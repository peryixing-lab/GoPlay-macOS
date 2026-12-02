<p align="center">
  <img src="./docs/banner.png" alt="GoPlay-macOS" width="100%" />
</p>

# GoPlay macOS

> 买了一只顺手的华为星跃鼠标 GT，回到 Mac 上却发现只有 Windows 版驱动——想看一眼剩余电量、调个 DPI 档位、或者把侧键改成 Mac 快捷键，难道还得找台 Windows 电脑来改板载配置？

在 macOS 上折腾华为星跃鼠标（CD28 / CD28S）时，通常都会遇到这几个现实卡点：

- 没有官方 macOS 客户端，状态栏既看不到实时电量与充电状态，也看不到当前激活的 DPI 档位和回报率；
- 默认 DPI 档位、静默高度（LOD）或 2K/4K/8K 回报率没法在 Mac 上就地调整，换档位全靠盲猜；
- 鼠标侧键、双键与宏指令需要靠底层 HID 报文写入板载存储，macOS 下普通改键工具碰不到硬件层，还很容易因为缺少「输入监控」权限直接被系统拦成 `kIOReturnNotPermitted (0xE00002E2)`；
- 按下鼠标本体上的物理 DPI 切换键时，传统一次性轮询工具没法第一时间把当前激活档位同步回界面。

**`GoPlay-macOS`** 就是一份零第三方依赖的**原生 macOS 华为星跃鼠标控制端与命令行工具**（基于 Swift / SwiftUI 与 IOKit HID）：直接通过星闪（NearLink）接收器或 USB 有线与鼠标通信，改参数即时下发到板载配置，同时保持后台 HID 监听以响应鼠标实体按键切换。

---

## 这个工具能帮你搞定什么？

- **菜单栏常驻 + 电量直显**：在 macOS 顶部菜单栏实时显示鼠标电量百分比与充电状态，下拉即可查看设备模式、固件版本并快速切换 DPI 档位与回报率。
- **性能参数修改即生效（无需额外点应用）**：
  - **4 档 DPI 精细调节**：支持 `100～30000 DPI`（步进 `50`）、单档停用/启用、X/Y 轴独立灵敏度，档位指示灯按 CD28 / CD28S 实体灯色固定对应（档位 1 红光、档位 2 绿光、档位 3 蓝光、档位 4 带描边白光）。
  - **切换速率（狙击键锁定）**：支持按住中键/前进/后退时临时锁定指定 DPI，修改后与按键表联动下发。
  - **回报率与静默高度（LOD）**：支持 `125 / 250 / 500 / 1000 / 2000 / 4000 Hz`（USB 有线模式额外支持 `8000 Hz`）与低 / 中 / 高三档静默高度，滑块防抖自动写回硬件。
- **鼠标实体按键切换 DPI 实时同步**：通过 [`GoPlayHIDSession`](Sources/GoPlayCore/GoPlayHIDSession.swift) 维护独立 `CFRunLoop` 监听线程，捕获鼠标推送的 `Report ID 0x02 / 0x03` 硬件事件报文并结合轻量状态校验，在鼠标本体按键切换 DPI 或板载配置后及时刷新界面。
- **按键分配与板载宏录制**：支持 5 个逻辑按键的可视化点选与拖拽绑定（单键实时捕获、`⌃⌥⇧⌘` 组合快捷键、设备/鼠标/DPI/媒体系统指令、自带左键防误删保护），支持录制键盘与鼠标点击事件序列并编译为 `0x55AA` 硬件宏上传至鼠标（支持执行一次、按住重复、切换开关三种模式）。
- **自定义配置方案管理**：在默认、办公、游戏配置基础上自由新建、重命名与删除配置名称，并将硬件配置块与按键表持久化映射至鼠标板载槽位（`0～4`）。
- **首启权限引导与 CLI 工具 `goplay-cli`**：内置 macOS「输入监控」权限状态检测、一键直达设置与切回自动重连；同时附带命令行工具，可做状态探测、批量改参、事件流监听（`watch`）与离线协议自检。

---

## 支持设备与环境要求

### 已适配硬件（USB VID `0x12D1`）

| 型号 | 硬件版本 | 连接模式 | USB PID | 控制 Report ID |
| :--- | :--- | :--- | :--- | :--- |
| **华为星跃鼠标 GT（专业版）** | `CD28` | USB 有线 | `0x10DC` | `0x04` |
| **华为星跃鼠标 GT（专业版）** | `CD28` | 星闪（NearLink）接收器 | `0x10DD` | `0x05` |
| **华为星跃鼠标 GT（竞技版）** | `CD28S` | USB 有线 | `0x10DA` | `0x04` |
| **华为星跃鼠标 GT（竞技版）** | `CD28S` | 星闪（NearLink）接收器 | `0x10DB` | `0x05` |

> 说明：实机报文与真机读写已通过 **星闪接收器 `PID 0x10DD`（固件 `CD28S 1.0.0.97`）** 验证；其余同系列 `0x10DA / 0x10DB / 0x10DC` 依据同固件族协议与 USB 描述符映射实现。当前仅支持**星闪接收器**与 **USB 有线**连接，暂未实现纯蓝牙（BLE GATT）模式控制。

### 运行与构建环境

- **运行系统**：macOS 13.0 (Ventura) 及以上（Apple Silicon / Intel）
- **源码编译**：Apple Command Line Tools 或 Xcode（Swift 5.10+），不依赖任何外部 Swift Package

---

## 安装与配置

### 1. 直接下载安装包（推荐）

前往 [GitHub Releases](https://github.com/peryixing-lab/GoPlay-macOS/releases) 下载对应版本的安装包：

- **`.dmg` 磁盘映像**：打开后将 `HUAWEI GoPlay.app` 拖入右侧 `Applications（应用程序）` 文件夹即可。
- **`.pkg` 安装程序**：按向导完成安装后，会自动将桌面客户端部署至 `/Applications/HUAWEI GoPlay.app`，并将命令行工具安装至 `/usr/local/bin/goplay-cli`。

### 2. 首次启动与「输入监控」权限

1. **本地签名放行**：由于开源发布构建采用 Ad-hoc 本地签名、未经过 Apple 公证，首次从「应用程序」打开若系统提示“无法验证开发者”，请在 Finder 中**右键点击 `HUAWEI GoPlay.app` → 选择「打开」**，或前往 **系统设置 → 隐私与安全性** 点击「仍要打开」。
2. **授予输入监控权限**：鼠标的复合控制接口（`IOUSBHostInterface@1`）在同一接口中同时声明了键盘集合与厂商控制集合，macOS 必须授权后才能打开 HID 设备通道。
   - 首次启动应用会自动弹出引导卡片，按提示点击「请求授权」或「打开系统设置」；
   - 前往 **系统设置 → 隐私与安全性 → 输入监控**，勾选并开启 **`HUAWEI GoPlay`**（使用终端调用 `goplay-cli` 时，需将所用终端应用如 Terminal / iTerm2 一并加入「输入监控」）；
   - 若开启开关后系统提示或仍未识别，在引导窗点击「重新打开应用以生效」即可连接鼠标。

### 3. 从源码编译与打包

```bash
git clone https://github.com/peryixing-lab/GoPlay-macOS.git
cd GoPlay-macOS

# 调试编译并运行离线协议编解码自检
swift build
.build/debug/goplay-cli self-test

# 仅构建 Release 应用与 CLI 到 dist/
./scripts/build_app.sh

# 完整生成可分发安装包（dist/HUAWEI-GoPlay-macOS-0.1.0.dmg 与 .pkg）
./scripts/package_installer.sh
```

<details>
<summary>展开查看：命令行工具 <code>goplay-cli</code> 完整用法</summary>

在已授予终端「输入监控」权限的环境中使用（若通过 PKG 安装，可直接运行 `goplay-cli`）：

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
goplay-cli watch                  # 实时监听鼠标推送的 Report 0x02/0x03 同步事件
goplay-cli self-test              # 运行无硬件依赖的离线协议/宏编码/会话自检
```

</details>

---

## 仓库地图

| 路径 | 作用 |
| :--- | :--- |
| [`Package.swift`](Package.swift) | SwiftPM 工程定义（`GoPlayCore`、`GoPlayCLI`、`GoPlayApp`） |
| [`Sources/GoPlayCore/GoPlayProtocol.swift`](Sources/GoPlayCore/GoPlayProtocol.swift) | 设备 VID/PID、64 字节帧校验、56 字节配置块编解码、固定指示灯颜色表、实时硬件事件解析 |
| [`Sources/GoPlayCore/GoPlayHIDClient.swift`](Sources/GoPlayCore/GoPlayHIDClient.swift) | 基于 `IOKit.hid` 的设备枚举、唤醒检测、异步报告分发、设备移除回调与读写事务封装 |
| [`Sources/GoPlayCore/GoPlayHIDSession.swift`](Sources/GoPlayCore/GoPlayHIDSession.swift) | 专用后台 `CFRunLoop` 常驻连接与无重入命令队列，保障实体按键切换实时通知不丢失 |
| [`Sources/GoPlayCore/GoPlayKeyProtocol.swift`](Sources/GoPlayCore/GoPlayKeyProtocol.swift) | 3 字节按键指令编码、`cmd 0x07/0x08/0x09` 键表映射、macOS 键码对照、硬件宏 `0x55AA` 打包与存储 |
| [`Sources/GoPlayCore/GoPlayProfileStore.swift`](Sources/GoPlayCore/GoPlayProfileStore.swift) | 本地自定义配置文件集合（名称、板载槽位与键表快照）持久化存储 |
| [`Sources/GoPlayApp/`](Sources/GoPlayApp/) | 原生 SwiftUI 桌面界面、菜单栏面板、`MouseViewModel` 状态联动引擎与设备图示资源 |
| [`Sources/GoPlayCLI/main.swift`](Sources/GoPlayCLI/main.swift) | `goplay-cli` 命令行控制、事件监听与全套离线自检实现 |
| [`docs/protocol.md`](docs/protocol.md) | 详尽的 USB HID 协议、寄存器偏移、键码与硬件事件逆向规格说明 |
| [`scripts/build_app.sh`](scripts/build_app.sh) | 编译 Release 目标、组装 `HUAWEI GoPlay.app` 并执行 Ad-hoc 签名 |
| [`scripts/package_installer.sh`](scripts/package_installer.sh) | 构建可分发 `.dmg` 镜像与 `.pkg` 安装包 |

---

## 协议与技术文档

完整的 HID 集合布局、64 字节报文校验算法、56 字节配置数据结构、按键编码与 `0x55AA` 宏二进制格式均已整理至：

- [HUAWEI GoPlay HID 协议文档](docs/protocol.md)

---

## 开源协议与免责声明

- 本项目源码及原创文档采用 [MIT 许可证](LICENSE) 开源（`Copyright (c) 2026 燐泽`）。
- 本项目为社区个人实现的第三方开源工具，**非华为技术有限公司（Huawei）官方软件**，亦未与其存在从属、授权或背书关系。
- 仓库中包含的鼠标外观产品图与相关品牌标识仅用于设备型号识别与界面展示，相关商标、外观及知识产权归其各自权利人所有；对固件读写造成的设备配置变更请自行备份默认方案并审慎使用。
