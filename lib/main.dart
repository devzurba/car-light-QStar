import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'ble/ble_manager.dart';
import 'theme.dart';
import 'ui/scan_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Quieter BLE logs in release; bump to verbose while debugging the device.
  FlutterBluePlus.setLogLevel(LogLevel.warning);
  await BleManager.instance.init();
  runApp(const DriveLightApp());
}

class DriveLightApp extends StatelessWidget {
  const DriveLightApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Drive Light',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const ScanScreen(),
    );
  }
}
