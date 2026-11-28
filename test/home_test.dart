import 'package:challenge/Module/Home/Repository/home_repository.dart';
import 'package:challenge/Module/Home/bloc/home_cubit.dart';
import 'package:challenge/Module/Home/model/dashboard_model.dart';
import 'package:challenge/core/commonApiBloc/commonStateBloc.dart';
import 'package:challenge/core/model/inspection_status.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/mock/mock_dashboard_backend.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:challenge/core/utils/date_format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

const String _dashboardJson = '''
{
  "vessel": {"id": "V-1", "name": "MV Test", "type": "Container Ship",
             "lastInspection": "2026-11-24"},
  "stats": {"partsInspected": 10, "openFindings": 2, "pending": 3},
  "recentInspections": [
    {"id": "A", "partName": "Old", "location": "Deck", "status": "pass",
     "inspectedAt": "2026-11-20T08:00:00"},
    {"id": "B", "partName": "New", "location": "Deck", "status": "needs_attention",
     "inspectedAt": "2026-11-26T21:10:00"}
  ]
}
''';

HomeCubit _cubit(String dashboardJson) {
  final api = MockApiService(
    bundle: FakeBundle('{}',
        files: {MockDashboardBackend.dashboardAsset: dashboardJson}),
    latency: Duration.zero,
  );
  return HomeCubit(
    repository: HomeRepository(api, APIServiceHandlerImpl()),
    session: SessionService(FakeStorage()),
  );
}

void main() {
  test('loadDashboard -> Loading then Success with parsed data', () async {
    final cubit = _cubit(_dashboardJson);
    final states = <APIState>[];
    final sub = cubit.stream.listen(states.add);

    await cubit.loadDashboard();
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(states.first, isA<ApiLoading>());
    final data = (states.last as ApiSuccess<DashboardModel>).data;
    expect(data.vessel.name, 'MV Test');
    expect(data.stats.openFindings, 2);
    // newest first
    expect(data.recentInspections.first.partName, 'New');
    expect(data.recentInspections.first.status, InspectionStatus.needsAttention);
    await cubit.close();
  });

  test('broken JSON -> Failure (error state with Retry)', () async {
    final cubit = _cubit('not json');
    await cubit.loadDashboard();
    expect(cubit.state, isA<ApiFailure>());
    await cubit.close();
  });

  test('refresh does not emit Loading', () async {
    final cubit = _cubit(_dashboardJson);
    await cubit.loadDashboard();
    final states = <APIState>[];
    final sub = cubit.stream.listen(states.add);

    await cubit.refresh();
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(states.whereType<ApiLoading>(), isEmpty);
    expect(cubit.state, isA<ApiSuccess<DashboardModel>>());
    await cubit.close();
  });

  test('InspectionStatus maps API values', () {
    expect(InspectionStatus.fromApi('pass'), InspectionStatus.pass);
    expect(InspectionStatus.fromApi('fail'), InspectionStatus.fail);
    expect(InspectionStatus.fromApi('needs_attention'),
        InspectionStatus.needsAttention);
    expect(InspectionStatus.needsAttention.apiValue, 'needs_attention');
  });

  test('date formats', () {
    final d = DateTime(2026, 11, 26, 21, 5);
    expect(AppDateFormat.date(d), '26 Nov 2026');
    expect(AppDateFormat.dayTime(d), '26 Nov, 21:05');
  });
}
