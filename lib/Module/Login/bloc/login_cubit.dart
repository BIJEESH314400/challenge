import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/commonApiBloc/commonStateBloc.dart';
import '../../../core/model/user_model.dart';
import '../../../core/network/results.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../Repository/login_repository.dart';
import '../model/login_request_model.dart';

/// ViewModel for the login screen. Uses the shared [APIState]:
/// ApiInitial -> ApiLoading -> ApiSuccess<UserModel> | ApiFailure
class LoginCubit extends Cubit<APIState> {
  LoginCubit({LoginRepository? repository})
      : _repository = repository ?? getIt<LoginRepository>(),
        super(ApiInitial());

  final LoginRepository _repository;

  Future<void> login({required String email, required String password}) async {
    // Ignore double taps while a request is running.
    if (state is ApiLoading) return;
    emit(ApiLoading());

    final APIResult<UserModel> result = await _repository.login(
      LoginRequestModel(email: email, password: password),
    );
    if (isClosed) return;

    switch (result) {
      case Success<UserModel>(:final model):
        emit(ApiSuccess<UserModel>(model));
      case Failure<UserModel>(:final errorMessage, :final errorCode):
        emit(ApiFailure(errorMessage, errorCode));
    }
  }

  /// Hide the error banner as soon as the user edits a field.
  void clearError() {
    if (state is ApiFailure) emit(ApiInitial());
  }
}
