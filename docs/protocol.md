# HUAWEI GoPlay Protocol Specification (Reverse-Engineered & Live-Verified)

> Sources:
> - Static disassembly & resource extraction of `HUAWEI GoPlay_13.0.5.185.exe` (`HUAWEI GoPlay.exe`, `evsBleCommunit.dll`, `Driver/*.inf`, `DefaultData/*`)
> - Live USB HID verification on macOS against `HUAWEI Mouse CD28` (`VID 0x12D1`, `PID 0x10DD`, Firmware `CD28S 1.0.0.97`)
> - Live BLE GATT verification on macOS against `HUAWEI Mouse CD28-80` (`7060C04A-1C61-968C-1840-535522CF426D`, Firmware `CD28 1.0.0.97`)

---

## 1. Supported Hardware & USB Identifiers

| Model Code | Product Name | Connection / Mode | USB VID | USB PID | Control Report ID |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `CD28` / `CD28S` | 华为星跃鼠标 GT（专业版 / 竞技版） | Wired USB | `0x12D1` | `0x10DA`, `0x10DC` | `0x04` (`UsagePage 0xFFB0`) |
| `CD28` / `CD28S` | 华为星跃鼠标 GT（专业版 / 竞技版） | NearLink (星闪) Dongle | `0x12D1` | `0x10DB`, `0x10DD` | `0x05` (`UsagePage 0xFFB3`) |
| `CD28` / `CD28S` | 华为星跃鼠标 GT（专业版 / 竞技版） | Bluetooth LE (GATT) | — | — | `0x04` (wrapped with `0x2E` prefix) |

- Firmware / OTA tools (`Mouse_USB_OTA_DA/DC.exe`, `Dongle_Mouse_OTA_DB/DD.exe`) target HiSilicon NearLink chips (`BS20_P2`, `BS21_P2E`, `BS22_P2`, `BS26_P2`).
- `Driver/VkmHid_310A.sys` (`VID_6666&PID_310A`) is only a Windows virtual keyboard/mouse driver for software-side macro injection (`DrvInDll.dll`), not a hardware driver for the mouse.

### macOS `IOUSBHostInterface@1` HID Collections

- `IOUSBHostInterface@0`: Standard pointer/mouse (`UsagePage 0x01, Usage 0x02`, `MaxInputReportSize = 7`, `MaxOutputReportSize = 0`).
- `IOUSBHostInterface@1`: Composite HID device (`MaxInputReportSize = 64`, `MaxOutputReportSize = 64`, `MaxFeatureReportSize = 1`) carrying Keyboard (`0x01/0x06`, Report ID `0x01`), Consumer (`0x0C`, ID `0x02`), System (`0x01/0x80`, ID `0x03`), and vendor collections (`0xFFB0`–`0xFFB4`, Report IDs `0x04`/`0x05`/`0x06`/`0x08`/`0x09`).
- **macOS TCC Note**: Because `Interface 1` declares a Keyboard collection, macOS requires **Input Monitoring** (`kIOHIDRequestTypeListenEvent`) for user-space access. Always open with `kIOHIDOptionsTypeNone` (non-seizing).

---

## 2. 64-Byte HID Frame Format

Both outgoing (`Output`) and incoming (`Input`) control reports are 64 bytes (`buf[0..63]`):

| Byte Offset | Size | Field | Description |
| :--- | :--- | :--- | :--- |
| `0` | 1 | `reportId` | `0x04` (Wired) or `0x05` (NearLink Dongle) |
| `1..2` | 2 | `checksum` | Little-endian `uint16`: `sum(buf[3..63]) & 0xFFFF` (`0x0000` on `cmd 0xF9` request) |
| `3` | 1 | `cmd` | Command opcode |
| `4` | 1 | `length` | Data chunk length (max `0x38` = 56 bytes) |
| `5..6` | 2 | `addr` | Little-endian `uint16` address / offset |
| `7` | 1 | `status` | `0x00` on request; on response `0xFF` (`-0x66`) or `0xFE` (`-0x67`) indicates error |
| `8..63` | 56 | `payload` | Command payload (zero-padded) |

### Response Validation (`0x4f0e00` / `0x4f2816`)
1. `recv[0] == expectedReportId`
2. `recv[3] == sentCmd` (mismatch -> `HID_CMD_STATUS_INVALID_DATA`)
3. `recv[7] != 0xFF && recv[7] != 0xFE`

---

## 3. Verified Commands & Live Captures

| Opcode | Name | Request | Live Verified Response (`CD28S 1.0.0.97`, `PID 0x10DD`) |
| :--- | :--- | :--- | :--- |
| `0xAA` | Dongle Mouse Online Ping (`0x4ef410`) | `05 AA 00 AA 00 00 00 00 ...` | `05 00 00 AA 00 00 00 00 FF ...` (`recv[8] == 0xFF`: awake/connected; `0x00`: asleep) |
| `0x1A` | Battery & Power State (`0x4f04b0`, `0x50b1a0`) | `05 20 00 1A 06 00 00 00 ...` | `05 20 00 1A 06 00 00 00 55 00 ...` (`recv[8] = 0x55 = 85%`, `recv[9] = 0` discharging) |
| `0xF9` | Firmware Version (`0x4ef6d0`, `0x50b570`) | `05 00 00 F9 00 00 00 00 ...` | `05 00 00 F9 43 44 32 38 53 20 31 2E 30 2E 30 2E 39 37 ...` (`"CD28S 1.0.0.97"`) |
| `0x03` | Device Basic Info (`0x4ef820`) | `len=0x1B, addr=0x0000` | `recv[8..34]` = 27-byte device info block |
| `0x05` | Read Profile Block (`0x4f0b40`, `0x518635`) | `len=0x38, addr=0x0000` (active slot) or `addr=(index << 7)` | `05 20 00 05 38 00 01 00 02 00 03 01 00 01 00 B4 FF 1E 01 03 03 01 ...` (56-byte block at `recv[8..63]`) |
| `0x01` | Begin Config Write (`0x4f3d30`) | `len=0x00, addr=0x0000` | Starts configuration write transaction |
| `0x06` | Write Profile Block (`0x4f3590`) | `len=0x38, addr=0x0000` and `addr=(index << 7)`, payload = 56-byte block | Writes shadow & slot profile block |
| `0x02` | End Config / Apply (`0x4f3050`) | `len=0x00, addr=0x0000` | Commits written configuration |
| `0x07` | Read Default Key Table (`0x4efb20`) | `len=chunkLen`, `addr=byteOffset` | Factory 3-byte key codes starting at `recv[8]` |
| `0x08` | Read Profile Key Table (`0x4f0850`) | `len=chunkLen+2`, `addr=(profileIndex << 8) + byteOffset` | `recv[8..9]` = 2-byte header; 3-byte key codes begin at `recv[10]` |
| `0x09` | Write Profile Key Table (`0x4f32a0`) | `len=chunkLen`, `addr=(profileIndex << 8) + byteOffset`, inside `0x01`/`0x02` tx | Writes 3-byte key assignments (chunked up to 56 bytes) |
| `0x15` | Write Onboard Macros (`0x4f3840`) | `len=chunkLen`, `addr=byteOffset`, inside `0x01`/`0x02` tx | Writes `0x55AA` macro binary blob (max 4096 bytes) |

---

## 4. 56-Byte Profile Block Layout (`cmd 0x05` / `cmd 0x06`)

Verified from `0x518635..0x518be6`, `0x49b880..0x49bf50`, `0x50aa41..0x50ab00`, and `0x528d50..0x5291a0`:

| Offset (0..55) | Size | Field | Notes |
| :--- | :--- | :--- | :--- |
| `0` | 1 | `profileIndex` | `0..4` (Profile 1..5) |
| `1..8` | 8 | LED / light fields | e.g. `00 03 01 00 01 00 B4 FF` (`[6..8]` = RGB `(0, 180, 255)`) |
| `9..10` | 2 | System / sleep misc | `1E 01` on live device; preserved verbatim on write |
| `11` | 1 | `pollingRateIndex` | `0`=125 Hz, `1`=250 Hz, `2`=500 Hz, `3`=1000 Hz, `4`=2000 Hz, `5`=4000 Hz, `6`=8000 Hz (wired) |
| `12` | 1 | `activeDpiStage` | `0..3` |
| `13` | 1 | `lod` (Static Height) | `0`=Low (低), `1`=Middle (中), `2`=High (高) |
| `14..49` | 36 | `dpiStages[0..3]` | 4 stages × 9 bytes each (see below) |
| `50` | 1 | `sniperKeyIndex` | Sniper DPI hold button index (`2` Middle, `3` Forward, `4` Back, `5` None) |
| `51..54` | 4 | `sniperDpiRaw` | Dual little-endian `uint16` encoding the Sniper lock DPI (defaults to `900` when `0`) |
| `55` | 1 | Trailing hardware field | Preserved verbatim on write |

### Fixed CD28 / CD28S DPI Indicator Colors
Static inspection of `CD28_mousedevice.xml` and `DPIControlUI/dpi_{red,yellow,blue,purple}.png` confirms CD28 / CD28S hardware uses fixed per-stage indicator LEDs:
- Stage 1: `#E53D24` (`红光`)
- Stage 2: `#00CC92` (`绿光`)
- Stage 3: `#48ADDD` (`蓝光`)
- Stage 4: `#FFFFFF` (`白光`)

### 9-Byte DPI Stage Layout (`off = 14 + stageIndex * 9`)

| Offset | Size | Field | Encoding |
| :--- | :--- | :--- | :--- |
| `0` | 1 | `enabled` | `0` = disabled, `1` = enabled (at least 1 stage must remain enabled) |
| `1` | 1 | `xyIndependent` | `0` = X/Y linked, `1` = X/Y independent |
| `2..3` | 2 | `rawDpiX` | Little-endian `uint16` |
| `4..5` | 2 | `rawDpiY` | Little-endian `uint16` |
| `6` | 1 | `colorR` | `0..255` |
| `7` | 1 | `colorG` | `0..255` |
| `8` | 1 | `colorB` | `0..255` |

### DPI Value Encoding (`0x50aacf..0x50aafa`, PAW3950 / standard non-3325 sensor)
- **Decode**: `dpi = (rawDpi + 1) * 50` (e.g., `7 -> 400`, `15 -> 800`, `31 -> 1600`, `63 -> 3200`, `599 -> 30000`).
- **Encode**: Clamp `dpi` to `100...30000`, round to nearest multiple of `50`, then `rawDpi = (rounded / 50) - 1` (`1...599`).

### Write Profile Transaction (`0x528fc0..0x5291a0`)
1. (Dongle only) `cmd 0xAA` — verify mouse awake (`recv[8] == 0xFF`).
2. `cmd 0x01` (`len=0, addr=0`) — begin config write.
3. `cmd 0x06` (`len=0x38, addr=0x0000`, 56-byte profile) — write active shadow slot.
4. If `profileIndex > 0`, `cmd 0x06` (`len=0x38, addr=profileIndex << 7`, 56-byte profile) — write dedicated profile slot.
5. Sleep `5 ms`, then `cmd 0x02` (`len=0, addr=0`) — commit config.

---

## 5. Key Assignment & Macro Binary Layout (`cmd 0x07` / `0x08` / `0x09` / `0x15`)

- Key counts (`5...16`) are reported in `deviceInfo[5]` from `cmd 0x03`; factory slots are matched via `cmd 0x07`, keeping non-mapped slots (such as bottom DPI cycle `13 03 00`) intact.
- Each logical button maps to a 3-byte code:
  - Mouse actions: `10 01 00` (Left Click), `10 02 00` (Right), `10 04 00` (Middle), `10 08 00` (Back), `10 10 00` (Forward), `14 32 02` (Double Click), Scroll Up/Down/Left/Right (`12 01 00` / `12 FF FF` / `11 FF FF` / `11 FF 01`).
  - DPI controls: `13 01 00` (DPI+), `13 02 00` (DPI-), `13 03 00` (DPI Cycle), `13 04 00` (Default DPI).
  - System / Device / Media: `A0 02 00` (Onboard Profile Cycle), `E0 00 00` (Double-Key Mode), `A0 00 00` (Disabled), `30 <usage> 00` (Media controls).
  - Keyboard / Shortcut: `20 <modMask> <hidUsage>` (standard USB HID modifier mask + usage ID).
  - Sniper DPI Lock: `F0 <rawL> <rawH>` (linked with `sniperKeyIndex` / `sniperDpi` in profile bytes `50..54`).
  - Hardware Macro: `70 <macroIndex> <playMode>` (`0`=Once, `1`=Repeat while held, `2`=Toggle).
- **Macro Blob (`cmd 0x15`, `addr=0x0000`, max 4096 bytes)**:
  - 16-byte header: `AA 55 <totalSize LE16> <macroCount LE16>` (zero-padded to 16 bytes), followed by `macroCount` × 2-byte little-endian offsets.
  - Each macro starts with a 4-byte header (`<actionCount LE16> 00 00`) followed by 4-byte actions: `[delayMsL, delayMsH, (kind & 0x7F) | (isDown ? 0x80 : 0), code]`, where `kind` is `0x01` (mouse button), `0x09` (modifier bitmask), or `0x0A` (USB HID key usage).

---

## 6. Unsolicited Hardware Sync Reports (`Report ID 0x02` / `0x03`)

When physical mouse buttons are pressed or power/link state changes, the firmware pushes 3-byte unsolicited Input Reports on `IOUSBHostInterface@1`:

- **Report ID `0x02`** (`cmdWord = (bytes[2] << 8) | bytes[1]`):
  - `0x0401` / `0x0402`: Physical DPI+ / DPI- button pressed (triggers ~50 ms debounced `cmd 0x05` read).
  - `0x0403`, `0x0500..0x05FF`, `0x0A00..0x0AFF`: Onboard profile/mode button pressed.
  - `high == 0x10`: Direct active profile update (`low & 0x0F`).
  - `high == 0x11`: Direct active profile (`low & 0x0F`) and DPI stage (`(low >> 4) & 0x0F`).
  - `high & 0x80 != 0`: Direct profile (`high & 0x0F`) and optional DPI stage (`((high & 0x70) >> 4) == 2 && (low & 0x80) == 0` -> `low & 0x7F`).
  - `0x0700..0x0764`: Battery percentage (`cmdWord - 0x0700`).
  - `0x0D00..0x0DFF`: Power/charging state (`cmdWord - 0x0D00`).
  - `low == 0x0C` with `high` in `{0x00, 0x01, 0xFF}`: Dongle link / wake status (`high != 0`).
- **Report ID `0x03`**: `bytes[2] == 0x0D` carries power state in `bytes[1]`; `bytes[2] == 0x08` carries dongle wake link (`bytes[1] == 0xFF`) over HID or charging state (`0xFF` = charging, `0x00` = discharging) over BLE; `bytes[2] == 0x04` carries DPI/profile button press (`0x01/0x02` = DPI, `0x03` = profile); `bytes[2] == 0x05` carries active profile; `bytes[2] == 0x07` carries battery percentage (`0..100`).

---

## 7. Bluetooth LE (BLE GATT) Transport (`evsBleCommunit.dll` / `HUAWEI GoPlay.exe`)

Reverse-engineered from `evsBleCommunit.dll` (`.rdata` `0x10024fb4..0x10024fe3`, `0x10012470`, `0x100140d0`, `0x100147f0`, `0x10016fc0`) and `HUAWEI GoPlay.exe` (`0x4f4561`, `0x4f14e0`, `0x5085ec..0x5089c5`):

### Vendor GATT UUIDs
- **Service UUID**: `7060C04A-1C61-968C-1840-535522CF426D` (reversed-order fallback: `6D42CF22-5553-4018-968C-1C617060C04A`)
- **TX Characteristic** (Write Without Response when MTU permits): `7060C14A-1C61-968C-1840-535522CF426D`
- **RX Characteristic** (Notify): `7060C24A-1C61-968C-1840-535522CF426D`
- **Optional Fallbacks**: Standard HID Service (`0x1812`) for enumerating macOS system-paired BLE mice, and Battery Service (`0x180F` / `0x2A19`) as battery fallback.

### Session Handshake & Framing
1. Subscribe to RX notifications (`setNotifyValue(true)`).
2. Write 2-byte enable handshake `[0x01, 0x00]` to TX (`TestDeviceIsConnected`).
3. Optional StdMbb (`0x2C`) firmware version query: write `[0x2C, 0x06, 0x01]` to TX; RX replies `[0x2C, ..., <null-terminated ASCII version at bytes[4...]>]`.
4. **Mouse Commands (`0x2E` BleMouse prefix)**:
   - Prepend `0x2E` to the standard 64-byte GoPlay command frame (total 65 bytes), using **`reportId = 0x04`** (`HUAWEI GoPlay.exe 0x4f4561`).
   - Command `0xAA` (Dongle online ping) is **not** sent over BLE (`0x4f14e0`).
   - Response matching strips the leading `0x2E` and matches a 64-byte frame on bytes `[0, 3, 5, 6]` (for `cmd 0xF9`, bytes `[0, 3]` since `[4..17]` carry the ASCII firmware string).
   - Commit delay before `cmd 0x02` is `15 ms` (`configCommitDelaySeconds`) for BLE reliability.
5. **Async Synchro Notifications**: RX frames starting with `0x2E 0x03 <val> <tag>` notify DPI switches (`tag=0x04`), active profile (`tag=0x05`), battery percentage (`tag=0x07`), charging state (`tag=0x08`: `0xFF` charging / `0x00` discharging), and power state (`tag=0x0D`).
6. **Model Identification**: `CD28` Pro firmware can report `"CD28S 1.0.0.97"`, so BLE advertised name (`HUAWEI Mouse CD28-...` vs `CD28S`) takes priority over the firmware string.
7. **macOS Permissions**: BLE GATT uses `CoreBluetooth` (`NSBluetoothAlwaysUsageDescription`) and does **not** require macOS Input Monitoring (`kIOHIDRequestTypeListenEvent`).
