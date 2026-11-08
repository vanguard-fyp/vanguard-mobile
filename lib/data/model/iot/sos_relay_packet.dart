import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';

/// An SOS written to a flood sensor over Bluetooth: hmac(4) + JSON. The hmac is
/// the first 4 bytes of HMAC-SHA256 over the JSON, and the sensor checks it. The
/// JSON has the same fields as `POST /incidents/assistance-requests`.
class SosRelayPacket {
  const SosRelayPacket._();

  /// The most one Bluetooth attribute can hold.
  static const maxLength = 512;

  static const _hmacLength = 4;
  static const _maxLocation = 80;
  static const _maxContact = 60;
  static const _minDescription = 40;

  /// Only what fits: long text is shortened and media is left out. Throws
  /// [ArgumentError] without a [client_request_id].
  static List<int> encode(Map<String, dynamic> payload) {
    final id = payload['client_request_id'];
    if (id is! String || id.isEmpty) {
      throw ArgumentError('An SOS needs a client_request_id to be relayed.');
    }
    var description = payload['description'] as String;
    final body = <String, dynamic>{
      'client_request_id': id,
      'request_type': payload['request_type'],
      if (payload['disaster_type'] != null)
        'disaster_type': payload['disaster_type'],
      'location': _shorten(payload['location'] as String, _maxLocation),
      'lat': payload['lat'],
      'lng': payload['lng'],
      'people_affected': payload['people_affected'],
      'reporter_contact': _shorten(
        payload['reporter_contact'] as String,
        _maxContact,
      ),
      'requested_at': payload['requested_at'] ?? myrIso(DateTime.now()),
    };

    while (true) {
      final json = utf8.encode(
        jsonEncode({...body, 'description': description}),
      );
      final over = json.length - (maxLength - _hmacLength);
      if (over <= 0) {
        final hmac = Hmac(
          sha256,
          utf8.encode(SensorAlertPacket.sharedKey),
        ).convert(json);
        return [...hmac.bytes.take(_hmacLength), ...json];
      }
      final characters = description.runes.length;
      if (characters <= _minDescription) {
        throw ArgumentError('This SOS is too long to relay.');
      }
      description = _shorten(
        description,
        max(_minDescription, characters - over),
      );
    }
  }

  static String _shorten(String text, int characters) =>
      String.fromCharCodes(text.runes.take(characters));
}
