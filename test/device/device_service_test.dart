import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radprolink/device/device_service.dart';
import 'package:radprolink/model/models.dart';

import '../fakes/fake_transport.dart';

void main() {
  test('connect reads id/sensitivity/type/power/tz, then one LiveReading per second', () {
    fakeAsync((async) {
      final t = FakeTransport(handler: healthyUnit);
      final s = DeviceService(opener: () async => t);
      final out = <LiveReading>[];
      s.readings.listen(out.add);
      s.connect();
      async.flushMicrotasks();
      expect(s.state, ConnState.connected);
      expect(s.info?.software, 'Rad Pro 3.1.2test2/en');
      expect(s.sensitivity, closeTo(153.8, 1e-9));
      expect(s.tubeType, 'J306');
      expect(s.poweredOn, isTrue);
      expect(s.timeZone, 2.0);
      async.elapse(const Duration(seconds: 3));
      expect(out.length, 3);
      expect(out.first.rateCpm, closeTo(142.857, 1e-9));
      expect(out.first.pulseCount, 1000);
      expect(out.first.batteryV, closeTo(3.912, 1e-9));
      expect(out.first.deviceTime, 1762257600);
      expect(s.latest, same(out.last));
      s.disconnect();
    });
  });

  test('opener returning null leaves state disconnected', () {
    fakeAsync((async) {
      final s = DeviceService(opener: () async => null);
      s.connect();
      async.flushMicrotasks();
      expect(s.state, ConnState.disconnected);
    });
  });

  test('3 failed polls -> state disconnected', () {
    fakeAsync((async) {
      final t = FakeTransport(
          handler: (r) => r == 'GET tubeRate' ? 'ERROR' : healthyUnit(r));
      final s = DeviceService(opener: () async => t);
      s.connect();
      async.flushMicrotasks();
      expect(s.state, ConnState.connected);
      async.elapse(const Duration(seconds: 2));
      expect(s.state, ConnState.connected);
      async.elapse(const Duration(seconds: 2));
      expect(s.state, ConnState.disconnected);
      expect(t.closed, isTrue);
    });
  });

  test('unplug -> state disconnected', () {
    fakeAsync((async) {
      final t = FakeTransport(handler: healthyUnit);
      final s = DeviceService(opener: () async => t);
      s.connect();
      async.flushMicrotasks();
      t.unplug();
      async.flushMicrotasks();
      expect(s.state, ConnState.disconnected);
    });
  });

  test('poll skipped while client busy', () {
    fakeAsync((async) {
      var quiet = false;
      final t = FakeTransport(
          handler: (r) => quiet && (r == 'GET tubeRate' || r == 'GET devicePower')
              ? null
              : healthyUnit(r));
      final s = DeviceService(opener: () async => t);
      s.connect();
      async.flushMicrotasks();
      quiet = true; // silent from now on, including the kick
      async.elapse(const Duration(milliseconds: 2500));
      expect(t.sent.where((r) => r == 'GET tubeRate').length, 1);
      s.disconnect();
    });
  });

  test('initial read retried once after a timeout', () {
    fakeAsync((async) {
      var idCalls = 0;
      final t = FakeTransport(handler: (r) {
        if (r == 'GET tubeSensitivity' && idCalls++ == 0) return null;
        return healthyUnit(r);
      });
      final s = DeviceService(opener: () async => t);
      s.connect();
      async.elapse(const Duration(seconds: 6));
      expect(s.info?.software, 'Rad Pro 3.1.2test2/en');
      expect(s.sensitivity, closeTo(153.8, 1e-9));
      s.disconnect();
    });
  });

  test('stalled GET deviceId (never answers) does not corrupt the other initial reads', () {
    fakeAsync((async) {
      final t = FakeTransport(
          handler: (r) => r == 'GET deviceId' ? null : healthyUnit(r));
      final s = DeviceService(opener: () async => t);
      s.connect();
      async.elapse(const Duration(seconds: 6));
      expect(s.state, ConnState.connected);
      expect(s.info, isNull);
      expect(s.sensitivity, closeTo(153.8, 1e-9));
      expect(s.tubeType, 'J306');
      expect(s.poweredOn, isTrue);
      expect(s.timeZone, 2.0);
      expect(t.sent.where((r) => r == 'GET deviceId').length, 1);
      s.disconnect();
    });
  });
}
