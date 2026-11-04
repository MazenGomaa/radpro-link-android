import 'package:flutter_test/flutter_test.dart';
import 'package:radprolink/protocol/datalog.dart';

DatalogRecord rec(int t, int pc) => DatalogRecord(t, pc);

void main() {
  test('one session', () {
    expect(
      parseDatalog(
        'time,tubePulseCount;;1690000000,1542;1690000060,1618;1690000120,1693',
      ),
      [
        [rec(1690000000, 1542), rec(1690000060, 1618), rec(1690000120, 1693)],
      ],
    );
  });
  test(';; starts a new session', () {
    final s = parseDatalog('time,tubePulseCount;;1,5;2,6;;10,7');
    expect(s, [
      [rec(1, 5), rec(2, 6)],
      [rec(10, 7)],
    ]);
  });
  test('records before the first ;; form their own session', () {
    expect(parseDatalog('time,tubePulseCount;1,5;;2,6'), [
      [rec(1, 5)],
      [rec(2, 6)],
    ]);
  });
  test('empty log', () => expect(parseDatalog('time,tubePulseCount'), isEmpty));
  test('empty sessions dropped', () {
    expect(parseDatalog('time,tubePulseCount;;;;3,4'), [
      [rec(3, 4)],
    ]);
  });
  test('wrong field list', () {
    expect(() => parseDatalog('foo,bar;;1,2'), throwsFormatException);
  });
  test('bad record', () {
    expect(
      () => parseDatalog('time,tubePulseCount;;1,x'),
      throwsFormatException,
    );
    expect(
      () => parseDatalog('time,tubePulseCount;;12'),
      throwsFormatException,
    );
  });
}
