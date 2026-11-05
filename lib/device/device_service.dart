import 'dart:async';

import 'package:flutter/foundation.dart';

import '../debug/debug_log.dart';
import '../model/models.dart';
import '../protocol/replies.dart';
import 'radpro_client.dart';
import 'reading_source.dart';
import 'serial_transport.dart';

enum ConnState { disconnected, connecting, connected }

class DeviceService extends ChangeNotifier implements ReadingSource {
  DeviceService({
    required this.opener,
    this.pollInterval = const Duration(seconds: 1),
  });

  final Future<SerialTransport?> Function() opener;
  final Duration pollInterval;

  ConnState _state = ConnState.disconnected;
  DeviceInfo? _info;
  double? _sensitivity;
  String? _tubeType;
  bool? _poweredOn;
  double? _timeZone;
  LiveReading? _latest;
  RadProClient? _client;
  SerialTransport? _transport;
  Timer? _timer;
  bool _polling = false;
  int _failures = 0;
  final StreamController<LiveReading> _readings =
      StreamController<LiveReading>.broadcast();

  ConnState get state => _state;
  @override
  DeviceInfo? get info => _info;
  @override
  double? get sensitivity => _sensitivity;
  String? get tubeType => _tubeType;
  bool? get poweredOn => _poweredOn;
  double? get timeZone => _timeZone;
  LiveReading? get latest => _latest;
  @override
  Stream<LiveReading> get readings => _readings.stream;
  RadProClient? get client => _client;

  void _setState(ConnState s) {
    if (_state == s) return;
    debugLog.add('STATE', '${_state.name} -> ${s.name}');
    _state = s;
    notifyListeners();
  }

  Future<void> connect() async {
    if (_state != ConnState.disconnected) return;
    _setState(ConnState.connecting);
    SerialTransport? t;
    try {
      t = await opener();
    } catch (e) {
      debugLog.add('ERR', 'open failed: $e');
    }
    if (t == null) {
      _setState(ConnState.disconnected);
      return;
    }
    final client = RadProClient(t);
    _transport = t;
    _client = client;
    _failures = 0;
    client.closed.then((_) {
      if (identical(_client, client)) disconnect();
    });
    await _initialReads(client);
    if (!identical(_client, client)) return; // disconnected meanwhile
    _setState(ConnState.connected);
    _timer = Timer.periodic(pollInterval, (_) => _tick());
  }

  Future<String> _get(RadProClient c, String name) async {
    final r = await c.request('GET $name');
    if (!r.ok) throw StateError('ERROR reply to GET $name');
    return r.value;
  }

  Future<void> _initialReads(RadProClient c) async {
    Future<void> step(String name, void Function(String v) apply,
        {bool retry = true}) async {
      if (!identical(_client, c)) return;
      try {
        String v;
        try {
          v = await _get(c, name);
        } on RadProTimeout {
          if (!retry) rethrow;
          debugLog.add('ERR', 'initial GET $name timed out, retrying once');
          v = await _get(c, name);
        }
        apply(v);
      } on RadProClosed {
        rethrowClosed();
      } catch (e) {
        debugLog.add('ERR', 'initial GET $name: $e');
      }
    }

    try {
      await step('tubeSensitivity', (v) => _sensitivity = parseDecimal(v));
      await step('tubeType', (v) => _tubeType = v);
      await step('devicePower', (v) => _poweredOn = parseUInt32(v) != 0);
      await step('deviceTimeZone', (v) => _timeZone = parseDecimal(v));
      // Last, and never retried: the unit's two-part reply to GET deviceId has been seen to stall until a
      // later write, which would shift every reply after it (see docs/notes.md 2026-11-04).
      await step('deviceId', (v) => _info = parseDeviceId(v), retry: false);
    } on _Closed {
      // link vanished; closed future triggers disconnect()
    }
  }

  Never rethrowClosed() => throw _Closed();

  Future<void> _tick() async {
    final c = _client;
    if (_state != ConnState.connected || c == null || _polling || c.busy) return;
    _polling = true;
    try {
      final rate = parseDecimal(await _get(c, 'tubeRate'));
      final pulses = parseUInt32(await _get(c, 'tubePulseCount'));
      final batt = parseDecimal(await _get(c, 'deviceBatteryVoltage'));
      final dt = parseUInt32(await _get(c, 'deviceTime'));
      if (!identical(_client, c)) return;
      final r = LiveReading(
        phoneTime: DateTime.now(),
        deviceTime: dt,
        rateCpm: rate,
        pulseCount: pulses,
        batteryV: batt,
      );
      _failures = 0;
      _latest = r;
      _readings.add(r);
      notifyListeners();
    } catch (e) {
      if (!identical(_client, c)) return;
      _failures++;
      debugLog.add('ERR', 'poll failed ($_failures/3): $e');
      if (_failures >= 3) await disconnect();
    } finally {
      _polling = false;
    }
  }

  Future<void> disconnect() async {
    final c = _client;
    final t = _transport;
    if (c == null && _state == ConnState.disconnected) return;
    _timer?.cancel();
    _timer = null;
    _client = null;
    _transport = null;
    c?.dispose();
    try {
      await t?.close();
    } catch (e) {
      debugLog.add('ERR', 'close failed: $e');
    }
    _setState(ConnState.disconnected);
  }

  // ---- Controls. Each returns true on OK, false on ERROR, throws on
  // timeout/closed. Argument and connection checks throw synchronously.

  RadProClient _requireClient() {
    final c = _client;
    if (_state != ConnState.connected || c == null) {
      throw StateError('Unit not connected');
    }
    return c;
  }

  Future<bool> _set(RadProClient c, String command) async {
    final r = await c.request(command);
    debugLog.add('CTRL', '$command -> ${r.ok ? 'OK' : 'ERROR'}');
    return r.ok;
  }

  /// `SET deviceTime <unix s>` then `SET deviceTimeZone <hours>`.
  Future<bool> syncTime(DateTime now, Duration offset) {
    final c = _requireClient();
    return () async {
      if (!await _set(c, 'SET deviceTime ${now.millisecondsSinceEpoch ~/ 1000}')) return false;
      if (!await _set(c, 'SET deviceTimeZone ${formatTimeZone(offset)}')) return false;
      _timeZone = unitTimeZoneHours(offset).toDouble();
      notifyListeners();
      return true;
    }();
  }

  /// [syncTime] sent right after the phone's next full second, so the unit
  /// (whole seconds only) starts that second in step with the phone. Whether
  /// the FM33 RTC also restarts its sub-second count on the write is unknown.
  Future<bool> syncTimeOnSecond(
    Duration offset, {
    DateTime Function() clock = DateTime.now,
  }) async {
    _requireClient();
    final ms = clock().millisecondsSinceEpoch;
    await Future<void>.delayed(Duration(milliseconds: 1000 - ms % 1000));
    final now = clock();
    // Round: a timer firing a few ms early must not send the previous second.
    final second = (now.millisecondsSinceEpoch + 500) ~/ 1000;
    return syncTime(DateTime.fromMillisecondsSinceEpoch(second * 1000), offset);
  }

  Future<bool> setPower(bool on) {
    final c = _requireClient();
    return () async {
      final ok = await _set(c, 'SET devicePower ${on ? 1 : 0}');
      if (ok) {
        _poweredOn = on;
        notifyListeners();
      }
      return ok;
    }();
  }

  Future<bool> eraseDatalog() => _set(_requireClient(), 'RESET datalog');

  static void _checkUInt32(int v, String name) {
    if (v < 0 || v > 0xFFFFFFFF) {
      throw ArgumentError.value(v, name, 'must be 0...4294967295');
    }
  }

  Future<bool> setTubeTime(int seconds) {
    _checkUInt32(seconds, 'seconds');
    return _set(_requireClient(), 'SET tubeTime $seconds');
  }

  Future<bool> setTubePulseCount(int count) {
    _checkUInt32(count, 'count');
    return _set(_requireClient(), 'SET tubePulseCount $count');
  }

  /// Reads `GET tubeTime` (seconds), for the controls dialog default.
  Future<int> readTubeTime() async => parseUInt32(await _get(_requireClient(), 'tubeTime'));

  @override
  void dispose() {
    _timer?.cancel();
    _readings.close();
    super.dispose();
  }
}

/// Offset in hours with up to 2 decimals, at least one (`2.0`, `5.5`, `5.75`, `-3.5`).
String formatTimeZone(Duration offset) {
  var s = (offset.inMinutes / 60).toStringAsFixed(2);
  s = s.replaceFirst(RegExp(r'0$'), '');
  return s == '-0.0' ? '0.0' : s;
}

/// The zone the unit will actually store: the firmware keeps whole hours
/// only, as `(int)(value + 12) - 12` (rtc.c `setDeviceTimeZone`).
int unitTimeZoneHours(Duration offset) => (offset.inMinutes / 60 + 12).floor() - 12;

/// Unit clock minus phone clock, rounded to whole seconds. The unit reports
/// whole seconds, so the result is good to about ±1 s.
int clockDiffSeconds(int deviceTime, DateTime phone) =>
    ((deviceTime * 1000 - phone.millisecondsSinceEpoch) / 1000).round();

class _Closed implements Exception {}
