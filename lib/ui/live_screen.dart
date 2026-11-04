import 'package:flutter/material.dart';

import '../datalog/datalog_importer.dart';
import '../device/device_service.dart';
import '../logging/log_recorder.dart';
import '../model/models.dart';
import 'dose_unit_dialog.dart';

class LiveScreen extends StatelessWidget {
  const LiveScreen({
    super.key,
    required this.device,
    required this.recorder,
    required this.importer,
  });

  final DeviceService device;
  final LogRecorder recorder;
  final DatalogImporter importer;

  Future<void> _start(BuildContext context) async {
    final unit = await pickDoseUnit(context, 'Dose unit for this log');
    if (unit != null) await recorder.start(unit);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([device, recorder, importer]),
      builder: (context, _) {
        final r = device.latest;
        final connected = device.state == ConnState.connected;
        final sens = device.sensitivity;
        final dose = (r != null && sens != null && sens > 0)
            ? r.rateCpm / sens
            : null;
        // dose rate in the recording session's unit; µSv/h when not logging
        final doseUnit = recorder.recording ? recorder.unit! : DoseUnit.uSvh;
        final text = Theme.of(context).textTheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('State: ${device.state.name}', style: text.titleMedium),
            if (importer.busy)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Downloading from unit (${importer.bytesReceived} bytes)'
                    '${recorder.recording ? '\nLive logging is paused during the download.' : ''}',
                  ),
                ),
              ),
            if (device.info != null)
              Text(
                '${device.info!.hardware} · ${device.info!.software}'
                '${device.info!.uid != null ? ' · ${device.info!.uid}' : ''}',
              ),
            const SizedBox(height: 24),
            Text(
              connected && r != null ? r.rateCpm.toStringAsFixed(1) : '--',
              style: text.displayLarge,
            ),
            const Text('cpm'),
            if (doseUnit != DoseUnit.cpm) ...[
              const SizedBox(height: 16),
              Text(
                connected && dose != null ? dose.toStringAsFixed(3) : '--',
                style: text.headlineMedium,
              ),
              Text(doseUnit.label),
            ],
            const SizedBox(height: 24),
            _row(
              'Pulse count',
              connected && r != null ? '${r.pulseCount}' : '--',
            ),
            _row(
              'Battery',
              connected && r != null
                  ? '${r.batteryV.toStringAsFixed(3)} V'
                  : '--',
            ),
            _row(
              'Device time',
              connected && r?.deviceTime != null
                  ? DateTime.fromMillisecondsSinceEpoch(
                      r!.deviceTime! * 1000,
                      isUtc: true,
                    ).toIso8601String()
                  : '--',
            ),
            _row('Tube', device.tubeType ?? '--'),
            _row('Sensitivity', sens != null ? '$sens cpm/(µSv/h)' : '--'),
            const SizedBox(height: 24),
            if (recorder.recording)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Logging: ${recorder.readingCount} readings (${recorder.unit!.label})',
                  style: text.titleMedium,
                ),
              ),
            OutlinedButton(
              onPressed: recorder.recording
                  ? recorder.stop
                  : (connected ? () => _start(context) : null),
              child: Text(recorder.recording ? 'Stop log' : 'Start log'),
            ),
            const SizedBox(height: 8),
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
