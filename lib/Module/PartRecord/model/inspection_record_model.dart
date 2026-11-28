import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../../../core/model/inspection_status.dart';

/// One saved inspection (brief req. 7): result, note, photo,
/// inspector name and time, plus which checklist items were ticked.
class InspectionRecord extends Equatable {
  final String id;

  /// Part (or group) id from the catalogue, e.g. "crane-1" or "Mashine02".
  final String partId;
  final String partName;
  final String partCategory;
  final String partAssembly;
  final String rawNode;

  final InspectionStatus status;
  final String note;
  final String? photoPath;

  /// Checklist item text -> ticked.
  final Map<String, bool> checklist;

  final String inspectorId;
  final String inspectorName;
  final DateTime createdAt;

  const InspectionRecord({
    required this.id,
    required this.partId,
    required this.partName,
    required this.partCategory,
    required this.partAssembly,
    required this.rawNode,
    required this.status,
    required this.note,
    this.photoPath,
    required this.checklist,
    required this.inspectorId,
    required this.inspectorName,
    required this.createdAt,
  });

  int get checkedCount => checklist.values.where((v) => v).length;

  /// Row for the `inspections` SQLite table (snake_case columns).
  Map<String, Object?> toMap() => {
        'id': id,
        'part_id': partId,
        'part_name': partName,
        'part_category': partCategory,
        'part_assembly': partAssembly,
        'raw_node': rawNode,
        'status': status.apiValue,
        'note': note,
        'photo_path': photoPath,
        'checklist_json': jsonEncode(checklist),
        'inspector_id': inspectorId,
        'inspector_name': inspectorName,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory InspectionRecord.fromMap(Map<String, Object?> m) => InspectionRecord(
        id: m['id'] as String,
        partId: m['part_id'] as String,
        partName: m['part_name'] as String,
        partCategory: m['part_category'] as String,
        partAssembly: m['part_assembly'] as String,
        rawNode: m['raw_node'] as String,
        status: InspectionStatus.fromApi(m['status'] as String?),
        note: m['note'] as String? ?? '',
        photoPath: m['photo_path'] as String?,
        checklist: _decodeChecklist(m['checklist_json']),
        inspectorId: m['inspector_id'] as String? ?? '',
        inspectorName: m['inspector_name'] as String? ?? '',
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );

  static Map<String, bool> _decodeChecklist(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return const {};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (Object? k, Object? v) => MapEntry(k.toString(), v == true),
        );
      }
    } on FormatException {
      return const {};
    }
    return const {};
  }

  @override
  List<Object?> get props => [
        id, partId, partName, partCategory, partAssembly, rawNode, status,
        note, photoPath, checklist, inspectorId, inspectorName, createdAt,
      ];
}
