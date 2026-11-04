import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../debug/debug_log.dart';
import '../device/device_service.dart';
import '../history/stats.dart';
import '../model/models.dart';
import '../protocol/datalog.dart';

class ImportResult {
  const ImportResult(
    this.sessionsAdded,
    this.recordsAdded,
    this.recordsSkipped,
  );
  final int sessionsAdded;
  final int recordsAdded;
  final int recordsSkipped;

  @override
  String toString() =>
      '$sessionsAdded session(s) added, $recordsAdded record(s) added, $recordsSkipped already stored';
}

class ImportCancelled implements Exception {
  @override
  String toString() => 'Import cancelled';
}

/// Before this the unit clock is taken as not set.
const clockValidFrom = 1577836800; // 2020-01-01 UTC

/// Downloads the unit's datalog (`GET datalog`) and stores it as History
/// sessions (source `device`). Nothing is written unless the whole reply
/// arrived and parsed.
class DatalogImporter extends ChangeNotifier {
  DatalogImporter(this._device, this._db);

  final DeviceService _device;
  final AppDatabase _db;

  bool _busy = false;
  bool _cancel = false;
  int _bytes = 0;

  bool get busy => _busy;
  int get bytesReceived => _bytes;

  /// The unit keeps sending; the reply is discarded when it ends.
  void cancel() {
    if (_busy) {
      _cancel = true;
      debugLog.add('DLOG', 'cancel requested');
      notifyListeners();
    }
  }

  bool get cancelling => _cancel;

  Future<ImportResult> downloadAndImport({
    DoseUnit unit = DoseUnit.uSvh,
    void Function(int bytes)? onProgress,
  }) async {
    final client = _device.client;
    if (_device.state != ConnState.connected || client == null) {
      throw StateError('Unit not connected');
    }
    if (_busy) throw StateError('Download already running');
    _busy = true;
    _cancel = false;
    _bytes = 0;
    notifyListeners();
    final sw = Stopwatch()..start();
    try {
      debugLog.add('DLOG', 'download started');
      final reply = await client.request(
        'GET datalog',
        onProgress: (n) {
          _bytes = n;
          onProgress?.call(n);
          if (n == 1 || n % 512 < 64) notifyListeners();
        },
      );
      debugLog.add(
        'DLOG',
        'reply ${reply.value.length} chars in ${sw.elapsedMilliseconds} ms',
      );
      if (!reply.ok) throw StateError('Unit answered ERROR to GET datalog');
      if (_cancel) throw ImportCancelled();
      final sessions = parseDatalog(reply.value);
      final res = await _store(sessions, unit);
      debugLog.add('DLOG', 'import: $res');
      return res;
    } catch (e) {
      debugLog.add('ERR', 'datalog import failed: $e');
      rethrow;
    } finally {
      _busy = false;
      _cancel = false;
      notifyListeners();
    }
  }

  Future<ImportResult> _store(
    List<List<DatalogRecord>> sessions,
    DoseUnit unit,
  ) async {
    final uid = _device.info?.uid;
    if (uid == null) {
      debugLog.add('DLOG', 'unit UID unknown, importing with UID null');
    }
    final known = await _db.deviceTimes(uid);
    final existing = {
      for (final s in await _db.deviceSessions(uid)) s.startedAt: s,
    };
    final newSessions = <(Session, List<Reading>)>[];
    final appends = <(int, int, List<Reading>)>[];
    var added = 0, skipped = 0;

    for (final recs in sessions) {
      // Readings for the whole downloaded session (for the rates), then drop known ones.
      final all = [
        for (final x in recs)
          Reading(
            sessionId: 0,
            tMs: x.time * 1000,
            deviceTime: x.time,
            pulseCount: x.pulseCount,
          ),
      ];
      final fresh = <Reading>[];
      for (var i = 0; i < all.length; i++) {
        if (known.contains(all[i].deviceTime)) {
          skipped++;
          continue;
        }
        final a = all[i];
        fresh.add(
          Reading(
            sessionId: 0,
            tMs: a.tMs,
            deviceTime: a.deviceTime,
            pulseCount: a.pulseCount,
            rateCpm: i > 0 ? rateBetween(all[i - 1], a) : null,
          ),
        );
      }
      if (fresh.isEmpty) continue;
      added += fresh.length;
      final startMs = all.first.tMs;
      final endMs = all.last.tMs;
      final old = existing[startMs];
      if (old != null) {
        appends.add((old.id!, endMs, fresh));
      } else {
        newSessions.add((
          Session(
            source: 'device',
            startedAt: startMs,
            endedAt: endMs,
            doseUnit: unit,
            sensitivity: _device.sensitivity,
            deviceUid: uid,
            clockSuspect: recs.first.time < clockValidFrom,
          ),
          fresh,
        ));
      }
    }
    await _db.writeImport(newSessions: newSessions, appends: appends);
    return ImportResult(newSessions.length, added, skipped);
  }
}
