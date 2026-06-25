import 'dart:typed_data';

import 'package:drive_light/ble/drive_light_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Command frames', () {
    test('power on/off', () {
      expect(DriveLightProtocol.power(true), [0xDD, 0x23, 0x33]);
      expect(DriveLightProtocol.power(false), [0xDD, 0x24, 0x33]);
    });

    test('color/brightness master command layout', () {
      // Full white at 100% → 56 00 64 64 00 00 AA
      expect(
        DriveLightProtocol.colorBrightness(amber: 0, brightness: 100),
        [0x56, 0x00, 0x64, 0x64, 0x00, 0x00, 0xAA],
      );
      // Full amber at 100% → 56 64 00 64 00 00 AA
      expect(
        DriveLightProtocol.colorBrightness(amber: 100, brightness: 100),
        [0x56, 0x64, 0x00, 0x64, 0x00, 0x00, 0xAA],
      );
      // 50/50 warm → amber + white both 50
      expect(
        DriveLightProtocol.colorBrightness(amber: 50, brightness: 80),
        [0x56, 0x32, 0x32, 0x50, 0x00, 0x00, 0xAA],
      );
    });

    test('brightness is floored at 5 like the firmware', () {
      final f = DriveLightProtocol.colorBrightness(amber: 0, brightness: 1);
      expect(f[3], 5);
    });

    test('flow toggle', () {
      expect(DriveLightProtocol.flow(true), [0x01, 0xF0, 0x32, 0x01, 0x00, 0x18]);
      expect(DriveLightProtocol.flow(false), [0x01, 0x0F, 0x32, 0x01, 0x00, 0x18]);
    });

    test('timer encodes minutes one digit per byte', () {
      expect(DriveLightProtocol.timerMinutes(125),
          [0xCF, 0x00, 0x01, 0x02, 0x05, 0xFC]);
      expect(DriveLightProtocol.timerMinutes(7),
          [0xCF, 0x00, 0x00, 0x00, 0x07, 0xFC]);
    });

    test('post-handshake status queries', () {
      expect(DriveLightProtocol.queryState(), [0xEF, 0x01, 0x77]);
      expect(DriveLightProtocol.queryExtra(), [0xC5, 0xF0, 0x5C]);
    });
  });

  group('Handshake', () {
    test('frame is FB <nonce> FA', () {
      final nonce = Uint8List.fromList(List.filled(16, 0x11));
      final f = DriveLightProtocol.handshakeFrame(nonce);
      expect(f.length, 18);
      expect(f.first, 0xFB);
      expect(f.last, 0xFA);
      expect(f.sublist(1, 17), nonce);
    });

    test('nonce bytes are within 1..90', () {
      for (var i = 0; i < 200; i++) {
        for (final b in DriveLightProtocol.newNonce()) {
          expect(b, inInclusiveRange(1, 90));
        }
      }
    });

    test('AES round-trip verifies a synthetic reply', () {
      final nonce = DriveLightProtocol.newNonce();
      final enc = DriveLightProtocol.aesEcbEncryptBlock(nonce);
      final reply = Uint8List(18)
        ..[0] = 0xF9
        ..setRange(1, 17, enc)
        ..[17] = 0xF8;
      expect(DriveLightProtocol.verifyHandshake(nonce, reply), isTrue);
    });

    test('rejects a wrong reply', () {
      final nonce = DriveLightProtocol.newNonce();
      final reply = Uint8List(18)
        ..[0] = 0xF9
        ..[17] = 0xF8; // body all zeros
      expect(DriveLightProtocol.verifyHandshake(nonce, reply), isFalse);
    });

    test('AES is deterministic for a known vector', () {
      final block = Uint8List.fromList(List.generate(16, (i) => i + 1));
      final a = DriveLightProtocol.aesEcbEncryptBlock(block);
      final b = DriveLightProtocol.aesEcbEncryptBlock(block);
      expect(a, b);
      expect(a.length, 16);
    });
  });

  group('Notification parsing', () {
    test('power-state frame', () {
      expect(DriveLightProtocol.parsePowerState([0x66, 0x00, 0x23]), isTrue);
      expect(DriveLightProtocol.parsePowerState([0x66, 0x00, 0x24]), isFalse);
      expect(DriveLightProtocol.parsePowerState([0x70, 0xF0]), isNull);
    });

    test('password-required frame', () {
      final yes = List<int>.filled(12, 0)
        ..[0] = 0x2F
        ..[8] = 1;
      expect(DriveLightProtocol.parsePasswordRequired(yes), isTrue);
    });
  });
}
