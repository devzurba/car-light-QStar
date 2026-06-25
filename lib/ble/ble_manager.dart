import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../ble/drive_light_protocol.dart';
import '../models/light_device.dart';
import '../services/device_storage.dart';

enum SequenceEffect { chase, dance, breathe, wave }

/// Central controller for scanning, connecting, and driving the lights.
///
/// Set [targetDevice] to a specific device to control it individually;
/// leave it null to broadcast every command to all connected lights.
class BleManager extends ChangeNotifier {
  BleManager._();
  static final BleManager instance = BleManager._();

  // ── Adapter / scan state ──────────────────────────────────────────────────
  BluetoothAdapterState adapterState = BluetoothAdapterState.unknown;
  bool isScanning = false;

  /// QStar~ devices found while scanning, keyed by remote id.
  final Map<String, ScanResult> scanResults = {};

  /// Connected lights, keyed by remote id.
  final Map<String, DriveLightDevice> connected = {};

  // ── "Both" control state ───────────────────────────────────────────────────
  bool masterOn = true;
  int amber = 0;
  int brightness = 100;
  int effect = 0;
  bool flowOn = false;

  // ── Target selection (null = broadcast to all) ─────────────────────────────
  DriveLightDevice? _targetDevice;
  DriveLightDevice? get targetDevice => _targetDevice;

  void setTarget(DriveLightDevice? device) {
    _targetDevice = device;
    notifyListeners();
  }

  /// Returns the control state for the active target (single device or "both").
  int get currentAmber => _targetDevice?.amber ?? amber;
  int get currentBrightness => _targetDevice?.brightness ?? brightness;
  int get currentEffect => _targetDevice?.effect ?? effect;
  bool get currentMasterOn => _targetDevice?.masterOn ?? masterOn;
  bool get currentFlowOn => _targetDevice?.flowOn ?? flowOn;

  // ── Sequence effects ───────────────────────────────────────────────────────
  SequenceEffect? activeSequence;
  int _seqStep = 0;
  Timer? _seqTimer;

  // ── Saved devices + heartbeat ──────────────────────────────────────────────
  List<String> savedDeviceIds = [];
  Timer? _heartbeat;
  Timer? _autoScanTimer;

  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _isScanningSub;
  Timer? _throttle;
  bool _colorDirty = false;

  bool get hasConnection => connected.isNotEmpty;
  int get connectedCount => connected.length;

  Future<void> init() async {
    if (await FlutterBluePlus.isSupported == false) return;

    // Restore last persisted state and saved device list.
    savedDeviceIds = await DeviceStorage.loadSavedIds();
    final last = await DeviceStorage.loadLastState();
    amber      = last.amber;
    brightness = last.brightness;
    effect     = last.effect;
    masterOn   = last.masterOn;

    _adapterSub = FlutterBluePlus.adapterState.listen((s) {
      adapterState = s;
      notifyListeners();
    });
    _isScanningSub = FlutterBluePlus.isScanning.listen((v) {
      isScanning = v;
      notifyListeners();
      if (!v) _scheduleAutoScan(); // scan ended — retry in 10 s if needed
    });
    _scanSub = FlutterBluePlus.onScanResults.listen((results) {
      var changed = false;
      for (final r in results) {
        final adv = r.advertisementData.advName;
        final plat = r.device.platformName;
        final n = adv.isNotEmpty ? adv : plat;
        if (n.contains(DriveLightProtocol.nameFilter)) {
          scanResults[r.device.remoteId.str] = r;
          changed = true;
          // Auto-connect to previously saved devices.
          final id = r.device.remoteId.str;
          if (savedDeviceIds.contains(id) && !connected.containsKey(id)) {
            unawaited(connect(r.device));
          }
        }
      }
      if (changed) notifyListeners();
    }, onError: (e) => debugPrint('scan error: $e'));

    // Heartbeat: resend current state every minute to keep devices in sync,
    // and persist the state so it survives app restarts.
    _heartbeat = Timer.periodic(const Duration(minutes: 1), (_) => _onHeartbeat());
  }

  // ── Permissions ────────────────────────────────────────────────────────────
  Future<bool> ensurePermissions() async {
    // Android 12+ (API 31+): BLUETOOTH_SCAN + BLUETOOTH_CONNECT are sufficient.
    // ACCESS_FINE_LOCATION is excluded from the merged manifest on API 31+ via
    // maxSdkVersion="30", so requesting it causes "No permissions found in manifest".
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();
    return statuses.values.every((s) => s.isGranted);
  }

  // ── Scanning ───────────────────────────────────────────────────────────────
  Future<void> startScan() async {
    if (isScanning) return;
    scanResults.clear();
    notifyListeners();
    if (!await ensurePermissions()) return;
    try {
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        androidUsesFineLocation: false,
      );
    } catch (e) {
      debugPrint('startScan failed: $e');
    }
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  // ── Connect / disconnect ───────────────────────────────────────────────────
  Future<void> connect(BluetoothDevice device) async {
    if (connected.length >= DriveLightProtocol.maxConnections) return;
    final id = device.remoteId.str;
    if (connected.containsKey(id)) return;

    final light = DriveLightDevice(device);
    connected[id] = light;
    light.authenticated.addListener(notifyListeners);
    light.isOn.addListener(notifyListeners);
    notifyListeners();

    try {
      await device.connect(timeout: const Duration(seconds: 10));
      // Attach only after connect() so the initial disconnected state on the
      // stream does not fire the callback and dispose the device prematurely.
      light.attachConnectionListener(() {
        connected.remove(id);
        if (_targetDevice?.id == id) _targetDevice = null;
        if (connected.isEmpty) stopSequence();
        light.dispose();
        notifyListeners();
        // Saved device dropped — start scanning again to reconnect.
        if (savedDeviceIds.contains(id)) _scheduleAutoScan();
      });
      await light.bind();
      // Persist so it auto-connects next launch.
      if (!savedDeviceIds.contains(id)) {
        savedDeviceIds = [...savedDeviceIds, id];
        unawaited(DeviceStorage.saveDeviceId(id));
      }
      // Restore last persisted state once the handshake completes.
      // The handshake reply arrives asynchronously via notify, so we watch
      // the authenticated notifier and push commands 400 ms after it fires
      // (giving the device time to finish processing queryState/queryExtra).
      late final VoidCallback authWatcher;
      authWatcher = () {
        if (!light.authenticated.value) return;
        light.authenticated.removeListener(authWatcher);
        Future.delayed(const Duration(milliseconds: 400), () {
          if (!connected.containsKey(id) || !light.isReady) return;
          light.masterOn   = masterOn;
          light.amber      = amber;
          light.brightness = brightness;
          light.effect     = effect;
          light.send(DriveLightProtocol.power(masterOn));
          light.send(DriveLightProtocol.colorBrightness(
            amber: amber, brightness: brightness, effect: effect,
          ));
          notifyListeners();
        });
      };
      light.authenticated.addListener(authWatcher);
      if (light.authenticated.value) authWatcher();
    } catch (e) {
      debugPrint('connect failed: $e');
      connected.remove(id);
      await light.dispose();
    }
    notifyListeners();
  }

  Future<void> disconnect(DriveLightDevice light) async {
    final id = light.id;
    if (_targetDevice?.id == id) _targetDevice = null;
    try {
      await light.device.disconnect();
    } catch (_) {}
    connected.remove(id);
    await light.dispose();
    notifyListeners();
  }

  // ── Send helpers ───────────────────────────────────────────────────────────
  void _broadcast(Uint8List bytes) {
    for (final light in connected.values) {
      if (light.isReady) light.send(bytes);
    }
  }

  void _sendToTarget(Uint8List bytes) {
    final target = _targetDevice;
    if (target == null) {
      _broadcast(bytes);
    } else if (target.isReady) {
      target.send(bytes);
    }
  }

  // ── Control API ────────────────────────────────────────────────────────────
  void setPower(bool on) {
    final target = _targetDevice;
    if (target != null) {
      target.masterOn = on;
    } else {
      masterOn = on;
    }
    _sendToTarget(DriveLightProtocol.power(on));
    notifyListeners();
  }

  void pushColor({bool immediate = false}) {
    _colorDirty = true;
    if (immediate) {
      _flushColor();
      return;
    }
    _throttle ??= Timer.periodic(DriveLightProtocol.streamThrottle, (_) {
      if (_colorDirty) _flushColor();
    });
  }

  void _flushColor() {
    _colorDirty = false;
    final target = _targetDevice;
    _sendToTarget(DriveLightProtocol.colorBrightness(
      amber: target?.amber ?? amber,
      brightness: target?.brightness ?? brightness,
      effect: target?.effect ?? effect,
    ));
  }

  void setAmber(int value, {bool immediate = false}) {
    final target = _targetDevice;
    if (target != null) {
      target.amber = value.clamp(0, 100);
    } else {
      amber = value.clamp(0, 100);
    }
    notifyListeners();
    pushColor(immediate: immediate);
  }

  void setBrightness(int value, {bool immediate = false}) {
    final target = _targetDevice;
    if (target != null) {
      target.brightness = value.clamp(5, 100);
    } else {
      brightness = value.clamp(5, 100);
    }
    notifyListeners();
    pushColor(immediate: immediate);
  }

  void setEffect(int value) {
    final target = _targetDevice;
    if (target != null) {
      target.effect = value;
    } else {
      effect = value;
    }
    notifyListeners();
    pushColor(immediate: true);
  }

  void applyPreset({required int amber, int? brightness, int effect = 0}) {
    final target = _targetDevice;
    if (target != null) {
      target.amber = amber.clamp(0, 100);
      if (brightness != null) target.brightness = brightness.clamp(5, 100);
      target.effect = effect;
    } else {
      this.amber = amber.clamp(0, 100);
      if (brightness != null) this.brightness = brightness.clamp(5, 100);
      this.effect = effect;
    }
    notifyListeners();
    pushColor(immediate: true);
  }

  void setFlow(bool on) {
    final target = _targetDevice;
    if (target != null) {
      target.flowOn = on;
    } else {
      flowOn = on;
    }
    _sendToTarget(DriveLightProtocol.flow(on));
    notifyListeners();
  }

  void setTimer(int minutes) =>
      _sendToTarget(DriveLightProtocol.timerMinutes(minutes));

  // ── Saved devices ──────────────────────────────────────────────────────────
  Future<void> forgetDevice(String id) async {
    savedDeviceIds = List.from(savedDeviceIds)..remove(id);
    await DeviceStorage.removeDeviceId(id);
    _scheduleAutoScan();
    notifyListeners();
  }

  // ── Auto-reconnect scan loop ───────────────────────────────────────────────
  // Called whenever a scan ends. If any saved device is still unconnected,
  // schedules a fresh scan 10 s later so we keep trying indefinitely.
  bool get _hasUnconnectedSaved =>
      savedDeviceIds.any((id) => !connected.containsKey(id));

  void _scheduleAutoScan() {
    _autoScanTimer?.cancel();
    _autoScanTimer = null;
    if (!_hasUnconnectedSaved) return;
    _autoScanTimer = Timer(const Duration(seconds: 10), () async {
      if (_hasUnconnectedSaved && !isScanning) await startScan();
    });
  }

  // ── Heartbeat ──────────────────────────────────────────────────────────────
  void _onHeartbeat() {
    if (connected.isEmpty) return;

    // Resend power + colour to every connected device to keep them in sync.
    for (final d in connected.values) {
      if (!d.isReady) continue;
      d.send(DriveLightProtocol.power(d.masterOn));
      d.send(DriveLightProtocol.colorBrightness(
        amber: d.amber, brightness: d.brightness, effect: d.effect,
      ));
    }
    // Also resend the "both" shared state if a sequence isn't running
    // (sequences manage their own output).
    if (activeSequence == null) {
      _broadcast(DriveLightProtocol.power(masterOn));
      _broadcast(DriveLightProtocol.colorBrightness(
        amber: amber, brightness: brightness, effect: effect,
      ));
    }

    // Persist current "both" state so it survives restarts.
    unawaited(DeviceStorage.saveLastState(
      amber: amber,
      brightness: brightness,
      effect: effect,
      masterOn: masterOn,
    ));
  }

  // ── Sequence effect engine ─────────────────────────────────────────────────

  void startSequence(SequenceEffect effect) {
    stopSequence();
    activeSequence = effect;
    _seqStep = 0;
    _runSeqStep();
    _seqTimer = Timer.periodic(_seqInterval(effect), (_) {
      _seqStep++;
      _runSeqStep();
    });
    notifyListeners();
  }

  void stopSequence() {
    _seqTimer?.cancel();
    _seqTimer = null;
    if (activeSequence == null) return;
    activeSequence = null;
    _broadcast(DriveLightProtocol.colorBrightness(
      amber: amber, brightness: brightness, effect: effect,
    ));
    notifyListeners();
  }

  Duration _seqInterval(SequenceEffect e) => switch (e) {
        SequenceEffect.chase   => const Duration(milliseconds: 450),
        SequenceEffect.dance   => const Duration(milliseconds: 350),
        SequenceEffect.breathe => const Duration(milliseconds: 40),
        SequenceEffect.wave    => const Duration(milliseconds: 450),
      };

  void _runSeqStep() {
    final devices = connected.values.toList();
    if (devices.isEmpty) { stopSequence(); return; }
    switch (activeSequence) {
      case SequenceEffect.chase:   _runChase(devices);
      case SequenceEffect.dance:   _runDance(devices);
      case SequenceEffect.breathe: _runBreathe(devices);
      case SequenceEffect.wave:    _runWave(devices);
      case null: break;
    }
  }

  // Chase: hot device strobes (flash amber / flash white alternating each step),
  // cold device goes static dim. Gives a ping-pong strobe feel.
  void _runChase(List<DriveLightDevice> devices) {
    final hot = _seqStep % devices.length;
    final hotEffect = _seqStep.isEven ? 2 : 1; // alternate flash amber / flash white
    for (var i = 0; i < devices.length; i++) {
      final d = devices[i];
      if (!d.isReady) continue;
      d.send(DriveLightProtocol.colorBrightness(
        amber: i == hot ? 85 : 0,
        brightness: i == hot ? 100 : 5,
        effect: i == hot ? hotEffect : 0,
      ));
    }
  }

  // Dance: flash white → flash amber → flash both → pause.
  void _runDance(List<DriveLightDevice> devices) {
    if (devices.length < 2) { stopSequence(); return; }
    final d0 = devices[0];
    final d1 = devices[1];
    // (amber0, bright0, effect0,  amber1, bright1, effect1)
    final (a0, b0, e0, a1, b1, e1) = switch (_seqStep % 4) {
      0 => (0,   100, 1, 0,   5,   0), // d0 flash white,  d1 dim static
      1 => (0,   5,   0, 100, 100, 2), // d0 dim static,   d1 flash amber
      2 => (50,  100, 3, 50,  100, 3), // both flash both  (warm strobe)
      _ => (0,   5,   0, 0,   5,   0), // pause — all dim static
    };
    if (d0.isReady) d0.send(DriveLightProtocol.colorBrightness(amber: a0, brightness: b0, effect: e0));
    if (d1.isReady) d1.send(DriveLightProtocol.colorBrightness(amber: a1, brightness: b1, effect: e1));
  }

  // Breathe: smooth brightness + color ramp (no built-in flash — it would
  // restart the strobe cycle every 40 ms and never complete a flash).
  void _runBreathe(List<DriveLightDevice> devices) {
    const steps = 50;
    final t = _seqStep % (steps * 2);
    final phase = t < steps ? t / steps : 2 - t / steps;
    final eased = _smoothstep(phase);
    final b = (5 + 95 * eased).round();
    final a = (100 * eased).round(); // white at dim → amber at peak
    _broadcast(DriveLightProtocol.colorBrightness(amber: a, brightness: b, effect: 0));
  }

  // Wave: d0 strobes flash white, d1 strobes flash amber — brightness
  // alternates so one is loud while the other is whisper-quiet, then swap.
  void _runWave(List<DriveLightDevice> devices) {
    if (devices.length < 2) { stopSequence(); return; }
    final step = _seqStep % 2;
    final d0 = devices[0];
    final d1 = devices[1];
    final (b0, b1) = step == 0 ? (100, 15) : (15, 100);
    if (d0.isReady) {
      d0.send(DriveLightProtocol.colorBrightness(amber: 0,   brightness: b0, effect: 1)); // flash white
    }
    if (d1.isReady) {
      d1.send(DriveLightProtocol.colorBrightness(amber: 100, brightness: b1, effect: 2)); // flash amber
    }
  }

  // Cubic smoothstep — natural-feeling ease curve without importing dart:math.
  static double _smoothstep(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  @override
  void dispose() {
    _adapterSub?.cancel();
    _scanSub?.cancel();
    _isScanningSub?.cancel();
    _throttle?.cancel();
    _seqTimer?.cancel();
    _heartbeat?.cancel();
    _autoScanTimer?.cancel();
    super.dispose();
  }
}
