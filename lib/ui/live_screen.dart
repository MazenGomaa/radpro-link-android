import 'package:flutter/material.dart';

import '../debug/debug_log_screen.dart';
import '../device/device_service.dart';

class LiveScreen extends StatelessWidget {
  const LiveScreen({super.key, required this.device});

  final DeviceService device;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rad Pro Link'),
        actions: [
          IconButton(
            tooltip: 'Debug log',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DebugLogScreen())),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: device,
        builder: (context, _) {
          final r = device.latest;
          final connected = device.state == ConnState.connected;
          final sens = device.sensitivity;
          final dose = (r != null && sens != null && sens > 0) ? r.rateCpm / sens : null;
          final text = Theme.of(context).textTheme;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('State: ${device.state.name}', style: text.titleMedium),
              if (device.info != null)
                Text('${device.info!.hardware} · ${device.info!.software}'
                    '${device.info!.uid != null ? ' · ${device.info!.uid}' : ''}'),
              const SizedBox(height: 24),
              Text(connected && r != null ? r.rateCpm.toStringAsFixed(1) : '--',
                  style: text.displayLarge),
              const Text('cpm'),
              const SizedBox(height: 16),
              Text(connected && dose != null ? dose.toStringAsFixed(3) : '--',
                  style: text.headlineMedium),
              const Text('µSv/h'),
              const SizedBox(height: 24),
              _row('Pulse count', connected && r != null ? '${r.pulseCount}' : '--'),
              _row('Battery', connected && r != null ? '${r.batteryV.toStringAsFixed(3)} V' : '--'),
              _row(
                  'Device time',
                  connected && r?.deviceTime != null
                      ? DateTime.fromMillisecondsSinceEpoch(r!.deviceTime! * 1000, isUtc: true)
                          .toIso8601String()
                      : '--'),
              _row('Tube', device.tubeType ?? '--'),
              _row('Sensitivity', sens != null ? '$sens cpm/(µSv/h)' : '--'),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: device.state == ConnState.connecting
                    ? null
                    : connected
                        ? device.disconnect
                        : device.connect,
                child: Text(connected ? 'Disconnect' : 'Connect'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(k), Text(v)],
        ),
      );
}
