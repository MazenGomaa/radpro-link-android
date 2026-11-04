import 'dart:async';
import 'dart:typed_data';

import 'package:usb_serial/usb_serial.dart';

import '../debug/debug_log.dart';

abstract class SerialTransport {
  Stream<Uint8List> get input;
  Future<void> write(Uint8List data);
  Future<void> close();
}

String _hex(int? v) => v == null ? '?' : '0x${v.toRadixString(16).padLeft(4, '0')}';

class UsbSerialTransport implements SerialTransport {
  UsbSerialTransport._(this._port);

  final UsbPort _port;

  static const int ch340Vid = 0x1A86;

  /// Lists USB devices (logging VID/PID of each) and opens the first CH340.
  static Future<UsbSerialTransport?> openFirst() async {
    final devices = await UsbSerial.listDevices();
    debugLog.add('USB', '${devices.length} device(s) listed');
    for (final d in devices) {
      debugLog.add(
          'USB',
          '${d.deviceName} vid=${_hex(d.vid)} pid=${_hex(d.pid)} '
              'product=${d.productName} mfr=${d.manufacturerName}');
    }
    UsbDevice? dev;
    for (final d in devices) {
      if (d.vid == ch340Vid) {
        dev = d;
        break;
      }
    }
    if (dev == null) {
      debugLog.add('USB', 'no CH340 (vid 0x1a86) device found');
      return null;
    }
    final port = await dev.create();
    if (port == null) {
      debugLog.add('USB', 'create() returned null (permission denied?)');
      return null;
    }
    if (!await port.open()) {
      debugLog.add('USB', 'open() failed');
      return null;
    }
    await port.setDTR(false);
    await port.setRTS(false);
    await port.setPortParameters(115200, UsbPort.DATABITS_8, UsbPort.STOPBITS_1,
        UsbPort.PARITY_NONE);
    await port.setFlowControl(UsbPort.FLOW_CONTROL_OFF);
    debugLog.add('USB', 'opened 115200 8N1');
    return UsbSerialTransport._(port);
  }

  @override
  Stream<Uint8List> get input => _port.inputStream ?? const Stream.empty();

  @override
  Future<void> write(Uint8List data) => _port.write(data);

  @override
  Future<void> close() async {
    try {
      await _port.close();
    } catch (e) {
      debugLog.add('USB', 'close error: $e');
    }
  }
}
