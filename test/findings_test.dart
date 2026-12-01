import 'dart:convert';
import 'dart:io';

import 'package:challenge/Module/Findings/Repository/findings_local_data_source.dart';
import 'package:challenge/Module/Findings/Repository/findings_repository.dart';
import 'package:challenge/Module/Findings/View/widgets/add_finding_dialog.dart';
import 'package:challenge/Module/Findings/model/finding_record.dart';
import 'package:challenge/Module/ShipInspector/Repository/parts_repository.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_bloc.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_event.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_state.dart';
import 'package:challenge/Module/ShipInspector/model/part_catalog.dart';
import 'package:challenge/Module/ShipInspector/model/viewer_message.dart';
import 'package:challenge/Module/ShipInspector/View/widgets/inspector_bottom_bar.dart';
import 'package:challenge/Module/ShipInspector/View/widgets/part_info_sheet.dart';
import 'package:challenge/core/database/app_database.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mock/mock_parts_backend.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/results.dart';
import 'package:challenge/core/services/photo_service.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:challenge/core/utils/date_format.dart';
import 'package:challenge/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/fakes.dart';
import 'inspector_bloc_test.dart';

const List<int> _validPng1x1 = <int>[
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0,
  0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 120,
  156, 99, 248, 207, 192, 240, 31, 0, 5, 0, 1, 255, 137, 153, 61, 29, 0, 0, 0,
  0, 73, 69, 78, 68, 174, 66, 96, 130,
];

const PartInfo _crane = PartInfo(
  id: 'crane-1',
  name: 'Gantry Crane 1',
  category: 'Cargo Handling',
  assembly: 'Main Deck · Forward Cargo Area',
  checklist: [
    'Check wire rope wear',
    'Inspect hook latch',
    'Verify limit switches',
  ],
  members: ['Tower_007', 'Upper_Crane_Part', 'Crane_Glass'],
  rawName: 'Upper_Crane_Part',
);

const PartInfo _winch = PartInfo(
  id: 'Anchor_Winch001',
  name: 'Port Anchor Windlass',
  category: 'Mooring & Anchoring',
  assembly: 'Forecastle',
  checklist: ['Brake band thickness', 'Hydraulic pressure', 'Drum guard'],
  members: ['Anchor_Winch001'],
  rawName: 'Anchor_Winch001',
);

class _FakePhotoService extends PhotoService {
  _FakePhotoService(this.result);
  APIResult<String?> result;
  final List<PhotoSource> calls = [];

  @override
  Future<APIResult<String?>> pick(PhotoSource source) async {
    calls.add(source);
    return result;
  }
}

class _FailingForPartDataSource implements FindingsLocalDataSource {
  bool shouldFail = true;

  @override
  Future<List<FindingRecord>> all({FindingStatus? status}) async => const [];

  @override
  Future<List<FindingRecord>> forPart(String partId) async {
    if (shouldFail) throw Exception('DB read failed');
    return const [];
  }

  @override
  Future<void> insert(FindingRecord record) async {}

  @override
  Future<Map<String, int>> openCountsByPart() async => const {};

  @override
  Future<void> seedIfNeeded(List<FindingRecord> seeds) async {}

  @override
  Future<FindingRecord> updateStatus(String id, FindingStatus status) {
    throw UnimplementedError();
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  final String sampleFindingsJson =
      File('assets/data/sample_findings.json').readAsStringSync();
  final String partsJson = File('assets/data/parts.json').readAsStringSync();

  group('sample_findings.json asset & SQLite persistence (sqflite_common_ffi)',
      () {
    late Directory tempDir;
    late AppDatabase appDb;
    late SqfliteFindingsDataSource dataSource;
    late FindingsRepository repository;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('marineinspect_findings_');
      await databaseFactory.setDatabasesPath(tempDir.path);
      appDb = AppDatabase();
      dataSource = SqfliteFindingsDataSource(appDb);
      repository = FindingsRepository(
        dataSource,
        bundle: FakeBundle(sampleFindingsJson),
        clock: () => DateTime(2026, 11, 28, 9, 30),
      );
    });

    tearDown(() async {
      await appDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('sample_findings.json matches expected schema and seeded parts', () {
      final Map<String, dynamic> decoded =
          jsonDecode(sampleFindingsJson) as Map<String, dynamic>;
      final List<dynamic> list = decoded['findings'] as List<dynamic>;
      expect(list, hasLength(5));

      final List<FindingRecord> records = list
          .cast<Map<String, dynamic>>()
          .map(FindingRecord.fromJson)
          .toList();
      final List<FindingRecord> open =
          records.where((FindingRecord r) => r.isOpen).toList();
      final List<FindingRecord> resolved =
          records.where((FindingRecord r) => !r.isOpen).toList();

      expect(open, hasLength(4));
      expect(resolved, hasLength(1));
      expect(
        open.map((FindingRecord r) => r.partId),
        containsAll(<String>[
          'crane-1',
          'Anchor_Winch001',
          'Life_Boat_002',
          'EngineRoom_MainEngine',
        ]),
      );
      expect(resolved.single.partId, 'Mashine02');
      for (final FindingRecord r in records) {
        expect(r.id, isNotEmpty);
        expect(r.partName, isNotEmpty);
        expect(r.description, isNotEmpty);
        expect(r.inspectorName, isNotEmpty);
      }
    });

    test(
        'seedIfNeeded() is idempotent across repeated calls, DB reopen, and user edits',
        () async {
      // Concurrent first calls coalesce cleanly and insert 5 rows once.
      final List<APIResult<void>> firstBatch = await Future.wait([
        repository.seedIfNeeded(),
        repository.seedIfNeeded(),
      ]);
      expect(firstBatch.every((r) => r is Success<void>), isTrue);

      final List<FindingRecord> afterFirst =
          (await repository.all() as Success<List<FindingRecord>>).model;
      expect(afterFirst, hasLength(5));

      // Resolve one seeded row (user edit).
      final APIResult<FindingRecord> toggled =
          await repository.toggleStatus('FND-SEED-001');
      expect(toggled, isA<Success<FindingRecord>>());
      expect((toggled as Success<FindingRecord>).model.status,
          FindingStatus.resolved);

      // Repeated seed call on the same DB does not duplicate or revert edit.
      expect(await repository.seedIfNeeded(), isA<Success<void>>());

      // Reopen a brand new AppDatabase + Repository pointing to same SQLite file.
      await appDb.close();
      appDb = AppDatabase();
      final FindingsRepository reopenedRepo = FindingsRepository(
        SqfliteFindingsDataSource(appDb),
        bundle: FakeBundle(sampleFindingsJson),
      );
      expect(await reopenedRepo.seedIfNeeded(), isA<Success<void>>());

      final List<FindingRecord> afterRestart =
          (await reopenedRepo.all() as Success<List<FindingRecord>>).model;
      expect(afterRestart, hasLength(5));
      final FindingRecord craneFinding =
          afterRestart.firstWhere((f) => f.id == 'FND-SEED-001');
      expect(craneFinding.status, FindingStatus.resolved);
    });

    test('AppDatabase v1 -> v2 migration creates app_metadata cleanly', () async {
      final String dbPath = '${tempDir.path}/legacy_v1.db';
      final Database legacyDb = await openDatabase(
        dbPath,
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE ${AppDatabase.inspections} (
              id TEXT PRIMARY KEY, part_id TEXT NOT NULL, part_name TEXT NOT NULL,
              part_category TEXT NOT NULL, part_assembly TEXT NOT NULL,
              raw_node TEXT NOT NULL, status TEXT NOT NULL, note TEXT NOT NULL,
              photo_path TEXT, checklist_json TEXT NOT NULL,
              inspector_id TEXT NOT NULL, inspector_name TEXT NOT NULL,
              created_at INTEGER NOT NULL
            )''');
          await db.execute('''
            CREATE TABLE ${AppDatabase.findings} (
              id TEXT PRIMARY KEY, part_id TEXT NOT NULL, part_name TEXT NOT NULL,
              description TEXT NOT NULL, severity TEXT NOT NULL, status TEXT NOT NULL,
              photo_path TEXT, inspector_name TEXT NOT NULL, created_at INTEGER NOT NULL
            )''');
        },
      );
      await legacyDb.close();

      final AppDatabase upgradedDb = AppDatabase(fileName: 'legacy_v1.db');
      addTearDown(upgradedDb.close);
      final FindingsRepository upgradedRepo = FindingsRepository(
        SqfliteFindingsDataSource(upgradedDb),
        bundle: FakeBundle(sampleFindingsJson),
      );

      expect(await upgradedRepo.seedIfNeeded(), isA<Success<void>>());
      final List<FindingRecord> seeded =
          (await upgradedRepo.all() as Success<List<FindingRecord>>).model;
      expect(seeded, hasLength(5));
    });

    test('fresh install: the first read (e.g. Home\'s open count) already '
        'includes the sample findings', () async {
      // Nothing has called seedIfNeeded() (the 3D Inspector was never opened).
      final Map<String, int> counts =
          (await repository.openCountsByPart() as Success<Map<String, int>>).model;
      final int expectedOpen = (jsonDecode(sampleFindingsJson)['findings'] as List)
          .where((f) => (f as Map)['status'] == 'open')
          .length;
      expect(expectedOpen, greaterThan(0));
      expect(counts.values.fold<int>(0, (a, b) => a + b), expectedOpen);
      // Repeated reads don't add them twice.
      final all1 = (await repository.all() as Success<List<FindingRecord>>).model;
      final all2 = (await repository.all() as Success<List<FindingRecord>>).model;
      expect(all2.length, all1.length);
    });

    test('CRUD: create validates, trims, persists, queries, counts, and toggles',
        () async {
      // CRUD on an empty database: reads load the sample findings first, so
      // use a repository without any.
      final FindingsRepository repository = FindingsRepository(
        dataSource,
        bundle: FakeBundle(_noSampleFindings),
        clock: () => DateTime(2026, 11, 28, 9, 30),
      );
      // Blank / whitespace descriptions are rejected without hitting DB.
      final APIResult<FindingRecord> emptyRes = await repository.create(
        part: _crane,
        description: '   \n\t ',
        severity: FindingSeverity.high,
        inspectorName: 'Arjun Menon',
      );
      expect(emptyRes, isA<Failure<FindingRecord>>());
      expect((emptyRes as Failure<FindingRecord>).errorCode, 'validation');
      expect((await repository.all() as Success<List<FindingRecord>>).model,
          isEmpty);

      // Create finding with leading/trailing whitespace + photo.
      final APIResult<FindingRecord> createdRes = await repository.create(
        part: _crane,
        description: '  Cracked hoist drum weld  ',
        severity: FindingSeverity.critical,
        photoPath: '/photos/crane_weld.jpg',
        inspectorName: 'Sana Rao',
      );
      expect(createdRes, isA<Success<FindingRecord>>());
      final FindingRecord created =
          (createdRes as Success<FindingRecord>).model;
      expect(created.id, startsWith('FND-'));
      expect(created.partId, 'crane-1');
      expect(created.partName, 'Gantry Crane 1');
      expect(created.description, 'Cracked hoist drum weld');
      expect(created.severity, FindingSeverity.critical);
      expect(created.status, FindingStatus.open);
      expect(created.photoPath, '/photos/crane_weld.jpg');
      expect(created.inspectorName, 'Sana Rao');

      // Query by part & open counts.
      final List<FindingRecord> partFindings =
          (await repository.forPart('crane-1') as Success<List<FindingRecord>>)
              .model;
      expect(partFindings, [created]);

      final Map<String, int> counts =
          (await repository.openCountsByPart() as Success<Map<String, int>>)
              .model;
      expect(counts, {'crane-1': 1});

      // Toggle open -> resolved updates counts and filtered queries.
      final APIResult<FindingRecord> resolvedRes =
          await repository.toggleStatus(created.id);
      expect((resolvedRes as Success<FindingRecord>).model.status,
          FindingStatus.resolved);
      expect(
        (await repository.openCountsByPart() as Success<Map<String, int>>)
            .model,
        isEmpty,
      );
      expect(
        (await repository.all(status: FindingStatus.resolved)
                as Success<List<FindingRecord>>)
            .model,
        hasLength(1),
      );

      // Toggle resolved -> open restores count.
      final APIResult<FindingRecord> reopenedRes =
          await repository.toggleStatus(created.id);
      expect((reopenedRes as Success<FindingRecord>).model.status,
          FindingStatus.open);
      expect(
        (await repository.openCountsByPart() as Success<Map<String, int>>)
            .model,
        {'crane-1': 1},
      );

      // Unknown finding id returns Failure.
      final APIResult<FindingRecord> missingRes =
          await repository.toggleStatus('FND-DOES-NOT-EXIST');
      expect(missingRes, isA<Failure<FindingRecord>>());
    });
  });

  group('InspectorBloc 3D badges integration', () {
    late Directory tempDir;
    late AppDatabase appDb;
    late FindingsRepository findingsRepo;
    late PartsRepository partsRepo;
    late FakeViewerBridge bridge;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir =
          Directory.systemTemp.createTempSync('marineinspect_bloc_findings_');
      await databaseFactory.setDatabasesPath(tempDir.path);
      appDb = AppDatabase();
      findingsRepo = FindingsRepository(
        SqfliteFindingsDataSource(appDb),
        bundle: FakeBundle(sampleFindingsJson),
      );
      partsRepo = PartsRepository(
        MockApiService(
          bundle: FakeBundle('{}', files: {MockPartsBackend.partsAsset: partsJson}),
          latency: Duration.zero,
        ),
        APIServiceHandlerImpl(),
      );
      bridge = FakeViewerBridge();
    });

    tearDown(() async {
      await appDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
        'InspectorStarted then ViewerLoaded maps partId -> rawName and filters inactive scene parts',
        () async {
      final InspectorBloc bloc = InspectorBloc(
        bridge: bridge,
        partsRepository: partsRepo,
        findingsRepository: findingsRepo,
      );
      addTearDown(bloc.close);

      bloc.add(const InspectorStarted());
      await bloc.stream
          .firstWhere((InspectorState s) =>
              s.catalog != null && s.openFindingsByPart.isNotEmpty)
          .timeout(const Duration(seconds: 10));

      // Viewer not loaded yet: badges should not be pushed prematurely.
      expect(bridge.lastBadges, isNull);
      expect(bloc.state.totalOpenFindings, 4);
      expect(bloc.state.openFindingsFor('crane-1'), 1);

      // Viewer loads: badges map crane-1 -> Upper_Crane_Part and skip EngineRoom_MainEngine.
      bloc.add(const ViewerMessageReceived(
          ViewerLoaded(nodes: 496, triangles: 576563)));
      await _settle();

      expect(bridge.lastBadges, {
        'Upper_Crane_Part': 1,
        'Anchor_Winch001': 1,
        'Life_Boat_002': 1,
      });
      expect(bridge.lastBadges!.containsKey('crane-1'), isFalse);
      expect(
          bridge.lastBadges!.containsKey('EngineRoom_MainEngine'), isFalse);
      expect(bridge.lastBadges!.containsKey('Mashine02'), isFalse);
    });

    test(
        'ViewerLoaded BEFORE InspectorStarted completes still syncs 3D badges',
        () async {
      final InspectorBloc bloc = InspectorBloc(
        bridge: bridge,
        partsRepository: partsRepo,
        findingsRepository: findingsRepo,
      );
      addTearDown(bloc.close);

      bloc.add(const ViewerMessageReceived(
          ViewerLoaded(nodes: 496, triangles: 576563)));
      await _settle();
      expect(bloc.state.status, InspectorStatus.ready);
      expect(bridge.lastBadges, isNull);

      bloc.add(const InspectorStarted());
      await bloc.stream
          .firstWhere((InspectorState s) =>
              s.catalog != null && s.openFindingsByPart.isNotEmpty)
          .timeout(const Duration(seconds: 10));
      await _settle();

      expect(bridge.lastBadges, {
        'Upper_Crane_Part': 1,
        'Anchor_Winch001': 1,
        'Life_Boat_002': 1,
      });
    });

    test(
        'FindingsRefreshRequested updates counts, increments group badge, and clears to {} when all resolved',
        () async {
      final InspectorBloc bloc = InspectorBloc(
        bridge: bridge,
        partsRepository: partsRepo,
        findingsRepository: findingsRepo,
      );
      addTearDown(bloc.close);

      bloc.add(const InspectorStarted());
      await bloc.stream
          .firstWhere((InspectorState s) =>
              s.catalog != null && s.openFindingsByPart.isNotEmpty)
          .timeout(const Duration(seconds: 10));
      bloc.add(const ViewerMessageReceived(
          ViewerLoaded(nodes: 496, triangles: 576563)));
      await _settle();

      // Add a second open finding to crane-1 -> Upper_Crane_Part should become 2.
      await findingsRepo.create(
        part: _crane,
        description: 'Limit switch guard loose',
        severity: FindingSeverity.medium,
        inspectorName: 'Tester',
      );
      bloc.add(const FindingsRefreshRequested());
      await _settle();

      expect(bloc.state.openFindingsFor('crane-1'), 2);
      expect(bridge.lastBadges?['Upper_Crane_Part'], 2);

      // Resolve all open findings -> setBadges({}) clears 3D badges.
      final List<FindingRecord> open =
          (await findingsRepo.all(status: FindingStatus.open)
                  as Success<List<FindingRecord>>)
              .model;
      for (final FindingRecord f in open) {
        await findingsRepo.toggleStatus(f.id);
      }

      bloc.add(const FindingsRefreshRequested());
      await _settle();

      expect(bloc.state.totalOpenFindings, 0);
      expect(bridge.lastBadges, isEmpty);
    });
  });

  group('Widget tests: PartInfoSheet, AddFindingDialog & InspectorBottomBar',
      () {
    late Directory tempDir;
    late AppDatabase appDb;
    late FindingsRepository repository;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir =
          Directory.systemTemp.createTempSync('marineinspect_findings_ui_');
      await databaseFactory.setDatabasesPath(tempDir.path);
      appDb = AppDatabase();
      // These widget tests start from an empty database: reads load the
      // sample findings first, so give them none.
      repository = FindingsRepository(
        SqfliteFindingsDataSource(appDb),
        bundle: FakeBundle(_noSampleFindings),
        clock: () => DateTime(2026, 11, 28, 10, 42),
      );
    });

    tearDown(() async {
      await appDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
        'PartInfoSheet Findings tab renders open pill, findings cards, photo + fallback, and live resolve/reopen toggle',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final File realPhoto = File('${tempDir.path}/finding_photo.png')
        ..writeAsBytesSync(_validPng1x1);
      final String missingPhotoPath = '${tempDir.path}/missing_photo.png';

      await tester.runAsync(() async {
        await repository.create(
          part: _crane,
          description: 'Hydraulics leak with real photo',
          severity: FindingSeverity.high,
          photoPath: realPhoto.path,
          inspectorName: 'Sana Rao',
        );
        await repository.create(
          part: _crane,
          description: 'Missing photo defect',
          severity: FindingSeverity.critical,
          photoPath: missingPhotoPath,
          inspectorName: 'Hendrik van der Berg',
        );
      });

      int changedCallbacks = 0;

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PartInfoSheet(
                part: _crane,
                ticks: <String>{},
                initialTab: 1,
                findingsRepository: repository,
                onFindingsChanged: () => changedCallbacks++,
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 2000));
      });
      await tester.pumpAndSettle();

      // Header pill & tab count reflect 2 open findings.
      expect(find.text('2 open'), findsOneWidget);
      expect(find.text('Findings (2)'), findsOneWidget);

      // Severity chips, status chips, descriptions, inspectors, formatted timestamp.
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Open'), findsNWidgets(2));
      expect(find.text('Hydraulics leak with real photo'), findsOneWidget);
      expect(find.text('Missing photo defect'), findsOneWidget);
      expect(find.text('Sana Rao'), findsOneWidget);
      expect(find.text('Hendrik van der Berg'), findsOneWidget);
      expect(
        find.text(AppDateFormat.dayTime(DateTime(2026, 11, 28, 10, 42))),
        findsNWidgets(2),
      );

      // Photos: 2 Image widgets (1 real + 1 missing fallback icon).
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);

      // Resolve one finding -> counts update live to 1 open & fires callback.
      final Finder firstResolve = find.text('Resolve').first;
      await tester.ensureVisible(firstResolve);
      await tester.runAsync(() async {
        await tester.tap(firstResolve);
        await Future<void>.delayed(const Duration(milliseconds: 2000));
      });
      await tester.pumpAndSettle();

      expect(changedCallbacks, 1);
      expect(find.text('1 open'), findsOneWidget);
      expect(find.text('Findings (1)'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Reopen'), findsOneWidget);

      // Resolve remaining finding -> pill disappears, Findings (0).
      final Finder nextResolve = find.text('Resolve').first;
      await tester.ensureVisible(nextResolve);
      await tester.runAsync(() async {
        await tester.tap(nextResolve);
        await Future<void>.delayed(const Duration(milliseconds: 2000));
      });
      await tester.pumpAndSettle();

      expect(changedCallbacks, 2);
      expect(find.text('0 open'), findsNothing);
      expect(find.text('Findings (0)'), findsOneWidget);
    });

    testWidgets('PartInfoSheet shows empty state and error+retry state',
        (WidgetTester tester) async {
      // Empty state when part has no findings.
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PartInfoSheet(
                part: _winch,
                ticks: <String>{},
                initialTab: 1,
                findingsRepository: repository,
              ),
            ),
          ),
        );
      });
      // Wait for the real SQLite query (slower when the whole suite runs in
      // parallel) instead of a fixed delay; until then the loading spinner
      // animates forever and pumpAndSettle would time out.
      for (int i = 0; i < 100 && find.byType(EmptyStateView).evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.byType(EmptyStateView), findsOneWidget);
      expect(find.text('No findings yet'), findsOneWidget);

      // Error state when repository fails, then Retry recovers.
      final _FailingForPartDataSource failingDs = _FailingForPartDataSource();
      final FindingsRepository failingRepo = FindingsRepository(failingDs);
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PartInfoSheet(
                key: const ValueKey<String>('error-sheet'),
                part: _winch,
                ticks: <String>{},
                initialTab: 1,
                findingsRepository: failingRepo,
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      failingDs.shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.byType(EmptyStateView), findsOneWidget);
    });

    testWidgets(
        'AddFindingDialog validates trimmed non-empty description, picks severity & photo, and persists to SQLite',
        (WidgetTester tester) async {
      final File realPhoto = File('${tempDir.path}/evidence.png')
        ..writeAsBytesSync(_validPng1x1);
      final _FakePhotoService photos = _FakePhotoService(Success(realPhoto.path));
      final SessionService session = SessionService(FakeStorage());
      await session.saveSession(
        token: 'mock',
        user: const UserModel(
          id: 'U-1001',
          name: 'Hendrik van der Berg',
          email: 'h@ship.io',
          role: UserRole.inspector,
        ),
      );

      FindingRecord? dialogResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    dialogResult = await AddFindingDialog.show(
                      context,
                      part: _crane,
                      repository: repository,
                      photoService: photos,
                      session: session,
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Empty submit -> validation message, dialog stays open, DB empty.
      await tester.tap(find.byKey(const Key('submit_finding_button')));
      await tester.pumpAndSettle();
      expect(find.text('Please describe the finding.'), findsOneWidget);

      // Whitespace-only submit -> validation message, DB still empty.
      await tester.enterText(
          find.byKey(const Key('finding_description_field')), '   \t  ');
      await tester.tap(find.byKey(const Key('submit_finding_button')));
      await tester.pumpAndSettle();
      expect(find.text('Please describe the finding.'), findsOneWidget);
      final List<FindingRecord> beforeCreate = (await tester.runAsync(
        () async => (await repository.all() as Success<List<FindingRecord>>).model,
      ))!;
      expect(beforeCreate, isEmpty);

      // Select Critical severity, attach photo, enter valid text, submit.
      await tester.tap(find.byKey(const Key('severity_critical')));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('take_photo_button')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(photos.calls, [PhotoSource.camera]);
      expect(find.text('1 attached'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('finding_description_field')),
        '  Hoist brake pad cracked  ',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('submit_finding_button')));
        await Future<void>.delayed(const Duration(milliseconds: 2000));
      });
      await tester.pumpAndSettle();

      expect(dialogResult, isNotNull);
      expect(dialogResult!.partId, 'crane-1');
      expect(dialogResult!.severity, FindingSeverity.critical);
      expect(dialogResult!.description, 'Hoist brake pad cracked');
      expect(dialogResult!.photoPath, realPhoto.path);
      expect(dialogResult!.inspectorName, 'Hendrik van der Berg');

      final List<FindingRecord> persisted = (await tester.runAsync(
        () async => (await repository.forPart('crane-1')
                as Success<List<FindingRecord>>)
            .model,
      ))!;
      expect(persisted, [dialogResult]);
    });

    testWidgets(
        'AddFindingDialog supports part == null with dropdown selector and surfaces photo picker errors cleanly',
        (WidgetTester tester) async {
      final _FakePhotoService photos = _FakePhotoService(
        const Failure(errorMessage: 'Camera permission denied.'),
      );
      final SessionService session = SessionService(FakeStorage());
      FindingRecord? dialogResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    dialogResult = await AddFindingDialog.show(
                      context,
                      availableParts: const [_crane, _winch],
                      repository: repository,
                      photoService: photos,
                      session: session,
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Submitting without picking a part or description fails validation.
      await tester.tap(find.byKey(const Key('submit_finding_button')));
      await tester.pumpAndSettle();
      expect(find.text('Please select a part.'), findsOneWidget);
      expect(find.text('Please describe the finding.'), findsOneWidget);

      // Photo picker failure shows inline error without crashing.
      await tester.tap(find.byKey(const Key('take_photo_button')));
      await tester.pumpAndSettle();
      expect(find.text('Camera permission denied.'), findsOneWidget);

      // Pick part from dropdown and submit valid finding.
      await tester.tap(find.byKey(const Key('finding_part_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Port Anchor Windlass').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('finding_description_field')),
        'Loose brake bolt',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('submit_finding_button')));
        await Future<void>.delayed(const Duration(milliseconds: 2000));
      });
      await tester.pumpAndSettle();

      expect(dialogResult, isNotNull);
      expect(dialogResult!.partId, 'Anchor_Winch001');
      expect(dialogResult!.inspectorName, 'Unknown inspector');
    });

    testWidgets(
        'InspectorBottomBar displays open findings count for selected and unselected states',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                InspectorBottomBar(
                  selected: _crane,
                  openFindingsCount: 2,
                  totalOpenFindings: 4,
                  onClearSelection: () {},
                  onMic: () {},
                ),
                InspectorBottomBar(
                  selected: _winch,
                  openFindingsCount: 1,
                  totalOpenFindings: 4,
                  onClearSelection: () {},
                  onMic: () {},
                ),
                InspectorBottomBar(
                  selected: null,
                  openFindingsCount: 0,
                  totalOpenFindings: 4,
                  onClearSelection: () {},
                  onMic: () {},
                ),
                InspectorBottomBar(
                  selected: null,
                  openFindingsCount: 0,
                  totalOpenFindings: 0,
                  onClearSelection: () {},
                  onMic: () {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('2 Open Findings • Gantry Crane 1 Selected'),
          findsOneWidget);
      expect(find.text('1 Open Finding • Port Anchor Windlass Selected'),
          findsOneWidget);
      expect(find.text('4 Open Findings • Tap a part to inspect'),
          findsOneWidget);
      expect(find.text('Tap a part to inspect it'), findsOneWidget);
    });
  });
}

/// A sample-findings asset with no findings (tests that need an empty DB).
const String _noSampleFindings = '{"findings": []}';
