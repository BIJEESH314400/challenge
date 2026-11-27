/// All API endpoints in one place (same idea as the reference project).
/// The app talks to these URLs through [BaseAPIService]. Right now the
/// MockApiService answers them locally; a real backend would use the
/// same paths with an HTTP client.
class APIURLS {
  APIURLS._();

  static const String baseUrl = 'https://mock.marineinspect.io/';

  // Auth
  static const String login = 'demo/login';
  static const String logout = 'demo/logout';

  // Added as the modules are built, e.g.:
  // static const String parts = 'demo/parts';
  // static const String findings = 'demo/findings';
  // static const String inspections = 'demo/inspections';
}
