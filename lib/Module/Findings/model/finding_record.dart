import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/appColor/appColor.dart';

/// Defect severity level stored in SQLite and shown on finding chips.
enum FindingSeverity {
  low,
  medium,
  high,
  critical;

  String get apiValue => name;

  String get label => switch (this) {
        FindingSeverity.low => 'Low',
        FindingSeverity.medium => 'Medium',
        FindingSeverity.high => 'High',
        FindingSeverity.critical => 'Critical',
      };

  Color get color => switch (this) {
        FindingSeverity.low => AppColors.cyanAccent,
        FindingSeverity.medium => AppColors.attention,
        FindingSeverity.high => const Color(0xFFEA580C),
        FindingSeverity.critical => AppColors.fail,
      };

  IconData get icon => switch (this) {
        FindingSeverity.low => Icons.info_outline_rounded,
        FindingSeverity.medium => Icons.warning_amber_rounded,
        FindingSeverity.high => Icons.priority_high_rounded,
        FindingSeverity.critical => Icons.error_rounded,
      };

  static FindingSeverity fromApi(String? value) =>
      switch (value?.trim().toLowerCase()) {
        'low' => FindingSeverity.low,
        'high' => FindingSeverity.high,
        'critical' => FindingSeverity.critical,
        _ => FindingSeverity.medium,
      };
}

/// Resolution status of a finding.
enum FindingStatus {
  open,
  resolved;

  String get apiValue => name;

  String get label => switch (this) {
        FindingStatus.open => 'Open',
        FindingStatus.resolved => 'Resolved',
      };

  Color get color => switch (this) {
        FindingStatus.open => AppColors.fail,
        FindingStatus.resolved => AppColors.pass,
      };

  IconData get icon => switch (this) {
        FindingStatus.open => Icons.flag_rounded,
        FindingStatus.resolved => Icons.check_circle_rounded,
      };

  static FindingStatus fromApi(String? value) =>
      switch (value?.trim().toLowerCase()) {
        'resolved' => FindingStatus.resolved,
        _ => FindingStatus.open,
      };
}

/// One marine defect/finding mapped 1:1 to the `findings` SQLite table.
class FindingRecord extends Equatable {
  const FindingRecord({
    required this.id,
    required this.partId,
    required this.partName,
    required this.description,
    required this.severity,
    required this.status,
    this.photoPath,
    required this.inspectorName,
    required this.createdAt,
  });

  final String id;
  final String partId;
  final String partName;
  final String description;
  final FindingSeverity severity;
  final FindingStatus status;
  final String? photoPath;
  final String inspectorName;
  final DateTime createdAt;

  bool get isOpen => status == FindingStatus.open;

  Map<String, Object?> toMap() => {
        'id': id,
        'part_id': partId,
        'part_name': partName,
        'description': description,
        'severity': severity.apiValue,
        'status': status.apiValue,
        'photo_path': photoPath,
        'inspector_name': inspectorName,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory FindingRecord.fromMap(Map<String, Object?> map) => FindingRecord(
        id: map['id'] as String,
        partId: map['part_id'] as String,
        partName: map['part_name'] as String,
        description: map['description'] as String? ?? '',
        severity: FindingSeverity.fromApi(map['severity'] as String?),
        status: FindingStatus.fromApi(map['status'] as String?),
        photoPath: map['photo_path'] as String?,
        inspectorName: map['inspector_name'] as String? ?? 'Unknown inspector',
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          (map['created_at'] as num).toInt(),
        ),
      );

  factory FindingRecord.fromJson(Map<String, dynamic> json) {
    final Object? rawCreatedAt = json['created_at'];
    final DateTime createdAt = switch (rawCreatedAt) {
      int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      num ms => DateTime.fromMillisecondsSinceEpoch(ms.toInt()),
      String iso => DateTime.tryParse(iso)?.toLocal() ?? DateTime.now(),
      _ => DateTime.now(),
    };
    return FindingRecord(
      id: json['id'] as String,
      partId: json['part_id'] as String,
      partName: json['part_name'] as String,
      description: (json['description'] as String? ?? '').trim(),
      severity: FindingSeverity.fromApi(json['severity'] as String?),
      status: FindingStatus.fromApi(json['status'] as String?),
      photoPath: json['photo_path'] as String?,
      inspectorName: json['inspector_name'] as String? ?? 'Unknown inspector',
      createdAt: createdAt,
    );
  }

  FindingRecord copyWith({
    String? id,
    String? partId,
    String? partName,
    String? description,
    FindingSeverity? severity,
    FindingStatus? status,
    String? photoPath,
    bool clearPhoto = false,
    String? inspectorName,
    DateTime? createdAt,
  }) {
    return FindingRecord(
      id: id ?? this.id,
      partId: partId ?? this.partId,
      partName: partName ?? this.partName,
      description: description ?? this.description,
      severity: severity ?? this.severity,
      status: status ?? this.status,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      inspectorName: inspectorName ?? this.inspectorName,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        partId,
        partName,
        description,
        severity,
        status,
        photoPath,
        inspectorName,
        createdAt,
      ];
}
