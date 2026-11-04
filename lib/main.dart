import 'package:flutter/material.dart';
import 'package:usb_serial/usb_serial.dart';

import 'debug/debug_log.dart';
import 'device/device_service.dart';
import 'device/serial_transport.dart';
import 'ui/live_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final device = DeviceService(opener: UsbSerialTransport.openFirst);
  debugLog.add('APP', 'started');

  UsbSerial.usbEventStream?.listen((e) {
    debugLog.add('USB', 'event ${e.event} ${e.device}');
    if (e.event == UsbEvent.ACTION_USB_ATTACHED) {
      device.connect();
    } else if (e.event == UsbEvent.ACTION_USB_DETACHED) {
      device.disconnect();
    }
  });

  runApp(RadProLinkApp(device: device));
  device.connect(); // device may already be attached at launch
}

class RadProLinkApp extends StatelessWidget {
  const RadProLinkApp({super.key, required this.device});

  final DeviceService device;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rad Pro Link',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: Colors.teal,
          brightness: Brightness.dark,
          useMaterial3: true),
      home: LiveScreen(device: device),
    );
  }
}
