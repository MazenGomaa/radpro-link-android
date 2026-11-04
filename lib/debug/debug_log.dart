import 'package:flutter/foundation.dart';

/// In-memory ring buffer of debug lines: `HH:mm:ss.SSS <tag> <text>`.
class DebugLog extends ChangeNotifier {
  DebugLog({this.capacity = 2000, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final int capacity;
  final DateTime Function() _clock;
  final List<String> _lines = [];

  List<String> get lines => List.unmodifiable(_lines);

  void add(String tag, String text) {
    final t = _clock();
    String two(int n) => n.toString().padLeft(2, '0');
    final ts = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.'
        '${t.millisecond.toString().padLeft(3, '0')}';
    _lines.add('$ts $tag $text');
    while (_lines.length > capacity) {
      _lines.removeAt(0);
    }
    notifyListeners();
  }

  String exportText() => _lines.join('\n');

  void clear() {
    _lines.clear();
    notifyListeners();
  }
}

final DebugLog debugLog = DebugLog();
