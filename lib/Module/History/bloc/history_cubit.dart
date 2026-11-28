import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/results.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../PartRecord/Repository/inspection_repository.dart';
import '../../PartRecord/model/inspection_record_model.dart';
import 'history_state.dart';

/// ViewModel for the Inspection History screen (Requirement 9).
class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit({InspectionRepository? repository})
      : _repository = repository ?? getIt<InspectionRepository>(),
        super(const HistoryState());

  final InspectionRepository _repository;
  int _fetchGeneration = 0;

  /// Loads inspection history newest-first.
  /// Shows the loading skeleton only on initial load or retry from error;
  /// when already loaded, refreshes silently so tab switches don't flicker.
  Future<void> load() async {
    if (state.status == HistoryStatus.initial ||
        state.status == HistoryStatus.error) {
      emit(state.copyWith(status: HistoryStatus.loading, clearError: true));
    }
    await _fetch();
  }

  /// Pull-to-refresh: keeps existing records visible while fetching.
  Future<void> refresh() => _fetch();

  /// Clears transient error messages after they have been surfaced (e.g. SnackBar).
  void clearError() {
    if (isClosed) return;
    emit(state.copyWith(clearError: true));
  }

  Future<void> _fetch() async {
    final int generation = ++_fetchGeneration;
    final APIResult<List<InspectionRecord>> result = await _repository.history();
    if (isClosed || generation != _fetchGeneration) return;

    switch (result) {
      case Success<List<InspectionRecord>>(:final model):
        emit(state.copyWith(
          status: HistoryStatus.loaded,
          records: model,
          clearError: true,
        ));
      case Failure<List<InspectionRecord>>(:final errorMessage):
        if (state.records.isEmpty) {
          emit(state.copyWith(
            status: HistoryStatus.error,
            errorMessage: errorMessage,
          ));
        } else {
          emit(state.copyWith(
            errorMessage: errorMessage,
          ));
        }
    }
  }
}
