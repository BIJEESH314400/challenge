import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/results.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../Repository/findings_repository.dart';
import '../model/finding_record.dart';
import 'findings_state.dart';

/// ViewModel for the findings review screen (supervisor inbox).
class FindingsCubit extends Cubit<FindingsState> {
  FindingsCubit({FindingsRepository? repository})
      : _repository = repository ?? getIt<FindingsRepository>(),
        super(const FindingsState()) {
    _repository.changes.addListener(_onRepositoryChanged);
  }

  final FindingsRepository _repository;

  /// A finding changed on another screen (e.g. added in the 3D Inspector):
  /// reload, unless the list hasn't loaded yet or the change is our own
  /// Resolve / Reopen (that one already updates the list below).
  void _onRepositoryChanged() {
    if (isClosed || state.status != FindingsStatus.loaded) return;
    if (state.toggling.isNotEmpty) return;
    refresh();
  }

  @override
  Future<void> close() {
    _repository.changes.removeListener(_onRepositoryChanged);
    return super.close();
  }

  Future<void> load() async {
    if (state.status == FindingsStatus.initial ||
        state.status == FindingsStatus.error) {
      emit(state.copyWith(status: FindingsStatus.loading, clearError: true));
    }
    await _fetch();
  }

  Future<void> refresh() => _fetch();

  Future<void> _fetch() async {
    final result = await _repository.all();
    if (isClosed) return;
    switch (result) {
      case Success<List<FindingRecord>>(:final model):
        emit(state.copyWith(
          status: FindingsStatus.loaded,
          findings: model,
          clearError: true,
        ));
      case Failure<List<FindingRecord>>(:final errorMessage):
        emit(state.copyWith(
          status: state.findings.isEmpty
              ? FindingsStatus.error
              : FindingsStatus.loaded,
          errorMessage: errorMessage,
        ));
    }
  }

  void clearError() {
    if (isClosed) return;
    emit(state.copyWith(clearError: true));
  }

  void setStatusFilter(FindingStatus? value) {
    emit(state.copyWith(
      statusFilter: value,
      clearStatusFilter: value == null,
    ));
  }

  void setSeverityFilter(FindingSeverity? value) {
    emit(state.copyWith(
      severityFilter: value,
      clearSeverityFilter: value == null,
    ));
  }

  Future<void> toggle(String findingId) async {
    if (state.toggling.contains(findingId)) return;
    emit(state.copyWith(toggling: {...state.toggling, findingId}));
    final result = await _repository.toggleStatus(findingId);
    if (isClosed) return;
    switch (result) {
      case Success<FindingRecord>(:final model):
        final updated = state.findings
            .map((f) => f.id == model.id ? model : f)
            .toList();
        emit(state.copyWith(
          findings: updated,
          toggling: state.toggling.where((id) => id != findingId).toSet(),
        ));
      case Failure<FindingRecord>(:final errorMessage):
        emit(state.copyWith(
          toggling: state.toggling.where((id) => id != findingId).toSet(),
          errorMessage: errorMessage,
        ));
    }
  }
}
