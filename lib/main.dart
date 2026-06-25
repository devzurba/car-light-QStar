import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'ble/ble_manager.dart';
import 'services/device_storage.dart';
import 'services/foreground_service.dart';
import 'theme.dart';
import 'ui/scan_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterBluePlus.setLogLevel(LogLevel.warning);

  final autoLaunch = await DeviceStorage.getAutoLaunch();
  await ForegroundService.init(autoRunOnBoot: autoLaunch);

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
      home: const _AppRoot(),
    );
  }
}

class _AppRoot extends StatefulWidget {
  const _AppRoot();

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  final _ble = BleManager.instance;

  @override
  void initState() {
    super.initState();
    ForegroundService.requestPermission();
    _ble.addListener(_onBleChanged);
    FlutterForegroundTask.addTaskDataCallback(_onNotificationAction);

    // If there are saved devices start scanning immediately so they
    // auto-connect without the user tapping Scan.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_ble.savedDeviceIds.isNotEmpty) _ble.startScan();
    });
  }

  @override
  void dispose() {
    _ble.removeListener(_onBleChanged);
    FlutterForegroundTask.removeTaskDataCallback(_onNotificationAction);
    super.dispose();
  }

  Future<void> _onBleChanged() async {
    if (_ble.hasConnection) {
      if (await ForegroundService.isRunning) {
        await ForegroundService.update(_ble);
      } else {
        await ForegroundService.start(_ble);
      }
    } else {
      if (await ForegroundService.isRunning) await ForegroundService.stop();
    }
  }

  void _onNotificationAction(Object data) {
    if (data is! Map) return;
    final action = data['action'] as String?;
    if (action == null) return;
    switch (action) {
      case 'chase':
        _ble.activeSequence == SequenceEffect.chase
            ? _ble.stopSequence()
            : _ble.startSequence(SequenceEffect.chase);
      case 'dance':
        _ble.activeSequence == SequenceEffect.dance
            ? _ble.stopSequence()
            : _ble.startSequence(SequenceEffect.dance);
      case 'white':
        _ble.applyPreset(amber: 0, brightness: 100);
      case 'amber':
        _ble.applyPreset(amber: 100, brightness: 100);
      case 'power':
        _ble.setPower(!_ble.currentMasterOn);
    }
  }

  @override
  Widget build(BuildContext context) => const ScanScreen();
}
