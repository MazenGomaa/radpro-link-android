import 'package:flutter_test/flutter_test.dart';
import 'package:radprolink/data/app_database.dart';
import 'package:radprolink/model/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Reading r(int sessionId, int t, {int? dev, int pc = 0}) => Reading(
    sessionId: sessionId, tMs: t, deviceTime: dev, pulseCount: pc, rateCpm: 1.5, batteryV: 4.1);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<AppDatabase> openDb() => AppDatabase.open(path: inMemoryDatabasePath);

  test('create session, add readings, read back in t_ms order', () async {
    final db = await openDb();
    final id = await db.createSession(Session(
        source: 'phone', startedAt: 1000, doseUnit: DoseUnit.uGyh, sensitivity: 68.27, deviceUid: 'abc'));
    await db.addReading(r(id, 3000, pc: 3));
    await db.addReading(r(id, 1000, pc: 1));
    await db.addReading(r(id, 2000, pc: 2));
    final rows = await db.readings(id);
    expect(rows.map((e) => e.tMs), [1000, 2000, 3000]);
    expect(rows.map((e) => e.pulseCount), [1, 2, 3]);
    final s = (await db.sessions()).single;
    expect(s.id, id);
    expect(s.source, 'phone');
    expect(s.doseUnit, DoseUnit.uGyh);
    expect(s.sensitivity, 68.27);
    expect(s.deviceUid, 'abc');
    expect(s.endedAt, isNull);
    expect(s.clockSuspect, isFalse);
    await db.close();
  });

  test('endSession sets ended_at', () async {
    final db = await openDb();
    final id = await db.createSession(
        Session(source: 'phone', startedAt: 1000, doseUnit: DoseUnit.cpm));
    await db.endSession(id, 5000);
    expect((await db.sessions()).single.endedAt, 5000);
    await db.close();
  });

  test('closeDanglingSessions sets ended_at to last reading time', () async {
    final db = await openDb();
    final a = await db.createSession(
        Session(source: 'phone', startedAt: 500, doseUnit: DoseUnit.cpm));
    await db.addReading(r(a, 1000));
    await db.addReading(r(a, 2000));
    final b = await db.createSession(
        Session(source: 'phone', startedAt: 9000, doseUnit: DoseUnit.cpm));
    final done = await db.createSession(Session(
        source: 'phone', startedAt: 100, endedAt: 200, doseUnit: DoseUnit.cpm));
    expect(await db.closeDanglingSessions(), 2);
    final byId = {for (final s in await db.sessions()) s.id: s};
    expect(byId[a]!.endedAt, 2000);
    expect(byId[b]!.endedAt, 9000); // no readings: started_at
    expect(byId[done]!.endedAt, 200); // untouched
    expect(await db.closeDanglingSessions(), 0);
    await db.close();
  });

  test('deleteSession removes its readings', () async {
    final db = await openDb();
    final id = await db.createSession(
        Session(source: 'phone', startedAt: 1, doseUnit: DoseUnit.cpm));
    await db.addReading(r(id, 1));
    await db.deleteSession(id);
    expect(await db.sessions(), isEmpty);
    expect(await db.readings(id), isEmpty);
    await db.close();
  });
}
