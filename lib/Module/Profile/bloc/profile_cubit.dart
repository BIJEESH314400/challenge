import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Login/Repository/login_repository.dart';
import 'profile_state.dart';

/// Profile ViewModel: current user + logout.
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({SessionService? session, LoginRepository? loginRepository})
      : _loginRepository = loginRepository ?? getIt<LoginRepository>(),
        super(ProfileState(
          user: (session ?? getIt<SessionService>()).currentUser,
        ));

  final LoginRepository _loginRepository;

  /// Calls demo/logout and clears the saved session.
  Future<void> logout() async {
    if (state.isLoggingOut) return;
    emit(state.copyWith(isLoggingOut: true));
    await _loginRepository.logout();
    if (isClosed) return;
    emit(state.copyWith(isLoggingOut: false, loggedOut: true));
  }
}
