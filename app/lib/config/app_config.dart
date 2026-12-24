/// Build-time configuration injected via `--dart-define`.
///
/// Example:
/// ```bash
/// flutter run \
///   --dart-define=RATMAP_API_URL=http://127.0.0.1:8000 \
///   --dart-define=RATMAP_API_KEY=dev-secret-key
/// ```
abstract final class AppConfig {
  /// Backend base URL injected via `--dart-define=RATMAP_API_URL=...`.
  /// Defaults to empty so the app stays cleanly offline until the API is ready.
  static const String apiBaseUrl = String.fromEnvironment(
    'RATMAP_API_URL',
    defaultValue: '',
  );

  static const String apiKey = String.fromEnvironment(
    'RATMAP_API_KEY',
    defaultValue: '',
  );

  /// URL to download the offline Mekelle `.pmtiles` archive inside the app,
  /// keeping the APK tiny. Override via `--dart-define=RATMAP_MAP_URL=...`.
  static const String mekelleMapUrl = String.fromEnvironment(
    'RATMAP_MAP_URL',
    defaultValue: '',
  );

  /// Default Mekelle, Ethiopia map center until the first GPS fix arrives.
  static const double defaultLatitude = 13.4967;
  static const double defaultLongitude = 39.4753;
  static const double defaultZoom = 14.0;
}
