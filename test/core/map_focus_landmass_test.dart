import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:vanguard_mobile/core/utils/landmass.dart';
import 'package:vanguard_mobile/data/model/map/map_focus.dart';

void main() {
  group('landmass', () {
    const kl = LatLng(3.139, 101.687);
    const kotaBharu = LatLng(6.125, 102.238);
    const johorBahru = LatLng(1.492, 103.741);
    const kotaKinabalu = LatLng(5.980, 116.073);
    const kuching = LatLng(1.553, 110.359);
    const sandakan = LatLng(5.839, 118.117);

    test('Peninsular to Sabah / Sarawak is separated by sea', () {
      expect(separatedBySea(kl, kotaKinabalu), isTrue);
      expect(separatedBySea(johorBahru, kuching), isTrue);
      expect(separatedBySea(kotaKinabalu, kotaBharu), isTrue);
    });

    test('same landmass is not', () {
      expect(separatedBySea(kl, kotaBharu), isFalse);
      expect(separatedBySea(kl, johorBahru), isFalse);
      expect(separatedBySea(kuching, kotaKinabalu), isFalse);
      expect(separatedBySea(kotaKinabalu, sandakan), isFalse);
    });

    test('unknown places are never blocked', () {
      expect(separatedBySea(kl, const LatLng(35.68, 139.69)), isFalse);
    });
  });

  group('MapFocus', () {
    test('search box shows the place, pin keeps the title', () {
      final f = MapFocus.fromQuery(Uri.parse(
        const MapFocus(
          point: LatLng(6.1, 102.2),
          name: 'Severe River Flooding',
          place: 'Kota Bharu, Kelantan',
        ).toLocation(),
      ).queryParameters)!;
      expect(f.name, 'Severe River Flooding');
      expect(f.searchText, 'Kota Bharu, Kelantan');
    });

    test('falls back to the name when no place is given', () {
      const f = MapFocus(point: LatLng(1, 1), name: 'PPS Dewan Orang Ramai');
      expect(f.searchText, 'PPS Dewan Orang Ramai');
      expect(Uri.parse(f.toLocation()).queryParameters.containsKey('place'), isFalse);
    });
  });
}
