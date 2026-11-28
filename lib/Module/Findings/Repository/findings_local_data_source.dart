import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../model/finding_record.dart';

/// Local storage contract for findings (abstract so unit tests can use fakes).
abstract class FindingsLocalDataSource {
  /// Idempotently seeds initial findings once per database.
  Future<void> seedIfNeeded(List<FindingRecord> seeds);

  Future<void> insert(FindingRecord record);

  /// Newest first, optionally filtered by [status].
  Future<List<FindingRecord>> all({FindingStatus? status});

  /// Newest first for [partId].
  Future<List<FindingRecord>> forPart(String partId);

  /// Count of open findings grouped by `part_id`.
  Future<Map<String, int>> openCountsByPart();

  /// Updates the status of [id] and returns the updated [FindingRecord].
  Future<FindingRecord> updateStatus(String id, FindingStatus status);
}

/// SQLite-backed implementation of [FindingsLocalDataSource].
class SqfliteFindingsDataSource implements FindingsLocalDataSource {
  SqfliteFindingsDataSource(this._appDatabase);

  final AppDatabase _appDatabase;

  static const String seedMetaKey = 'findings_seeded_v1';

  @override
  Future<void> seedIfNeeded(List<FindingRecord> seeds) async {
    final Database db = await _appDatabase.database;
    await db.transaction((Transaction txn) async {
      final List<Map<String, Object?>> marker = await txn.query(
        AppDatabase.appMetadata,
        columns: ['value'],
        where: 'key = ?',
        whereArgs: [seedMetaKey],
        limit: 1,
      );
      if (marker.isNotEmpty) return;

      for (final FindingRecord seed in seeds) {
        await txn.insert(
          AppDatabase.findings,
          seed.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      await txn.insert(
        AppDatabase.appMetadata,
        {'key': seedMetaKey, 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  @override
  Future<void> insert(FindingRecord record) async {
    final Database db = await _appDatabase.database;
    await db.insert(AppDatabase.findings, record.toMap());
  }

  @override
  Future<List<FindingRecord>> all({FindingStatus? status}) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      AppDatabase.findings,
      where: status != null ? 'status = ?' : null,
      whereArgs: status != null ? [status.apiValue] : null,
      orderBy: 'created_at DESC, rowid DESC',
    );
    return rows.map(FindingRecord.fromMap).toList();
  }

  @override
  Future<List<FindingRecord>> forPart(String partId) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      AppDatabase.findings,
      where: 'part_id = ?',
      whereArgs: [partId],
      orderBy: 'created_at DESC, rowid DESC',
    );
    return rows.map(FindingRecord.fromMap).toList();
  }

  @override
  Future<Map<String, int>> openCountsByPart() async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT part_id, COUNT(*) AS cnt FROM ${AppDatabase.findings} '
      'WHERE status = ? GROUP BY part_id',
      [FindingStatus.open.apiValue],
    );
    return <String, int>{
      for (final Map<String, Object?> row in rows)
        row['part_id'] as String: (row['cnt'] as num).toInt(),
    };
  }

  @override
  Future<FindingRecord> updateStatus(String id, FindingStatus status) async {
    final Database db = await _appDatabase.database;
    return db.transaction((Transaction txn) async {
      final int updated = await txn.update(
        AppDatabase.findings,
        {'status': status.apiValue},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated == 0) {
        throw StateError('Finding not found: $id');
      }
      final List<Map<String, Object?>> rows = await txn.query(
        AppDatabase.findings,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      return FindingRecord.fromMap(rows.first);
    });
  }
}
