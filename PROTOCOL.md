# Drive Light — reverse-engineered BLE protocol

This documents the byte protocol used by the original `Drive_Light.apk`
(`com.dl.drivelight`, internal package `com.fl.light`) to control "QStar~"
car daytime-running-light (DRL) strips. The Flutter app in this repo is a
clean reimplementation of it.

The original app used the **FastBle** library (`com.clj.fastble`) for BLE and
shipped its logic in a single `classes.dex` (no native `.so`).

---

## 1. Transport (BLE / GATT)

| Purpose | Service UUID | Characteristic UUID |
|---------|--------------|---------------------|
| **Write** (commands → device) | `0000ffd5-0000-1000-8000-00805f9b34fb` | `0000ffd9-0000-1000-8000-00805f9b34fb` |
| **Notify** (status → app) | `0000ffd0-0000-1000-8000-00805f9b34fb` | `0000ffd4-0000-1000-8000-00805f9b34fb` |

* Devices are matched by **advertised name containing `QStar~`**.
* Notifications are enabled by writing the standard CCCD `0x2902`.
* The app caps itself at **4 simultaneous connections** and broadcasts each
  command to all of them.

---

## 2. Connect handshake (challenge / response, AES)

On every connection the app proves the module is genuine before it will send
control commands:

1. Generate a 16-byte **nonce** — each byte random in `1..90`.
2. Send `FB <nonce[0..15]> FA` (18 bytes) to the **write** characteristic.
   Resent every 1 s, up to 3 times, until a reply arrives.
3. The module replies on **notify** with `F9 <AES_ECB(nonce)> F8` (18 bytes).
4. The app computes `AES_ECB(nonce)` locally and compares. Match ⇒ genuine.
   (The original disconnects on mismatch; this app logs and continues, to
   tolerate firmware variants.)

**Cipher:** AES-128, **ECB**, **NoPadding**, single 16-byte block.

**Key (16 bytes):**

```
D0 F9 F4 8C 59 A2 69 1D 20 53 CB DA 80 84 43 93
```

Right after a successful handshake the app sends two status queries:

```
EF 01 77      (request current on/off + settings → device answers with 66 ..)
C5 F0 5C      (secondary query)
```

> All **control** commands below are written **verbatim** — they are *not*
> encrypted. Only the handshake uses AES.

---

## 3. Control commands (write characteristic)

### Power
```
DD 23 33      ON
DD 24 33      OFF
```

### Color blend + brightness — the one master command
```
56 [amber] [white] [brightness] [effect] 00 AA
```
* `amber`  `0..100` — weight of the amber/yellow channel.
* `white`  `100 - amber` — sent automatically (the two crossfade).
* `brightness` `5..100` — firmware floors it at **5**.
* `effect` lighting mode (4th byte). Recovered from the original app's
  per-row "custom" buttons (assets `flash_w` / `flash_y` / `flash_yy`):
  * `0` = static
  * `1` = flash **white** (strobe the white channel)
  * `2` = flash **amber** (strobe the amber channel)
  * `3` = flash **both** (warm / dual-channel strobe, hazard-style)

  The blend + brightness bytes are still sent; the firmware uses this byte to
  select the strobe pattern.

The device is a **two-color strip: cool white `#FFFFFF` ↔ amber `#FEDD08`**
(a 50/50 blend is the warm `#FFF2A3`). In the original UI:

* the "color rows" set `amber` to 0 (white), 100 (amber) or 50 (warm) and use
  the tapped value (100/75/50) as `brightness`;
* the "scene/mode" presets just pick different `amber` ratios:
  `{0, 67, 100, 82}` and `{20, 33, 0, 50}`.

### Flow / animation toggle
```
01 F0 32 01 00 18      ON
01 0F 32 01 00 18      OFF
```

### Auto-off timer (minutes, one decimal digit per byte)
```
CF d1000 d100 d10 d1 FC      e.g. 125 → CF 00 01 02 05 FC
```

### Optional device password enable/disable
```
F2 00 00 00 00 00 00 00 [enabled?1:0] 00 00 2F
```

> **Throttling:** streaming `56` writes (slider drags) were rate-limited to
> ~**50 ms** in the original, to avoid flooding the BLE link. This app does the
> same.

---

## 4. Notifications (notify characteristic → app)

| Frame | Meaning |
|-------|---------|
| `F9 … F8` (18 B) | Handshake reply (`AES(nonce)`) — verify. |
| `66 .. 23 …` | Status: lights **ON**. |
| `66 .. 24 …` | Status: lights **OFF**. |
| `2F …` (12 B), byte[8]=1 | Device requires a password. |
| `70 F0 …` | Mode confirmation. |
| `A0 ..`, `B0 ..` | Various status/result codes. |
| 8-byte frames keyed by `"2Rr4Tt"` | Stored slot/scene readback. |

---

## 5. Permissions

* **Android 12+:** `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`.
* **Android ≤ 11:** `BLUETOOTH`, `BLUETOOTH_ADMIN`, `ACCESS_FINE_LOCATION`
  (location is required to do a BLE scan on older Android).

---

*Derived by static analysis of the APK (androguard decompilation) for the
purpose of building an interoperable controller for hardware the user owns.*
