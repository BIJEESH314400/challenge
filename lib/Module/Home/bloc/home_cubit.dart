import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/commonApiBloc/commonStateBloc.dart';
import '../../../core/model/user_model.dart';
import '../../../core/network/results.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../Repository/home_repository.dart';
import '../model/dashboard_model.dart';

/// Home ViewModel. Uses the shared APIState:
/// ApiLoading -> ApiSuccess<DashboardModel> | ApiFailure (with Retry).
class HomeCubit extends Cubit<APIState> {
  HomeCubit({HomeRepository? repository, SessionService? session})
      : _repository = repository ?? getIt<HomeRepository>(),
        user = (session ?? getIt<SessionService>()).currentUser,
        super(ApiInitial());

  final HomeRepository _repository;

  /// Logged-in user for the header (doesn't change while on Home).
  final UserModel? user;

  /// First load / Retry: shows the skeleton while loading.
  Future<void> loadDashboard() async {
    emit(ApiLoading());
    await _fetch();
  }

  /// Pull-to-refresh: keeps the current content on screen (the
  /// RefreshIndicator already shows progress), then swaps in new data.
  Future<void> refresh() => _fetch();

  Future<void> _fetch() async {
    final APIResult<DashboardModel> result = await _repository.getDashboard();
    if (isClosed) return;
    switch (result) {
      case Success(:final model):
        emit(ApiSuccess<DashboardModel>(model));
      case Failure(:final errorMessage, :final errorCode):
        emit(ApiFailure(errorMessage, errorCode));
    }
  }
}
