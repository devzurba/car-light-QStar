import 'package:flutter/material.dart';

import '../ble/ble_manager.dart';
import '../ble/drive_light_protocol.dart';
import '../services/device_storage.dart';
import '../services/foreground_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _ble = BleManager.instance;

  bool _autoLaunch = false;

  @override
  void initState() {
    super.initState();
    _ble.addListener(_onBleChanged);
    _load();
  }

  @override
  void dispose() {
    _ble.removeListener(_onBleChanged);
    super.dispose();
  }

  void _onBleChanged() => setState(() {});

  Future<void> _load() async {
    final v = await DeviceStorage.getAutoLaunch();
    if (mounted) setState(() => _autoLaunch = v);
  }

  Future<void> _setAutoLaunch(bool value) async {
    setState(() => _autoLaunch = value);
    await DeviceStorage.setAutoLaunch(value);
    await ForegroundService.init(autoRunOnBoot: value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saved = _ble.savedDeviceIds;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          // ── General ─────────────────────────────────────────────────────────
          _header('General', theme),
          SwitchListTile(
            title: const Text('Auto-launch on boot'),
            subtitle: const Text('Start Drive Light automatically when the device boots'),
            value: _autoLaunch,
            onChanged: _setAutoLaunch,
          ),

          // ── Saved devices ────────────────────────────────────────────────────
          _header('Saved Devices', theme),
          if (saved.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                'No saved devices yet. Connect to a device and it will appear here.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurface.withValues(alpha: 0.6)),
              ),
            )
          else
            ...saved.map((id) => _SavedDeviceTile(
                  deviceId: id,
                  onForget: () => _ble.forgetDevice(id),
                )),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _header(String title, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

class _SavedDeviceTile extends StatelessWidget {
  const _SavedDeviceTile({required this.deviceId, required this.onForget});

  final String deviceId;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    final ble = BleManager.instance;
    final isConnected = ble.connected.containsKey(deviceId);
    final shortName = _shortName(ble, deviceId);

    return ListTile(
      leading: Icon(
        Icons.lightbulb,
        color: isConnected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
      ),
      title: Text(shortName),
      subtitle: Text(
        isConnected ? 'Connected' : deviceId,
        style: TextStyle(
          color: isConnected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
          fontSize: 12,
        ),
      ),
      trailing: TextButton(
        onPressed: () async {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Forget device?'),
              content: Text(
                  'Remove $shortName from saved devices. It will not auto-connect in future.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Forget'),
                ),
              ],
            ),
          );
          if (confirmed == true) onForget();
        },
        child: const Text('Forget'),
      ),
    );
  }

  String _shortName(BleManager ble, String id) {
    final scanResult = ble.scanResults[id];
    final advName = scanResult?.advertisementData.advName ?? '';
    final platName = scanResult?.device.platformName ?? '';
    final full = advName.isNotEmpty ? advName : platName;
    return full.isNotEmpty
        ? full.replaceFirst(DriveLightProtocol.nameFilter, '')
        : id;
  }
}
