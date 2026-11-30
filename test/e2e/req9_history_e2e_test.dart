import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:challenge/Module/History/View/HistoryScreen.dart';
import 'package:challenge/Module/History/View/widgets/history_tile.dart';
import 'package:challenge/Module/History/bloc/history_cubit.dart';
import 'package:challenge/Module/Home/Repository/home_repository.dart';
import 'package:challenge/Module/Home/View/HomeScreen.dart';
import 'package:challenge/Module/Home/bloc/home_cubit.dart';
import 'package:challenge/Module/Home/model/dashboard_model.dart';
import 'package:challenge/Module/Login/Repository/login_repository.dart';
import 'package:challenge/Module/Login/View/LoginScreen.dart';
import 'package:challenge/Module/Login/bloc/login_cubit.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_local_data_source.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_repository.dart';
import 'package:challenge/Module/PartRecord/model/inspection_record_model.dart';
import 'package:challenge/core/commonApiBloc/commonStateBloc.dart';
import 'package:challenge/core/config/config.dart';
import 'package:challenge/core/database/app_database.dart';
import 'package:challenge/core/model/inspection_status.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/network/apiService.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mock/mock_auth_backend.dart';
import 'package:challenge/core/network/mock/mock_dashboard_backend.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/results.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:challenge/core/utils/date_format.dart';
import 'package:challenge/core/utils/dependencyInjection/api_service_launcher.dart';
import 'package:challenge/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/e2e_harness.dart';

class _MutableAssetBundle extends AssetBundle {
  _MutableAssetBundle(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final String content = files[key] ?? '{}';
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      files[key] ?? '{}';
}

class _CountingToggleInspectionDataSource implements InspectionLocalDataSource {
  _CountingToggleInspectionDataSource(this._delegate);

  final SqfliteInspectionDataSource _delegate;
  int allCalls = 0;
  bool failAll = false;
  Future<List<InspectionRecord>> Function(
    Future<List<InspectionRecord>> Function() realAll,
  )? interceptAll;
  Future<List<InspectionRecord>>? _pendingAll;

  Future<void> waitForPendingAll() async {
    final Future<List<InspectionRecord>>? pending = _pendingAll;
    if (pending != null) {
      await pending.catchError((_) => <InspectionRecord>[]);
    }
  }

  @override
  Future<void> insert(InspectionRecord record) => _delegate.insert(record);

  @override
  Future<List<InspectionRecord>> all() async {
    allCalls++;
    final Future<List<InspectionRecord>> future = interceptAll != null
        ? interceptAll!(_delegate.all)
        : failAll
            ? Future<List<InspectionRecord>>.error(
                Exception('Simulated SQLite read failure'),
              )
            : _delegate.all();
    _pendingAll = future;
    try {
      return await future;
    } finally {
      if (identical(_pendingAll, future)) {
        _pendingAll = null;
      }
    }
  }

  @override
  Future<List<InspectionRecord>> forPart(String partId) =>
      _delegate.forPart(partId);
}

InspectionRecord makeRecord({
  required String id,
  String partId = 'crane-1',
  String partName = 'Gantry Crane 1',
  String partCategory = 'Cargo Handling',
  String partAssembly = 'Main Deck',
  String rawNode = 'Upper_Crane_Part',
  InspectionStatus status = InspectionStatus.pass,
  String note = 'Inspection completed',
  String? photoPath,
  Map<String, bool> checklist = const {'Wire rope': true, 'Latch': false},
  String inspectorId = 'U-1',
  String inspectorName = 'Test Inspector',
  required DateTime createdAt,
}) {
  return InspectionRecord(
    id: id,
    partId: partId,
    partName: partName,
    partCategory: partCategory,
    partAssembly: partAssembly,
    rawNode: rawNode,
    status: status,
    note: note,
    photoPath: photoPath,
    checklist: checklist,
    inspectorId: inspectorId,
    inspectorName: inspectorName,
    createdAt: createdAt,
  );
}

Future<void> settleAsyncIo(WidgetTester tester, {int ms = 60}) async {
  for (int i = 0; i < 20; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: ms)),
    );
    if (find.byType(SkeletonBox).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(Duration(milliseconds: ms * 2)),
  );
  await tester.pumpAndSettle();
}

Finder navTab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

_CountingToggleInspectionDataSource _installCountingDs(E2ETestContext ctx) {
  final _CountingToggleInspectionDataSource ds =
      _CountingToggleInspectionDataSource(SqfliteInspectionDataSource(ctx.db));
  getIt.unregister<InspectionLocalDataSource>();
  getIt.unregister<InspectionRepository>();
  getIt.registerSingleton<InspectionLocalDataSource>(ds);
  getIt.registerSingleton<InspectionRepository>(InspectionRepository(ds));
  return ds;
}

void main() {
  E2ETestContext? ctx;

  tearDown(() async {
    await ctx?.dispose();
    ctx = null;
  });

  group('Feature #0 — Baseline Test Race Fix', () {
    test('T1-F00-1: HomeCubit.loadDashboard sorts recentInspections newest-first',
        () async {
      const String dashboardJson = '''
      {
        "vessel": {
          "id": "V-1",
          "name": "MV Ocean Pioneer",
          "type": "Container Ship",
          "lastInspection": "2026-11-26"
        },
        "stats": {"partsInspected": 2, "openFindings": 1, "pending": 0},
        "recentInspections": [
          {
            "id": "REC-OLD",
            "partName": "Older Rudder",
            "location": "Stern",
            "status": "pass",
            "inspectedAt": "2026-11-20T08:00:00Z"
          },
          {
            "id": "REC-NEW",
            "partName": "Newer Crane",
            "location": "Main Deck",
            "status": "needs_attention",
            "inspectedAt": "2026-11-26T14:30:00Z"
          }
        ]
      }
      ''';
      ctx = await setupE2EDi(dashboardJson: dashboardJson);
      final HomeCubit cubit = HomeCubit(
        repository: getIt<HomeRepository>(),
        session: getIt<SessionService>(),
      );
      final List<APIState> states = [];
      final StreamSubscription<APIState> sub = cubit.stream.listen(states.add);

      await cubit.loadDashboard();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      await cubit.close();

      expect(states.first, isA<ApiLoading>());
      expect(states.last, isA<ApiSuccess<DashboardModel>>());
      final DashboardModel model =
          (states.last as ApiSuccess<DashboardModel>).data;
      expect(model.vessel.name, 'MV Ocean Pioneer');
      expect(
        model.recentInspections.map((e) => e.id).toList(),
        ['REC-NEW', 'REC-OLD'],
      );
    });

    test('T1-F00-2: HomeCubit.refresh emits ApiSuccess without ApiLoading',
        () async {
      ctx = await setupE2EDi();
      final Map<String, String> files = {
        MockDashboardBackend.dashboardAsset: defaultTestDashboardJson,
      };
      final MockApiService api = MockApiService(
        bundle: _MutableAssetBundle(files),
        latency: Duration.zero,
      );
      final HomeCubit cubit = HomeCubit(
        repository: HomeRepository(api, APIServiceHandlerImpl()),
        session: ctx!.session,
      );
      await cubit.loadDashboard();

      files[MockDashboardBackend.dashboardAsset] = '''
      {
        "vessel": {
          "id": "V-1",
          "name": "MV Ocean Pioneer",
          "type": "Container Ship",
          "lastInspection": "2026-11-26"
        },
        "stats": {"partsInspected": 15, "openFindings": 3, "pending": 1},
        "recentInspections": []
      }
      ''';

      final List<APIState> states = [];
      final StreamSubscription<APIState> sub = cubit.stream.listen(states.add);

      await cubit.refresh();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      await cubit.close();

      expect(states.whereType<ApiLoading>(), isEmpty);
      expect(states.last, isA<ApiSuccess<DashboardModel>>());
      expect(
        (cubit.state as ApiSuccess<DashboardModel>).data.stats.partsInspected,
        15,
      );
    });

    test('T1-F00-3: LoginCubit logs in inspector with trimmed/cased email',
        () async {
      ctx = await setupE2EDi(loggedInUser: null);
      final LoginCubit cubit = LoginCubit(repository: getIt<LoginRepository>());
      final List<APIState> states = [];
      final StreamSubscription<APIState> sub = cubit.stream.listen(states.add);

      await cubit.login(
        email: ' Inspector@NordicFleet.io ',
        password: 'Inspect#2026',
      );
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      await cubit.close();

      expect(states.first, isA<ApiLoading>());
      expect(states.last, isA<ApiSuccess<UserModel>>());
      final UserModel user = (states.last as ApiSuccess<UserModel>).data;
      expect(user.role, UserRole.inspector);
      expect(ctx!.storage.data[Config.keyToken], startsWith('mock.'));
      expect(ctx!.session.isLoggedIn, isTrue);
    });

    test('T1-F00-4: LoginCubit logs in supervisor and updates session',
        () async {
      ctx = await setupE2EDi(loggedInUser: null);
      final LoginCubit cubit = LoginCubit(repository: getIt<LoginRepository>());
      final List<APIState> states = [];
      final StreamSubscription<APIState> sub = cubit.stream.listen(states.add);

      await cubit.login(
        email: 'boss@nordicfleet.io',
        password: 'Supervise#2026',
      );
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      await cubit.close();

      expect(states.first, isA<ApiLoading>());
      expect(states.last, isA<ApiSuccess<UserModel>>());
      final UserModel user = (states.last as ApiSuccess<UserModel>).data;
      expect(user.role, UserRole.supervisor);
      expect(ctx!.session.currentUser?.role, UserRole.supervisor);
    });

    test('T1-F00-5: LoginRepository.logout clears session and storage',
        () async {
      ctx = await setupE2EDi(loggedInUser: defaultTestInspector);
      expect(ctx!.session.isLoggedIn, isTrue);

      await getIt<LoginRepository>().logout();

      expect(ctx!.session.isLoggedIn, isFalse);
      expect(ctx!.session.currentUser, isNull);
      expect(ctx!.storage.data, isEmpty);
    });

    test('T2-F00-1: HomeCubit handles malformed dashboard JSON with ApiFailure',
        () async {
      ctx = await setupE2EDi(dashboardJson: '{broken_json');
      final HomeCubit cubit = HomeCubit(
        repository: getIt<HomeRepository>(),
        session: getIt<SessionService>(),
      );
      final List<APIState> states = [];
      final StreamSubscription<APIState> sub = cubit.stream.listen(states.add);

      await cubit.loadDashboard();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      await cubit.close();

      expect(states.first, isA<ApiLoading>());
      expect(states.last, isA<ApiFailure>());
      final ApiFailure failure = states.last as ApiFailure;
      expect(failure.error, 'Server error');
      expect(failure.errorCode, '500');
    });

    testWidgets(
        'T2-F00-2: LoginScreen validates email/password client-side without calling backend',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi(loggedInUser: null);
      });

      await pumpE2EApp(
        tester,
        const LoginScreen(),
        storage: ctx!.storage,
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('email_field')),
        'invalid-email',
      );
      await tester.enterText(find.byKey(const Key('password_field')), 'short');
      await tester.tap(find.byKey(const Key('sign_in_button')));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid email address'), findsOneWidget);
      // Helper text + TextFormField validation error both render 'Minimum 8 characters'.
      expect(find.text('Minimum 8 characters'), findsNWidgets(2));
      expect(find.byKey(const Key('login_error_banner')), findsNothing);
      expect(ctx!.session.isLoggedIn, isFalse);
    });

    test('T2-F00-3: LoginCubit 401 failure and clearError recovery', () async {
      ctx = await setupE2EDi(loggedInUser: null);
      final LoginCubit cubit = LoginCubit(repository: getIt<LoginRepository>());
      final List<APIState> states = [];
      final StreamSubscription<APIState> sub = cubit.stream.listen(states.add);

      await cubit.login(
        email: 'inspector@nordicfleet.io',
        password: 'wrongpass1',
      );
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(
        states.last,
        const ApiFailure('Invalid email or password', '401'),
      );
      expect(ctx!.storage.data, isEmpty);
      expect(ctx!.session.isLoggedIn, isFalse);

      cubit.clearError();
      expect(cubit.state, isA<ApiInitial>());
      await cubit.close();
    });

    test('T2-F00-4: HomeCubit and LoginCubit ignore late async emissions after close()',
        () async {
      ctx = await setupE2EDi(loggedInUser: null);
      final E2EFakeBundle bundle = E2EFakeBundle(
        files: {
          MockAuthBackend.usersAsset: defaultTestUsersJson,
          MockDashboardBackend.dashboardAsset: defaultTestDashboardJson,
        },
      );
      final MockApiService slowApi = MockApiService(
        bundle: bundle,
        latency: const Duration(milliseconds: 80),
      );
      final APIServiceHandlerImpl handler = APIServiceHandlerImpl();

      final HomeCubit homeCubit = HomeCubit(
        repository: HomeRepository(slowApi, handler),
        session: ctx!.session,
      );
      final LoginCubit loginCubit = LoginCubit(
        repository: LoginRepository(slowApi, handler, ctx!.session),
      );

      unawaited(homeCubit.loadDashboard());
      unawaited(
        loginCubit.login(
          email: 'inspector@nordicfleet.io',
          password: 'Inspect#2026',
        ),
      );
      await homeCubit.close();
      await loginCubit.close();
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(homeCubit.isClosed, isTrue);
      expect(loginCubit.isClosed, isTrue);
    });

    test('T2-F00-5: MockApiService returns 404 Failure for unknown route',
        () async {
      ctx = await setupE2EDi();
      final APIResult<ApiResponse> res =
          await ctx!.apiService.getAPICall('demo/unknown_route');

      expect(res, isA<Failure<ApiResponse>>());
      final Failure<ApiResponse> failure = res as Failure<ApiResponse>;
      expect(failure.errorCode, '404');
      expect(failure.errorMessage, contains('Not found'));
    });
  });

  group('Feature #1 — R9: SQLite Inspection Query', () {
    test('T1-F01-1: Empty inspections table returns empty Success lists',
        () async {
      ctx = await setupE2EDi();

      final APIResult<List<InspectionRecord>> allRes =
          await ctx!.inspectionRepository.history();
      final APIResult<List<InspectionRecord>> partRes =
          await ctx!.inspectionRepository.forPart('crane-1');

      expect(allRes, isA<Success<List<InspectionRecord>>>());
      expect((allRes as Success<List<InspectionRecord>>).model, isEmpty);
      expect(partRes, isA<Success<List<InspectionRecord>>>());
      expect((partRes as Success<List<InspectionRecord>>).model, isEmpty);
    });

    test('T1-F01-2: Saving and reading InspectionRecord preserves all 13 fields',
        () async {
      ctx = await setupE2EDi();
      final InspectionRecord rec = makeRecord(
        id: 'INS-1',
        partId: 'crane-1',
        status: InspectionStatus.needsAttention,
        note: 'Rust on boom',
        photoPath: '/tmp/p.png',
        checklist: const {'Wire rope': true, 'Latch': false},
        createdAt: DateTime(2026, 11, 27, 10, 42),
      );

      final APIResult<InspectionRecord> saveRes =
          await ctx!.inspectionRepository.save(rec);
      final APIResult<List<InspectionRecord>> histRes =
          await ctx!.inspectionRepository.history();

      expect(saveRes, isA<Success<InspectionRecord>>());
      expect((saveRes as Success<InspectionRecord>).model, rec);
      expect(histRes, isA<Success<List<InspectionRecord>>>());
      final List<InspectionRecord> list =
          (histRes as Success<List<InspectionRecord>>).model;
      expect(list, [rec]);
    });

    test('T1-F01-3: history() returns records sorted newest-first regardless of insert order',
        () async {
      ctx = await setupE2EDi();
      final InspectionRecord mid = makeRecord(
        id: 'INS-MID',
        status: InspectionStatus.needsAttention,
        createdAt: DateTime(2026, 11, 26, 14, 30),
      );
      final InspectionRecord old = makeRecord(
        id: 'INS-OLD',
        status: InspectionStatus.pass,
        createdAt: DateTime(2026, 11, 25, 9, 15),
      );
      final InspectionRecord newest = makeRecord(
        id: 'INS-NEW',
        status: InspectionStatus.fail,
        createdAt: DateTime(2026, 11, 27, 16, 45),
      );

      await ctx!.inspectionRepository.save(mid);
      await ctx!.inspectionRepository.save(old);
      await ctx!.inspectionRepository.save(newest);

      final APIResult<List<InspectionRecord>> res =
          await ctx!.inspectionRepository.history();
      final List<InspectionRecord> list =
          (res as Success<List<InspectionRecord>>).model;

      expect(list.map((r) => r.id).toList(), ['INS-NEW', 'INS-MID', 'INS-OLD']);
    });

    test('T1-F01-4: Persisted records survive DB close and reopen', () async {
      ctx = await setupE2EDi();
      final InspectionRecord r1 = makeRecord(
        id: 'INS-1',
        createdAt: DateTime(2026, 11, 25, 10, 0),
      );
      final InspectionRecord r2 = makeRecord(
        id: 'INS-2',
        createdAt: DateTime(2026, 11, 27, 10, 0),
      );

      await ctx!.inspectionRepository.save(r1);
      await ctx!.inspectionRepository.save(r2);
      await ctx!.db.close();

      final AppDatabase reopenedDb = AppDatabase();
      final InspectionRepository reopenedRepo = InspectionRepository(
        SqfliteInspectionDataSource(reopenedDb),
      );
      try {
        final APIResult<List<InspectionRecord>> res =
            await reopenedRepo.history();
        expect(res, isA<Success<List<InspectionRecord>>>());
        final List<InspectionRecord> list =
            (res as Success<List<InspectionRecord>>).model;
        expect(list, [r2, r1]);
      } finally {
        await reopenedDb.close();
      }
    });

    test('T1-F01-5: forPart filters by part_id newest-first and returns empty for unknown part',
        () async {
      ctx = await setupE2EDi();
      final InspectionRecord c1 = makeRecord(
        id: 'INS-C1',
        partId: 'crane-1',
        createdAt: DateTime(2026, 11, 25, 10, 0),
      );
      final InspectionRecord c2 = makeRecord(
        id: 'INS-C2',
        partId: 'crane-1',
        createdAt: DateTime(2026, 11, 27, 10, 0),
      );
      final InspectionRecord w1 = makeRecord(
        id: 'INS-W1',
        partId: 'Anchor_Winch001',
        partName: 'Anchor Winch',
        createdAt: DateTime(2026, 11, 28, 8, 0),
      );

      await ctx!.inspectionRepository.save(c1);
      await ctx!.inspectionRepository.save(w1);
      await ctx!.inspectionRepository.save(c2);

      final Success<List<InspectionRecord>> craneRes =
          await ctx!.inspectionRepository.forPart('crane-1')
              as Success<List<InspectionRecord>>;
      final Success<List<InspectionRecord>> unknownRes =
          await ctx!.inspectionRepository.forPart('unknown-part')
              as Success<List<InspectionRecord>>;

      expect(craneRes.model.map((r) => r.id).toList(), ['INS-C2', 'INS-C1']);
      expect(unknownRes.model, isEmpty);
    });

    test('T2-F01-1: Corrupt checklist_json rows fall back safely to empty map',
        () async {
      ctx = await setupE2EDi();
      final db = await ctx!.db.database;

      Map<String, Object?> rawRow(String id, String checklistJson, int ts) => {
            'id': id,
            'part_id': 'crane-1',
            'part_name': 'Crane $id',
            'part_category': 'Deck',
            'part_assembly': 'Main',
            'raw_node': 'Upper_Crane_Part',
            'status': 'pass',
            'note': '',
            'photo_path': null,
            'checklist_json': checklistJson,
            'inspector_id': 'U-1',
            'inspector_name': 'Inspector',
            'created_at': ts,
          };

      await db.insert(AppDatabase.inspections, rawRow('R-EMPTY', '', 1000));
      await db.insert(AppDatabase.inspections, rawRow('R-ARRAY', '[]', 2000));
      await db.insert(
        AppDatabase.inspections,
        rawRow('R-BAD', '{bad json', 3000),
      );
      await db.insert(
        AppDatabase.inspections,
        rawRow('R-GOOD', '{"Hook":true}', 4000),
      );

      final Success<List<InspectionRecord>> res =
          await ctx!.inspectionRepository.history()
              as Success<List<InspectionRecord>>;
      expect(res.model.length, 4);

      final Map<String, InspectionRecord> byId = {
        for (final r in res.model) r.id: r,
      };
      expect(byId['R-EMPTY']!.checklist, const <String, bool>{});
      expect(byId['R-EMPTY']!.checkedCount, 0);
      expect(byId['R-ARRAY']!.checklist, const <String, bool>{});
      expect(byId['R-ARRAY']!.checkedCount, 0);
      expect(byId['R-BAD']!.checklist, const <String, bool>{});
      expect(byId['R-BAD']!.checkedCount, 0);
      expect(byId['R-GOOD']!.checklist, const {'Hook': true});
    });

    test('T2-F01-2: Unknown SQLite status string falls back to needsAttention',
        () async {
      ctx = await setupE2EDi();
      final db = await ctx!.db.database;
      await db.insert(AppDatabase.inspections, {
        'id': 'R-CORRUPT',
        'part_id': 'crane-1',
        'part_name': 'Crane',
        'part_category': 'Deck',
        'part_assembly': 'Main',
        'raw_node': 'Upper_Crane_Part',
        'status': 'corrupt_status',
        'note': '',
        'photo_path': null,
        'checklist_json': '{}',
        'inspector_id': 'U-1',
        'inspector_name': 'Inspector',
        'created_at': 1000,
      });

      final Success<List<InspectionRecord>> res =
          await ctx!.inspectionRepository.history()
              as Success<List<InspectionRecord>>;
      expect(res.model.length, 1);
      expect(res.model.first.status, InspectionStatus.needsAttention);
    });

    test('T2-F01-3: Nullable photoPath, empty note, and empty checklist round-trip cleanly',
        () async {
      ctx = await setupE2EDi();
      final InspectionRecord rec = makeRecord(
        id: 'INS-MIN',
        photoPath: null,
        note: '',
        checklist: const {},
        createdAt: DateTime(2026, 11, 27, 11, 0),
      );

      await ctx!.inspectionRepository.save(rec);
      final Success<List<InspectionRecord>> res =
          await ctx!.inspectionRepository.history()
              as Success<List<InspectionRecord>>;

      expect(res.model.single.photoPath, isNull);
      expect(res.model.single.note, '');
      expect(res.model.single.checklist, isEmpty);
    });

    test('T2-F01-4: Equal timestamps break ties newest-inserted first via rowid DESC',
        () async {
      ctx = await setupE2EDi();
      final DateTime ts = DateTime(2026, 11, 27, 12, 0, 0, 123);
      await ctx!.inspectionRepository.save(
        makeRecord(id: 'INS-1', partId: 'crane-1', createdAt: ts),
      );
      await ctx!.inspectionRepository.save(
        makeRecord(id: 'INS-2', partId: 'crane-1', createdAt: ts),
      );
      await ctx!.inspectionRepository.save(
        makeRecord(id: 'INS-3', partId: 'crane-1', createdAt: ts),
      );

      final Success<List<InspectionRecord>> hist =
          await ctx!.inspectionRepository.history()
              as Success<List<InspectionRecord>>;
      final Success<List<InspectionRecord>> part =
          await ctx!.inspectionRepository.forPart('crane-1')
              as Success<List<InspectionRecord>>;

      expect(hist.model.map((r) => r.id).toList(), ['INS-3', 'INS-2', 'INS-1']);
      expect(part.model.map((r) => r.id).toList(), ['INS-3', 'INS-2', 'INS-1']);
    });

    test('T2-F01-5: SQLite table failure maps to exact Repository Failure messages',
        () async {
      ctx = await setupE2EDi();
      final db = await ctx!.db.database;
      await db.execute('DROP TABLE ${AppDatabase.inspections}');

      final APIResult<List<InspectionRecord>> histRes =
          await ctx!.inspectionRepository.history();
      final APIResult<List<InspectionRecord>> partRes =
          await ctx!.inspectionRepository.forPart('crane-1');
      final APIResult<InspectionRecord> saveRes =
          await ctx!.inspectionRepository.save(
        makeRecord(id: 'INS-FAIL', createdAt: DateTime(2026, 11, 27)),
      );

      expect(
        histRes,
        const Failure<List<InspectionRecord>>(
          errorMessage: "Couldn't load the inspection history.",
          errorCode: 'db-read',
        ),
      );
      expect(
        partRes,
        const Failure<List<InspectionRecord>>(
          errorMessage: "Couldn't load this part's records.",
          errorCode: 'db-read',
        ),
      );
      expect(
        saveRes,
        const Failure<InspectionRecord>(
          errorMessage: "Couldn't save the record. Please try again.",
          errorCode: 'db-insert',
        ),
      );
    });
  });

  group('Feature #2 — R9: History Tab Refresh', () {
    testWidgets(
        'T1-F02-1: MainShellScreen starts on Home and does not query SQLite prematurely',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
      });

      await pumpMainShell(tester, storage: ctx!.storage);

      expect(ds.allCalls, 0);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(HistoryScreen), findsNothing);
    });

    testWidgets(
        'T1-F02-2: Switching to History tab loads SQLite inspections',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-1',
            partName: 'Gantry Crane 1',
            createdAt: DateTime(2026, 11, 27, 10, 0),
          ),
        );
      });

      await pumpMainShell(tester, storage: ctx!.storage);
      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);

      expect(ds.allCalls, 1);
      expect(find.byType(HistoryScreen), findsOneWidget);
      expect(find.text('Gantry Crane 1'), findsOneWidget);
    });

    testWidgets(
        'T1-F02-3: Switching away from History and returning reloads newly saved SQLite rows',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-1',
            partName: 'Initial Winch',
            createdAt: DateTime(2026, 11, 26, 10, 0),
          ),
        );
      });

      await pumpMainShell(tester, storage: ctx!.storage);
      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);
      expect(find.text('Initial Winch'), findsOneWidget);

      await tester.tap(navTab('Profile'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-2',
            partName: 'New Lifeboat',
            createdAt: DateTime(2026, 11, 27, 14, 0),
          ),
        );
      });

      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);

      expect(ds.allCalls, 2);
      expect(find.text('New Lifeboat'), findsOneWidget);
      expect(find.text('Initial Winch'), findsOneWidget);
    });

    testWidgets(
        'T1-F02-4: Pull-to-refresh on History tab reloads SQLite without skeleton flash',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-1',
            partName: 'Initial Crane',
            createdAt: DateTime(2026, 11, 26, 10, 0),
          ),
        );
      });

      await pumpMainShell(tester, storage: ctx!.storage);
      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);
      expect(find.text('Initial Crane'), findsOneWidget);

      await tester.runAsync(() async {
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-2',
            partName: 'Pulled Crane',
            createdAt: DateTime(2026, 11, 27, 15, 0),
          ),
        );
      });

      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      for (int i = 0; i < 30 && ds.allCalls < 2; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.runAsync(() => ds.waitForPendingAll());
      await tester.pumpAndSettle();

      expect(ds.allCalls, 2);
      expect(find.text('Pulled Crane'), findsOneWidget);
      expect(find.byType(SkeletonBox), findsNothing);
    });

    testWidgets(
        'T1-F02-5: HistoryScreen uses ancestor BlocProvider<HistoryCubit> backed by SQLite',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-ANC',
            partName: 'Ancestor Crane',
            createdAt: DateTime(2026, 11, 27, 12, 0),
          ),
        );
      });

      await pumpE2EApp(
        tester,
        BlocProvider<HistoryCubit>(
          create: (_) => HistoryCubit()..load(),
          child: const HistoryScreen(),
        ),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(find.text('Ancestor Crane'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'T2-F02-1: Re-tapping already active History tab does not trigger redundant SQLite query',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
      });

      await pumpMainShell(tester, storage: ctx!.storage);
      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);
      expect(ds.allCalls, 1);

      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);
      expect(ds.allCalls, 1);
    });

    testWidgets(
        'T2-F02-2: Pull-to-refresh error retains existing records and recovers via Retry SnackBar',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-1',
            partName: 'Anchor Winch',
            createdAt: DateTime(2026, 11, 26, 10, 0),
          ),
        );
      });

      await pumpMainShell(tester, storage: ctx!.storage);
      await tester.tap(navTab('History'));
      await settleAsyncIo(tester);
      expect(find.text('Anchor Winch'), findsOneWidget);

      ds.failAll = true;
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await settleAsyncIo(tester);

      expect(find.text('Anchor Winch'), findsOneWidget);
      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text("Couldn't load the inspection history."),
        ),
        findsOneWidget,
      );
      final Finder retryBtn = find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Retry'),
      );
      expect(retryBtn, findsOneWidget);

      ds.failAll = false;
      await tester.runAsync(() async {
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-2',
            partName: 'Recovered Crane',
            createdAt: DateTime(2026, 11, 27, 16, 0),
          ),
        );
      });

      await tester.tap(retryBtn);
      await settleAsyncIo(tester);

      expect(find.text('Recovered Crane'), findsOneWidget);
      expect(find.text('Anchor Winch'), findsOneWidget);
    });

    test(
        'T2-F02-3: HistoryCubit drops stale out-of-order responses and ignores late events after close',
        () async {
      ctx = await setupE2EDi();
      final Completer<List<InspectionRecord>> c1 = Completer();
      final Completer<List<InspectionRecord>> c2 = Completer();
      int call = 0;

      final _CountingToggleInspectionDataSource ds1 =
          _CountingToggleInspectionDataSource(
        SqfliteInspectionDataSource(ctx!.db),
      )..interceptAll = (_) {
              call++;
              return call == 1 ? c1.future : c2.future;
            };

      final HistoryCubit cubit1 = HistoryCubit(
        repository: InspectionRepository(ds1),
      );

      final Future<void> f1 = cubit1.load();
      final Future<void> f2 = cubit1.refresh();

      final InspectionRecord fresh = makeRecord(
        id: 'FRESH',
        partName: 'Fresh Part',
        createdAt: DateTime(2026, 11, 27, 12, 0),
      );
      final InspectionRecord stale = makeRecord(
        id: 'STALE',
        partName: 'Stale Part',
        createdAt: DateTime(2026, 11, 25, 12, 0),
      );

      c2.complete([fresh, stale]);
      await f2;
      c1.complete([stale]);
      await f1;

      expect(cubit1.state.records, [fresh, stale]);
      await cubit1.close();

      final Completer<List<InspectionRecord>> c3 = Completer();
      final _CountingToggleInspectionDataSource ds2 =
          _CountingToggleInspectionDataSource(
        SqfliteInspectionDataSource(ctx!.db),
      )..interceptAll = (_) => c3.future;

      final HistoryCubit cubit2 = HistoryCubit(
        repository: InspectionRepository(ds2),
      );
      final Future<void> f3 = cubit2.load();
      await cubit2.close();
      c3.complete([fresh]);
      await f3;
      cubit2.clearError();

      expect(cubit2.isClosed, isTrue);
    });

    testWidgets(
        'T2-F02-4: Skeleton loading displays only on initial load, not on subsequent tab re-entry',
        (tester) async {
      final Completer<List<InspectionRecord>> c1 = Completer();
      final Completer<List<InspectionRecord>> c2 = Completer();

      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        ds.interceptAll = (_) => ds.allCalls == 1 ? c1.future : c2.future;
      });

      await pumpMainShell(tester, storage: ctx!.storage);
      await tester.tap(navTab('History'));
      await tester.pump();

      // While initial load is pending: SkeletonBox + semantics label shown.
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(
        find.bySemanticsLabel('Loading inspection history'),
        findsOneWidget,
      );

      final InspectionRecord first = makeRecord(
        id: 'INS-1',
        partName: 'First Crane',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      );
      final InspectionRecord second = makeRecord(
        id: 'INS-2',
        partName: 'Second Crane',
        createdAt: DateTime(2026, 11, 27, 10, 0),
      );

      c1.complete([first]);
      await tester.pumpAndSettle();
      expect(find.text('First Crane'), findsOneWidget);
      expect(find.byType(SkeletonBox), findsNothing);

      // Switch to Profile, then back to History while c2 is pending.
      await tester.tap(navTab('Profile'));
      await tester.pumpAndSettle();

      await tester.tap(navTab('History'));
      await tester.pump();

      expect(find.byType(SkeletonBox), findsNothing);
      expect(find.text('First Crane'), findsOneWidget);

      c2.complete([second, first]);
      await tester.pumpAndSettle();
      expect(find.text('Second Crane'), findsOneWidget);
    });

    testWidgets(
        'T2-F02-5: Switching between Home and Profile never triggers History SQLite queries',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
      });

      await pumpMainShell(tester, storage: ctx!.storage);

      await tester.tap(navTab('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(navTab('Home'));
      await tester.pumpAndSettle();

      expect(ds.allCalls, 0);
    });
  });

  group('Feature #3 — R9: History List UI (Empty & Populated)', () {
    testWidgets('T1-F03-1: Empty SQLite DB renders EmptyStateView',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(find.byType(EmptyStateView), findsOneWidget);
      expect(find.byIcon(Icons.history_rounded), findsOneWidget);
      expect(find.text('No inspections yet'), findsOneWidget);
      expect(
        find.text(
          'Open the 3D Inspector and save an inspection to see it here.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'T1-F03-2: Renders Pass, Needs Attention, and Fail status chips with icons',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-PASS',
            partName: 'Port Crane',
            status: InspectionStatus.pass,
            createdAt: DateTime(2026, 11, 25, 9, 0),
          ),
        );
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-ATTN',
            partName: 'Anchor Winch',
            status: InspectionStatus.needsAttention,
            createdAt: DateTime(2026, 11, 26, 11, 0),
          ),
        );
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-FAIL',
            partName: 'Lifeboat Davit',
            status: InspectionStatus.fail,
            createdAt: DateTime(2026, 11, 27, 13, 0),
          ),
        );
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(find.byKey(const Key('history_status_pass')), findsOneWidget);
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('history_status_fail')), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.byIcon(Icons.warning_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
    });

    testWidgets(
        'T1-F03-3: Populated HistoryTile renders real PNG photo, note, checks, inspector, and timestamp',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        final File photo = createTempPhotoFile(ctx!.tempDir);
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-POP',
            partId: 'Anchor_Winch001',
            partName: 'Anchor Winch',
            partAssembly: 'Forecastle',
            partCategory: 'Mooring',
            status: InspectionStatus.needsAttention,
            note: 'Brake wear',
            photoPath: photo.path,
            checklist: const {
              'Brake band': true,
              'Guard': false,
              'Motor': false,
            },
            inspectorName: 'Elena Vance',
            createdAt: DateTime(2026, 11, 27, 17, 55),
          ),
        );
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester, ms: 100);

      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
      expect(find.text('Anchor Winch'), findsOneWidget);
      expect(find.text('Brake wear'), findsOneWidget);
      expect(find.text('Elena Vance • 17:55'), findsOneWidget);
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );
      expect(find.textContaining('27 NOV 2026'), findsOneWidget);
    });

    testWidgets(
        'T1-F03-4: Tapping HistoryTile opens detail modal sheet with full note, photo, and checklist',
        (tester) async {
      final DateTime createdAt = DateTime(2026, 11, 27, 17, 55);
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        final File photo = createTempPhotoFile(ctx!.tempDir);
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-SHEET',
            partId: 'Anchor_Winch001',
            partName: 'Anchor Winch',
            partAssembly: 'Forecastle',
            partCategory: 'Mooring',
            status: InspectionStatus.needsAttention,
            note: 'Brake wear',
            photoPath: photo.path,
            checklist: const {
              'Brake band': true,
              'Guard': false,
              'Motor': false,
            },
            inspectorName: 'Elena Vance',
            createdAt: createdAt,
          ),
        );
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester, ms: 100);

      await tester.tap(find.byType(HistoryTile));
      await settleAsyncIo(tester, ms: 100);

      expect(find.text('Inspection Note'), findsOneWidget);
      expect(find.text('Evidence Photo'), findsOneWidget);
      expect(find.text('Checklist (1/3)'), findsOneWidget);
      expect(find.text('Brake band'), findsOneWidget);
      expect(find.text('Guard'), findsOneWidget);
      expect(find.text('Motor'), findsOneWidget);
      expect(
        find.text('Elena Vance • ${AppDateFormat.dateTime(createdAt)}'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNWidgets(2));
    });

    testWidgets(
        'T1-F03-5: Initial error renders ErrorStateView and Retry recovers when DB read succeeds',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        ds.failAll = true;
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(
        find.text("Couldn't load the inspection history."),
        findsOneWidget,
      );

      ds.failAll = false;
      await tester.runAsync(() async {
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-REC',
            partName: 'Recovered Winch',
            createdAt: DateTime(2026, 11, 27, 18, 0),
          ),
        );
      });

      await tester.tap(find.text('Retry'));
      await settleAsyncIo(tester);

      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.text('Recovered Winch'), findsOneWidget);
    });

    testWidgets(
        'T2-F03-1: Missing photo file falls back cleanly in tile and detail sheet',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-MISSING-IMG',
            partName: 'Missing Photo Winch',
            photoPath: '${ctx!.tempDir.path}/missing.png',
            createdAt: DateTime(2026, 11, 27, 10, 0),
          ),
        );
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester, ms: 100);

      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(HistoryTile));
      await settleAsyncIo(tester, ms: 100);

      expect(find.byIcon(Icons.broken_image_outlined), findsNWidgets(2));
      expect(find.text('Photo unavailable'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'T2-F03-2: Whitespace-only note and photoPath are omitted from tile and detail sheet',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-BLANK',
            partName: 'Clean Crane',
            note: '   \n\t ',
            photoPath: '   ',
            createdAt: DateTime(2026, 11, 27, 10, 0),
          ),
        );
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(find.byType(Image), findsNothing);
      expect(find.text('   \n\t '), findsNothing);

      await tester.tap(find.byType(HistoryTile));
      await tester.pumpAndSettle();

      expect(find.text('Inspection Note'), findsNothing);
      expect(find.text('Evidence Photo'), findsNothing);
    });

    testWidgets(
        'T2-F03-3: Empty checklist renders the tile and omits Checklist section in detail sheet',
        (tester) async {
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-ZERO',
            partName: 'Deck Valve',
            checklist: const {},
            createdAt: DateTime(2026, 11, 27, 10, 0),
          ),
        );
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(find.text('Deck Valve'), findsOneWidget);

      await tester.tap(find.byType(HistoryTile));
      await tester.pumpAndSettle();

      expect(find.textContaining('Checklist'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'T2-F03-4: Dense record with 500-char note and 100/100 checks renders without overflow at small viewport & 1.5x text scale',
        (tester) async {
      final String longNote = List<String>.generate(
        50,
        (i) => 'Obs${i.toString().padLeft(2, '0')}____',
      ).join();
      final Map<String, bool> largeChecklist = {
        for (int i = 0; i < 100; i++) 'Check item $i': true,
      };

      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-DENSE',
            partName: 'Very Long Port Anchor Windlass Assembly Unit',
            partAssembly: 'Forecastle Deck',
            partCategory: 'Mooring Equipment',
            status: InspectionStatus.needsAttention,
            note: longNote,
            checklist: largeChecklist,
            inspectorName: 'Commander Subramanian Krishnan',
            createdAt: DateTime(2026, 11, 27, 17, 55),
          ),
        );
      });

      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(360, 800));
      await pumpE2EApp(
        tester,
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(1.0),
          ),
          child: HistoryScreen(),
        ),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );

      await tester.binding.setSurfaceSize(const Size(320, 640));
      await pumpE2EApp(
        tester,
        const MediaQuery(
          data: MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.5),
          ),
          child: HistoryScreen(),
        ),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );

      await tester.tap(find.byType(HistoryTile));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Checklist (100/100)'), findsOneWidget);
      expect(find.text(longNote), findsNWidgets(2));
    });

    testWidgets(
        'T2-F03-5: Repeated ErrorStateView Retry failures persist error UI and recover on third attempt',
        (tester) async {
      late _CountingToggleInspectionDataSource ds;
      await tester.runAsync(() async {
        ctx = await setupE2EDi();
        ds = _installCountingDs(ctx!);
        ds.failAll = true;
      });

      await pumpE2EApp(
        tester,
        const HistoryScreen(),
        storage: ctx!.storage,
      );
      await settleAsyncIo(tester);

      expect(ds.allCalls, 1);
      expect(find.byType(ErrorStateView), findsOneWidget);

      // 2nd attempt still fails.
      await tester.tap(find.text('Retry'));
      await settleAsyncIo(tester);

      expect(ds.allCalls, 2);
      expect(find.byType(ErrorStateView), findsOneWidget);

      // 3rd attempt succeeds.
      ds.failAll = false;
      await tester.runAsync(() async {
        await ctx!.inspectionRepository.save(
          makeRecord(
            id: 'INS-3RD',
            partName: 'Third Try Part',
            createdAt: DateTime(2026, 11, 27, 19, 0),
          ),
        );
      });

      await tester.tap(find.text('Retry'));
      await settleAsyncIo(tester);

      expect(ds.allCalls, 3);
      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.text('Third Try Part'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
