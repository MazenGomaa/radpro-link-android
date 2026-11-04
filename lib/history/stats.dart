import '../model/models.dart';

/// Pulses between two counter readings. Handles the uint32 wrap; a delta
/// above 2^31 is a reset (e.g. `SET tubePulseCount`) and returns -1.
int pulseDelta(int prev, int next) {
  final d = (next - prev) & 0xFFFFFFFF;
  return d > 0x80000000 ? -1 : d;
}

/// Interval between two readings in ms: unit clock if both have it and it
/// moved, else phone time. Null when the interval is not positive.
int? _intervalMs(Reading a, Reading b) {
  final da = a.deviceTime, db = b.deviceTime;
  if (da != null && db != null && db - da > 0) return (db - da) * 1000;
  final dt = b.tMs - a.tMs;
  return dt > 0 ? dt : null;
}

/// cpm from the pulse delta between [a] and [b]; null on reset or dt <= 0.
double? rateBetween(Reading a, Reading b) {
  final dt = _intervalMs(a, b);
  final d = pulseDelta(a.pulseCount, b.pulseCount);
  if (dt == null || d < 0) return null;
  return d * 60000 / dt;
}

class SessionStats {
  const SessionStats({
    required this.duration,
    required this.totalCounts,
    required this.avgCpm,
    required this.maxCpm,
    required this.doseTotal,
  });

  final Duration duration;
  final int totalCounts;
  final double? avgCpm;
  final double? maxCpm;

  /// µSv or µGy (per the session unit); null for cpm-only or no sensitivity.
  final double? doseTotal;
}

SessionStats computeStats(Session s, List<Reading> r) {
  var total = 0;
  var coveredMs = 0;
  double? maxCpm;
  void takeMax(double? v) {
    if (v != null && (maxCpm == null || v > maxCpm!)) maxCpm = v;
  }

  if (r.isNotEmpty) takeMax(r.first.rateCpm);
  for (var i = 1; i < r.length; i++) {
    final dt = _intervalMs(r[i - 1], r[i]);
    final d = pulseDelta(r[i - 1].pulseCount, r[i].pulseCount);
    if (dt != null && d >= 0) {
      total += d;
      coveredMs += dt;
    }
    takeMax(r[i].rateCpm ?? rateBetween(r[i - 1], r[i]));
  }

  final end = s.endedAt ?? (r.isNotEmpty ? r.last.tMs : s.startedAt);
  final sens = s.sensitivity;
  return SessionStats(
    duration: Duration(milliseconds: end > s.startedAt ? end - s.startedAt : 0),
    totalCounts: total,
    avgCpm: coveredMs > 0 ? total * 60000 / coveredMs : null,
    maxCpm: maxCpm,
    doseTotal: (s.doseUnit == DoseUnit.cpm || sens == null || sens <= 0)
        ? null
        : total / (sens * 60),
  );
}

class RatePoint {
  const RatePoint(this.tMs, this.cpm);
  final int tMs;
  final double cpm;
}

/// Points for the rate chart: `rate_cpm` of each reading, or the rate from
/// the previous reading when it is missing. More than [maxPoints] points are
/// reduced to [maxPoints] buckets (mean time, mean rate).
List<RatePoint> chartRates(List<Reading> r, {int maxPoints = 2000}) {
  final pts = <RatePoint>[];
  for (var i = 0; i < r.length; i++) {
    final v = r[i].rateCpm ?? (i > 0 ? rateBetween(r[i - 1], r[i]) : null);
    if (v != null) pts.add(RatePoint(r[i].tMs, v));
  }
  if (pts.length <= maxPoints) return pts;
  final out = <RatePoint>[];
  for (var b = 0; b < maxPoints; b++) {
    final from = b * pts.length ~/ maxPoints;
    final to = (b + 1) * pts.length ~/ maxPoints;
    var t = 0.0, c = 0.0;
    for (var i = from; i < to; i++) {
      t += pts[i].tMs;
      c += pts[i].cpm;
    }
    final n = to - from;
    out.add(RatePoint((t / n).round(), c / n));
  }
  return out;
}
