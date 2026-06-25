# Drive Light (Flutter)

A Flutter controller for **QStar~ car headlight / DRL strips** — a drop-in
replacement for the original `Drive_Light.apk` that wouldn't install on your
Android head unit.

It talks to the same BLE hardware with the exact same byte protocol
(reverse-engineered from the APK — see [`PROTOCOL.md`](PROTOCOL.md)), so the
results are identical: power, the white↔amber blend, brightness, effects, a
flow/animation toggle, and an auto-off timer.

| | |
|---|---|
| **BLE** | `flutter_blue_plus` (cross-platform; works on head units, phones, iOS) |
| **Handshake** | `pointycastle` (AES-128/ECB challenge-response) |
| **Permissions** | `permission_handler` |
| **State** | a single `ChangeNotifier` + `ListenableBuilder` (no extra deps) |

---

## Project layout

```
lib/
  main.dart                       app entry
  theme.dart                      dark "dashboard at night" theme
  ble/
    drive_light_protocol.dart     all command bytes + AES handshake (pure Dart)
    ble_manager.dart              scan / connect / broadcast commands
  models/
    light_device.dart            one connected light (handshake, notify, write)
  ui/
    scan_screen.dart             find & connect lights
    control_screen.dart          the control surface
    widgets/
      headlight_preview.dart     live DRL preview (the signature element)
      section_card.dart          card + gradient slider
test/
  protocol_test.dart             verifies every command frame + the AES handshake
PROTOCOL.md                       the reverse-engineered spec
```

---

## Build & run

You have only the Dart sources here, so generate the platform folders once,
then run:

```bash
# 1. Scaffold android/ (and ios/ if you want) without touching lib/ or pubspec.
flutter create --platforms=android .

# 2. Make sure the BLE permissions are present. A ready-made manifest is included
#    at android/app/src/main/AndroidManifest.xml — keep it (or copy its
#    <uses-permission> block into the one flutter create generates).

# 3. Dependencies + run on your connected head unit / device.
flutter pub get
flutter run
```

Run the protocol tests (no device needed):

```bash
flutter test
```

---

## Using it

1. Power on the lights and open the app — it auto-scans for `QStar~` devices.
2. Tap **Connect**. The app runs the handshake; the tile shows **Ready**.
3. On the control screen:
   * **Lights** — master on/off.
   * **Color blend** — slide between cool white and amber.
   * **Brightness** — 5–100 %.
   * **Quick presets** — white / amber / warm at 100/75/50 %, plus blend chips.
   * **Effect** — static, or one of the device's three strobe modes
     (flash white / flash amber / flash both).
   * **Flow** — the animation/demo toggle.
   * **Timer** — auto-off after a delay.

Commands broadcast to every connected light at once (up to 4), exactly like the
original app.

---

## Notes for Android head units

* Head units running **Android ≤ 11** need **location permission** granted for
  BLE scanning to return any results — the app requests it, but if your unit has
  a quirky permission UI, grant Location manually in Settings.
* A few head units expose only Classic Bluetooth, not BLE. These lights are
  **BLE only**; if the unit genuinely lacks BLE, no app (including the original)
  can drive them. Most modern units are fine.
* If a connect succeeds but controls do nothing, set
  `FlutterBluePlus.setLogLevel(LogLevel.verbose)` in `main.dart` and watch the
  GATT log — some clones report the write characteristic as write-without-
  response only; the app already auto-detects this.

---

## Legal

Built to interoperate with BLE hardware you own. The protocol was recovered by
static analysis of the APK you provided. No original code or assets are reused.
