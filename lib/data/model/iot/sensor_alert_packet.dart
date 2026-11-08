import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum SensorStatus { normal, warning, critical, fault }

/// The 12-byte broadcast from a flood sensor node, as in
/// `vanguard-iot/esp32s3_flood_node`: type(1) node_id(2) level_mm(2) status(1)
/// seq(2) hmac(4), little-endian. The hmac is the first 4 bytes of HMAC-SHA256
/// over the first 8 bytes.
class SensorAlertPacket {
  const SensorAlertPacket({
    required this.nodeId,
    required this.levelMm,
    required this.status,
    required this.seq,
  });

  /// Bluetooth SIG ID reserved for testing, used by the prototype nodes.
  static const companyId = 0xFFFF;
  static const length = 12;

  static const _type = 0x01;
  static const _signedLength = 8;
  static const _hmacLength = 4;

  // Prototype key, shared with the firmware. A real deployment needs one key
  // per node, because anyone can read a key out of the app.
  static const sharedKey = 'vanguard-dev-key-change-me';

  final int nodeId;
  final int levelMm;
  final SensorStatus status;
  final int seq;

  /// The packet in [bytes], or null if it isn't a genuine sensor broadcast.
  static SensorAlertPacket? tryParse(List<int> bytes) {
    if (bytes.length != length || bytes[0] != _type) return null;
    final expected = _sign(bytes.sublist(0, _signedLength));
    for (var i = 0; i < _hmacLength; i++) {
      if (bytes[_signedLength + i] != expected[i]) return null;
    }
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final status = data.getUint8(5);
    if (status >= SensorStatus.values.length) return null;
    return SensorAlertPacket(
      nodeId: data.getUint16(1, Endian.little),
      levelMm: data.getUint16(3, Endian.little),
      status: SensorStatus.values[status],
      seq: data.getUint16(6, Endian.little),
    );
  }

  static List<int> _sign(List<int> signed) =>
      Hmac(sha256, utf8.encode(sharedKey)).convert(signed).bytes;
}
