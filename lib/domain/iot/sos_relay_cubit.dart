import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/model/iot/sos_relay_packet.dart';
import 'package:vanguard_mobile/data/service/iot/sos_relay_service.dart';
import 'package:vanguard_mobile/domain/iot/flood_sensor_cubit.dart';

enum SosRelayStage {
  idle,
  searching,
  sending,

  /// The sensor holds it. Officers have NOT confirmed it yet.
  sentToSensor,

  /// The backend has it, so officers can see it.
  delivered,
  noSensor,
  failed,
}

class SosRelayState {
  const SosRelayState({this.stage = SosRelayStage.idle, this.reference});

  final SosRelayStage stage;

  /// The SOS-YYYY-NNN reference, once delivered.
  final String? reference;
}

/// Sends an SOS made with no internet through a flood sensor in Bluetooth range.
///
/// Says it reached officers only after the sensor reports that the backend
/// confirmed it. An SOS it could only hand over stays at [sentToSensor].
class SosRelayCubit extends Cubit<SosRelayState> {
  SosRelayCubit(
    this._service,
    this._sensors, {
    @visibleForTesting Duration confirmationWait = const Duration(seconds: 60),
  }) : _confirmationWait = confirmationWait,
       super(const SosRelayState());

  static const _connectAttempts = 3;

  final SosRelayService _service;
  final FloodSensorCubit _sensors;
  final Duration _confirmationWait;
  Future<SosRelayStage>? _active;

  /// Relays [payload] and returns where it got to. While one is under way, a
  /// second call joins it.
  Future<SosRelayStage> relay(Map<String, dynamic> payload) =>
      _active ??= _run(payload).whenComplete(() => _active = null);

  void dismiss() {
    if (_active == null) emit(const SosRelayState());
  }

  Future<SosRelayStage> _run(Map<String, dynamic> payload) async {
    final SosRelayLink link;
    final List<int> packet;
    try {
      packet = SosRelayPacket.encode(payload);
      _emit(SosRelayStage.searching);
      final sensor = await _sensors.findSensor();
      if (sensor == null) return _emit(SosRelayStage.noSensor);
      _emit(SosRelayStage.sending);
      link = await _connect(sensor);
    } catch (e) {
      debugPrint('[SosRelay] could not reach a sensor: $e');
      return _emit(SosRelayStage.failed);
    }

    final requestId = payload['client_request_id'] as String;
    final outcome = Completer<SosSensorUpdate?>();
    final updates = link.updates
        .where((update) => update.requestId == requestId)
        .listen(
          (update) {
            if (update.state != SosSensorState.waiting &&
                !outcome.isCompleted) {
              outcome.complete(update);
            }
          },
          onDone: () {
            if (!outcome.isCompleted) outcome.complete(null);
          },
          onError: (Object _) {
            if (!outcome.isCompleted) outcome.complete(null);
          },
        );
    try {
      await link.send(packet);
      _emit(SosRelayStage.sentToSensor);
      final update = await outcome.future.timeout(
        _confirmationWait,
        onTimeout: () => null,
      );
      return switch (update?.state) {
        SosSensorState.delivered => _emit(
          SosRelayStage.delivered,
          reference: update!.reference,
        ),
        SosSensorState.rejected ||
        SosSensorState.full => _emit(SosRelayStage.failed),
        // The sensor keeps retrying on its own, but nothing has confirmed it.
        _ => SosRelayStage.sentToSensor,
      };
    } catch (e) {
      debugPrint('[SosRelay] could not send to the sensor: $e');
      return _emit(SosRelayStage.failed);
    } finally {
      await updates.cancel();
      try {
        await link.close();
      } catch (e) {
        debugPrint('[SosRelay] could not disconnect: $e');
      }
    }
  }

  // Many phones fail to connect during a scan, so it pauses just for this.
  Future<SosRelayLink> _connect(String sensor) async {
    await _sensors.pauseScan();
    try {
      for (var attempt = 1; ; attempt++) {
        try {
          return await _service.connect(sensor);
        } catch (e) {
          if (attempt >= _connectAttempts) rethrow;
          debugPrint('[SosRelay] connect attempt $attempt failed: $e');
        }
      }
    } finally {
      await _sensors.resumeScan();
    }
  }

  SosRelayStage _emit(SosRelayStage stage, {String? reference}) {
    if (!isClosed) emit(SosRelayState(stage: stage, reference: reference));
    return stage;
  }
}
