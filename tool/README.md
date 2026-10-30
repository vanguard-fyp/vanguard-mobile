# Mobile client configuration

Run `dart run tool/prepare_client_config.dart` from the mobile project before building or testing. It reads the existing local `.env` variants and writes five ignored public configuration assets under `assets/config/`.

Only explicitly allowlisted client settings are copied. Supabase service-role/secret keys and unknown settings are excluded; an administrator key in the public-key slot is rejected. The original environment files are preserved. Mobile profile changes use the signed-in user's client and must not construct an administrator client.

Use `--dart-define` or the isolated test definitions to select local test services. Never distribute the integration-test APK or its synthetic account definitions as a production build.
