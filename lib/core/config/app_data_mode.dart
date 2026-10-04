/// Selects where feature data comes from at runtime.
///
/// The app now runs against live backends (Supabase + the Vanguard FastAPI)
/// by default. Mock data has been retired, so [api] is the default and the
/// only actively wired mode. [mock] is retained for compatibility with code
/// that still references the enum, but is no longer selected automatically.
enum AppDataMode { mock, api }

AppDataMode parseAppDataMode(String? value) {
  // Default to live/api. Only an explicit APP_DATA_MODE=mock opts back out.
  return value?.trim().toLowerCase() == 'mock'
      ? AppDataMode.mock
      : AppDataMode.api;
}
