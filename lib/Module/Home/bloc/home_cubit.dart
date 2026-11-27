import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Login/Repository/login_repository.dart';
import 'home_state.dart';

/// Home ViewModel (placeholder for now): current user + logout.
class HomeCubit extends Cubit<HomeState> {
  HomeCubit({SessionService? session, LoginRepository? loginRepository})
      : this._(
          session ?? getIt<SessionService>(),
          loginRepository ?? getIt<LoginRepository>(),
        );

  HomeCubit._(SessionService session, this._loginRepository)
      : super(HomeState(user: session.currentUser));

  final LoginRepository _loginRepository;

  /// Calls demo/logout and clears the saved session.
  Future<void> logout() async {
    await _loginRepository.logout();
    if (isClosed) return;
    emit(state.copyWith(loggedOut: true));
  }
}
