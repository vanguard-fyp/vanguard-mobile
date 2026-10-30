import 'dart:convert';
import 'dart:io';

/// Raw environment files remain local; mobile assets contain public settings only.
void main(List<String> arguments) =>
    prepareClientConfig(Directory(arguments.isEmpty ? '.' : arguments.first));

void prepareClientConfig(Directory root) {
  const publicKeys = {
    'APP_DATA_MODE',
    'API_BASE_URL',
    'FLUTTER_API_BASE_URL',
    'HOST_IP',
    'LOCAL_IP',
    'FLUTTER_SUPABASE_PROJECT_URL',
    'SUPABASE_URL',
    'FLUTTER_SUPABASE_PUBLISHABLE_KEY',
    'SUPABASE_KEY',
    'FLUTTER_SUPABASE_GOOGLE_WEBCLIENT',
    'FLUTTER_SUPABASE_GOOGLE_ANDROIDCLIENT',
    'FLUTTER_SUPABASE_RESET_PASSWORD_ROUTE_WEB',
    'FLUTTER_SUPABASE_RESET_PASSWORD_ROUTE',
    'FLUTTER_AGORA_APP_ID',
    'FLUTTER_AI_UID',
    'FLUTTER_PORCUPINE_ACCESS_KEY',
  };
  final directory = Directory('${root.path}/assets/config')
    ..createSync(recursive: true);
  for (final flavor in [
    '',
    'development',
    'physical',
    'production',
    'staging',
  ]) {
    final suffix = flavor.isEmpty ? '' : '.$flavor';
    final source = File('${root.path}/.env$suffix');
    final lines = <String>[
      '# Generated public mobile settings. Run dart run tool/prepare_client_config.dart.',
    ];
    if (source.existsSync()) {
      for (var line in source.readAsLinesSync()) {
        line = line.trim().replaceFirst(RegExp(r'^export\s+'), '');
        final separator = line.indexOf('=');
        if (separator < 1 || line.startsWith('#')) continue;
        final key = line.substring(0, separator).trim();
        if (!publicKeys.contains(key)) continue;
        final value = line
            .substring(separator + 1)
            .trim()
            .replaceAll(RegExp(r'''^['"]|['"]$'''), '');
        if (key == 'SUPABASE_KEY' ||
            key == 'FLUTTER_SUPABASE_PUBLISHABLE_KEY') {
          if (value.startsWith('sb_secret_')) {
            throw StateError('$key must be a public Supabase key');
          }
          if (value.split('.').length == 3) {
            final claims = jsonDecode(
              utf8.decode(
                base64Url.decode(base64Url.normalize(value.split('.')[1])),
              ),
            ) as Map;
            if (claims['role'] != 'anon') {
              throw StateError('$key must have the anon role');
            }
          }
        }
        lines.add(line);
      }
    }
    File('${directory.path}/.env.public$suffix')
        .writeAsStringSync('${lines.join('\n')}\n');
  }
  stdout.writeln(
    'Generated public configurations for five mobile environments; privileged settings excluded.',
  );
}
