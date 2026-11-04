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

  @override
  void dispose() {
    _timer?.cancel();
    _readings.close();
    super.dispose();
  }
}

class _Closed implements Exception {}
