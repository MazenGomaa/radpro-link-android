class LiveReading {
  const LiveReading({
    required this.phoneTime,
    required this.deviceTime,
    required this.rateCpm,
    required this.pulseCount,
    required this.batteryV,
  });

  final DateTime phoneTime;
  final int? deviceTime;
  final double rateCpm;
  final int pulseCount;
  final double batteryV;
}

enum DoseUnit {
  cpm,
  uSvh,
  uGyh;

  String get label => switch (this) {
        DoseUnit.cpm => 'cpm',
        DoseUnit.uSvh => 'µSv/h',
        DoseUnit.uGyh => 'µGy/h',
      };
}
