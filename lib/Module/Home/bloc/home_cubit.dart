import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/commonApiBloc/commonStateBloc.dart';
import '../../../core/model/user_model.dart';
import '../../../core/network/results.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Findings/Repository/findings_repository.dart';
import '../Repository/home_repository.dart';
import '../model/dashboard_model.dart';

/// Home ViewModel. Uses the shared APIState:
/// ApiLoading -> ApiSuccess<DashboardModel> | ApiFailure (with Retry).
class HomeCubit extends Cubit<APIState> {
  HomeCubit({HomeRepository? repository, SessionService? session})
      : _repository = repository ?? getIt<HomeRepository>(),
        user = (session ?? getIt<SessionService>()).currentUser,
        super(ApiInitial()) {
    _findings = getIt.isRegistered<FindingsRepository>()
        ? getIt<FindingsRepository>()
        : null;
    _findings?.changes.addListener(_onFindingsChanged);
  }

  final HomeRepository _repository;

  /// Open findings / Pending must follow changes made on other tabs
  /// (the Home tab stays alive in the background).
  FindingsRepository? _findings;

  void _onFindingsChanged() {
    if (isClosed || state is! ApiSuccess) return;
    refresh();
  }

  @override
  Future<void> close() {
    _findings?.changes.removeListener(_onFindingsChanged);
    return super.close();
  }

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
