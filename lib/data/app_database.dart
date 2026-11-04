import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../model/models.dart';

class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  /// [path] null: the app's default database file. Tests pass
  /// `inMemoryDatabasePath` after setting `databaseFactory` to the ffi one.
  static Future<AppDatabase> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), 'radprolink.db');
    final db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(version: 1, onCreate: _create),
    );
    return AppDatabase._(db);
  }

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
CREATE TABLE sessions(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL,
  started_at INTEGER NOT NULL,
  ended_at INTEGER,
  dose_unit TEXT NOT NULL,
  sensitivity REAL,
  device_uid TEXT,
  clock_suspect INTEGER NOT NULL DEFAULT 0
)''');
    await db.execute('''
CREATE TABLE readings(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_id INTEGER NOT NULL,
  t_ms INTEGER NOT NULL,
  device_time INTEGER,
  pulse_count INTEGER NOT NULL,
  rate_cpm REAL,
  battery_v REAL
)''');
    await db.execute('CREATE INDEX readings_session_t ON readings(session_id, t_ms)');
  }

  Future<int> createSession(Session s) => _db.insert('sessions', s.toMap());

  Future<void> endSession(int id, int endedAtMs) => _db.update(
      'sessions', {'ended_at': endedAtMs},
      where: 'id = ?', whereArgs: [id]);

  Future<void> addReading(Reading r) => _db.insert('readings', r.toMap());

  Future<List<Session>> sessions() async {
    final rows = await _db.query('sessions', orderBy: 'started_at DESC, id DESC');
    return rows.map(Session.fromMap).toList();
  }

  Future<List<Reading>> readings(int sessionId) async {
    final rows = await _db.query('readings',
        where: 'session_id = ?', whereArgs: [sessionId], orderBy: 't_ms ASC, id ASC');
    return rows.map(Reading.fromMap).toList();
  }

  Future<void> deleteSession(int id) => _db.transaction((txn) async {
        await txn.delete('readings', where: 'session_id = ?', whereArgs: [id]);
        await txn.delete('sessions', where: 'id = ?', whereArgs: [id]);
      });

  /// Sessions left open (app killed, phone rebooted) get ended_at = time of
  /// their last reading, or started_at if they have none. Returns how many.
  Future<int> closeDanglingSessions() => _db.rawUpdate('''
UPDATE sessions SET ended_at = COALESCE(
  (SELECT MAX(t_ms) FROM readings WHERE readings.session_id = sessions.id),
  started_at)
WHERE ended_at IS NULL''');

  Future<void> close() => _db.close();
}
