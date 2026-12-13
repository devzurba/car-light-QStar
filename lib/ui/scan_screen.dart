import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../ble/ble_manager.dart';
import '../theme.dart';
import '../models/light_device.dart';
import 'control_screen.dart';
import 'settings_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _ble = BleManager.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ble.startScan());
  }

  void _openControl() => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ControlScreen()),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Drive Light',
            style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        actions: [
          // Must rebuild on BLE changes: lights can auto-connect in the
          // background and the button has to appear without a manual reconnect.
          ListenableBuilder(
            listenable: _ble,
            builder: (context, _) => _ble.hasConnection
                ? TextButton.icon(
                    onPressed: _openControl,
                    icon: const Icon(Icons.tune, color: AppTheme.amber),
                    label: const Text('Control',
                        style: TextStyle(color: AppTheme.amber)),
                  )
                : const SizedBox.shrink(),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _ble,
        builder: (context, _) {
          if (_ble.adapterState != BluetoothAdapterState.on) {
            return _centered(
              icon: Icons.bluetooth_disabled,
              title: 'Bluetooth is off',
              subtitle: 'Turn on Bluetooth to find your lights.',
            );
          }

          final found = _ble.scanResults.values.toList()
            ..sort((a, b) => b.rssi.compareTo(a.rssi));

          return RefreshIndicator(
            onRefresh: () => _ble.startScan(),
            color: AppTheme.amber,
            backgroundColor: AppTheme.surface,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _scanHeader(),
                const SizedBox(height: 12),
                if (_ble.connected.isNotEmpty) ...[
                  _label('CONNECTED'),
                  ..._ble.connected.values.map(_connectedTile),
                  const SizedBox(height: 18),
                ],
                _label('AVAILABLE'),
                if (found.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        _ble.isScanning
                            ? 'Searching for QStar~ lights…'
                            : 'No lights found. Pull to scan again.',
                        style: const TextStyle(color: AppTheme.textMuted),
                      ),
                    ),
                  ),
                ...found
                    .where((r) => !_ble.connected.containsKey(r.device.remoteId.str))
                    .map(_availableTile),
              ],
            ),
          );
        },
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _ble,
        builder: (context, _) => FloatingActionButton.extended(
          backgroundColor: AppTheme.surfaceHigh,
          onPressed: _ble.isScanning ? _ble.stopScan : _ble.startScan,
          icon: _ble.isScanning
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppTheme.amber),
                )
              : const Icon(Icons.refresh, color: AppTheme.amber),
          label: Text(_ble.isScanning ? 'Scanning' : 'Scan',
              style: const TextStyle(color: AppTheme.textPrimary)),
        ),
      ),
    );
  }

  Widget _scanHeader() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0xFF15181D), Color(0xFF0E1116)],
          ),
          border: Border.all(color: AppTheme.hairline),
        ),
        child: const Row(
          children: [
            Icon(Icons.lightbulb_circle, color: AppTheme.amber, size: 36),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Front headlight controller',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 16)),
                  SizedBox(height: 2),
                  Text('Connect to your QStar~ DRL strips to control color, '
                      'brightness and effects.',
                      style:
                          TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _availableTile(ScanResult r) {
    final name = r.advertisementData.advName.isNotEmpty
        ? r.advertisementData.advName
        : (r.device.platformName.isNotEmpty
            ? r.device.platformName
            : r.device.remoteId.str);
    return Card(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.hairline),
      ),
      child: ListTile(
        leading: _signalIcon(r.rssi),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(r.device.remoteId.str,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
        trailing: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.surfaceHigh),
          onPressed: () async {
            await _ble.connect(r.device);
            if (mounted && _ble.connected.containsKey(r.device.remoteId.str)) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ControlScreen()),
              );
            }
          },
          child: const Text('Connect', style: TextStyle(color: AppTheme.amber)),
        ),
      ),
    );
  }

  Widget _connectedTile(DriveLightDevice d) {
    return Card(
      color: AppTheme.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.hairline),
      ),
      child: ListTile(
        onTap: _openControl,
        leading: ValueListenableBuilder<bool>(
          valueListenable: d.authenticated,
          builder: (_, ok, __) => Icon(
            ok ? Icons.check_circle : Icons.sync,
            color: ok ? AppTheme.ok : AppTheme.textMuted,
          ),
        ),
        title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: ValueListenableBuilder<bool>(
          valueListenable: d.authenticated,
          builder: (_, ok, __) => Text(
            ok ? 'Ready' : 'Handshaking…',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.link_off, color: AppTheme.danger),
          onPressed: () => _ble.disconnect(d),
        ),
      ),
    );
  }

  Widget _signalIcon(int rssi) {
    IconData icon;
    if (rssi > -60) {
      icon = Icons.network_wifi_3_bar;
    } else if (rssi > -75) {
      icon = Icons.network_wifi_2_bar;
    } else {
      icon = Icons.network_wifi_1_bar;
    }
    return Icon(icon, color: AppTheme.textMuted);
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
        child: Text(t,
            style: const TextStyle(
                color: AppTheme.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4)),
      );

  Widget _centered(
      {required IconData icon,
      required String title,
      required String subtitle}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: AppTheme.textMuted),
            const SizedBox(height: 16),
            Text(title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textMuted)),
          ],
        ),
      ),
    );
  }
}
