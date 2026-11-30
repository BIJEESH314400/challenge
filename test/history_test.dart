import 'dart:async';
import 'dart:io';

import 'package:challenge/Module/History/View/HistoryScreen.dart';
import 'package:challenge/Module/History/View/widgets/history_tile.dart';
import 'package:challenge/Module/History/bloc/history_cubit.dart';
import 'package:challenge/Module/History/bloc/history_state.dart';
import 'package:challenge/Module/Home/Repository/home_repository.dart';
import 'package:challenge/Module/Login/Repository/login_repository.dart';
import 'package:challenge/Module/MainShell/View/MainShellScreen.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_local_data_source.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_repository.dart';
import 'package:challenge/Module/PartRecord/model/inspection_record_model.dart';
import 'package:challenge/core/database/app_database.dart';
import 'package:challenge/core/model/inspection_status.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mock/mock_dashboard_backend.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/results.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:challenge/core/utils/date_format.dart';
import 'package:challenge/core/utils/dependencyInjection/api_service_launcher.dart';
import 'package:challenge/theme/ThemeCubit.dart';
import 'package:challenge/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/fakes.dart';

class _FakeInspectionDataSource implements InspectionLocalDataSource {
  final List<InspectionRecord> rows = [];
  bool failAll = false;
  int allCallCount = 0;
  Future<List<InspectionRecord>> Function()? onAll;

  @override
  Future<void> insert(InspectionRecord record) async {
    rows.add(record);
  }

  @override
  Future<List<InspectionRecord>> all() async {
    allCallCount++;
    if (onAll != null) return onAll!();
    if (failAll) throw Exception('SQLite read failed');
    return [...rows]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<List<InspectionRecord>> forPart(String partId) async {
    if (failAll) throw Exception('SQLite read failed');
    return (await all()).where((r) => r.partId == partId).toList();
  }
}

/// Minimal valid 1x1 RGBA PNG bytes for real file-backed Image.file widget tests.
const List<int> _validPng1x1 = <int>[
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0,
  0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 120,
  156, 99, 248, 207, 192, 240, 31, 0, 5, 0, 1, 255, 137, 153, 61, 29, 0, 0, 0,
  0, 73, 69, 78, 68, 174, 66, 96, 130,
];

InspectionRecord _record({
  required String id,
  required String partName,
  String partId = 'crane-1',
  String partCategory = 'Cargo Handling',
  String partAssembly = 'Main Deck',
  String rawNode = 'Upper_Crane_Part',
  InspectionStatus status = InspectionStatus.pass,
  String note = '',
  String? photoPath,
  Map<String, bool> checklist = const {'Check latch': true, 'Verify limit': false},
  String inspectorName = 'Arjun Menon',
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
    inspectorId: 'U-1',
    inspectorName: inspectorName,
    createdAt: createdAt,
  );
}

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  group('SQLite inspection persistence (sqflite_common_ffi)', () {
    late Directory tempDir;
    late AppDatabase appDb;
    late SqfliteInspectionDataSource dataSource;
    late InspectionRepository repository;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('marineinspect_history_');
      await databaseFactory.setDatabasesPath(tempDir.path);
      appDb = AppDatabase();
      dataSource = SqfliteInspectionDataSource(appDb);
      repository = InspectionRepository(dataSource);
    });

    tearDown(() async {
      await appDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('empty database returns Success([])', () async {
      final result = await repository.history();
      expect(result, isA<Success<List<InspectionRecord>>>());
      expect((result as Success<List<InspectionRecord>>).model, isEmpty);
    });

    test('persists records across reopen and queries newest-first', () async {
      final older = _record(
        id: 'INS-1',
        partId: 'crane-1',
        partName: 'Gantry Crane 1',
        status: InspectionStatus.pass,
        note: '',
        photoPath: null,
        checklist: const {'Check wire rope': true, 'Inspect latch': true},
        inspectorName: 'Arjun Menon',
        createdAt: DateTime(2026, 11, 25, 9, 15),
      );
      final middle = _record(
        id: 'INS-2',
        partId: 'winch-1',
        partName: 'Anchor Winch',
        partCategory: 'Mooring',
        partAssembly: 'Forecastle',
        rawNode: 'Anchor_Winch001',
        status: InspectionStatus.needsAttention,
        note: 'Light corrosion on brake band',
        photoPath: '/photos/winch.jpg',
        checklist: const {'Brake lining': true, 'Hydraulic line': false, 'Drum guard': false},
        inspectorName: 'Elena Vance',
        createdAt: DateTime(2026, 11, 26, 14, 30),
      );
      final newest = _record(
        id: 'INS-3',
        partId: 'lifeboat-2',
        partName: 'Port Lifeboat',
        partCategory: 'Safety',
        partAssembly: 'Boat Deck',
        rawNode: 'Life_Boat_002',
        status: InspectionStatus.fail,
        note: 'Release hook pin seized',
        photoPath: '/photos/lifeboat.jpg',
        checklist: const {'Hull check': false, 'Davit release': false},
        inspectorName: 'Vikram Nair',
        createdAt: DateTime(2026, 11, 27, 16, 45),
      );

      // Insert out of chronological order to verify SQLite ORDER BY created_at DESC.
      expect(await repository.save(middle), isA<Success<InspectionRecord>>());
      expect(await repository.save(older), isA<Success<InspectionRecord>>());
      expect(await repository.save(newest), isA<Success<InspectionRecord>>());

      // Close and reopen a fresh AppDatabase instance pointing to the same dir.
      await appDb.close();
      appDb = AppDatabase();
      final reopenedRepo =
          InspectionRepository(SqfliteInspectionDataSource(appDb));

      final result = await reopenedRepo.history();
      expect(result, isA<Success<List<InspectionRecord>>>());
      final records = (result as Success<List<InspectionRecord>>).model;
      expect(records, hasLength(3));
      expect(records.map((r) => r.id).toList(), ['INS-3', 'INS-2', 'INS-1']);
      expect(records[0], newest);
      expect(records[1], middle);
      expect(records[2], older);
    });

    test('identical created_at timestamps return newest-inserted first via rowid tie-breaker',
        () async {
      final sameTime = DateTime(2026, 11, 27, 12, 0, 0, 123);
      for (final id in ['INS-1', 'INS-2', 'INS-3']) {
        expect(
          await repository.save(_record(
            id: id,
            partName: 'Part $id',
            createdAt: sameTime,
          )),
          isA<Success<InspectionRecord>>(),
        );
      }

      final allResult = await repository.history();
      expect(allResult, isA<Success<List<InspectionRecord>>>());
      expect(
        (allResult as Success<List<InspectionRecord>>).model.map((r) => r.id),
        ['INS-3', 'INS-2', 'INS-1'],
      );

      final partRows = await dataSource.forPart('crane-1');
      expect(partRows.map((r) => r.id).toList(), ['INS-3', 'INS-2', 'INS-1']);
    });

    test('empty, non-map, or malformed checklist_json falls back to {} without failing query',
        () async {
      final valid = _record(
        id: 'INS-VALID',
        partName: 'Valid Crane',
        checklist: const {'Wire rope': true, 'Hook latch': false},
        createdAt: DateTime(2026, 11, 27, 15, 0),
      );
      expect(await repository.save(valid), isA<Success<InspectionRecord>>());

      final db = await appDb.database;
      Future<void> insertBadChecklist(String id, String rawJson, int offsetMs) {
        return db.insert(AppDatabase.inspections, {
          'id': id,
          'part_id': 'crane-1',
          'part_name': 'Part $id',
          'part_category': 'Cargo Handling',
          'part_assembly': 'Main Deck',
          'raw_node': 'Upper_Crane_Part',
          'status': 'pass',
          'note': '',
          'photo_path': null,
          'checklist_json': rawJson,
          'inspector_id': 'U-1',
          'inspector_name': 'Arjun',
          'created_at':
              DateTime(2026, 11, 27, 14, 0).millisecondsSinceEpoch - offsetMs,
        });
      }

      await insertBadChecklist('INS-EMPTY', '', 1);
      await insertBadChecklist('INS-ARRAY', '[]', 2);
      await insertBadChecklist('INS-CORRUPT', '{bad json', 3);

      final result = await repository.history();
      expect(result, isA<Success<List<InspectionRecord>>>());
      final records = (result as Success<List<InspectionRecord>>).model;
      expect(records.map((r) => r.id).toList(), [
        'INS-VALID',
        'INS-EMPTY',
        'INS-ARRAY',
        'INS-CORRUPT',
      ]);
      expect(records[0].checklist, {'Wire rope': true, 'Hook latch': false});
      expect(records[1].checklist, isEmpty);
      expect(records[2].checklist, isEmpty);
      expect(records[3].checklist, isEmpty);
    });
  });

  group('HistoryCubit', () {
    late _FakeInspectionDataSource dataSource;
    late InspectionRepository repository;
    late HistoryCubit cubit;

    setUp(() {
      dataSource = _FakeInspectionDataSource();
      repository = InspectionRepository(dataSource);
      cubit = HistoryCubit(repository: repository);
    });

    tearDown(() => cubit.close());

    test('load() emits [loading, loaded(records)] when populated', () async {
      final rec = _record(
        id: 'INS-1',
        partName: 'Gantry Crane 1',
        createdAt: DateTime(2026, 11, 27, 10, 42),
      );
      dataSource.rows.add(rec);

      final emitted = <HistoryState>[];
      final sub = cubit.stream.listen(emitted.add);

      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(emitted, [
        const HistoryState(status: HistoryStatus.loading),
        HistoryState(status: HistoryStatus.loaded, records: [rec]),
      ]);
    });

    test('load() emits [loading, loaded([])] when empty', () async {
      final emitted = <HistoryState>[];
      final sub = cubit.stream.listen(emitted.add);

      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(emitted, const [
        HistoryState(status: HistoryStatus.loading),
        HistoryState(status: HistoryStatus.loaded, records: []),
      ]);
    });

    test('load() on DB failure emits [loading, error], then retry succeeds',
        () async {
      dataSource.failAll = true;
      final emitted = <HistoryState>[];
      final sub = cubit.stream.listen(emitted.add);

      await cubit.load();
      await Future<void>.delayed(Duration.zero);

      expect(emitted, const [
        HistoryState(status: HistoryStatus.loading),
        HistoryState(
          status: HistoryStatus.error,
          errorMessage: "Couldn't load the inspection history.",
        ),
      ]);

      emitted.clear();
      dataSource.failAll = false;
      final rec = _record(
        id: 'INS-9',
        partName: 'Anchor Winch',
        createdAt: DateTime(2026, 11, 27, 11, 0),
      );
      dataSource.rows.add(rec);

      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(emitted, [
        const HistoryState(status: HistoryStatus.loading),
        HistoryState(status: HistoryStatus.loaded, records: [rec]),
      ]);
    });

    test('load() when already loaded refreshes without emitting loading',
        () async {
      final rec1 = _record(
        id: 'INS-1',
        partName: 'Part 1',
        createdAt: DateTime(2026, 11, 26, 9, 0),
      );
      dataSource.rows.add(rec1);
      await cubit.load();

      final rec2 = _record(
        id: 'INS-2',
        partName: 'Part 2',
        createdAt: DateTime(2026, 11, 27, 9, 0),
      );
      dataSource.rows.add(rec2);

      final emitted = <HistoryState>[];
      final sub = cubit.stream.listen(emitted.add);

      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(emitted.where((s) => s.status == HistoryStatus.loading), isEmpty);
      expect(emitted, [
        HistoryState(status: HistoryStatus.loaded, records: [rec2, rec1]),
      ]);
    });

    test('refresh() updates records without emitting loading', () async {
      await cubit.load();

      final rec = _record(
        id: 'INS-2',
        partName: 'Part 2',
        createdAt: DateTime(2026, 11, 27, 12, 0),
      );
      dataSource.rows.add(rec);

      final emitted = <HistoryState>[];
      final sub = cubit.stream.listen(emitted.add);

      await cubit.refresh();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(emitted.where((s) => s.status == HistoryStatus.loading), isEmpty);
      expect(emitted, [
        HistoryState(status: HistoryStatus.loaded, records: [rec]),
      ]);
    });

    test('refresh() failure with existing records surfaces error and preserves records',
        () async {
      final rec = _record(
        id: 'INS-1',
        partName: 'Part 1',
        createdAt: DateTime(2026, 11, 27, 12, 0),
      );
      dataSource.rows.add(rec);
      await cubit.load();

      dataSource.failAll = true;
      await cubit.refresh();

      expect(cubit.state.status, HistoryStatus.loaded);
      expect(cubit.state.records, [rec]);
      expect(cubit.state.errorMessage, "Couldn't load the inspection history.");

      cubit.clearError();
      expect(cubit.state.errorMessage, isNull);
    });

    test('concurrent slow load() completing after refresh() does not overwrite newer state',
        () async {
      final stale = _record(
        id: 'STALE-1',
        partName: 'Stale Part',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      );
      final fresh = _record(
        id: 'FRESH-2',
        partName: 'Fresh Part',
        createdAt: DateTime(2026, 11, 27, 10, 0),
      );

      final c1 = Completer<List<InspectionRecord>>();
      final c2 = Completer<List<InspectionRecord>>();
      var call = 0;
      dataSource.onAll = () => (++call == 1) ? c1.future : c2.future;

      final loadFuture = cubit.load();
      final refreshFuture = cubit.refresh();

      c2.complete([fresh, stale]);
      await refreshFuture;
      expect(cubit.state.status, HistoryStatus.loaded);
      expect(cubit.state.records, [fresh, stale]);

      c1.complete([stale]);
      await loadFuture;
      expect(cubit.state.status, HistoryStatus.loaded);
      expect(cubit.state.records, [fresh, stale]);
    });

    test('clearError() after close() is a safe no-op', () async {
      await cubit.close();
      expect(() => cubit.clearError(), returnsNormally);
    });
  });

  group('HistoryScreen widget tests', () {
    late _FakeInspectionDataSource dataSource;
    late InspectionRepository repository;
    late Directory photoTempDir;

    setUp(() {
      dataSource = _FakeInspectionDataSource();
      repository = InspectionRepository(dataSource);
      photoTempDir =
          Directory.systemTemp.createTempSync('marineinspect_history_photos_');
    });

    tearDown(() {
      if (photoTempDir.existsSync()) {
        photoTempDir.deleteSync(recursive: true);
      }
    });

    testWidgets('loading state renders SkeletonBox placeholders',
        (tester) async {
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);

      await tester.pumpWidget(_wrap(HistoryScreen(cubit: cubit)));

      expect(find.byType(SkeletonBox), findsWidgets);
      expect(
        find.bySemanticsLabel('Loading inspection history'),
        findsOneWidget,
      );
    });

    testWidgets('empty state renders EmptyStateView', (tester) async {
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(_wrap(HistoryScreen(cubit: cubit)));

      expect(find.byType(EmptyStateView), findsOneWidget);
      expect(find.text('No inspections yet'), findsOneWidget);
    });

    testWidgets('error state renders ErrorStateView and Retry reloads data',
        (tester) async {
      dataSource.failAll = true;
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(_wrap(HistoryScreen(cubit: cubit)));

      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(find.text("Couldn't load the inspection history."), findsOneWidget);

      dataSource.failAll = false;
      dataSource.rows.add(_record(
        id: 'INS-1',
        partName: 'Gantry Crane 1',
        createdAt: DateTime(2026, 11, 27, 10, 42),
      ));

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.byType(HistoryTile), findsOneWidget);
      expect(find.text('Gantry Crane 1'), findsOneWidget);
    });

    testWidgets(
        'populated state renders status chips, photos (real + missing fallback), notes, checklist summary, inspector, timestamps, and detail sheet',
        (tester) async {
      final File realPhoto = File('${photoTempDir.path}/evidence.png')
        ..writeAsBytesSync(_validPng1x1);
      final String missingPhotoPath = '${photoTempDir.path}/deleted.png';

      final rPass = _record(
        id: 'INS-1',
        partName: 'Gantry Crane 1',
        partAssembly: 'Main Deck',
        partCategory: 'Cargo Handling',
        status: InspectionStatus.pass,
        note: '   ', // whitespace-only should be omitted cleanly
        photoPath: null,
        checklist: const {'Wire rope': true, 'Hook latch': true},
        inspectorName: 'Arjun Menon',
        createdAt: DateTime(2026, 11, 25, 8, 5),
      );
      final rAttention = _record(
        id: 'INS-2',
        partName: 'Anchor Winch',
        partAssembly: 'Forecastle',
        partCategory: 'Mooring',
        status: InspectionStatus.needsAttention,
        note: 'Surface rust near brake drum',
        photoPath: realPhoto.path,
        checklist: const {'Brake band': true, 'Guard': false, 'Motor': false},
        inspectorName: 'Elena Vance',
        createdAt: DateTime(2026, 11, 26, 14, 20),
      );
      final rFail = _record(
        id: 'INS-3',
        partName: 'Port Lifeboat',
        partAssembly: 'Boat Deck',
        partCategory: 'Safety',
        status: InspectionStatus.fail,
        note: 'Release pin jammed and requires replacement',
        photoPath: missingPhotoPath,
        checklist: const {'Hull': false, 'Davit': false},
        inspectorName: 'Vikram Nair',
        createdAt: DateTime(2026, 11, 27, 17, 55),
      );

      dataSource.rows.addAll([rPass, rAttention, rFail]);
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.load();

      await tester.runAsync(() async {
        await tester.pumpWidget(_wrap(HistoryScreen(cubit: cubit)));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      // Status icons on the cards (+ filter pills above the list)
      expect(find.byKey(const Key('history_status_pass')), findsOneWidget);
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('history_status_fail')), findsOneWidget);
      expect(find.text('Needs Attention'), findsOneWidget); // filter pill
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.byIcon(Icons.warning_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);

      // Notes: non-empty rendered, whitespace omitted
      expect(
        find.text('Release pin jammed and requires replacement'),
        findsOneWidget,
      );
      expect(find.text('Surface rust near brake drum'), findsOneWidget);
      expect(find.text('   '), findsNothing);

      // Inspector + time on each card
      expect(find.text('Vikram Nair • 17:55'), findsOneWidget);
      expect(find.text('Elena Vance • 14:20'), findsOneWidget);
      expect(find.text('Arjun Menon • 08:05'), findsOneWidget);

      // Day group headers ("TODAY • ..." / "YESTERDAY • ..." when recent)
      for (final DateTime d in [
        rFail.createdAt,
        rAttention.createdAt,
        rPass.createdAt,
      ]) {
        expect(
          find.textContaining(AppDateFormat.date(d).toUpperCase()),
          findsOneWidget,
        );
      }

      // Photo thumbnails: 2 Image.file widgets (one valid, one missing -> 1 fallback icon)
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);

      // Tap card to open read-only detail modal sheet
      await tester.tap(find.text('Anchor Winch'));
      await tester.pumpAndSettle();

      expect(find.text('Inspection Note'), findsOneWidget);
      expect(find.text('Evidence Photo'), findsOneWidget);
      expect(find.text('Checklist (1/3)'), findsOneWidget);
      expect(find.text('Brake band'), findsOneWidget);
      expect(find.text('Guard'), findsOneWidget);
      expect(find.text('Motor'), findsOneWidget);
    });

    testWidgets('pull-to-refresh triggers HistoryCubit.refresh()',
        (tester) async {
      dataSource.rows.add(_record(
        id: 'INS-1',
        partName: 'Initial Part',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      ));
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(_wrap(HistoryScreen(cubit: cubit)));
      expect(find.text('Initial Part'), findsOneWidget);

      dataSource.rows.add(_record(
        id: 'INS-2',
        partName: 'Freshly Saved Part',
        createdAt: DateTime(2026, 11, 27, 10, 0),
      ));

      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      expect(find.text('Freshly Saved Part'), findsOneWidget);
    });

    testWidgets('uses ancestor BlocProvider<HistoryCubit> when cubit param is omitted',
        (tester) async {
      dataSource.rows.add(_record(
        id: 'INS-1',
        partName: 'Shell Provided Part',
        createdAt: DateTime(2026, 11, 27, 9, 0),
      ));
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(
        _wrap(
          BlocProvider<HistoryCubit>.value(
            value: cubit,
            child: const HistoryScreen(),
          ),
        ),
      );

      expect(find.text('Shell Provided Part'), findsOneWidget);
    });

    testWidgets(
        'standalone HistoryScreen() without explicit cubit or ancestor BlocProvider resolves getIt and renders',
        (tester) async {
      await getIt.reset();
      addTearDown(getIt.reset);
      getIt.registerSingleton<InspectionRepository>(repository);
      dataSource.rows.add(_record(
        id: 'INS-STANDALONE',
        partName: 'Standalone Part',
        createdAt: DateTime(2026, 11, 27, 12, 0),
      ));

      await tester.pumpWidget(const MaterialApp(home: HistoryScreen()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Standalone Part'), findsOneWidget);
    });

    testWidgets(
        'renders without overflow at 360x800 (1.0x) and 320x640 (1.5x textScaler) with 100/100 checks and needsAttention',
        (tester) async {
      final Map<String, bool> largeChecklist = {
        for (int i = 0; i < 100; i++) 'Check item $i': true,
      };
      final record = _record(
        id: 'INS-DENSE',
        partName: 'Very Long Port Anchor Windlass Assembly Unit',
        partAssembly: 'Forecastle Deck',
        partCategory: 'Mooring Equipment',
        status: InspectionStatus.needsAttention,
        note: 'Detailed inspection observation across multiple fittings.',
        photoPath: '   ', // whitespace-only should be ignored cleanly
        checklist: largeChecklist,
        inspectorName: 'Commander Subramanian Krishnan',
        createdAt: DateTime(2026, 11, 27, 17, 55),
      );
      dataSource.rows.add(record);
      final cubit = HistoryCubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.load();

      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 360x800 at 1.0x textScaler
      await tester.binding.setSurfaceSize(const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.0),
            ),
            child: HistoryScreen(cubit: cubit),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Commander Subramanian Krishnan • 17:55'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);

      // 320x640 at 1.5x textScaler (tile + detail modal sheet)
      await tester.binding.setSurfaceSize(const Size(320, 640));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: HistoryScreen(cubit: cubit),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('history_status_needsAttention')),
        findsOneWidget,
      );

      await tester.tap(find.byType(HistoryTile));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Checklist (100/100)'), findsOneWidget);
    });
  });

  group('MainShellScreen History tab refresh', () {
    const String shellDashboardJson = '''
    {
      "vessel": {"id": "V-1", "name": "MV Test", "type": "Container Ship", "lastInspection": "2026-11-24"},
      "stats": {"partsInspected": 1, "openFindings": 0, "pending": 0},
      "recentInspections": []
    }
    ''';

    late _FakeInspectionDataSource dataSource;
    late FakeStorage storage;

    setUp(() async {
      await getIt.reset();
      dataSource = _FakeInspectionDataSource();
      storage = FakeStorage();
      final session = SessionService(storage);
      await session.saveSession(
        token: 'mock.token',
        user: const UserModel(
          id: 'U-1',
          name: 'Test Inspector',
          email: 'inspector@nordicfleet.io',
          role: UserRole.inspector,
        ),
      );
      final mockApi = MockApiService(
        bundle: FakeBundle(
          testUsersJson,
          files: {MockDashboardBackend.dashboardAsset: shellDashboardJson},
        ),
        latency: Duration.zero,
      );
      final handler = APIServiceHandlerImpl();

      getIt.registerSingleton<SessionService>(session);
      getIt.registerSingleton<HomeRepository>(HomeRepository(mockApi, handler));
      getIt.registerSingleton<LoginRepository>(
          LoginRepository(mockApi, handler, session));
      getIt.registerSingleton<InspectionRepository>(
          InspectionRepository(dataSource));
    });

    tearDown(() async {
      await getIt.reset();
    });

    testWidgets(
        'does not query on Home startup, loads on first History tab switch, and refreshes on return to History',
        (tester) async {
      dataSource.rows.add(_record(
        id: 'INS-1',
        partName: 'Initial Shell Record',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      ));

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(storage: storage),
          child: const MaterialApp(home: MainShellScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Still on Home tab: HistoryCubit must not query prematurely.
      expect(dataSource.allCallCount, 0);

      // Switch to History tab -> triggers HistoryCubit.load().
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(dataSource.allCallCount, 1);
      expect(find.text('Initial Shell Record'), findsOneWidget);

      // Switch away to Profile, add a new inspection record, then switch back.
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      dataSource.rows.add(_record(
        id: 'INS-2',
        partName: 'Saved While Away',
        createdAt: DateTime(2026, 11, 27, 15, 30),
      ));

      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(dataSource.allCallCount, 2);
      expect(find.text('Saved While Away'), findsOneWidget);
      expect(find.text('Initial Shell Record'), findsOneWidget);
    });
  });
}
