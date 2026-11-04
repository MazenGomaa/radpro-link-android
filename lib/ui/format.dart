String two(int v) => v.toString().padLeft(2, '0');

/// Local `YYYY-MM-DD HH:mm` from ms since epoch.
String fmtDateTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// Local `HH:mm:ss` from ms since epoch.
String fmtTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

/// Local `HH:mm` from ms since epoch.
String fmtHm(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.hour)}:${two(d.minute)}';
}

/// `1 h 05 min`, `3 min 20 s`, `12 s`.
String fmtDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  if (h > 0) return '$h h ${two(m)} min';
  if (m > 0) return '$m min ${two(s)} s';
  return '$s s';
}

/// Unit clock (unix seconds, UTC) as `YYYY-MM-DD HH:mm:ss`, as stored.
String fmtDeviceTime(int s) {
  final d = DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

/// Compact file-name stamp `YYYYMMDD-HHmmss` (local).
String fmtStamp(DateTime d) =>
    '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}${two(d.second)}';
