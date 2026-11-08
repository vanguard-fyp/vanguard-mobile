import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';
import 'package:vanguard_mobile/data/service/iot/ble_alert_scanner.dart';
import 'package:vanguard_mobile/data/service/iot/flood_alarm_notifier.dart';
import 'package:vanguard_mobile/domain/iot/flood_sensor_cubit.dart';

class _FakeScanner implements BleAlertScanner {
  final packetSource = StreamController<HeardSensorPacket>.broadcast();
  final bluetoothSource = StreamController<bool>.broadcast();
  BleAccess access = BleAccess.granted;
  int scansStarted = 0;
  int scansStopped = 0;

  @override
  Stream<HeardSensorPacket> get packets => packetSource.stream;

  @override
  Stream<bool> get bluetoothOn => bluetoothSource.stream;

  @override
  Future<BleAccess> requestAccess() async => access;

  @override
  Future<void> startScan() async => scansStarted++;

  @override
  Future<void> stopScan() async => scansStopped++;
}

class _FakeNotifier implements FloodAlarmNotifier {
  final alarms = <SensorAlertPacket>[];

  @override
  Future<void> prepare() async {}

  @override
  Future<void> showCritical(SensorAlertPacket packet) async =>
      alarms.add(packet);
}

SensorAlertPacket _packet(SensorStatus status, int seq, {int node = 1}) =>
    SensorAlertPacket(nodeId: node, levelMm: 65, status: status, seq: seq);

void main() {
  late _FakeScanner scanner;
  late _FakeNotifier notifier;
  late SharedPreferences preferences;
  late FloodSensorCubit cubit;
  late DateTime now;

  Future<void> hear(SensorAlertPacket packet) async {
    scanner.packetSource.add((packet: packet, remoteId: 'AA:BB'));
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    scanner = _FakeScanner();
    notifier = _FakeNotifier();
    now = DateTime.utc(2026, 11, 3, 12);
    cubit = FloodSensorCubit(scanner, notifier, preferences, clock: () => now);
  });

  tearDown(() => cubit.close());

  test('alarms once per critical episode, not per broadcast', () async {
    await cubit.enable();
    await hear(_packet(SensorStatus.warning, 1));
    expect(notifier.alarms, isEmpty);

    await hear(_packet(SensorStatus.critical, 2));
    await hear(_packet(SensorStatus.critical, 2));
    await hear(_packet(SensorStatus.critical, 3));
    expect(notifier.alarms, hasLength(1));

    await hear(_packet(SensorStatus.normal, 4));
    await hear(_packet(SensorStatus.critical, 5));
    expect(notifier.alarms, hasLength(2));
  });

  test('each sensor alarms on its own', () async {
    await cubit.enable();
    await hear(_packet(SensorStatus.critical, 1));
    await hear(_packet(SensorStatus.critical, 1, node: 2));
    expect(notifier.alarms.map((p) => p.nodeId), [1, 2]);
    expect(cubit.state.nodes.keys, containsAll([1, 2]));
  });

  test('a sensor gone silent counts as lost', () async {
    await cubit.enable();
    await hear(_packet(SensorStatus.critical, 1));
    final node = cubit.state.nodes[1]!;
    expect(cubit.state.isLost(node), isFalse);
    now = now.add(FloodSensorCubit.lostAfter);
    expect(cubit.state.copyWith(now: now).isLost(node), isTrue);
  });

  test('a lost sensor alarms again on return, then is forgotten', () async {
    await cubit.enable();
    await hear(_packet(SensorStatus.critical, 1));
    now = now.add(FloodSensorCubit.lostAfter);
    cubit.checkLost();
    expect(cubit.state.nodes, contains(1));

    await hear(_packet(SensorStatus.critical, 2));
    expect(notifier.alarms, hasLength(2));

    now = now.add(FloodSensorCubit.forgetAfter);
    cubit.checkLost();
    expect(cubit.state.nodes, isEmpty);
  });

  test('scans only once Bluetooth is on, and shows when it is off', () async {
    await cubit.enable();
    scanner.bluetoothSource.add(false);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.phase, FloodSensorPhase.bluetoothOff);
    expect(scanner.scansStarted, 0);

    scanner.bluetoothSource.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.phase, FloodSensorPhase.listening);
    expect(scanner.scansStarted, 1);
  });

  test('a denied permission stops listening and is not remembered', () async {
    scanner.access = BleAccess.denied;
    await cubit.enable();
    expect(cubit.state.phase, FloodSensorPhase.permissionDenied);
    expect(preferences.getBool('flood_sensor_listening'), isFalse);
    expect(scanner.packetSource.hasListener, isFalse);
  });

  test('listening is remembered until turned off', () async {
    await cubit.restore();
    expect(scanner.packetSource.hasListener, isFalse);

    await cubit.enable();
    expect(preferences.getBool('flood_sensor_listening'), isTrue);
    await cubit.close();

    final next = FloodSensorCubit(scanner, notifier, preferences);
    await next.restore();
    expect(scanner.packetSource.hasListener, isTrue);

    await next.disable();
    expect(next.state.phase, FloodSensorPhase.off);
    expect(preferences.getBool('flood_sensor_listening'), isFalse);
    expect(scanner.packetSource.hasListener, isFalse);
    await next.close();
  });
}
