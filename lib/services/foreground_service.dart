import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../ble/ble_manager.dart';

// ── Background-isolate task handler ───────────────────────────────────────────
// This runs in a separate Dart isolate created by the foreground service.
// Its only job is to forward notification button presses to the main isolate.

@pragma('vm:entry-point')
void taskCallback() {
  FlutterForegroundTask.setTaskHandler(_DriveLightTaskHandler());
}

class _DriveLightTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp) async {}

  @override
  void onNotificationButtonPressed(String id) {
    // Forward to main isolate; BleManager lives there.
    FlutterForegroundTask.sendDataToMain({'action': id});
  }
}

// ── Main-isolate helper ────────────────────────────────────────────────────────

class ForegroundService {
  static const _serviceId = 1001;

  static Future<void> init({required bool autoRunOnBoot}) async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'drive_light',
        channelName: 'Drive Light Controls',
        channelDescription: 'Quick controls for your DRL strips',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: autoRunOnBoot,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  static Future<void> requestPermission() async {
    final status = await FlutterForegroundTask.checkNotificationPermission();
    if (status != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
  }

  static Future<void> start(BleManager ble) async {
    await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      notificationTitle: _title(ble),
      notificationText: _body(ble),
      notificationButtons: _buttons(ble),
      callback: taskCallback,
    );
  }

  static Future<void> update(BleManager ble) async {
    if (!await isRunning) return;
    await FlutterForegroundTask.updateService(
      notificationTitle: _title(ble),
      notificationText: _body(ble),
      notificationButtons: _buttons(ble),
    );
  }

  static Future<void> stop() async {
    await FlutterForegroundTask.stopService();
  }

  static Future<bool> get isRunning => FlutterForegroundTask.isRunningService;

  // ── Notification content helpers ─────────────────────────────────────────

  static String _title(BleManager ble) {
    final n = ble.connectedCount;
    return 'Drive Light — $n light${n == 1 ? '' : 's'} connected';
  }

  static String _body(BleManager ble) {
    final seq = ble.activeSequence;
    if (seq != null) {
      final name = seq.name[0].toUpperCase() + seq.name.substring(1);
      return '$name sequence running';
    }
    return ble.currentMasterOn ? 'Lights on' : 'Lights off';
  }

  static List<NotificationButton> _buttons(BleManager ble) {
    final seq = ble.activeSequence;
    return [
      NotificationButton(
        id: 'chase',
        text: seq == SequenceEffect.chase ? 'Stop Chase' : 'Chase',
      ),
      NotificationButton(
        id: 'dance',
        text: seq == SequenceEffect.dance ? 'Stop Dance' : 'Dance',
      ),
      const NotificationButton(id: 'white', text: '100% White'),
      const NotificationButton(id: 'amber', text: '100% Amber'),
      NotificationButton(
        id: 'power',
        text: ble.currentMasterOn ? 'Lights Off' : 'Lights On',
      ),
    ];
  }
}
