import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Low-level protocol for the "Drive Light" / QStar~ headlight controllers.
///
/// This is a clean-room reimplementation of the byte protocol used by the
/// original `com.dl.drivelight` Android app (internal package `com.fl.light`),
/// which drove the lights through a small BLE module.
///
/// ── GATT layout ───────────────────────────────────────────────────────────
///   • Device name contains:  "QStar~"
///   • WRITE   → service ffd5, characteristic ffd9   (commands go here)
///   • NOTIFY  → service ffd0, characteristic ffd4   (status comes back here)
///
/// ── Connect handshake (challenge / response) ──────────────────────────────
///   On every connection the app proves the module is genuine:
///     1. Generate a 16-byte nonce (each byte random in 1..90).
///     2. Send  FB <nonce[0..15]> FA   (18 bytes) to the WRITE characteristic.
///     3. The module replies on NOTIFY with  F9 <AES_ECB(nonce)> F8  (18 bytes).
///     4. The app encrypts the same nonce locally and compares. Match = ok.
///   The AES key is embedded in the firmware/app (see [aesKey]).
///
/// All control commands below are written verbatim (NOT encrypted).
class DriveLightProtocol {
  DriveLightProtocol._();

  // ── GATT UUIDs ────────────────────────────────────────────────────────────
  static const String nameFilter = 'QStar~';

  static const String writeServiceUuid = '0000ffd5-0000-1000-8000-00805f9b34fb';
  static const String writeCharUuid = '0000ffd9-0000-1000-8000-00805f9b34fb';
  static const String notifyServiceUuid = '0000ffd0-0000-1000-8000-00805f9b34fb';
  static const String notifyCharUuid = '0000ffd4-0000-1000-8000-00805f9b34fb';

  /// Short forms, handy because some BLE stacks report 16-bit UUIDs.
  static const String writeServiceShort = 'ffd5';
  static const String writeCharShort = 'ffd9';
  static const String notifyServiceShort = 'ffd0';
  static const String notifyCharShort = 'ffd4';

  /// The app limits itself to 4 simultaneous light connections.
  static const int maxConnections = 4;

  /// Streaming color/brightness writes were throttled to ~50 ms in the
  /// original app so dragging a slider wouldn't flood the BLE link.
  static const Duration streamThrottle = Duration(milliseconds: 50);

  // ── Handshake AES key (16 bytes) ─────────────────────────────────────────
  // Bytes as they appear in the firmware, expressed unsigned.
  static final Uint8List aesKey = Uint8List.fromList(const [
    0xD0, 0xF9, 0xF4, 0x8C, 0x59, 0xA2, 0x69, 0x1D, //
    0x20, 0x53, 0xCB, 0xDA, 0x80, 0x84, 0x43, 0x93,
  ]);

  static final Random _rng = Random.secure();

  // ── Handshake ─────────────────────────────────────────────────────────────

  /// Generates a fresh 16-byte nonce (each byte in 1..90, matching the app).
  static Uint8List newNonce() {
    return Uint8List.fromList(
      List<int>.generate(16, (_) => _rng.nextInt(90) + 1),
    );
  }

  /// The handshake frame to send: `FB <nonce> FA`.
  static Uint8List handshakeFrame(Uint8List nonce) {
    assert(nonce.length == 16);
    final out = Uint8List(18);
    out[0] = 0xFB;
    out.setRange(1, 17, nonce);
    out[17] = 0xFA;
    return out;
  }

  /// Single-block AES-128/ECB/NoPadding encryption (the device's transform).
  static Uint8List aesEcbEncryptBlock(Uint8List block16) {
    assert(block16.length == 16);
    final cipher = ECBBlockCipher(AESEngine())
      ..init(true, KeyParameter(aesKey));
    final out = Uint8List(16);
    cipher.processBlock(block16, 0, out, 0);
    return out;
  }

  /// True if [frame] is a valid handshake reply (`F9 <AES(nonce)> F8`) for
  /// the nonce we sent.
  static bool isHandshakeReply(List<int> frame) =>
      frame.length == 18 && frame[0] == 0xF9 && frame[17] == 0xF8;

  /// Verifies a handshake reply against the nonce we generated.
  static bool verifyHandshake(Uint8List nonce, List<int> reply) {
    if (!isHandshakeReply(reply)) return false;
    final expected = aesEcbEncryptBlock(nonce);
    for (var i = 0; i < 16; i++) {
      if (expected[i] != (reply[i + 1] & 0xFF)) return false;
    }
    return true;
  }

  /// Status queries the app fires right after a successful handshake.
  static Uint8List queryState() => Uint8List.fromList(const [0xEF, 0x01, 0x77]);
  static Uint8List queryExtra() => Uint8List.fromList(const [0xC5, 0xF0, 0x5C]);

  // ── Control commands ──────────────────────────────────────────────────────

  /// Power the strip on/off.
  ///   on  → DD 23 33
  ///   off → DD 24 33
  static Uint8List power(bool on) =>
      Uint8List.fromList([0xDD, on ? 0x23 : 0x24, 0x33]);

  /// The single master command that sets the White/Amber blend, the
  /// brightness, and the lighting effect.
  ///
  ///   56 [amber] [white] [brightness] [effect] 00 AA
  ///
  /// • [amber] 0..100  weight of the amber/yellow channel
  /// • white is the complement (100 - amber) and is sent automatically
  /// • [brightness] 0..100, clamped to a minimum of 5 (as the firmware does)
  /// • [effect] lighting mode (4th byte of the command):
  ///     0 = static,
  ///     1 = flash white,
  ///     2 = flash amber,
  ///     3 = flash both (warm/dual strobe).
  ///   Blend + brightness are kept; the firmware uses this byte to pick the
  ///   strobe pattern. (In the original app these were the "custom" cell in
  ///   each White/Amber/Warm color row — assets flash_w / flash_y / flash_yy.)
  static Uint8List colorBrightness({
    required int amber,
    required int brightness,
    int effect = 0,
  }) {
    final a = amber.clamp(0, 100);
    final w = 100 - a;
    final b = brightness.clamp(5, 100); // firmware floors speed/brightness at 5
    return Uint8List.fromList([0x56, a, w, b, effect & 0xFF, 0x00, 0xAA]);
  }

  /// The "flow / animation" toggle (master demo mode).
  ///   on  → 01 F0 32 01 00 18
  ///   off → 01 0F 32 01 00 18
  static Uint8List flow(bool on) =>
      Uint8List.fromList([0x01, on ? 0xF0 : 0x0F, 0x32, 0x01, 0x00, 0x18]);

  /// Countdown timer in minutes, encoded one decimal digit per byte.
  ///   CF d1000 d100 d10 d1 FC   (e.g. 125 → CF 00 01 02 05 FC)
  static Uint8List timerMinutes(int minutes) {
    final m = minutes.clamp(0, 9999);
    return Uint8List.fromList([
      0xCF,
      m ~/ 1000,
      (m % 1000) ~/ 100,
      (m % 100) ~/ 10,
      m % 10,
      0xFC,
    ]);
  }

  /// Optional device-level password enable/disable frame.
  ///   F2 00 00 00 00 00 00 00 [enabled] 00 00 2F
  static Uint8List setPasswordEnabled(bool enabled) => Uint8List.fromList(
        [0xF2, 0, 0, 0, 0, 0, 0, 0, enabled ? 1 : 0, 0, 0, 0x2F],
      );

  // ── Notification parsing ──────────────────────────────────────────────────

  /// Interprets the on/off state reported by the device in a `66 ..` frame.
  /// Returns true(on)/false(off)/null(not a power-state frame).
  static bool? parsePowerState(List<int> frame) {
    if (frame.isEmpty || frame[0] != 0x66 || frame.length < 3) return null;
    if (frame[2] == 0x23) return true;
    if (frame[2] == 0x24) return false;
    return null;
  }

  /// Whether a `2F ..` frame reports that the device requires a password.
  static bool? parsePasswordRequired(List<int> frame) {
    if (frame.length != 12 || frame[0] != 0x2F) return null;
    return frame[8] == 1;
  }
}
