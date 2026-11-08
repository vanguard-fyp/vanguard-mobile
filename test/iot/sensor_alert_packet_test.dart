import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';

void main() {
  // Same test vector as the firmware's boot self-test.
  const vector = [
    0x01, 0x01, 0x00, 0x41, 0x00, 0x02, //
    0x2A, 0x00, 0xC8, 0x06, 0xBB, 0x0D,
  ];

  test('decodes the packet the firmware signs', () {
    final packet = SensorAlertPacket.tryParse(vector);
    expect(packet, isNotNull);
    expect(packet!.nodeId, 1);
    expect(packet.levelMm, 65);
    expect(packet.status, SensorStatus.critical);
    expect(packet.seq, 42);
  });

  test('rejects a forged status', () {
    final forged = [...vector]..[5] = 0x00;
    expect(SensorAlertPacket.tryParse(forged), isNull);
  });

  test('rejects a wrong signature, type or length', () {
    expect(SensorAlertPacket.tryParse([...vector]..[11] ^= 0xFF), isNull);
    expect(SensorAlertPacket.tryParse([...vector]..[0] = 0x02), isNull);
    expect(SensorAlertPacket.tryParse(vector.sublist(0, 11)), isNull);
    expect(SensorAlertPacket.tryParse(const []), isNull);
  });
}
