import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../datalog/datalog_importer.dart';
import '../debug/debug_log_screen.dart';
import '../device/device_service.dart';
import '../logging/log_recorder.dart';
import 'controls_screen.dart';
import 'history_screen.dart';
import 'live_screen.dart';
import 'theme.dart';

/// App bar (with the debug-log button) + bottom navigation.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.device,
    required this.recorder,
    required this.db,
  });

  final DeviceService device;
  final LogRecorder recorder;
  final AppDatabase db;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  late final DatalogImporter _importer = DatalogImporter(
    widget.device,
    widget.db,
  );

  @override
  void dispose() {
    _importer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      LiveScreen(
        device: widget.device,
        recorder: widget.recorder,
        importer: _importer,
      ),
      HistoryScreen(
        db: widget.db,
        recorder: widget.recorder,
        device: widget.device,
        importer: _importer,
      ),
      ControlsScreen(device: widget.device, importer: _importer),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rad Pro Link'),
        actions: [
          _ConnectionBadge(device: widget.device),
          IconButton(
            tooltip: 'Debug log',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const DebugLogScreen()),
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      floatingActionButton: _tab == 1
          ? DownloadFab(device: widget.device, importer: _importer)
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.speed_outlined),
            label: 'Live',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Controls'),
        ],
      ),
    );
  }
}

/// Small status in the app bar: filled dot = connected, spinner =
/// connecting, hollow dot = not connected.
class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge({required this.device});
  final DeviceService device;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = AppColors.of(context).muted;
    return ListenableBuilder(
      listenable: device,
      builder: (context, _) {
        final (label, Widget mark) = switch (device.state) {
          ConnState.connected => (
            'Connected',
            Icon(Icons.circle, size: 10, color: scheme.primary),
          ),
          ConnState.connecting => (
            'Connecting',
            SizedBox.square(
              dimension: 10,
              child: CircularProgressIndicator(strokeWidth: 2, color: muted),
            ),
          ),
          ConnState.disconnected => (
            'Not connected',
            Icon(Icons.circle_outlined, size: 10, color: muted),
          ),
        };
        return Semantics(
          label: 'Unit: $label',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                mark,
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: device.state == ConnState.connected
                        ? scheme.onSurface
                        : muted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
