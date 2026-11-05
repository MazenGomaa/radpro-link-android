import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../debug/debug_log.dart';
import '../device/reading_source.dart';
import '../model/models.dart';
import 'background_service.dart';

/// Records the live readings of one session into SQLite while the app (kept
/// alive by [BackgroundService]) is running.
class LogRecorder extends ChangeNotifier {
  LogRecorder(
    this._source,
    this._db,
    this._background, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ReadingSource _source;
  final AppDatabase _db;
  final BackgroundService _background;
  final DateTime Function() _clock;

  StreamSubscription<LiveReading>? _sub;
  Future<void> _chain = Future<void>.value();
  bool _recording = false;
  int? _sessionId;
  DoseUnit? _unit;
  int _count = 0;
  int? _lastReadingMs;

  bool get recording => _recording;
  int? get sessionId => _sessionId;
  DoseUnit? get unit => _unit;
  int get readingCount => _count;

  /// Phone time (ms) the current session started; null when not recording.
  int? get startedAtMs => _recording ? _startedAt : null;
  int? _startedAt;

  String _text() => 'Rad Pro Link: logging, $_count readings';

  Future<void> start(DoseUnit unit) async {
    if (_recording) return;
    final now = _clock().millisecondsSinceEpoch;
    _sessionId = await _db.createSession(
      Session(
        source: 'phone',
        startedAt: now,
        doseUnit: unit,
        sensitivity: _source.sensitivity,
        deviceUid: _source.info?.uid,
      ),
    );
    _unit = unit;
    _startedAt = now;
    _count = 0;
    _lastReadingMs = null;
    _recording = true;
    debugLog.add('LOG', 'session $_sessionId started (${unit.name})');
    _sub = _source.readings.listen(_onReading);
    await _background.start(_text());
    notifyListeners();
  }

  void _onReading(LiveReading r) {
    final id = _sessionId;
    if (!_recording || id == null) return;
    _chain = _chain
        .then((_) async {
          await _db.addReading(
            Reading(
              sessionId: id,
              tMs: r.phoneTime.millisecondsSinceEpoch,
              deviceTime: r.deviceTime,
              pulseCount: r.pulseCount,
              rateCpm: r.rateCpm,
              batteryV: r.batteryV,
            ),
          );
          _count++;
          _lastReadingMs = r.phoneTime.millisecondsSinceEpoch;
          if (_count == 1 || _count % 10 == 0) {
            await _background.update(_text());
          }
          notifyListeners();
        })
        .catchError((Object e) {
          debugLog.add('ERR', 'log write failed: $e');
        });
  }

  /// Completes when all queued writes are done.
  Future<void> flush() => _chain;

  Future<void> stop() async {
    if (!_recording) return;
    _recording = false;
    await _sub?.cancel();
    _sub = null;
    await flush();
    final id = _sessionId;
    if (id != null) {
      await _db.endSession(
        id,
        _lastReadingMs ?? _clock().millisecondsSinceEpoch,
      );
      debugLog.add('LOG', 'session $id stopped, $_count readings');
    }
    await _background.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
