import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';
import 'package:vanguard_mobile/data/service/iot/ble_alert_scanner.dart';
import 'package:vanguard_mobile/data/service/iot/flood_alarm_notifier.dart';

enum FloodSensorPhase {
  off,
  starting,
  listening,
  bluetoothOff,
  permissionDenied,
  unsupported,
  failed,
}

class FloodSensorNode {
  const FloodSensorNode(this.packet, this.heardAt, this.remoteId);

  final SensorAlertPacket packet;
  final DateTime heardAt;

  /// The Bluetooth address to connect to it.
  final String remoteId;
}

class FloodSensorState {
  const FloodSensorState({
    this.phase = FloodSensorPhase.off,
    this.nodes = const {},
    this.now,
  });

  final FloodSensorPhase phase;
  final Map<int, FloodSensorNode> nodes;

  /// The time of the last update, for "signal lost" checks while rendering.
  final DateTime? now;

  bool isLost(FloodSensorNode node) =>
      now != null &&
      now!.difference(node.heardAt) >= FloodSensorCubit.lostAfter;

  FloodSensorState copyWith({
    FloodSensorPhase? phase,
    Map<int, FloodSensorNode>? nodes,
    DateTime? now,
  }) => FloodSensorState(
    phase: phase ?? this.phase,
    nodes: nodes ?? this.nodes,
    now: now ?? this.now,
  );
}

/// Hears nearby flood sensors and raises the alarm when one turns critical.
///
/// It lives outside the signed-in account, because a flood alarm must not
/// depend on who is signed in. Listening is opt-in, since it asks for Bluetooth
/// permission, and is remembered for the next launch.
class FloodSensorCubit extends Cubit<FloodSensorState> {
  FloodSensorCubit(
    this._scanner,
    this._notifier,
    this._preferences, {
    @visibleForTesting DateTime Function()? clock,
    @visibleForTesting Duration sensorSearch = const Duration(seconds: 8),
  }) : _clock = clock ?? DateTime.now,
       _sensorSearch = sensorSearch,
       super(const FloodSensorState());

  static const _enabledKey = 'flood_sensor_listening';

  /// A node broadcasts every second, so this much silence means it is out of
  /// range or off, and its last reading can no longer be trusted.
  static const lostAfter = Duration(seconds: 15);
  static const forgetAfter = Duration(minutes: 5);
  static const _lostCheckEvery = Duration(seconds: 5);

  final BleAlertScanner _scanner;
  final FloodAlarmNotifier _notifier;
  final SharedPreferences _preferences;
  final DateTime Function() _clock;
  final Duration _sensorSearch;

  StreamSubscription<HeardSensorPacket>? _packets;
  StreamSubscription<bool>? _bluetooth;
  Timer? _lostCheck;
  final _alarmed = <int>{};
  bool _enabled = false;

  /// Resumes listening if the user turned it on before.
  Future<void> restore() async {
    if (_preferences.getBool(_enabledKey) ?? false) await enable();
  }

  Future<void> enable() async {
    if (_enabled) return;
    _enabled = true;
    emit(state.copyWith(phase: FloodSensorPhase.starting));
    try {
      final access = await _scanner.requestAccess();
      if (!_enabled) return;
      if (access != BleAccess.granted) {
        _enabled = false;
        await _preferences.setBool(_enabledKey, false);
        emit(
          state.copyWith(
            phase: access == BleAccess.denied
                ? FloodSensorPhase.permissionDenied
                : FloodSensorPhase.unsupported,
          ),
        );
        return;
      }
      await _notifier.prepare();
      if (!_enabled) return;
      await _preferences.setBool(_enabledKey, true);
    } catch (e) {
      _enabled = false;
      _fail(e);
      return;
    }
    _packets = _scanner.packets.listen(_onPacket);
    _bluetooth = _scanner.bluetoothOn.listen(_onBluetooth);
    _lostCheck = Timer.periodic(_lostCheckEvery, (_) => checkLost());
  }

  /// The address of a sensor in range, or null if none answers in time. An SOS
  /// needs this even if the user never turned listening on.
  Future<String?> findSensor() async {
    await enable();
    final heard = _closestInTime(state);
    if (heard != null) return heard;
    try {
      return await stream
          .map(_closestInTime)
          .firstWhere((address) => address != null)
          .timeout(_sensorSearch);
    } on TimeoutException {
      return null;
    }
  }

  String? _closestInTime(FloodSensorState state) {
    final now = _clock();
    FloodSensorNode? best;
    for (final node in state.nodes.values) {
      if (now.difference(node.heardAt) < lostAfter &&
          (best == null || node.heardAt.isAfter(best.heardAt))) {
        best = node;
      }
    }
    return best?.remoteId;
  }

  Future<void> pauseScan() async {
    try {
      await _scanner.stopScan();
    } catch (e) {
      debugPrint('[FloodSensor] could not pause the scan: $e');
    }
  }

  Future<void> resumeScan() async {
    if (!_enabled || state.phase != FloodSensorPhase.listening) return;
    try {
      await _scanner.startScan();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> disable() async {
    _enabled = false;
    await _stopListening();
    await _preferences.setBool(_enabledKey, false);
    _alarmed.clear();
    emit(const FloodSensorState());
  }

  Future<void> _stopListening() async {
    await _packets?.cancel();
    await _bluetooth?.cancel();
    _packets = null;
    _bluetooth = null;
    _lostCheck?.cancel();
    _lostCheck = null;
    try {
      await _scanner.stopScan();
    } catch (e) {
      debugPrint('[FloodSensor] could not stop the scan: $e');
    }
  }

  // Android ends the scan when Bluetooth goes off, so it restarts here.
  Future<void> _onBluetooth(bool on) async {
    if (!on) {
      emit(state.copyWith(phase: FloodSensorPhase.bluetoothOff));
      return;
    }
    try {
      await _scanner.startScan();
      if (_enabled) emit(state.copyWith(phase: FloodSensorPhase.listening));
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object error) {
    debugPrint('[FloodSensor] could not start listening: $error');
    if (!isClosed) emit(state.copyWith(phase: FloodSensorPhase.failed));
  }

  void _onPacket(HeardSensorPacket heard) {
    final packet = heard.packet;
    if (packet.status != SensorStatus.critical) {
      _alarmed.remove(packet.nodeId);
    } else if (_alarmed.add(packet.nodeId)) {
      _notifier.showCritical(packet).catchError((Object e) {
        // Logged, not swallowed: a failure here means an alarm was lost.
        debugPrint('[FloodSensor] could not show the alarm: $e');
      });
    }

    // The scanner repeats each broadcast; only a new one is a new reading.
    if (state.nodes[packet.nodeId]?.packet.seq == packet.seq) return;
    final now = _clock();
    emit(
      state.copyWith(
        nodes: {
          ...state.nodes,
          packet.nodeId: FloodSensorNode(packet, now, heard.remoteId),
        },
        now: now,
      ),
    );
  }

  // A sensor that comes back still critical alarms again: the user may have
  // walked away from it and returned. Long gone sensors leave the screen.
  @visibleForTesting
  void checkLost() {
    final now = _clock();
    final next = state.copyWith(
      now: now,
      nodes: {
        for (final entry in state.nodes.entries)
          if (now.difference(entry.value.heardAt) < forgetAfter)
            entry.key: entry.value,
      },
    );
    for (final node in state.nodes.values) {
      if (next.isLost(node)) _alarmed.remove(node.packet.nodeId);
    }
    emit(next);
  }

  @override
  Future<void> close() async {
    _enabled = false;
    await _stopListening();
    return super.close();
  }
}
