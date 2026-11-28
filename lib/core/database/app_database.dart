import 'package:sqflite/sqflite.dart';

/// The app's local SQLite database (brief: records are "saved locally").
///
/// Tables
///   inspections   one row per saved inspection record
///   findings      findings per part (used by the Findings module)
///   app_metadata  key/value flags (e.g. idempotent seed markers)
///
/// Opened lazily on first use and kept open for the app's lifetime.
class AppDatabase {
  AppDatabase({this.fileName = 'marineinspect.db'});

  final String fileName;
  Database? _db;

  static const int _version = 2;

  static const String inspections = 'inspections';
  static const String findings = 'findings';
  static const String appMetadata = 'app_metadata';

  static const String _createMetadataSql = '''
    CREATE TABLE IF NOT EXISTS $appMetadata (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )''';

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    final String dir = await getDatabasesPath();
    return openDatabase(
      '$dir/$fileName',
      version: _version,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $inspections (
            id             TEXT PRIMARY KEY,
            part_id        TEXT NOT NULL,
            part_name      TEXT NOT NULL,
            part_category  TEXT NOT NULL,
            part_assembly  TEXT NOT NULL,
            raw_node       TEXT NOT NULL,
            status         TEXT NOT NULL,
            note           TEXT NOT NULL,
            photo_path     TEXT,
            checklist_json TEXT NOT NULL,
            inspector_id   TEXT NOT NULL,
            inspector_name TEXT NOT NULL,
            created_at     INTEGER NOT NULL
          )''');
        await db.execute(
            'CREATE INDEX idx_inspections_part ON $inspections(part_id, created_at DESC)');

        await db.execute('''
          CREATE TABLE $findings (
            id             TEXT PRIMARY KEY,
            part_id        TEXT NOT NULL,
            part_name      TEXT NOT NULL,
            description    TEXT NOT NULL,
            severity       TEXT NOT NULL,
            status         TEXT NOT NULL,
            photo_path     TEXT,
            inspector_name TEXT NOT NULL,
            created_at     INTEGER NOT NULL
          )''');
        await db.execute(
            'CREATE INDEX idx_findings_part ON $findings(part_id, created_at DESC)');

        await db.execute(_createMetadataSql);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(_createMetadataSql);
        }
      },
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
