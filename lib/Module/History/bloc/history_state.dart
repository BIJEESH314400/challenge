import 'package:equatable/equatable.dart';

import '../../PartRecord/model/inspection_record_model.dart';

enum HistoryStatus { initial, loading, loaded, error }

class HistoryState extends Equatable {
  const HistoryState({
    this.status = HistoryStatus.initial,
    this.records = const [],
    this.errorMessage,
  });

  final HistoryStatus status;
  final List<InspectionRecord> records;
  final String? errorMessage;

  HistoryState copyWith({
    HistoryStatus? status,
    List<InspectionRecord>? records,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      status: status ?? this.status,
      records: records ?? this.records,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [status, records, errorMessage];
}
