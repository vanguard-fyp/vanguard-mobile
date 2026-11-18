import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/core/utils/address.dart';

void main() {
  test('a full stored address is not repeated', () {
    expect(
      joinAddress([
        'Jalan Reko, 43000 Kajang, Selangor, Malaysia',
        'Kajang',
        'Selangor',
        '43000',
      ]),
      'Jalan Reko, 43000 Kajang, Selangor, Malaysia',
    );
  });

  test('repeats inside the stored text are dropped too', () {
    expect(
      joinAddress([
        'Kuantan, Pahang, 25000, Malaysia, Pahang, 25000, Malaysia',
      ]),
      'Kuantan, Pahang, 25000, Malaysia',
    );
  });

  test('a short location gets its district, state and postcode', () {
    expect(
      joinAddress([
        'Taman Sri Muda',
        'Shah Alam',
        'Selangor',
        '40400',
        null,
        '',
      ]),
      'Taman Sri Muda, Shah Alam, Selangor, 40400',
    );
  });

  test('a fuller later part replaces a shorter one', () {
    expect(joinAddress(['43000', '43000 Kajang']), '43000 Kajang');
  });

  test('a word inside a longer name is not treated as a repeat', () {
    expect(joinAddress(['Kota Bharu', 'Bharu']), 'Kota Bharu');
    expect(joinAddress(['Kelantan', 'Kelantan Utara']), 'Kelantan Utara');
  });
}
