/// Base URL of the billing API.
///
/// Defaults to the API deployed on Netlify Functions
/// (site `medic-billing-api`, team `haarish363`), which is always online and
/// connects to its managed Postgres database through `DATABASE_URL`
/// (currently Prisma Postgres).
///
/// For local development you can override it on the command line:
///
/// ```bash
/// flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:8899/api
/// ```
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://medic-billing-api.netlify.app/api',
  );
}
