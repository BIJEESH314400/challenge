import 'package:equatable/equatable.dart';

import '../model/finding_record.dart';

enum FindingsStatus { initial, loading, loaded, error }

/// State for the findings review screen (supervisor inbox + filters).
class FindingsState extends Equatable {
  const FindingsState({
    this.status = FindingsStatus.initial,
    this.findings = const [],
    this.statusFilter,
    this.severityFilter,
    this.toggling = const {},
    this.errorMessage,
  });

  final FindingsStatus status;
  final List<FindingRecord> findings;
  final FindingStatus? statusFilter;
  final FindingSeverity? severityFilter;
  final Set<String> toggling;
  final String? errorMessage;

  List<FindingRecord> get filtered => findings.where((f) {
        if (statusFilter != null && f.status != statusFilter) return false;
        if (severityFilter != null && f.severity != severityFilter) {
          return false;
        }
        return true;
      }).toList();

  int get openCount => findings.where((f) => f.isOpen).length;

  int get criticalOpenCount => findings
      .where((f) => f.isOpen && f.severity == FindingSeverity.critical)
      .length;

  FindingsState copyWith({
    FindingsStatus? status,
    List<FindingRecord>? findings,
    FindingStatus? statusFilter,
    bool clearStatusFilter = false,
    FindingSeverity? severityFilter,
    bool clearSeverityFilter = false,
    Set<String>? toggling,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FindingsState(
      status: status ?? this.status,
      findings: findings ?? this.findings,
      statusFilter:
          clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      severityFilter:
          clearSeverityFilter ? null : (severityFilter ?? this.severityFilter),
      toggling: toggling ?? this.toggling,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props =>
      [status, findings, statusFilter, severityFilter, toggling, errorMessage];
}
