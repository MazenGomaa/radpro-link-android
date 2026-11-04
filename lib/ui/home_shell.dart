import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../datalog/datalog_importer.dart';
import '../debug/debug_log_screen.dart';
import '../device/device_service.dart';
import '../logging/log_recorder.dart';
import 'controls_screen.dart';
import 'history_screen.dart';
import 'live_screen.dart';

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
