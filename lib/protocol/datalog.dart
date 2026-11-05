/// One record of the unit's datalog: unit time (unix s) and pulse counter.
class DatalogRecord {
  const DatalogRecord(this.time, this.pulseCount);
  final int time;
  final int pulseCount;

  @override
  bool operator ==(Object other) =>
      other is DatalogRecord &&
      other.time == time &&
      other.pulseCount == pulseCount;

  @override
  int get hashCode => Object.hash(time, pulseCount);

  @override
  String toString() => 'DatalogRecord($time, $pulseCount)';
}

const datalogFields = 'time,tubePulseCount';

/// Parses the text after `OK ` of a `GET datalog` reply.
///
/// Format (radpro comm.c, TRANSMIT_DATALOG): the field list, then each
/// record as `;time,pulseCount`; a record that starts a logging session gets
/// an extra `;` in front, so `;;` starts a new session. Records before the
/// first `;;` form their own session; empty sessions are dropped.
List<List<DatalogRecord>> parseDatalog(String value) {
  final parts = value.split(';');
  if (parts.first != datalogFields) {
    throw FormatException('Unexpected datalog fields', parts.first);
  }
  final sessions = <List<DatalogRecord>>[];
  var current = <DatalogRecord>[];
  for (var i = 1; i < parts.length; i++) {
    final p = parts[i];
    if (p.isEmpty) {
      if (current.isNotEmpty) sessions.add(current);
      current = <DatalogRecord>[];
      continue;
    }
    final f = p.split(',');
    if (f.length != 2) throw FormatException('Bad datalog record', p);
    final t = int.tryParse(f[0]);
    final pc = int.tryParse(f[1]);
    // Both fields are uint32 on the unit; a bigger number means bytes were
    // lost on the link and two records ran together.
    if (t == null || pc == null || t < 0 || pc < 0 || t > 0xFFFFFFFF || pc > 0xFFFFFFFF) {
      throw FormatException('Bad datalog record', p);
    }
    current.add(DatalogRecord(t, pc));
  }
  if (current.isNotEmpty) sessions.add(current);
  return sessions;
}

/// Splits a session wherever the unit time goes backwards (the clock was set
/// back while logging), so every part is in time order.
List<List<DatalogRecord>> splitAtClockSteps(List<DatalogRecord> recs) {
  final out = <List<DatalogRecord>>[];
  var cur = <DatalogRecord>[];
  for (final r in recs) {
    if (cur.isNotEmpty && r.time < cur.last.time) {
      out.add(cur);
      cur = <DatalogRecord>[];
    }
    cur.add(r);
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}
