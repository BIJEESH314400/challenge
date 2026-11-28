import '../../../core/model/inspection_status.dart';
import '../../../core/network/apiService.dart';
import '../../../core/network/apiServiceHandle.dart';
import '../../../core/network/apiUrls.dart';
import '../../../core/network/results.dart';
import '../../PartRecord/Repository/inspection_repository.dart';
import '../../PartRecord/model/inspection_record_model.dart';
import '../../Findings/Repository/findings_repository.dart';
import '../model/dashboard_model.dart';

/// Home data. Combines the (optional) server dashboard with live local data:
/// parts inspected / open findings / pending are computed from SQLite when the
/// local repositories are provided, and recent inspections come from the local
/// inspection log. Falls back to the server payload (or a sensible default)
/// when no local data is available.
class HomeRepository {
  HomeRepository(
    this._apiService,
    this._apiHandler, {
    InspectionRepository? inspections,
    FindingsRepository? findings,
  })  : _inspections = inspections,
        _findings = findings;

  final BaseAPIService _apiService;
  final APIServiceHandlerImpl _apiHandler;
  final InspectionRepository? _inspections;
  final FindingsRepository? _findings;

  Future<APIResult<DashboardModel>> getDashboard() async {
    DashboardModel? server;
    try {
      final APIResult<ApiResponse> response =
          await _apiService.getAPICall(APIURLS.dashboard);
      final APIResult<DashboardModel> parsed =
          _apiHandler.getSuccessErrorHandler<DashboardModel>(
        response,
        modelKey: 'Data',
        fromJson: DashboardModel.fromJson,
      );
      if (parsed case Success<DashboardModel>(:final model)) {
        server = model;
      }
    } catch (_) {
      // Network failure: fall back to local data below.
    }

    final InspectionRepository? inspections = _inspections;
    if (inspections == null) {
      // No local data source wired (e.g. tests): original server-only path.
      try {
        final APIResult<ApiResponse> response =
            await _apiService.getAPICall(APIURLS.dashboard);
        return _apiHandler.getSuccessErrorHandler<DashboardModel>(
          response,
          modelKey: 'Data',
          fromJson: DashboardModel.fromJson,
        );
      } catch (_) {
        return const Failure<DashboardModel>(
          errorMessage: "Couldn't load the dashboard",
          errorCode: '-500',
        );
      }
    }

    // Live from SQLite.
    final APIResult<List<InspectionRecord>> historyResult =
        await inspections.history();
    final List<InspectionRecord> records = switch (historyResult) {
      Success<List<InspectionRecord>>(:final model) => model,
      Failure<List<InspectionRecord>>() => const <InspectionRecord>[],
    };

    int openFindings = 0;
    final FindingsRepository? findings = _findings;
    if (findings != null) {
      final APIResult<Map<String, int>> counts = await findings.openCountsByPart();
      if (counts case Success<Map<String, int>>(:final model)) {
        openFindings = model.values.fold(0, (a, b) => a + b);
      }
    }

    // Distinct parts inspected.
    final Set<String> partsInspected = <String>{};
    for (final InspectionRecord r in records) {
      partsInspected.add(r.partId);
    }

    // Pending = distinct parts whose latest inspection is not a pass.
    final Map<String, InspectionRecord> latestByPart = <String, InspectionRecord>{};
    for (final InspectionRecord r in records) {
      final InspectionRecord? existing = latestByPart[r.partId];
      if (existing == null || r.createdAt.isAfter(existing.createdAt)) {
        latestByPart[r.partId] = r;
      }
    }
    int pending = 0;
    for (final InspectionRecord r in latestByPart.values) {
      if (r.status != InspectionStatus.pass) pending++;
    }

    // Recent inspections: newest 5.
    final List<RecentInspection> recent = records
        .take(5)
        .map((r) => RecentInspection(
              id: r.id,
              partName: r.partName,
              location: r.partAssembly,
              status: r.status,
              inspectedAt: r.createdAt,
            ))
        .toList();

    final VesselModel vessel = server?.vessel ??
        const VesselModel(
          id: 'V-1',
          name: 'MV Ocean Pioneer',
          type: 'Container Ship',
          lastInspection: null,
        );

    final DashboardModel dashboard = DashboardModel(
      vessel: vessel,
      stats: DashboardStats(
        partsInspected: partsInspected.length,
        openFindings: openFindings,
        pending: pending,
      ),
      recentInspections: recent,
    );
    return Success<DashboardModel>(dashboard);
  }
}
