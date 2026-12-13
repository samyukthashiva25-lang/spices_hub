/// API endpoint configuration.
///
/// Override at build time with:
///   flutter run --dart-define=API_BASE_URL=http://localhost:8080
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://spiceshub-production-2783.up.railway.app',
);

const String apiRoot = '$apiBaseUrl/api';

/// Network timeout applied to every API call.
const Duration apiTimeout = Duration(seconds: 20);
