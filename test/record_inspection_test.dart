import 'package:challenge/Module/PartRecord/Repository/inspection_local_data_source.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_repository.dart';
import 'package:challenge/Module/PartRecord/View/RecordInspectionScreen.dart';
import 'package:challenge/Module/PartRecord/bloc/record_inspection_cubit.dart';
import 'package:challenge/Module/PartRecord/model/inspection_record_model.dart';
import 'package:challenge/Module/ShipInspector/model/part_catalog.dart';
import 'package:challenge/core/model/inspection_status.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/network/results.dart';
import 'package:challenge/core/services/photo_service.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

/// In-memory replacement for SQLite.
class FakeInspectionDataSource implements InspectionLocalDataSource {
  final List<InspectionRecord> rows = [];
  bool failNext = false;

  @override
  Future<void> insert(InspectionRecord record) async {
    if (failNext) throw Exception('disk full');
    rows.add(record);
  }

  @override
  Future<List<InspectionRecord>> all() async =>
      [...rows]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<List<InspectionRecord>> forPart(String partId) async =>
      (await all()).where((r) => r.partId == partId).toList();
}

/// Returns a fixed result instead of opening the camera.
class FakePhotoService extends PhotoService {
  FakePhotoService(this.result);
  APIResult<String?> result;

  @override
  Future<APIResult<String?>> pick(PhotoSource source) async => result;
}

const PartInfo crane = PartInfo(
  id: 'crane-1',
  name: 'Gantry Crane 1',
  category: 'Cargo Handling',
  assembly: 'Main Deck · Forward Cargo Area',
  checklist: ['Check wire rope wear', 'Inspect hook latch', 'Verify limit switches'],
  members: ['Tower_007', 'Upper_Crane_Part'],
  rawName: 'Upper_Crane_Part',
);

void main() {
  late FakeInspectionDataSource db;
  late FakePhotoService photos;
  late SessionService session;
  final DateTime fixedNow = DateTime(2026, 11, 27, 10, 42);

  RecordInspectionCubit build({Map<String, bool> ticks = const {}}) =>
      RecordInspectionCubit(
        part: crane,
        checklist: ticks,
        repository: InspectionRepository(db),
        photoService: photos,
        session: session,
        clock: () => fixedNow,
      );

  setUp(() async {
    db = FakeInspectionDataSource();
    photos = FakePhotoService(const Success('/photos/a.jpg'));
    session = SessionService(FakeStorage());
    await session.saveSession(
      token: 't',
      user: const UserModel(
        id: 'U-1', name: 'Arjun Menon', email: 'a@x.io', role: UserRole.inspector),
    );
  });

  test('save without a result shows validation, saves nothing', () async {
    final cubit = build();
    await cubit.save();
    expect(cubit.state.statusError, isNotNull);
    expect(db.rows, isEmpty);
  });

  test('Fail / Needs Attention need a note; Pass does not', () async {
    final cubit = build()..selectStatus(InspectionStatus.fail);
    await cubit.save();
    expect(cubit.state.noteError, isNotNull);
    expect(db.rows, isEmpty);

    cubit.selectStatus(InspectionStatus.pass);
    await cubit.save();
    expect(db.rows, hasLength(1));
  });

  test('saves status, note, photo, checklist, inspector and time', () async {
    final cubit = build(ticks: {'Check wire rope wear': true})
      ..selectStatus(InspectionStatus.needsAttention)
      ..updateNote('  Boom bracket shows surface oxidation  ');
    await cubit.pickPhoto(PhotoSource.camera);
    await cubit.save();

    final r = db.rows.single;
    expect(cubit.state.saved, r);
    expect(r.partId, 'crane-1');
    expect(r.rawNode, 'Upper_Crane_Part');
    expect(r.status, InspectionStatus.needsAttention);
    expect(r.note, 'Boom bracket shows surface oxidation'); // trimmed
    expect(r.photoPath, '/photos/a.jpg');
    expect(r.checklist, {
      'Check wire rope wear': true,
      'Inspect hook latch': false,
      'Verify limit switches': false,
    });
    expect(r.checkedCount, 1);
    expect(r.inspectorName, 'Arjun Menon');
    expect(r.createdAt, fixedNow);
  });

  group('checklist on the Record Inspection screen', () {
    test('starts with the ticks made on the info sheet, in checklist order', () {
      final cubit = build(ticks: {'Inspect hook latch': true});
      expect(cubit.state.checklist.keys.toList(), crane.checklist);
      expect(cubit.state.checklist['Inspect hook latch'], isTrue);
      expect(cubit.state.checkedCount, 1);
    });

    test('can be changed before saving and is saved exactly as shown', () async {
      final cubit = build(ticks: {'Check wire rope wear': true})
        ..toggleCheck('Verify limit switches')
        ..toggleCheck('Check wire rope wear')
        ..selectStatus(InspectionStatus.pass);
      expect(cubit.state.checkedCount, 1);
      await cubit.save();
      expect(db.rows.single.checklist, {
        'Check wire rope wear': false,
        'Inspect hook latch': false,
        'Verify limit switches': true,
      });
      // Locked after saving.
      cubit.toggleCheck('Inspect hook latch');
      expect(cubit.state.checklist['Inspect hook latch'], isFalse);
    });

    testWidgets('screen shows the ticked items and the count', (tester) async {
      final cubit = build(ticks: {
        'Check wire rope wear': true,
        'Inspect hook latch': true,
      });
      await tester.pumpWidget(MaterialApp(
        home: RecordInspectionScreen(part: crane, cubit: cubit),
      ));
      expect(find.text('Checklist'), findsOneWidget);
      expect(find.text('2/3 checked'), findsOneWidget);
      for (final String item in crane.checklist) {
        expect(find.text(item), findsOneWidget);
      }
      final checks = tester.widgetList<Checkbox>(find.byType(Checkbox)).map((c) => c.value).toList();
      expect(checks, [true, true, false]);

      await tester.tap(find.text('Verify limit switches'));
      await tester.pump();
      expect(find.text('3/3 checked'), findsOneWidget);
    });
  });

  test('second save is ignored (no duplicate records)', () async {
    final cubit = build()..selectStatus(InspectionStatus.pass);
    await cubit.save();
    await cubit.save();
    expect(db.rows, hasLength(1));
  });

  test('camera permission denied -> message, no photo', () async {
    photos.result = const Failure(errorMessage: 'Camera permission denied.');
    final cubit = build();
    await cubit.pickPhoto(PhotoSource.camera);
    expect(cubit.state.photoPath, isNull);
    expect(cubit.state.message, contains('denied'));
    cubit.messageShown();
    expect(cubit.state.message, isNull);
  });

  test('cancelling the picker keeps the previous photo', () async {
    final cubit = build();
    await cubit.pickPhoto(PhotoSource.gallery);
    photos.result = const Success(null);
    await cubit.pickPhoto(PhotoSource.gallery);
    expect(cubit.state.photoPath, '/photos/a.jpg');
    cubit.removePhoto();
    expect(cubit.state.photoPath, isNull);
  });

  test('database error -> message, user can retry', () async {
    db.failNext = true;
    final cubit = build()..selectStatus(InspectionStatus.pass);
    await cubit.save();
    expect(cubit.state.saved, isNull);
    expect(cubit.state.message, isNotNull);
  });

  test('record <-> SQLite row round trip', () {
    final r = InspectionRecord(
      id: 'INS-1', partId: 'crane-1', partName: 'Gantry Crane 1',
      partCategory: 'Cargo Handling', partAssembly: 'Deck', rawNode: 'Crane_Car',
      status: InspectionStatus.needsAttention, note: 'n', photoPath: null,
      checklist: const {'a': true, 'b': false},
      inspectorId: 'U-1', inspectorName: 'Arjun', createdAt: fixedNow,
    );
    expect(InspectionRecord.fromMap(r.toMap()), r);
    expect(r.toMap()['status'], 'needs_attention');
  });

  test('repository history is newest first', () async {
    final repo = InspectionRepository(db);
    final cubit1 = RecordInspectionCubit(
      part: crane, checklist: const {}, repository: repo, photoService: photos,
      session: session, clock: () => DateTime(2026, 11, 1),
    )..selectStatus(InspectionStatus.pass);
    await cubit1.save();
    final cubit2 = build()..selectStatus(InspectionStatus.pass);
    await cubit2.save();

    final history = (await repo.history() as Success<List<InspectionRecord>>).model;
    expect(history.first.createdAt, fixedNow);
  });
}
