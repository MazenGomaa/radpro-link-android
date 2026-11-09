import 'package:flutter/material.dart';
import 'package:usb_serial/usb_serial.dart';

import 'app_version.dart';
import 'data/app_database.dart';
import 'debug/debug_log.dart';
import 'device/connection_profile.dart';
import 'device/device_service.dart';
import 'device/serial_transport.dart';
import 'logging/foreground_service.dart';
import 'logging/log_recorder.dart';
import 'settings/settings_scope.dart';
import 'settings/settings_store.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsStore.load();
  debugLog.capacity = settings.value.logLength;
  final device = DeviceService(
    // Interim (Task 5): first listed device, preset profile. Task 7 picks
    // the remembered device through the registry.
    opener: (s) async {
      final refs = await UsbSerialTransport.list();
      if (refs.isEmpty) return null;
      final r = refs.first;
      return UsbSerialTransport.open(
          r, presetFor(vid: r.vid, pid: r.pid, settings: s));
    },
    settings: () => settings.value,
  );
  debugLog.add('APP', 'started, version $appVersion');

  final db = await AppDatabase.open();
  final closed = await db.closeDanglingSessions();
  debugLog.add('APP', 'database open, closed $closed dangling session(s)');
  AndroidBackgroundService.init();
  final recorder = LogRecorder(device, db, AndroidBackgroundService());

  UsbSerial.usbEventStream?.listen((e) {
    debugLog.add('USB', 'event ${e.event} ${e.device}');
    // Interim (Task 5): attach policy with the remembered device in Task 8.
    if (e.event == UsbEvent.ACTION_USB_ATTACHED) {
      if (settings.value.autoConnectOnAttach) device.connect();
    } else if (e.event == UsbEvent.ACTION_USB_DETACHED) {
      device.disconnect();
    }
  });

  runApp(
    SettingsScope(
      store: settings,
      child: RadProLinkApp(device: device, recorder: recorder, db: db),
    ),
  );
  device.connect(); // device may already be attached at launch
}

class RadProLinkApp extends StatelessWidget {
  const RadProLinkApp({
    super.key,
    required this.device,
    required this.recorder,
    required this.db,
  });

  final DeviceService device;
  final LogRecorder recorder;
  final AppDatabase db;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rad Pro Link',
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: HomeShell(device: device, recorder: recorder, db: db),
    );
  }
}
