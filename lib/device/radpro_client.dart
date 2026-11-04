import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../debug/debug_log.dart';
import '../protocol/line_framer.dart';
import '../protocol/replies.dart';
import 'serial_transport.dart';

class RadProTimeout implements Exception {
  RadProTimeout(this.command);
  final String command;
  @override
  String toString() => 'RadProTimeout($command)';
}

class RadProClosed implements Exception {
  @override
  String toString() => 'RadProClosed';
}

class _Pending {
  _Pending(this.command);
  final String command;
  final Completer<RadProReply> completer = Completer<RadProReply>();
}

/// Serialises requests: one in flight, replies matched in order.
/// The timeout restarts whenever any byte arrives.
class RadProClient {
  RadProClient(this._transport,
      {this.inactivityTimeout = const Duration(seconds: 3),
      this.settleAfterTimeout = const Duration(seconds: 1)}) {
    _inputSub = _transport.input.listen(_onBytes, onDone: _onDone, onError: (Object e) {
      debugLog.add('ERR', 'input error: $e');
      _onDone();
    });
    _lineSub = _framer.lines.listen(_onLine);
  }

  final SerialTransport _transport;
  final Duration inactivityTimeout;

  /// After a timeout the next request is held back this long and any line
  /// arriving meanwhile is dropped: replies carry no request id, so a late
  /// reply would otherwise be matched to the next request.
  final Duration settleAfterTimeout;
  final LineFramer _framer = LineFramer();
  final Queue<_Pending> _queue = Queue<_Pending>();
  final Completer<void> _closed = Completer<void>();
  late final StreamSubscription<Uint8List> _inputSub;
  late final StreamSubscription<String> _lineSub;
  _Pending? _inFlight;
  Timer? _timer;
  bool _isClosed = false;
  bool _settling = false;
  Timer? _settleTimer;

  bool get busy => _inFlight != null || _queue.isNotEmpty;

  /// Completes when the link is gone (unplug or dispose).
  Future<void> get closed => _closed.future;

  Future<RadProReply> request(String command) {
    if (_isClosed) return Future.error(RadProClosed());
    final p = _Pending(command);
    _queue.add(p);
    _pump();
    return p.completer.future;
  }

  void _pump() {
    if (_inFlight != null || _queue.isEmpty || _isClosed || _settling) return;
    final p = _queue.removeFirst();
    _inFlight = p;
    debugLog.add('TX', p.command);
    _restartTimer();
    _transport.write(Uint8List.fromList(latin1.encode('${p.command}\r\n'))).catchError((Object e) {
      debugLog.add('ERR', 'write failed: $e');
      _failAll(RadProClosed());
    });
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer(inactivityTimeout, _onTimeout);
  }

  void _onTimeout() {
    final p = _inFlight;
    if (p == null) return;
    _inFlight = null;
    debugLog.add('ERR', 'timeout waiting for reply to "${p.command}"');
    p.completer.completeError(RadProTimeout(p.command));
    _settling = true;
    _settleTimer = Timer(settleAfterTimeout, () {
      _settling = false;
      _pump();
    });
  }

  void _onBytes(Uint8List bytes) {
    if (_inFlight != null) _restartTimer();
    // Diagnostics: log chunks that do not end a line, and chunks that continue one.
    if (bytes.isNotEmpty && (bytes.last != 10 || _framer.hasPartial)) {
      final text = String.fromCharCodes(
          bytes.map((b) => (b < 0x20 || b > 0x7E) ? 0x2E : b).take(80));
      debugLog.add('RX-PART', '${bytes.length} bytes: $text');
    }
    _framer.addBytes(bytes);
  }

  void _onLine(String line) {
    final shown = line.length > 200 ? '${line.substring(0, 200)}... (${line.length} chars)' : line;
    if (_settling) {
      debugLog.add('RX-LATE', shown);
      return;
    }
    final p = _inFlight;
    if (p == null) {
      debugLog.add('RX-UNSOLICITED', shown);
      return;
    }
    debugLog.add('RX', shown);
    _timer?.cancel();
    _inFlight = null;
    try {
      p.completer.complete(parseReply(line));
    } catch (e) {
      p.completer.completeError(e);
    }
    _pump();
  }

  void _onDone() {
    debugLog.add('USB', 'input closed');
    _failAll(RadProClosed());
  }

  void _failAll(Object error) {
    if (_isClosed) return;
    _isClosed = true;
    _timer?.cancel();
    _settleTimer?.cancel();
    final p = _inFlight;
    _inFlight = null;
    p?.completer.completeError(error);
    while (_queue.isNotEmpty) {
      _queue.removeFirst().completer.completeError(error);
    }
    if (!_closed.isCompleted) _closed.complete();
  }

  void dispose() {
    _failAll(RadProClosed());
    _inputSub.cancel();
    _lineSub.cancel();
    _framer.dispose();
  }
}
