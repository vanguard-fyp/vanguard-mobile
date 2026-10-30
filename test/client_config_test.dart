import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/prepare_client_config.dart' as generator;

void main() {
  late Directory root;
  setUp(
    () => root = Directory.systemTemp.createTempSync('vanguard-public-config-'),
  );
  tearDown(() => root.deleteSync(recursive: true));

  test('mobile assets exclude privileged and unknown settings', () {
    File('${root.path}/.env').writeAsStringSync(
      'API_BASE_URL=http://localhost:8010/api/v1\nFLUTTER_SUPABASE_SERVICE_ROLE_KEY=synthetic-secret\nUNRELATED_PRIVATE_KEY=another-secret\n',
    );
    generator.prepareClientConfig(root);
    final asset = File('${root.path}/assets/config/.env.public')
        .readAsStringSync();
    expect(asset, contains('API_BASE_URL=http://localhost:8010/api/v1'));
    expect(asset, isNot(contains('synthetic-secret')));
    expect(asset, isNot(contains('another-secret')));
    expect(
      File('${root.path}/.env').readAsStringSync(),
      contains('synthetic-secret'),
    );
  });

  test('a privileged key in the public-key slot is rejected', () {
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'role': 'service_role'})))
        .replaceAll('=', '');
    File('${root.path}/.env')
        .writeAsStringSync('SUPABASE_KEY=header.$payload.signature\n');
    expect(() => generator.prepareClientConfig(root), throwsStateError);
    expect(
      File('${root.path}/assets/config/.env.public').existsSync(),
      isFalse,
    );
  });
}
