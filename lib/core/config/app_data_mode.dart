/// Selects where feature data comes from at runtime.
///
/// The mobile application deliberately defaults to [mock].  The current
/// Vanguard API does not yet implement every mobile feature that existed in
/// the source application (contacts, matching, MFA, and voice assistance).
/// Set `APP_DATA_MODE=api` in `.env` only when an API implementation for the
/// feature is available.
enum AppDataMode { mock, api }

AppDataMode parseAppDataMode(String? value) {
  return value?.trim().toLowerCase() == 'api'
      ? AppDataMode.api
      : AppDataMode.mock;
}
