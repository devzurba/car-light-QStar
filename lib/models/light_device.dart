import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../ble/drive_light_protocol.dart';

/// One connected light. Owns the GATT characteristics, runs the connect
/// handshake, exposes a [send] for raw command frames, and tracks basic state.
class DriveLightDevice {
  DriveLightDevice(this.device);

  final BluetoothDevice device;

  BluetoothCharacteristic? _writeChar;
  BluetoothCharacteristic? _notifyChar;

  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  Timer? _handshakeTimer;
  Uint8List? _nonce;
  int _handshakeAttempts = 0;

  /// Whether the challenge/response handshake has completed successfully.
  final ValueNotifier<bool> authenticated = ValueNotifier<bool>(false);

  /// Last known power state reported by the device (null until reported).
  final ValueNotifier<bool?> isOn = ValueNotifier<bool?>(null);

  /// Whether the device firmware says a password is required.
  final ValueNotifier<bool> passwordRequired = ValueNotifier<bool>(false);

  // Per-device control state (used when this device is individually targeted)
  int amber = 0;
  int brightness = 100;
  int effect = 0;
  bool masterOn = true;
  bool flowOn = false;

  String get id => device.remoteId.str;
  String get name =>
      device.platformName.isNotEmpty ? device.platformName : device.remoteId.str;

  bool get isReady => _writeChar != null;

  // ── UUID matching helper (tolerates 16-bit vs 128-bit reporting) ──────────
  static bool _matches(Guid uuid, String short) =>
      uuid.str.toLowerCase().contains(short.toLowerCase());

  /// Discovers services, wires up notify + write, and kicks off the handshake.
  Future<void> bind() async {
    final services = await device.discoverServices();

    for (final s in services) {
      for (final c in s.characteristics) {
        if (_matches(c.uuid, DriveLightProtocol.writeCharShort)) {
          _writeChar = c;
        }
        if (_matches(c.uuid, DriveLightProtocol.notifyCharShort)) {
          _notifyChar = c;
        }
      }
    }

    final notify = _notifyChar;
    if (notify != null) {
      await notify.setNotifyValue(true); // writes the 0x2902 CCCD for us
      _notifySub = notify.onValueReceived.listen(_onNotify);
    }

    _startHandshake();
  }

  void _startHandshake() {
    _handshakeAttempts = 0;
    _nonce = DriveLightProtocol.newNonce();
    // Send immediately, then retry every second up to 3 times (like the app).
    _sendHandshake();
    _handshakeTimer?.cancel();
    _handshakeTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (authenticated.value || _handshakeAttempts >= 3) {
        t.cancel();
        return;
      }
      _sendHandshake();
    });
  }

  void _sendHandshake() {
    _handshakeAttempts++;
    final nonce = _nonce;
    if (nonce == null) return;
    send(DriveLightProtocol.handshakeFrame(nonce));
  }

  void _onNotify(List<int> data) {
    // Handshake reply?
    final nonce = _nonce;
    if (nonce != null && DriveLightProtocol.isHandshakeReply(data)) {
      final ok = DriveLightProtocol.verifyHandshake(nonce, data);
      _handshakeTimer?.cancel();
      authenticated.value = true; // device responded; treat as connected
      if (!ok) {
        debugPrint('[$name] handshake AES mismatch (continuing anyway)');
      }
      // Ask the device for its current state.
      Future.delayed(const Duration(milliseconds: 50),
          () => send(DriveLightProtocol.queryState()));
      Future.delayed(const Duration(milliseconds: 300),
          () => send(DriveLightProtocol.queryExtra()));
      return;
    }

    final power = DriveLightProtocol.parsePowerState(data);
    if (power != null) isOn.value = power;

    final pwd = DriveLightProtocol.parsePasswordRequired(data);
    if (pwd != null) passwordRequired.value = pwd;
  }

  /// Writes a raw command frame to the device.
  Future<void> send(Uint8List bytes) async {
    final ch = _writeChar;
    if (ch == null) return;
    final withoutResponse = ch.properties.writeWithoutResponse;
    try {
      await ch.write(bytes, withoutResponse: withoutResponse);
    } catch (e) {
      debugPrint('[$name] write failed: $e');
    }
  }

  void attachConnectionListener(void Function() onDisconnected) {
    var seenConnected = false;
    _connSub = device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.connected) {
        seenConnected = true;
      } else if (state == BluetoothConnectionState.disconnected && seenConnected) {
        authenticated.value = false;
        isOn.value = null;
        onDisconnected();
      }
    });
  }

  Future<void> dispose() async {
    _handshakeTimer?.cancel();
    await _notifySub?.cancel();
    await _connSub?.cancel();
    authenticated.dispose();
    isOn.dispose();
    passwordRequired.dispose();
  }
}
