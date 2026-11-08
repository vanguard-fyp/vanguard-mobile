import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';
import 'package:vanguard_mobile/data/model/iot/sos_relay_packet.dart';
import 'package:vanguard_mobile/data/service/iot/ble_alert_scanner.dart';
import 'package:vanguard_mobile/data/service/iot/flood_alarm_notifier.dart';
import 'package:vanguard_mobile/data/service/iot/sos_relay_service.dart';
import 'package:vanguard_mobile/domain/iot/flood_sensor_cubit.dart';
import 'package:vanguard_mobile/domain/iot/sos_relay_cubit.dart';

const _id = 'aaaaaaaa-1111-4111-8111-aaaaaaaaaaaa';

Map<String, dynamic> _payload({String description = 'Trapped on roof'}) => {
  'client_request_id': _id,
  'request_type': 'Rescue',
  'description': description,
  'location': 'Kg Sireh',
  'lat': 6.12,
  'lng': 102.24,
  'people_affected': 3,
  'reporter_contact': '0123456789',
  'media_urls': const <String>[],
  'requested_at': '2026-11-05T12:00:00+08:00',
};

class _FakeScanner implements BleAlertScanner {
  final packetSource = StreamController<HeardSensorPacket>.broadcast();
  final bluetoothSource = StreamController<bool>.broadcast();
  int scansStarted = 0;
  int scansStopped = 0;

  @override
  Stream<HeardSensorPacket> get packets => packetSource.stream;
  @override
  Stream<bool> get bluetoothOn => bluetoothSource.stream;
  @override
  Future<BleAccess> requestAccess() async => BleAccess.granted;
  @override
  Future<void> startScan() async => scansStarted++;
  @override
  Future<void> stopScan() async => scansStopped++;
}

class _FakeNotifier implements FloodAlarmNotifier {
  @override
  Future<void> prepare() async {}
  @override
  Future<void> showCritical(SensorAlertPacket packet) async {}
}

class _FakeLink implements SosRelayLink {
  final source = StreamController<SosSensorUpdate>.broadcast();
  final sent = <List<int>>[];
  bool closed = false;
  bool failSend = false;

  @override
  Stream<SosSensorUpdate> get updates => source.stream;

  @override
  Future<void> send(List<int> packet) async {
    if (failSend) throw StateError('write failed');
    sent.add(packet);
  }

  @override
  Future<void> close() async => closed = true;
}

class _FakeService implements SosRelayService {
  _FakeService(this.link);

  final _FakeLink link;
  int failuresLeft = 0;
  final connectedTo = <String>[];

  @override
  Future<SosRelayLink> connect(String remoteId) async {
    if (failuresLeft > 0) {
      failuresLeft--;
      throw StateError('connect failed');
    }
    connectedTo.add(remoteId);
    return link;
  }
}

void main() {
  group('SosRelayPacket', () {
    test('signs the JSON the way the sensor checks it', () {
      final packet = SosRelayPacket.encode(_payload());
      final json = packet.sublist(4);
      final hmac = Hmac(
        sha256,
        utf8.encode(SensorAlertPacket.sharedKey),
      ).convert(json);
      expect(packet.sublist(0, 4), hmac.bytes.sublist(0, 4));

      final body = jsonDecode(utf8.decode(json)) as Map<String, dynamic>;
      expect(body['client_request_id'], _id);
      expect(body['lat'], 6.12);
      expect(body['description'], 'Trapped on roof');
      expect(body.containsKey('media_urls'), isFalse);
    });

    test('shortens long text to fit one Bluetooth write', () {
      final packet = SosRelayPacket.encode(
        _payload(description: 'Air naik 水位上升 ' * 40),
      );
      expect(packet.length, lessThanOrEqualTo(SosRelayPacket.maxLength));
      final body = jsonDecode(utf8.decode(packet.sublist(4))) as Map;
      expect(body['description'], startsWith('Air naik'));
    });

    test('refuses an SOS with no request ID', () {
      expect(
        () => SosRelayPacket.encode(_payload()..remove('client_request_id')),
        throwsArgumentError,
      );
    });
  });

  group('SosSensorUpdate', () {
    test('parses the sensor status and ignores anything else', () {
      final update = SosSensorUpdate.tryParse(
        utf8.encode('$_id|delivered|SOS-2026-001'),
      )!;
      expect(update.requestId, _id);
      expect(update.state, SosSensorState.delivered);
      expect(update.reference, 'SOS-2026-001');
      expect(
        SosSensorUpdate.tryParse(utf8.encode('$_id|waiting|'))!.reference,
        isNull,
      );
      expect(SosSensorUpdate.tryParse(utf8.encode('garbage')), isNull);
      expect(SosSensorUpdate.tryParse(utf8.encode('$_id|odd|')), isNull);
    });
  });

  group('SosRelayCubit', () {
    late _FakeScanner scanner;
    late FloodSensorCubit sensors;
    late _FakeLink link;
    late _FakeService service;
    late SosRelayCubit cubit;

    Future<void> tick() => Future<void>.delayed(Duration.zero);

    Future<void> hearSensor() async {
      await sensors.enable();
      scanner.bluetoothSource.add(true);
      await tick();
      scanner.packetSource.add((
        packet: const SensorAlertPacket(
          nodeId: 1,
          levelMm: 10,
          status: SensorStatus.normal,
          seq: 1,
        ),
        remoteId: 'AA:BB',
      ));
      await tick();
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      scanner = _FakeScanner();
      sensors = FloodSensorCubit(
        scanner,
        _FakeNotifier(),
        await SharedPreferences.getInstance(),
        sensorSearch: const Duration(milliseconds: 20),
      );
      link = _FakeLink();
      service = _FakeService(link);
      cubit = SosRelayCubit(
        service,
        sensors,
        confirmationWait: const Duration(milliseconds: 50),
      );
    });

    tearDown(() async {
      await cubit.close();
      await sensors.close();
    });

    test('says received by officers only once the sensor confirms', () async {
      await hearSensor();
      final done = cubit.relay(_payload());
      await tick();
      await tick();
      expect(cubit.state.stage, SosRelayStage.sentToSensor);
      expect(link.sent, hasLength(1));
      expect(service.connectedTo, ['AA:BB']);

      link.source.add(const SosSensorUpdate(_id, SosSensorState.waiting, null));
      await tick();
      expect(cubit.state.stage, SosRelayStage.sentToSensor);

      link.source.add(
        const SosSensorUpdate(_id, SosSensorState.delivered, 'SOS-2026-001'),
      );
      expect(await done, SosRelayStage.delivered);
      expect(cubit.state.reference, 'SOS-2026-001');
      expect(link.closed, isTrue);
    });

    test('a delivery report for another SOS changes nothing', () async {
      await hearSensor();
      final done = cubit.relay(_payload());
      await tick();
      await tick();
      link.source.add(
        const SosSensorUpdate(
          'other',
          SosSensorState.delivered,
          'SOS-2026-009',
        ),
      );
      expect(await done, SosRelayStage.sentToSensor);
      expect(cubit.state.reference, isNull);
    });

    test('with no confirmation it stays sent to sensor', () async {
      await hearSensor();
      expect(await cubit.relay(_payload()), SosRelayStage.sentToSensor);
      expect(cubit.state.stage, SosRelayStage.sentToSensor);
      expect(link.closed, isTrue);
    });

    test('a sensor that refuses it counts as failed', () async {
      await hearSensor();
      final done = cubit.relay(_payload());
      await tick();
      await tick();
      link.source.add(const SosSensorUpdate(_id, SosSensorState.full, null));
      expect(await done, SosRelayStage.failed);
    });

    test('no sensor heard means no sensor, and turns listening on', () async {
      expect(await cubit.relay(_payload()), SosRelayStage.noSensor);
      expect(scanner.packetSource.hasListener, isTrue);
      expect(service.connectedTo, isEmpty);
    });

    test('a sensor heard during the search is used', () async {
      final done = cubit.relay(_payload());
      await tick();
      scanner.bluetoothSource.add(true);
      await tick();
      scanner.packetSource.add((
        packet: const SensorAlertPacket(
          nodeId: 1,
          levelMm: 10,
          status: SensorStatus.normal,
          seq: 1,
        ),
        remoteId: 'CC:DD',
      ));
      expect(await done, SosRelayStage.sentToSensor);
      expect(service.connectedTo, ['CC:DD']);
    });

    test('retries the connection, and resumes the scan either way', () async {
      await hearSensor();
      final startedBefore = scanner.scansStarted;
      service.failuresLeft = 2;
      expect(await cubit.relay(_payload()), SosRelayStage.sentToSensor);
      expect(scanner.scansStopped, 1);
      expect(scanner.scansStarted, startedBefore + 1);

      service.failuresLeft = 3;
      expect(await cubit.relay(_payload()), SosRelayStage.failed);
      expect(scanner.scansStarted, startedBefore + 2);
    });

    test('a failed write is a failure and closes the connection', () async {
      await hearSensor();
      link.failSend = true;
      expect(await cubit.relay(_payload()), SosRelayStage.failed);
      expect(link.closed, isTrue);
    });

    test('a second call joins the relay under way', () async {
      await hearSensor();
      final first = cubit.relay(_payload());
      final second = cubit.relay(_payload());
      await Future.wait([first, second]);
      expect(link.sent, hasLength(1));
    });
  });
}
