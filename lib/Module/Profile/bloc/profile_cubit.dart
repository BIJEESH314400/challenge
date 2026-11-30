import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/model/user_model.dart';
import '../../../core/network/results.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Findings/Repository/findings_repository.dart';
import '../../Findings/model/finding_record.dart';
import '../../Login/Repository/login_repository.dart';
import '../../PartRecord/Repository/inspection_repository.dart';
import '../../PartRecord/model/inspection_record_model.dart';
import 'profile_state.dart';

/// Profile ViewModel: current user, their stats, and logout.
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    SessionService? session,
    LoginRepository? loginRepository,
    InspectionRepository? inspections,
    FindingsRepository? findings,
  })  : _loginRepository = loginRepository ?? getIt<LoginRepository>(),
        _inspections = inspections ??
            (getIt.isRegistered<InspectionRepository>()
                ? getIt<InspectionRepository>()
                : null),
        _findings = findings ??
            (getIt.isRegistered<FindingsRepository>()
                ? getIt<FindingsRepository>()
                : null),
        super(ProfileState(
          user: (session ?? getIt<SessionService>()).currentUser,
        ));

  final LoginRepository _loginRepository;
  final InspectionRepository? _inspections;
  final FindingsRepository? _findings;

  /// "Inspections done" and "Findings raised" for the signed-in user.
  Future<void> loadStats() async {
    final UserModel? user = state.user;
    int inspectionsDone = 0;
    int findingsRaised = 0;
    if (user != null) {
      final InspectionRepository? inspections = _inspections;
      if (inspections != null) {
        final APIResult<List<InspectionRecord>> r = await inspections.history();
        if (r case Success<List<InspectionRecord>>(:final model)) {
          inspectionsDone =
              model.where((InspectionRecord i) => i.inspectorId == user.id).length;
        }
      }
      final FindingsRepository? findings = _findings;
      if (findings != null) {
        final APIResult<List<FindingRecord>> r = await findings.all();
        if (r case Success<List<FindingRecord>>(:final model)) {
          findingsRaised =
              model.where((FindingRecord f) => f.inspectorName == user.name).length;
        }
      }
    }
    if (isClosed) return;
    emit(state.copyWith(
      inspectionsDone: inspectionsDone,
      findingsRaised: findingsRaised,
      loadingStats: false,
    ));
  }

  /// Calls demo/logout and clears the saved session.
  Future<void> logout() async {
    if (state.isLoggingOut) return;
    emit(state.copyWith(isLoggingOut: true));
    await _loginRepository.logout();
    if (isClosed) return;
    emit(state.copyWith(isLoggingOut: false, loggedOut: true));
  }
}
