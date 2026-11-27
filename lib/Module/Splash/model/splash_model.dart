/// Where the app goes after the splash.
enum SplashDestination { login, home }

/// Result of the splash start-up check.
class SplashModel {
  final SplashDestination destination;
  final bool hasSession;

  const SplashModel({required this.destination, required this.hasSession});
}
