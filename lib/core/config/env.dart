/// The production API (FR-G10, the user's request 2026-12-18: "point app
/// to triptel.co"). Beta stays one flag away:
/// `--dart-define=API_BASE_URL=https://beta.triptel.co/api/v1`.
const productionApiBaseUrl = 'https://triptel.co/api/v1';

/// App-wide environment config. Only `ApiClient` and `SupportSocket` (its
/// WS counterpart) read [apiBaseUrl]; nothing else in the app should
/// hardcode a host.
abstract final class Env {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: productionApiBaseUrl,
  );
}
