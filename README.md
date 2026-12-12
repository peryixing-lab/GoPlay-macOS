<p align="center">
  <img src="./docs/banner.png" alt="GoPlay-macOS" width="100%" />
</p>

<h1 align="center">GoPlay-macOS</h1>

<p align="center">
  <strong>专为 macOS 打造的零依赖原生华为星跃鼠标（CD28 / CD28S）控制端、菜单栏工具与 CLI</strong>
</p>

<p align="center">
  <strong>简体中文</strong> · <a href="./README.en.md">English</a>
</p>

<p align="center">
  <a href="https://github.com/peryixing-lab/GoPlay-macOS/releases/latest"><img src="https://img.shields.io/github/v/release/peryixing-lab/GoPlay-macOS?style=flat-square&label=Release&color=6D28D9" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20Universal-111111?style=flat-square" alt="macOS 13+ Universal" />
  <img src="https://img.shields.io/badge/SwiftUI-IOKit%20HID%20%C2%B7%20CoreBluetooth-7C3AED?style=flat-square" alt="SwiftUI IOKit HID CoreBluetooth" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="https://github.com/peryixing-lab/GoPlay-macOS/releases/latest"><strong>下载 macOS 版</strong></a> ·
  <a href="#这个工具能帮你搞定什么">核心功能</a> ·
  <a href="#支持设备与环境要求">支持设备</a> ·
  <a href="#安装与使用">安装与使用</a> ·
  <a href="#从源码编译与打包">源码构建</a> ·
  <a href="#项目结构">项目结构</a> ·
  <a href="#开源协议与免责声明">开源协议</a>
</p>

---

> 买了一只顺手的华为星跃鼠标 GT，回到 Mac 上却发现只有 Windows 版驱动——想看一眼剩余电量、调个 DPI 档位、或者把侧键改成 Mac 快捷键，难道还得找台 Windows 电脑来改板载配置？

在 macOS 上使用华为星跃鼠标（CD28 / CD28S）时，通常都会遇到这几个现实卡点：

- 没有官方 macOS 客户端，无论插着星闪接收器、USB 有线还是使用蓝牙连接，状态栏都看不到实时电量与充电状态，也看不到当前激活的 DPI 档位和回报率；
- 默认 DPI 档位、静默高度（LOD）或 2K/4K/8K 回报率没法在 Mac 上就地调整，侧键、双键与板载宏指令也没法跨有线 / 星闪 / 蓝牙直接写入鼠标；
- USB/星闪通道很容易因为缺少「输入监控」权限被系统拦成 `kIOReturnNotPermitted (0xE00002E2)`，而传统 Ad-hoc 本地签名应用每次重新编译重装后还会导致 TCC 授权失效、反复弹出重授提示；
- 按下鼠标本体上的物理 DPI 切换键时，传统一次性轮询工具没法第一时间把当前激活档位同步回界面。

**`GoPlay-macOS`** 就是一份零第三方依赖的**原生 macOS 华为星跃鼠标控制端与命令行工具**（基于 Swift / SwiftUI、IOKit HID 与 CoreBluetooth）：同时支持**USB 有线、星闪（NearLink）接收器与低功耗蓝牙（BLE GATT）三模连接**（含自动切换回退）、参数即时下发板载存储、后台实体按键实时监听，以及覆盖更新不失效的持久化本地代码签名。

---

## 这个工具能帮你搞定什么？

- **菜单栏常驻 + 电量直显**：在 macOS 顶部菜单栏实时显示鼠标电量百分比与充电状态，下拉即可查看设备模式、固件版本并快速切换 DPI 档位与回报率。
- **性能参数修改即生效（无需额外点应用）**：
  - **4 档 DPI 精细调节**：支持 `100～30000 DPI`（步进 `50`）、单档停用/启用、X/Y 轴独立灵敏度，档位指示灯按 CD28 / CD28S 实体灯色固定对应（档位 1 红光、档位 2 绿光、档位 3 蓝光、档位 4 带描边白光）。
  - **切换速率（狙击键锁定）**：支持按住中键/前进/后退时临时锁定指定 DPI，修改后与按键表联动下发。
  - **回报率与静默高度（LOD）**：支持 `125 / 250 / 500 / 1000 / 2000 / 4000 Hz`（USB 有线模式额外支持 `8000 Hz`，蓝牙模式按 BLE 标准约 `125 Hz` 运行）与低 / 中 / 高三档静默高度，滑块防抖自动写回硬件。
- **鼠标实体按键切换 DPI 实时同步**：通过 [`GoPlayHIDSession`](Sources/GoPlayCore/GoPlayHIDSession.swift) 维护独立 `CFRunLoop` 监听线程与 `CoreBluetooth` 异步通知通道，捕获鼠标推送的 `Report ID 0x02 / 0x03`（及蓝牙 `0x2E 0x03`）硬件事件报文，在鼠标本体按键切换 DPI 或板载配置后及时刷新界面。
- **按键分配与板载宏录制**：支持 5 个逻辑按键的可视化点选与拖拽绑定（单键实时捕获、`⌃⌥⇧⌘` 组合快捷键、设备/鼠标/DPI/媒体系统指令、自带左键防误删保护），支持录制键盘与鼠标点击事件序列并编译为 `0x55AA` 硬件宏上传至鼠标（支持执行一次、按住重复、切换开关三种模式）。
- **自定义配置方案管理**：在默认、办公、游戏配置基础上自由新建、重命名与删除配置名称，并将硬件配置块与按键表持久化映射至鼠标板载槽位（`0～4`）。
- **三模权限引导、持久化本地签名与 CLI 工具 `goplay-cli`**：纯蓝牙模式仅需系统「蓝牙」权限即可直接控制；USB/星闪模式内置「输入监控」引导，且构建脚本默认生成固定本地代码签名证书，避免每次重新编译覆盖安装后 macOS 撤销「输入监控」授权。同时附带命令行工具，可做状态探测、批量改参、事件流监听（`watch`）与离线协议自检。

---

## 支持设备与环境要求

### 已适配硬件（USB VID `0x12D1` + BLE GATT）

| 型号 | 硬件版本 | 连接模式 | USB PID / 通道 | 控制 Report ID |
| :--- | :--- | :--- | :--- | :--- |
| **华为星跃鼠标 GT（专业版）** | `CD28` | USB 有线 | `0x10DC` | `0x04` |
| **华为星跃鼠标 GT（专业版）** | `CD28` | 星闪（NearLink）接收器 | `0x10DD` | `0x05` |
| **华为星跃鼠标 GT（专业版）** | `CD28` | 蓝牙（BLE GATT） | `7060C04A-...` (`0x2E` 封装) | `0x04` |
| **华为星跃鼠标 GT（竞技版）** | `CD28S` | USB 有线 | `0x10DA` | `0x04` |
| **华为星跃鼠标 GT（竞技版）** | `CD28S` | 星闪（NearLink）接收器 | `0x10DB` | `0x05` |
| **华为星跃鼠标 GT（竞技版）** | `CD28S` | 蓝牙（BLE GATT） | `7060C04A-...` (`0x2E` 封装) | `0x04` |

> 说明：自动连接优先级为 **USB 有线 → 星闪接收器 → 蓝牙 BLE**。当星闪接收器仍插在 Mac 上且鼠标已切换至蓝牙模式（接收器处于休眠/空闲）时，客户端会自动无缝回退至已配对的蓝牙鼠标。实机协议已通过 **星闪接收器 `PID 0x10DD`（固件 `CD28S 1.0.0.97`）** 与 **蓝牙 BLE `HUAWEI Mouse CD28-80`（固件 `CD28 1.0.0.97`）** 双端验证，蓝牙 GATT 帧格式严格依据官方 `evsBleCommunit.dll` 与 `HUAWEI GoPlay.exe` 实现。

### 运行与构建环境

- **运行系统**：macOS 13.0 (Ventura) 及以上（Apple Silicon / Intel）
- **源码编译**：Apple Command Line Tools 或 Xcode（Swift 5.10+），不依赖任何外部 Swift Package

---

## 安装与使用

### 1. 直接下载安装包（推荐）

前往 [GitHub Releases](https://github.com/peryixing-lab/GoPlay-macOS/releases) 下载对应版本的安装包：

- **`.dmg` 磁盘映像**：打开后将 `HUAWEI GoPlay.app` 拖入右侧 `Applications（应用程序）` 文件夹即可。
- **`.pkg` 安装程序**：按向导完成安装后，会自动将桌面客户端部署至 `/Applications/HUAWEI GoPlay.app`，并将命令行工具安装至 `/usr/local/bin/goplay-cli`。

### 2. 首次启动、系统权限与更新保活

1. **本地签名放行**：由于开源发布构建采用本地证书签名、未经过 Apple 公证，首次从「应用程序」打开若系统提示“无法验证开发者”，请在 Finder 中**右键点击 `HUAWEI GoPlay.app` → 选择「打开」**，或前往 **系统设置 → 隐私与安全性** 点击「仍要打开」。
2. **蓝牙模式权限**：先在 macOS「系统设置 → 蓝牙」中完成鼠标配对并连接，启动应用时允许「蓝牙」权限即可直接读写电量、DPI、静默高度与按键映射，**无需**开启「输入监控」。
3. **USB / 星闪模式「输入监控」权限**：鼠标的复合控制接口（`IOUSBHostInterface@1`）在同一接口中同时声明了键盘集合与厂商控制集合，macOS 必须授权后才能打开 HID 设备通道。
   - 首次接入 USB / 星闪设备启动应用会自动弹出引导卡片，按提示点击「前往系统设置」；
   - 前往 **系统设置 → 隐私与安全性 → 输入监控**，勾选并开启 **`HUAWEI GoPlay`**（使用终端调用 `goplay-cli` 时，需将所用终端应用如 Terminal / iTerm2 一并加入「输入监控」）；
   - 若开启开关后仍未立即生效，在引导窗点击「重新打开应用以生效」即可连接鼠标。
4. **覆盖更新不再失效（持久化本地代码签名）**：
   - `./scripts/build_app.sh` 会在 `~/Library/Application Support/HUAWEI GoPlay macOS/signing.keychain-db` 自动生成并复用一把本地 10 年期 Code Signing 证书（也支持通过环境变量 `GOPLAY_SIGN_IDENTITY` 指定已有的 Apple Developer 证书）。
   - 应用的 Designated Requirement 固定为 `identifier "com.local.huawei-goplay-mac" and certificate root = H"<固定指纹>"`，而非随构建变化的 `cdhash`，因此后续每次重新编译并覆盖安装 `/Applications/HUAWEI GoPlay.app` 后，macOS「输入监控」授权将持续有效。
   - **从 v0.1.0 升级说明**：若此前安装过 v0.1.0（旧版 Ad-hoc 签名），仅需在「输入监控」列表中选中旧的 `HUAWEI GoPlay` 点击 **`-`** 移除后再点 **`+`** 重新添加一次，此后更新即可永久保活。

---

## 从源码编译与打包

```bash
git clone https://github.com/peryixing-lab/GoPlay-macOS.git
cd GoPlay-macOS

# 调试编译并运行标准单元测试与离线协议自检
swift build
swift test
.build/debug/goplay-cli self-test

# 构建 Release Universal Binary（arm64 + x86_64）应用与 CLI 到 dist/
./scripts/build_app.sh

# 本地快速单架构调试打包可使用 native：
# GOPLAY_ARCHS=native ./scripts/build_app.sh

# 完整生成可分发 Universal 安装包（dist/HUAWEI-GoPlay-macOS-0.2.1.dmg 与 .pkg）
./scripts/package_installer.sh

# 如已有 Apple Developer ID 证书，也可显式指定签名身份：
# GOPLAY_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/build_app.sh
```

<details>
<summary>展开查看：命令行工具 <code>goplay-cli</code> 完整用法</summary>

若通过 `.pkg` 安装，可在终端直接运行 `goplay-cli`（纯蓝牙模式仅需授予终端「蓝牙」权限；USB 有线或星闪接收器模式需授予终端「输入监控」权限）：

```bash
goplay-cli probe                  # 探测设备、电量、固件、当前配置与按键表
goplay-cli set-active-dpi 2       # 切换当前激活 DPI 档位 (1-4)
goplay-cli set-dpi 1 1600         # 设置档位 1 为 1600 DPI
goplay-cli set-dpi 2 1600 1200    # 开启档位 2 X/Y 轴独立：X=1600, Y=1200
goplay-cli set-rate 2000          # 设置回报率 (125/250/500/1000/2000/4000/8000)
goplay-cli set-lod middle         # 设置静默高度 (low/middle/high)
goplay-cli set-profile 1          # 切换板载配置槽位 (1-5)
goplay-cli set-key 4 200806       # 为按键 4(前进) 写入 6 位十六进制键值 (200806=⌘C)
goplay-cli set-key 4 default      # 将按键 4 恢复为固件出厂默认键值
goplay-cli reset-keys             # 将当前配置全部按键恢复出厂默认
goplay-cli watch                  # 实时监听鼠标推送的 HID Report 0x02/0x03 与 BLE 0x2E 0x03 同步事件
goplay-cli self-test              # 运行无硬件依赖的离线协议/宏编码/会话自检
```

</details>

---

## 项目结构

| 路径 | 作用 |
| :--- | :--- |
| [`Package.swift`](Package.swift) | SwiftPM 工程定义（`GoPlayCore`、`GoPlayCLI`、`GoPlayApp`） |
| [`Sources/GoPlayCore/GoPlayProtocol.swift`](Sources/GoPlayCore/GoPlayProtocol.swift) | 设备 VID/PID、64 字节帧校验、56 字节配置块编解码、固定指示灯颜色表、实时硬件事件解析 |
| [`Sources/GoPlayCore/GoPlayHIDClient.swift`](Sources/GoPlayCore/GoPlayHIDClient.swift) | 基于 `IOKit.hid` 的设备枚举、唤醒检测、异步报告分发、读写事务及多传输统一客户端 `GoPlayClient` |
| [`Sources/GoPlayCore/GoPlayBLEClient.swift`](Sources/GoPlayCore/GoPlayBLEClient.swift) | 基于 `CoreBluetooth` 的低功耗蓝牙 GATT 发现、握手、`0x2E` 帧收发与异步事件通知客户端 |
| [`Sources/GoPlayCore/GoPlayHIDSession.swift`](Sources/GoPlayCore/GoPlayHIDSession.swift) | 专用后台 `CFRunLoop` 常驻连接与无重入命令队列，保障实体按键切换实时通知不丢失 |
| [`Sources/GoPlayCore/GoPlayKeyProtocol.swift`](Sources/GoPlayCore/GoPlayKeyProtocol.swift) | 3 字节按键指令编码、`cmd 0x07/0x08/0x09` 键表映射、macOS 键码对照、硬件宏 `0x55AA` 打包与存储 |
| [`Sources/GoPlayCore/GoPlayProfileStore.swift`](Sources/GoPlayCore/GoPlayProfileStore.swift) | 本地自定义配置文件集合（名称、板载槽位与键表快照）持久化存储 |
| [`Sources/GoPlayApp/`](Sources/GoPlayApp/) | 原生 SwiftUI 桌面界面、[`ViewModel/`](Sources/GoPlayApp/ViewModel/) 领域状态引擎、[`Views/`](Sources/GoPlayApp/Views/) 模块化视图与设备图示资源 |
| [`Sources/GoPlayCLI/main.swift`](Sources/GoPlayCLI/main.swift) | `goplay-cli` 命令行控制、事件监听与全套离线自检实现 |
| [`Tests/GoPlayCoreTests/`](Tests/GoPlayCoreTests/) | 基于 Swift Testing 的标准 SwiftPM 单元测试套件（协议、键表宏重排、配置存储、BLE 与会话生命周期） |
| [`docs/protocol.md`](docs/protocol.md) | 详尽的 USB HID 与 BLE GATT 协议、寄存器偏移、键码与硬件事件逆向规格说明 |
| [`scripts/build_app.sh`](scripts/build_app.sh) | 默认编译 Universal Binary（`arm64` + `x86_64`）Release 目标、组装 `HUAWEI GoPlay.app` 并执行持久化本地代码签名 |
| [`scripts/package_installer.sh`](scripts/package_installer.sh) | 构建可分发 `.dmg` 镜像与 `.pkg` 安装包 |

---

## 协议与技术文档

完整的 HID 集合布局、BLE GATT 服务/通道与 `0x2E` 封装格式、64 字节报文校验算法、56 字节配置数据结构、按键编码与 `0x55AA` 宏二进制格式均已整理至：

- [HUAWEI GoPlay HID & BLE 协议文档](docs/protocol.md)

---

## 开源协议与免责声明

- 本项目源码及原创文档采用 [MIT 许可证](LICENSE) 开源（`Copyright (c) 2026 燐泽`）。
- 本项目为社区个人实现的第三方开源工具，**非华为技术有限公司（Huawei）官方软件**，亦未与其存在从属、授权或背书关系。
- 仓库中包含的鼠标外观产品图与相关品牌标识仅用于设备型号识别与界面展示，相关商标、外观及知识产权归其各自权利人所有；对固件读写造成的设备配置变更请自行备份默认方案并审慎使用。
