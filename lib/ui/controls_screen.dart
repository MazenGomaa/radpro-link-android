import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datalog/datalog_importer.dart';
import '../debug/debug_log.dart';
import '../device/device_service.dart';
import 'format.dart';

class ControlsScreen extends StatelessWidget {
  const ControlsScreen({
    super.key,
    required this.device,
    required this.importer,
  });

  final DeviceService device;
  final DatalogImporter importer;

  Future<void> _run(
    BuildContext context,
    String what,
    Future<bool> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    String msg;
    try {
      msg = await action() ? '$what: OK' : '$what: the unit answered ERROR';
    } catch (e) {
      msg = '$what failed: $e';
    }
    debugLog.add('CTRL', msg);
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<int?> _askNumber(
    BuildContext context,
    String title,
    String label,
    int initial,
  ) {
    final ctrl = TextEditingController(text: '$initial');
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: label,
            helperText: '0 ... 4294967295',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final v = int.tryParse(ctrl.text);
              if (v == null || v > 0xFFFFFFFF) return;
              Navigator.pop(ctx, v);
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
  }

  Future<void> _syncTime(BuildContext context) async {
    final now = DateTime.now();
    final off = now.timeZoneOffset;
    final unitZone = unitTimeZoneHours(off);
    if (off.inMinutes % 60 != 0) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Time zone'),
          content: Text(
            'The phone is at UTC${formatTimeZone(off)} h. The unit only stores '
            'whole-hour zones and will use UTC${unitZone >= 0 ? '+' : ''}$unitZone. '
            'The unit clock itself (UTC) is set exactly.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sync'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    if (!context.mounted) return;
    await _run(
      context,
      'Sync time & zone',
      () => device.syncTime(DateTime.now(), off),
    );
  }

  Future<void> _tubeTime(BuildContext context) async {
    int current = 0;
    try {
      current = await device.readTubeTime();
    } catch (e) {
      debugLog.add('ERR', 'GET tubeTime: $e');
    }
    if (!context.mounted) return;
    final v = await _askNumber(
      context,
      'Set tube time',
      'Tube life time (seconds)',
      current,
    );
    if (v == null || !context.mounted) return;
    await _run(context, 'Set tube time', () => device.setTubeTime(v));
  }

  Future<void> _pulseCount(BuildContext context) async {
    final v = await _askNumber(
      context,
      'Set tube pulse count',
      'Pulse count',
      device.latest?.pulseCount ?? 0,
    );
    if (v == null || !context.mounted) return;
    await _run(context, 'Set pulse count', () => device.setTubePulseCount(v));
  }

  Future<void> _erase(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Erase unit datalog'),
        content: const Text(
          'Erase all records stored in the unit? This cannot be undone. '
          'Download them first from History if you need them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, 'Erase unit datalog', device.eraseDatalog);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([device, importer]),
      builder: (context, _) {
        final connected = device.state == ConnState.connected;
        final enabled = connected && !importer.busy;
        final info = device.info;
        final r = device.latest;
        final clockDiff = (connected && r?.deviceTime != null)
            ? r!.deviceTime! - r.phoneTime.millisecondsSinceEpoch ~/ 1000
            : null;
        final tz = device.timeZone;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    _row('State', device.state.name),
                    _row('Hardware', info?.hardware ?? '--'),
                    _row('Software', info?.software ?? '--'),
                    _row('UID', info?.uid ?? '--'),
                    _row('Tube', device.tubeType ?? '--'),
                    _row(
                      'Sensitivity',
                      device.sensitivity != null
                          ? '${device.sensitivity} cpm/(µSv/h)'
                          : '--',
                    ),
                    _row(
                      'Power',
                      device.poweredOn == null
                          ? '--'
                          : (device.poweredOn! ? 'on' : 'off'),
                    ),
                    _row(
                      'Unit time zone',
                      tz == null
                          ? '--'
                          : 'UTC${tz >= 0 ? '+' : ''}${tz.toStringAsFixed(0)}',
                    ),
                    _row(
                      'Unit clock (UTC)',
                      connected && r?.deviceTime != null
                          ? fmtDeviceTime(r!.deviceTime!)
                          : '--',
                    ),
                    _row(
                      'Unit clock - phone',
                      clockDiff == null
                          ? '--'
                          : '${clockDiff >= 0 ? '+' : ''}$clockDiff s',
                    ),
                  ],
                ),
              ),
            ),
            if (importer.busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Controls are disabled while downloading from the unit.',
                ),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.schedule),
              label: const Text('Sync time & zone from phone'),
              onPressed: enabled ? () => _syncTime(context) : null,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              title: const Text('Unit power'),
              subtitle: const Text('SET devicePower'),
              value: device.poweredOn ?? false,
              onChanged: enabled && device.poweredOn != null
                  ? (v) => _run(
                      context,
                      v ? 'Power on' : 'Power off',
                      () => device.setPower(v),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: enabled ? () => _tubeTime(context) : null,
              child: const Text('Set tube time...'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: enabled ? () => _pulseCount(context) : null,
              child: const Text('Set tube pulse count...'),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Erase unit datalog...'),
              onPressed: enabled ? () => _erase(context) : null,
            ),
          ],
        );
      },
    );
  }

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(k)),
        Flexible(child: Text(v, textAlign: TextAlign.right)),
      ],
    ),
  );
}
