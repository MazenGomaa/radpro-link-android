import 'package:flutter/material.dart';
import 'package:usb_serial/usb_serial.dart';

import 'data/app_database.dart';
import 'debug/debug_log.dart';
import 'device/device_service.dart';
import 'device/serial_transport.dart';
import 'logging/foreground_service.dart';
import 'logging/log_recorder.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final device = DeviceService(opener: UsbSerialTransport.openFirst);
  debugLog.add('APP', 'started');

  final db = await AppDatabase.open();
  final closed = await db.closeDanglingSessions();
  debugLog.add('APP', 'database open, closed $closed dangling session(s)');
  AndroidBackgroundService.init();
  final recorder = LogRecorder(device, db, AndroidBackgroundService());

  UsbSerial.usbEventStream?.listen((e) {
    debugLog.add('USB', 'event ${e.event} ${e.device}');
    if (e.event == UsbEvent.ACTION_USB_ATTACHED) {
      device.connect();
    } else if (e.event == UsbEvent.ACTION_USB_DETACHED) {
      device.disconnect();
    }
  });

  runApp(RadProLinkApp(device: device, recorder: recorder, db: db));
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
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: HomeShell(device: device, recorder: recorder, db: db),
    );
  }
}
