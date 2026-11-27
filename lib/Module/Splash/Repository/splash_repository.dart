import '../../../core/model/user_model.dart';
import '../../../core/services/session_service.dart';
import '../model/splash_model.dart';

/// Start-up checks: is there a saved session (auto-login)?
/// Later: preload ship model / parts JSON here.
class SplashRepository {
  final SessionService _session;

  SplashRepository(this._session);

  Future<SplashModel> checkSession() async {
    // restoreSession() never throws: on any problem it returns null.
    final UserModel? user = await _session.restoreSession();
    final bool hasSession = user != null;
    return SplashModel(
      destination: hasSession ? SplashDestination.home : SplashDestination.login,
      hasSession: hasSession,
    );
  }
}
