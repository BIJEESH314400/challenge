import '../../../core/database/app_database.dart';
import '../model/inspection_record_model.dart';

/// Where inspection records are stored. Abstract so the repository can be
/// tested with an in-memory fake (no SQLite in unit tests).
abstract class InspectionLocalDataSource {
  Future<void> insert(InspectionRecord record);

  /// Newest first.
  Future<List<InspectionRecord>> all();

  /// Newest first.
  Future<List<InspectionRecord>> forPart(String partId);
}

/// SQLite implementation (sqflite).
class SqfliteInspectionDataSource implements InspectionLocalDataSource {
  SqfliteInspectionDataSource(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<void> insert(InspectionRecord record) async {
    final db = await _appDatabase.database;
    await db.insert(AppDatabase.inspections, record.toMap());
  }

  @override
  Future<List<InspectionRecord>> all() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.inspections,
      orderBy: 'created_at DESC, rowid DESC',
    );
    return rows.map(InspectionRecord.fromMap).toList();
  }

  @override
  Future<List<InspectionRecord>> forPart(String partId) async {
    final db = await _appDatabase.database;
    // Parameterised query (?): values are never concatenated into SQL.
    final rows = await db.query(
      AppDatabase.inspections,
      where: 'part_id = ?',
      whereArgs: [partId],
      orderBy: 'created_at DESC, rowid DESC',
    );
    return rows.map(InspectionRecord.fromMap).toList();
  }
}
