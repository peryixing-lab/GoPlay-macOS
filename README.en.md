<p align="center">
  <img src="./docs/banner.png" alt="GoPlay-macOS" width="100%" />
</p>

<h1 align="center">GoPlay-macOS</h1>

<p align="center">
  <strong>Zero-Dependency Native Controller, Menu Bar Utility, and CLI for Huawei NearLink Mouse (CD28 / CD28S) on macOS</strong>
</p>

<p align="center">
  <a href="./README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <a href="https://github.com/peryixing-lab/GoPlay-macOS/releases/latest"><img src="https://img.shields.io/github/v/release/peryixing-lab/GoPlay-macOS?style=flat-square&label=Release&color=6D28D9" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20Universal-111111?style=flat-square" alt="macOS 13+ Universal" />
  <img src="https://img.shields.io/badge/SwiftUI-IOKit%20HID%20%C2%B7%20CoreBluetooth-7C3AED?style=flat-square" alt="SwiftUI IOKit HID CoreBluetooth" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="https://github.com/peryixing-lab/GoPlay-macOS/releases/latest"><strong>Download for macOS</strong></a> ·
  <a href="#what-can-this-tool-do">Features</a> ·
  <a href="#supported-devices-and-requirements">Supported Devices</a> ·
  <a href="#installation-and-usage">Installation</a> ·
  <a href="#building-from-source-and-packaging">Build</a> ·
  <a href="#project-structure">Project Structure</a> ·
  <a href="#license-and-disclaimer">License</a>
</p>

---

> Bought a comfortable Huawei NearLink Mouse GT, only to come back to your Mac and discover there's only a Windows driver—do you really have to find a Windows PC just to glance at the battery level, tweak a DPI stage, or remap the side buttons to Mac shortcuts in onboard memory?

When using the Huawei NearLink Mouse (CD28 / CD28S) on macOS, you typically run into these practical bottlenecks:

- There is no official macOS client: whether plugged in via the NearLink receiver, wired USB, or Bluetooth, the menu bar shows neither real-time battery level and charging status nor the active DPI stage and polling rate;
- Default DPI stages, lift-off distance (LOD), or 2K/4K/8K polling rates cannot be tuned natively on a Mac, and side buttons, dual-button combos, and onboard macros cannot be written directly to the mouse across wired / NearLink / Bluetooth;
- USB and NearLink channels are easily blocked by macOS as `kIOReturnNotPermitted (0xE00002E2)` without "Input Monitoring" permission, while traditional ad-hoc locally signed apps invalidate TCC authorization after every rebuild and reinstall, repeatedly prompting you to re-grant access;
- When you press the physical DPI switch button on the mouse body, conventional one-shot polling tools fail to sync the newly active stage back to the UI immediately.

**`GoPlay-macOS`** is a zero-third-party-dependency **native macOS controller and CLI for the Huawei NearLink Mouse** (built with Swift / SwiftUI, IOKit HID, and CoreBluetooth): it simultaneously supports **tri-mode connectivity across USB wired, NearLink receiver, and Bluetooth Low Energy (BLE GATT)** (with automatic fallback), instant parameter writes to onboard storage, real-time background listening for physical button events, and persistent local code signing that survives in-place updates.

---

## What Can This Tool Do?

- **Persistent Menu Bar + Live Battery Display**: Displays real-time mouse battery percentage and charging status in the macOS top menu bar; click to inspect connection mode and firmware version and quickly switch DPI stages and polling rates.
- **Live Performance Tuning (No Extra "Apply" Click Required)**:
  - **4-Stage Fine-Grained DPI Control**: Supports `100–30000 DPI` (in steps of `50`), per-stage enable/disable, and independent X/Y axis sensitivity, with stage indicator colors mapped accurately to the CD28 / CD28S physical LEDs (Stage 1 Red, Stage 2 Green, Stage 3 Blue, Stage 4 outlined White).
  - **DPI Shift (Sniper Lock)**: Supports holding the middle, forward, or back button to temporarily lock to a specified DPI; changes are synced and written alongside the button mapping table.
  - **Polling Rate & Lift-Off Distance (LOD)**: Supports `125 / 250 / 500 / 1000 / 2000 / 4000 Hz` (USB wired mode additionally supports `8000 Hz`, while Bluetooth mode operates at the BLE standard ~`125 Hz`) and Low / Middle / High lift-off distance; sliders debounce and automatically write back to hardware.
- **Real-Time Sync on Physical DPI Button Presses**: Maintains a dedicated `CFRunLoop` listener thread and asynchronous `CoreBluetooth` notification channel via [`GoPlayHIDSession`](Sources/GoPlayCore/GoPlayHIDSession.swift), capturing `Report ID 0x02 / 0x03` (and BLE `0x2E 0x03`) hardware event packets pushed by the mouse so the UI updates promptly after switching DPI or onboard profiles via physical buttons.
- **Button Remapping & Onboard Macro Recording**: Supports visual point-and-click and drag binding for 5 logical buttons (live single-key capture, `⌃⌥⇧⌘` modifier shortcuts, device/mouse/DPI/media system commands, and built-in left-click deletion protection), plus recording keyboard and mouse-click sequences compiled into `0x55AA` hardware macros uploaded to the mouse (supporting run-once, repeat-while-held, and toggle modes).
- **Custom Profile Management**: Freely create, rename, and delete custom profile names on top of Default, Office, and Gaming presets, persisting hardware configuration blocks and button tables directly to the mouse's onboard slots (`0–4`).
- **Tri-Mode Permission Onboarding, Persistent Local Signing & CLI Tool `goplay-cli`**: Bluetooth-only mode requires only macOS "Bluetooth" permission for direct control; USB/NearLink mode includes built-in "Input Monitoring" onboarding, and the build script generates a fixed local code-signing certificate by default so macOS does not revoke "Input Monitoring" permission after each rebuild and overwrite install. Also ships with a command-line tool for device probing, batch parameter updates, live event streaming (`watch`), and offline protocol self-testing.

---

## Supported Devices and Requirements

### Supported Hardware (USB VID `0x12D1` + BLE GATT)

| Model | Hardware Revision | Connection Mode | USB PID / Channel | Control Report ID |
| :--- | :--- | :--- | :--- | :--- |
| **HUAWEI NearLink Mouse GT (Pro)** | `CD28` | USB Wired | `0x10DC` | `0x04` |
| **HUAWEI NearLink Mouse GT (Pro)** | `CD28` | NearLink Receiver | `0x10DD` | `0x05` |
| **HUAWEI NearLink Mouse GT (Pro)** | `CD28` | Bluetooth (BLE GATT) | `7060C04A-...` (`0x2E` framing) | `0x04` |
| **HUAWEI NearLink Mouse GT (Esports)** | `CD28S` | USB Wired | `0x10DA` | `0x04` |
| **HUAWEI NearLink Mouse GT (Esports)** | `CD28S` | NearLink Receiver | `0x10DB` | `0x05` |
| **HUAWEI NearLink Mouse GT (Esports)** | `CD28S` | Bluetooth (BLE GATT) | `7060C04A-...` (`0x2E` framing) | `0x04` |

> Note: Auto-connection priority is **USB Wired → NearLink Receiver → Bluetooth BLE**. When the NearLink receiver stays plugged into your Mac while the mouse has been switched to Bluetooth mode (leaving the receiver idle/asleep), the client automatically and seamlessly falls back to the paired Bluetooth mouse. Real-device protocol behavior has been verified on both **NearLink Receiver `PID 0x10DD` (firmware `CD28S 1.0.0.97`)** and **Bluetooth BLE `HUAWEI Mouse CD28-80` (firmware `CD28 1.0.0.97`)**, with BLE GATT packet framing strictly matching official `evsBleCommunit.dll` and `HUAWEI GoPlay.exe`.

### Runtime and Build Environment

- **Operating System**: macOS 13.0 (Ventura) or later (Apple Silicon / Intel)
- **Building from Source**: Apple Command Line Tools or Xcode (Swift 5.10+), with zero external Swift Package dependencies

---

## Installation and Usage

### 1. Download Installer Directly (Recommended)

Go to [GitHub Releases](https://github.com/peryixing-lab/GoPlay-macOS/releases) to download the installer for your version:

- **`.dmg` Disk Image**: Open it and drag `HUAWEI GoPlay.app` into the `Applications` folder on the right.
- **`.pkg` Installer**: Follow the wizard to automatically deploy the desktop client to `/Applications/HUAWEI GoPlay.app` and install the command-line tool to `/usr/local/bin/goplay-cli`.

### 2. First Launch, System Permissions, and Update Persistence

1. **Local Signature Bypass**: Because the open-source release builds are signed with a local certificate and not notarized by Apple, if macOS displays *"cannot be verified"* when you first open it from Applications, **right-click `HUAWEI GoPlay.app` in Finder → choose Open**, or go to **System Settings → Privacy & Security** and click **Open Anyway**.
2. **Bluetooth Mode Permission**: Pair and connect the mouse in **System Settings → Bluetooth** first, then grant **Bluetooth** permission when launching the app to read and write battery, DPI, lift-off distance, and button mappings directly—**no** "Input Monitoring" permission required.
3. **USB / NearLink Mode "Input Monitoring" Permission**: The mouse's composite control interface (`IOUSBHostInterface@1`) declares both a keyboard collection and a vendor-defined control collection on the same interface, so macOS requires explicit authorization before opening the HID device channel.
   - Launching the app for the first time with a USB / NearLink device connected automatically opens an onboarding card—click **"Open System Settings"** as prompted;
   - Go to **System Settings → Privacy & Security → Input Monitoring**, check and enable **`HUAWEI GoPlay`** (when running `goplay-cli` from a terminal, also add your terminal app such as Terminal / iTerm2 to **Input Monitoring**);
   - If toggling the switch does not take effect immediately, click **"Reopen App to Apply"** in the onboarding window to connect to the mouse.
4. **Surviving Overwrite Updates (Persistent Local Code Signing)**:
   - `./scripts/build_app.sh` automatically generates and reuses a local 10-year Code Signing certificate in `~/Library/Application Support/HUAWEI GoPlay macOS/signing.keychain-db` (you can also specify an existing Apple Developer certificate via the `GOPLAY_SIGN_IDENTITY` environment variable).
   - The app's Designated Requirement is pinned to `identifier "com.local.huawei-goplay-mac" and certificate root = H"<fixed-fingerprint>"` rather than a per-build `cdhash`, so every subsequent rebuild and overwrite install to `/Applications/HUAWEI GoPlay.app` keeps macOS "Input Monitoring" permission valid.
   - **Upgrading from v0.1.0**: If you previously installed v0.1.0 (legacy ad-hoc signature), simply select the old `HUAWEI GoPlay` entry in **Input Monitoring**, click **`-`** to remove it, and then click **`+`** to re-add it once; all future updates will remain authorized permanently.

---

## Building from Source and Packaging

```bash
git clone https://github.com/peryixing-lab/GoPlay-macOS.git
cd GoPlay-macOS

# Debug build and run standard unit tests plus offline protocol self-test
swift build
swift test
.build/debug/goplay-cli self-test

# Build Release Universal Binary (arm64 + x86_64) app and CLI into dist/
./scripts/build_app.sh

# For fast local single-architecture debug packaging, use native:
# GOPLAY_ARCHS=native ./scripts/build_app.sh

# Build distributable Universal installers (dist/HUAWEI-GoPlay-macOS-0.2.1.dmg and .pkg)
./scripts/package_installer.sh

# If you have an Apple Developer ID certificate, you can also specify the signing identity explicitly:
# GOPLAY_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/build_app.sh
```

<details>
<summary>Expand to view: Full usage of the <code>goplay-cli</code> command-line tool</summary>

If installed via `.pkg`, you can run `goplay-cli` directly in Terminal (Bluetooth-only mode only requires granting your terminal **Bluetooth** permission; USB wired or NearLink receiver mode requires granting your terminal **Input Monitoring** permission):

```bash
goplay-cli probe                  # Probe device, battery, firmware, active profile, and button table
goplay-cli set-active-dpi 2       # Switch active DPI stage (1-4)
goplay-cli set-dpi 1 1600         # Set stage 1 to 1600 DPI
goplay-cli set-dpi 2 1600 1200    # Enable independent X/Y for stage 2: X=1600, Y=1200
goplay-cli set-rate 2000          # Set polling rate (125/250/500/1000/2000/4000/8000)
goplay-cli set-lod middle         # Set lift-off distance (low/middle/high)
goplay-cli set-profile 1          # Switch onboard profile slot (1-5)
goplay-cli set-key 4 200806       # Write 6-hex-digit key code to button 4 (Forward) (200806=⌘C)
goplay-cli set-key 4 default      # Reset button 4 to factory default key code
goplay-cli reset-keys             # Reset all buttons in the active profile to factory defaults
goplay-cli watch                  # Stream real-time HID Report 0x02/0x03 and BLE 0x2E 0x03 sync events from the mouse
goplay-cli self-test              # Run hardware-free offline protocol / macro encoding / session self-tests
```

</details>

---

## Project Structure

| Path | Purpose |
| :--- | :--- |
| [`Package.swift`](Package.swift) | SwiftPM package definition (`GoPlayCore`, `GoPlayCLI`, `GoPlayApp`) |
| [`Sources/GoPlayCore/GoPlayProtocol.swift`](Sources/GoPlayCore/GoPlayProtocol.swift) | Device VID/PID, 64-byte frame checksum, 56-byte profile block codec, fixed LED color table, and live hardware event parsing |
| [`Sources/GoPlayCore/GoPlayHIDClient.swift`](Sources/GoPlayCore/GoPlayHIDClient.swift) | `IOKit.hid`-based device enumeration, wake detection, async report dispatch, read/write transactions, and unified multi-transport `GoPlayClient` |
| [`Sources/GoPlayCore/GoPlayBLEClient.swift`](Sources/GoPlayCore/GoPlayBLEClient.swift) | `CoreBluetooth`-based BLE GATT discovery, handshake, `0x2E` frame I/O, and async event notification client |
| [`Sources/GoPlayCore/GoPlayHIDSession.swift`](Sources/GoPlayCore/GoPlayHIDSession.swift) | Dedicated background `CFRunLoop` persistent connection and non-reentrant command queue ensuring zero missed physical button sync events |
| [`Sources/GoPlayCore/GoPlayKeyProtocol.swift`](Sources/GoPlayCore/GoPlayKeyProtocol.swift) | 3-byte key action encoding, `cmd 0x07/0x08/0x09` button table mapping, macOS keycode map, and `0x55AA` hardware macro packing & storage |
| [`Sources/GoPlayCore/GoPlayProfileStore.swift`](Sources/GoPlayCore/GoPlayProfileStore.swift) | Persistent local storage for custom profile collections (names, onboard slots, and button table snapshots) |
| [`Sources/GoPlayApp/`](Sources/GoPlayApp/) | Native SwiftUI desktop UI, [`ViewModel/`](Sources/GoPlayApp/ViewModel/) domain state engine, [`Views/`](Sources/GoPlayApp/Views/) modular views, and device illustration assets |
| [`Sources/GoPlayCLI/main.swift`](Sources/GoPlayCLI/main.swift) | `goplay-cli` CLI controls, event watcher, and full offline self-test suite |
| [`Tests/GoPlayCoreTests/`](Tests/GoPlayCoreTests/) | Standard SwiftPM unit test suite using Swift Testing (protocol, key-table macro reordering, profile store, BLE, and session lifecycle) |
| [`docs/protocol.md`](docs/protocol.md) | Detailed reverse-engineered specification for USB HID & BLE GATT protocols, register offsets, key codes, and hardware events |
| [`scripts/build_app.sh`](scripts/build_app.sh) | Builds Universal Binary (`arm64` + `x86_64`) Release targets by default, assembles `HUAWEI GoPlay.app`, and applies persistent local code signing |
| [`scripts/package_installer.sh`](scripts/package_installer.sh) | Packages distributable `.dmg` disk image and `.pkg` installer |

---

## Protocol and Technical Documentation

Full HID collection layout, BLE GATT services/characteristics and `0x2E` framing, 64-byte packet checksum algorithm, 56-byte profile data structure, button encoding, and `0x55AA` macro binary format are documented in:

- [HUAWEI GoPlay HID & BLE Protocol Specification](docs/protocol.md)

---

## License and Disclaimer

- Source code and original documentation in this project are open-sourced under the [MIT License](LICENSE) (`Copyright (c) 2026 燐泽 (peryixing-lab)`).
- This project is an independent community-built third-party open-source tool and is **not official software from Huawei Technologies Co., Ltd. (Huawei)**, nor is it affiliated with, authorized by, or endorsed by Huawei.
- Mouse product images and brand marks included in this repository are used solely for hardware model identification and UI display; all trademarks, industrial designs, and intellectual property belong to their respective owners. Please back up your default onboard profile and exercise caution when modifying device configuration via firmware reads/writes.
