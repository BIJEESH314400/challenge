import 'package:equatable/equatable.dart';

import '../../../core/model/inspection_status.dart';

/// Everything the Home screen shows, parsed from GET demo/dashboard.
class DashboardModel extends Equatable {
  final VesselModel vessel;
  final DashboardStats stats;
  final List<RecentInspection> recentInspections;

  const DashboardModel({
    required this.vessel,
    required this.stats,
    required this.recentInspections,
  });

  factory DashboardModel.fromJson(Map<String, dynamic> json) {
    final List<RecentInspection> recent =
        ((json['recentInspections'] as List?) ?? [])
            .map((e) => RecentInspection.fromJson(e as Map<String, dynamic>))
            .toList()
          // newest first, whatever order the server sends
          ..sort((a, b) => b.inspectedAt.compareTo(a.inspectedAt));
    return DashboardModel(
      vessel: VesselModel.fromJson(json['vessel'] as Map<String, dynamic>),
      stats: DashboardStats.fromJson(
          (json['stats'] as Map<String, dynamic>?) ?? const {}),
      recentInspections: recent,
    );
  }

  @override
  List<Object?> get props => [vessel, stats, recentInspections];
}

class VesselModel extends Equatable {
  final String id;
  final String name;
  final String type;
  final DateTime? lastInspection;

  const VesselModel({
    required this.id,
    required this.name,
    required this.type,
    this.lastInspection,
  });

  factory VesselModel.fromJson(Map<String, dynamic> json) => VesselModel(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Unknown vessel',
        type: json['type']?.toString() ?? '',
        lastInspection: DateTime.tryParse(json['lastInspection']?.toString() ?? ''),
      );

  @override
  List<Object?> get props => [id, name, type, lastInspection];
}

class DashboardStats extends Equatable {
  final int partsInspected;
  final int openFindings;
  final int pending;

  const DashboardStats({
    required this.partsInspected,
    required this.openFindings,
    required this.pending,
  });

  factory DashboardStats.fromJson(Map<String, dynamic> json) {
    int read(String key) => int.tryParse(json[key]?.toString() ?? '') ?? 0;
    return DashboardStats(
      partsInspected: read('partsInspected'),
      openFindings: read('openFindings'),
      pending: read('pending'),
    );
  }

  @override
  List<Object?> get props => [partsInspected, openFindings, pending];
}

class RecentInspection extends Equatable {
  final String id;
  final String partName;
  final String location;
  final InspectionStatus status;
  final DateTime inspectedAt;

  const RecentInspection({
    required this.id,
    required this.partName,
    required this.location,
    required this.status,
    required this.inspectedAt,
  });

  factory RecentInspection.fromJson(Map<String, dynamic> json) =>
      RecentInspection(
        id: json['id']?.toString() ?? '',
        partName: json['partName']?.toString() ?? '',
        location: json['location']?.toString() ?? '',
        status: InspectionStatus.fromApi(json['status']?.toString()),
        inspectedAt: DateTime.tryParse(json['inspectedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  @override
  List<Object?> get props => [id, partName, location, status, inspectedAt];
}
