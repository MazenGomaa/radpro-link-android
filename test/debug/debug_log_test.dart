import 'package:flutter_test/flutter_test.dart';
import 'package:radprolink/debug/debug_log.dart';

void main() {
  test('ring buffer keeps the newest lines', () {
    final l = DebugLog(capacity: 3);
    for (var i = 1; i <= 5; i++) {
      l.add('T', 'line$i');
    }
    expect(l.lines.length, 3);
    expect(l.lines.first, endsWith('T line3'));
  });
  test('line format', () {
    final l = DebugLog();
    l.add('TX', 'GET deviceId');
    expect(l.lines.single, matches(RegExp(r'^\d\d:\d\d:\d\d\.\d{3} TX GET deviceId$')));
  });
  test('exportText joins lines; clear empties', () {
    final l = DebugLog();
    l.add('A', '1');
    l.add('A', '2');
    expect(l.exportText().split('\n').length, 2);
    l.clear();
    expect(l.lines, isEmpty);
  });
}
