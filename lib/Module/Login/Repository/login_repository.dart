import '../../../core/model/user_model.dart';
import '../../../core/network/apiService.dart';
import '../../../core/network/apiServiceHandle.dart';
import '../../../core/network/apiUrls.dart';
import '../../../core/network/results.dart';
import '../../../core/services/session_service.dart';
import '../model/login_request_model.dart';
import '../model/login_response_model.dart';

/// Login data access:
///   1. POST demo/login through [BaseAPIService]
///   2. [APIServiceHandlerImpl] checks StatusCode and parses the model
///   3. on success, save token + user in [SessionService]
class LoginRepository {
  final BaseAPIService _apiService;
  final APIServiceHandlerImpl _apiHandler;
  final SessionService _session;

  LoginRepository(this._apiService, this._apiHandler, this._session);

  Future<APIResult<UserModel>> login(LoginRequestModel request) async {
    try {
      final APIResult<ApiResponse> response =
          await _apiService.postAPICall(APIURLS.login, request.toJson());

      final APIResult<LoginResponseModel> result =
          _apiHandler.getSuccessErrorHandler<LoginResponseModel>(
        response,
        fromJson: LoginResponseModel.fromJson,
      );

      switch (result) {
        case Success(:final model):
          await _session.saveSession(token: model.token, user: model.user);
          return Success(model.user);
        case Failure(:final errorMessage, :final errorCode):
          return Failure(errorMessage: errorMessage, errorCode: errorCode);
      }
    } catch (_) {
      return const Failure(
        errorMessage: 'Something went wrong. Please try again.',
        errorCode: '-500',
      );
    }
  }

  /// POST demo/logout, then clear the local session.
  /// The local session is cleared even if the server call fails,
  /// so the user is never stuck logged in.
  Future<void> logout() async {
    try {
      await _apiService.postAPICall(APIURLS.logout, const {});
    } finally {
      await _session.clearSession();
    }
  }
}
