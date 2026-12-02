import AppKit
import Foundation
import IOKit
import IOKit.hid

public enum GoPlayError: LocalizedError, Equatable, Sendable {
    case notPermitted
    case bluetoothUnauthorized
    case bluetoothPoweredOff
    case bleOperationFailed(String)
    case deviceNotFound
    case mouseAsleep
    case setReportFailed(IOReturn)
    case timeout
    case invalidStatus(UInt8)
    case invalidProfileData(String)

    public var errorDescription: String? {
        switch self {
        case .notPermitted:
            return "macOS 拒绝了 HID 访问（需要“输入监控”权限，错误码 0xE00002E2）。"
        case .bluetoothUnauthorized:
            return "macOS 拒绝了蓝牙访问权限，请在“系统设置 -> 隐私与安全性 -> 蓝牙”中允许本应用访问蓝牙。"
        case .bluetoothPoweredOff:
            return "本机蓝牙已关闭，请开启蓝牙后重试。"
        case .bleOperationFailed(let detail):
            return "蓝牙 GATT 通信失败：\(detail)"
        case .deviceNotFound:
            return "未检测到华为星跃鼠标（USB 有线、星闪接收器或已连接的蓝牙鼠标）。"
        case .mouseAsleep:
            return "鼠标当前处于休眠或未连接接收器状态，请晃动或点击鼠标唤醒后重试。"
        case .setReportFailed(let ret):
            return String(format: "发送 HID 报文失败：%@ (0x%08X)", Self.ioReturnName(ret), UInt32(bitPattern: ret))
        case .timeout:
            return "等待鼠标响应超时。"
        case .invalidStatus(let status):
            return String(format: "鼠标返回错误状态码 0x%02X（可能处于休眠或传输无效）。", status)
        case .invalidProfileData(let detail):
            return "配置数据格式无效：\(detail)"
        }
    }

    public static func ioReturnName(_ ret: IOReturn) -> String {
        switch ret {
        case kIOReturnSuccess: return "kIOReturnSuccess"
        case kIOReturnNotPermitted: return "kIOReturnNotPermitted"
        case kIOReturnExclusiveAccess: return "kIOReturnExclusiveAccess"
        case kIOReturnBadArgument: return "kIOReturnBadArgument"
        case kIOReturnUnsupported: return "kIOReturnUnsupported"
        case kIOReturnOverrun: return "kIOReturnOverrun"
        case kIOReturnNotOpen: return "kIOReturnNotOpen"
        case kIOReturnNotReady: return "kIOReturnNotReady"
        case kIOReturnTimeout: return "kIOReturnTimeout"
        default: return "IOReturn"
        }
    }
}

public enum GoPlayAccessStatus: String, Sendable {
    case granted
    case denied
    case unknown

    public var isGranted: Bool { self == .granted }

    public static func current() -> GoPlayAccessStatus {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: return .granted
        case kIOHIDAccessTypeDenied: return .denied
        default: return .unknown
        }
    }

    @discardableResult
    public static func requestAccess() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    @MainActor
    public static func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }
}

private final class HIDCallbackBox {
    var expectedCmd: UInt8?
    var expectedReportId: UInt8 = 0x05
    var matchedResponse: [UInt8]?
    var runLoopToStop: CFRunLoop?
    var onHardwareEvent: ((GoPlayHardwareEvent, [UInt8]) -> Void)?
    var onRawInputReport: (([UInt8]) -> Void)?
    var onDeviceRemoved: (() -> Void)?

    func handleReport(data: UnsafeMutablePointer<UInt8>, length: CFIndex) {
        guard length > 0 else { return }
        let bytes = Array(UnsafeBufferPointer(start: data, count: Int(length)))
        if bytes.count >= 8,
           bytes[0] == expectedReportId,
           let expected = expectedCmd,
           bytes[3] == expected,
           matchedResponse == nil {
            matchedResponse = bytes
            if let rl = runLoopToStop {
                CFRunLoopStop(rl)
            }
            return
        }

        onRawInputReport?(bytes)
        if let event = GoPlayHardwareEvent.parse(inputReport: bytes) {
            onHardwareEvent?(event, bytes)
        }
    }
}

private let sharedHIDInputCallback: IOHIDReportCallback = { context, _, _, _, _, report, reportLength in
    guard let context else { return }
    let box = Unmanaged<HIDCallbackBox>.fromOpaque(context).takeUnretainedValue()
    box.handleReport(data: report, length: reportLength)
}

private let sharedHIDRemovalCallback: IOHIDCallback = { context, _, _ in
    guard let context else { return }
    let box = Unmanaged<HIDCallbackBox>.fromOpaque(context).takeUnretainedValue()
    box.onDeviceRemoved?()
}

public protocol GoPlayTransportClient: AnyObject {
    var isConnected: Bool { get }
    var currentDeviceSummary: GoPlayDeviceSummary? { get }
    var onHardwareEvent: ((GoPlayHardwareEvent, [UInt8]) -> Void)? { get set }
    var onRawInputReport: (([UInt8]) -> Void)? { get set }
    var onDeviceRemoved: (() -> Void)? { get set }
    var configCommitDelaySeconds: TimeInterval { get }

    func disconnect()
    func sendAndReceive(
        cmd: GoPlayCommand,
        length: UInt8,
        addr: UInt16,
        payload: [UInt8],
        useChecksum: Bool,
        timeoutMs: Int,
        retries: Int
    ) throws -> [UInt8]
    func fallbackFirmwareVersion() -> (version: String, raw: [UInt8])?
    func fallbackBatteryInfo() -> GoPlayBatteryInfo?
}

public extension GoPlayTransportClient {
    var configCommitDelaySeconds: TimeInterval { 0.005 }

    func fallbackFirmwareVersion() -> (version: String, raw: [UInt8])? { nil }
    func fallbackBatteryInfo() -> GoPlayBatteryInfo? { nil }

    func sendAndReceive(
        cmd: GoPlayCommand,
        length: UInt8,
        addr: UInt16 = 0,
        payload: [UInt8] = [],
        useChecksum: Bool = true,
        timeoutMs: Int = 1000,
        retries: Int = 2
    ) throws -> [UInt8] {
        try sendAndReceive(
            cmd: cmd,
            length: length,
            addr: addr,
            payload: payload,
            useChecksum: useChecksum,
            timeoutMs: timeoutMs,
            retries: retries
        )
    }

    func ensureAwakeIfDongle() throws -> Bool {
        guard let summary = currentDeviceSummary else { throw GoPlayError.deviceNotFound }
        guard summary.product.isDongle else { return true }
        let resp = try sendAndReceive(cmd: .dongleOnlinePing, length: 0x00, addr: 0x0000)
        return resp.count > 8 && resp[8] == 0xFF
    }

    func readBattery() throws -> GoPlayBatteryInfo {
        do {
            let resp = try sendAndReceive(cmd: .battery, length: 0x06, addr: 0x0000)
            let info = GoPlayBatteryInfo(respBytes: resp)
            if info.rawPercentage > 0 {
                return info
            }
            if let fallback = fallbackBatteryInfo() {
                return fallback
            }
            return info
        } catch {
            if let fallback = fallbackBatteryInfo() {
                return fallback
            }
            throw error
        }
    }

    func readFirmwareVersion() throws -> (version: String, raw: [UInt8]) {
        if currentDeviceSummary?.product.isBluetooth == true,
           let stdMbb = fallbackFirmwareVersion(),
           !stdMbb.version.isEmpty {
            return stdMbb
        }
        do {
            let resp = try sendAndReceive(cmd: .firmwareVersion, length: 0x00, addr: 0x0000, useChecksum: false)
            let raw = Array(resp[4..<min(18, resp.count)])
            let version = GoPlayFrame.asciiString(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            if !version.isEmpty {
                return (version, raw)
            }
            if let fallback = fallbackFirmwareVersion() {
                return fallback
            }
            return (version, raw)
        } catch {
            if let fallback = fallbackFirmwareVersion() {
                return fallback
            }
            throw error
        }
    }

    func readDeviceInfoRaw() throws -> [UInt8] {
        let resp = try sendAndReceive(cmd: .deviceInfo, length: 0x1B, addr: 0x0000)
        return Array(resp[8..<min(35, resp.count)])
    }

    func readActiveProfileIndex() throws -> UInt8 {
        let resp = try sendAndReceive(cmd: .readProfile, length: 0x38, addr: 0x0000)
        let idx = resp[8]
        guard Int(idx) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Active profile index out of range: \(idx)")
        }
        return idx
    }

    func readProfile(index: UInt8) throws -> GoPlayProfile {
        guard Int(index) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Profile index \(index) out of range (0..4)")
        }
        let addr = UInt16(index) << 7
        let resp = try sendAndReceive(cmd: .readProfile, length: 0x38, addr: addr)
        var payload = Array(resp[8..<GoPlayConstants.frameSize])
        payload[0] = index
        return try GoPlayProfile(bytes: payload)
    }

    func readProfileLenient(slot: UInt8) throws -> GoPlayProfile? {
        guard Int(slot) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Profile index \(slot) out of range (0..4)")
        }
        let addr = UInt16(slot) << 7
        let resp = try sendAndReceive(cmd: .readProfile, length: 0x38, addr: addr)
        let payload = Array(resp[8..<GoPlayConstants.frameSize])
        return GoPlayHIDClient.validateAndNormalizeProfilePayload(payload, slot: slot)
    }

    /// Reads factory default key table via cmd 0x07 (chunked by <= 56 bytes, data starts at resp[8]).
    func readDefaultKeyTableRaw(deviceInfo: [UInt8]) -> [UInt8] {
        let keyCount = GoPlayHIDClient.resolvedKeyCount(from: deviceInfo)
        let totalBytes = keyCount * 3
        var out: [UInt8] = []
        out.reserveCapacity(totalBytes)

        var offset = 0
        while offset < totalBytes {
            let chunkLen = min(GoPlayConstants.maxPayloadSize, totalBytes - offset)
            guard let resp = try? sendAndReceive(
                cmd: .readDefaultKeys,
                length: UInt8(chunkLen),
                addr: UInt16(offset)
            ) else {
                return []
            }
            let end = min(resp.count, 8 + chunkLen)
            guard end > 8 else { return [] }
            out.append(contentsOf: resp[8..<end])
            offset += chunkLen
        }
        return out
    }

    func readKeyTableRaw(profileIndex: UInt8, deviceInfo: [UInt8]) -> [UInt8] {
        guard Int(profileIndex) < GoPlayConstants.profileCount else { return [] }
        let keyCount = GoPlayHIDClient.resolvedKeyCount(from: deviceInfo)
        let totalBytes = keyCount * 3
        var out: [UInt8] = []
        out.reserveCapacity(totalBytes)

        var offset = 0
        while offset < totalBytes {
            // Maximum 54 key bytes per frame so length = chunkLen + 2 <= 56.
            let chunkLen = min(54, totalBytes - offset)
            let addr = (UInt16(profileIndex) << 8) + UInt16(offset)
            guard let resp = try? sendAndReceive(
                cmd: .readKeys,
                length: UInt8(chunkLen + 2),
                addr: addr
            ) else {
                return []
            }
            let chunk = GoPlayHIDClient.extractCmd08KeyChunk(from: resp, expectedLen: chunkLen)
            guard !chunk.isEmpty else { return [] }
            out.append(contentsOf: chunk)
            offset += chunkLen
        }
        return out
    }

    func readLiveState() throws -> GoPlayLiveState {
        guard let summary = currentDeviceSummary else { throw GoPlayError.deviceNotFound }
        let awake = try ensureAwakeIfDongle()
        guard awake else { throw GoPlayError.mouseAsleep }

        let resp0 = try sendAndReceive(cmd: .readProfile, length: 0x38, addr: 0x0000)
        let activeIndex = resp0[8]
        guard Int(activeIndex) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Active profile index out of range: \(activeIndex)")
        }

        let profile: GoPlayProfile
        if activeIndex == 0 {
            var payload = Array(resp0[8..<GoPlayConstants.frameSize])
            payload[0] = 0
            profile = try GoPlayProfile(bytes: payload)
        } else {
            profile = try readProfile(index: activeIndex)
        }

        return GoPlayLiveState(
            device: summary,
            isAwake: true,
            activeProfileIndex: activeIndex,
            profile: profile
        )
    }

    func readSnapshot() throws -> GoPlaySnapshot {
        guard let summary = currentDeviceSummary else { throw GoPlayError.deviceNotFound }
        let awake = try ensureAwakeIfDongle()
        guard awake else { throw GoPlayError.mouseAsleep }

        let battery = try readBattery()
        let (fwString, fwRaw) = try readFirmwareVersion()
        let activeIndex = try readActiveProfileIndex()
        let profile = try readProfile(index: activeIndex)
        let infoRaw = try readDeviceInfoRaw()
        let defaultKeyTableRaw = readDefaultKeyTableRaw(deviceInfo: infoRaw)
        let keyTableRaw = readKeyTableRaw(profileIndex: activeIndex, deviceInfo: infoRaw)

        return GoPlaySnapshot(
            device: summary,
            isAwake: awake,
            battery: battery,
            firmwareVersion: fwString,
            firmwareRawBytes: fwRaw,
            deviceInfoRawBytes: infoRaw,
            defaultKeyTableRawBytes: defaultKeyTableRaw,
            keyTableRawBytes: keyTableRaw,
            activeProfileIndex: activeIndex,
            profile: profile
        )
    }

    private func withConfigTransaction(_ body: () throws -> Void) throws {
        guard let summary = currentDeviceSummary else { throw GoPlayError.deviceNotFound }
        if summary.product.isDongle {
            let awake = try ensureAwakeIfDongle()
            guard awake else { throw GoPlayError.mouseAsleep }
        }

        _ = try sendAndReceive(cmd: .beginConfig, length: 0x00, addr: 0x0000)
        try body()
        Thread.sleep(forTimeInterval: configCommitDelaySeconds)
        _ = try sendAndReceive(cmd: .endConfig, length: 0x00, addr: 0x0000)
    }

    private func sendChunkedWrite(cmd: GoPlayCommand, baseAddr: UInt16, bytes: [UInt8]) throws {
        var offset = 0
        while offset < bytes.count {
            let chunkLen = min(GoPlayConstants.maxPayloadSize, bytes.count - offset)
            let chunk = Array(bytes[offset..<(offset + chunkLen)])
            let addr = baseAddr &+ UInt16(offset)
            _ = try sendAndReceive(cmd: cmd, length: UInt8(chunkLen), addr: addr, payload: chunk)
            offset += chunkLen
        }
    }

    func writeProfile(_ profile: GoPlayProfile) throws {
        let payload = try profile.toBytes()
        try withConfigTransaction {
            _ = try sendAndReceive(cmd: .writeProfile, length: 0x38, addr: 0x0000, payload: payload)
            if profile.profileIndex > 0 {
                let slotAddr = UInt16(profile.profileIndex) << 7
                _ = try sendAndReceive(cmd: .writeProfile, length: 0x38, addr: slotAddr, payload: payload)
            }
        }
    }

    func writeKeyTable(_ keyBytes: [UInt8], profileIndex: UInt8) throws {
        guard Int(profileIndex) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Profile index \(profileIndex) out of range (0..4)")
        }
        guard keyBytes.count >= 15 && keyBytes.count % 3 == 0 else {
            throw GoPlayError.invalidProfileData("按键表字节长度无效: \(keyBytes.count)")
        }
        let baseAddr = UInt16(profileIndex) << 8
        try withConfigTransaction {
            try sendChunkedWrite(cmd: .writeKeys, baseAddr: baseAddr, bytes: keyBytes)
        }
    }

    func writeMacros(_ macros: [GoPlayMacro]) throws {
        try writeMacrosAndKeyTables(macros: macros, keyTablesBySlot: [:])
    }

    func writeMacrosAndKeyTable(macros: [GoPlayMacro], keyBytes: [UInt8], profileIndex: UInt8) throws {
        try writeMacrosAndKeyTables(macros: macros, keyTablesBySlot: [profileIndex: keyBytes])
    }

    func writeMacrosAndKeyTables(macros: [GoPlayMacro], keyTablesBySlot: [UInt8: [UInt8]]) throws {
        let sortedEntries = keyTablesBySlot.sorted { $0.key < $1.key }
        for (slot, keyBytes) in sortedEntries {
            guard Int(slot) < GoPlayConstants.profileCount else {
                throw GoPlayError.invalidProfileData("Profile index \(slot) out of range (0..4)")
            }
            guard keyBytes.count >= 15 && keyBytes.count % 3 == 0 else {
                throw GoPlayError.invalidProfileData("按键表字节长度无效: \(keyBytes.count)")
            }
        }
        let blob = try GoPlayMacroBinary.encode(macros)
        try withConfigTransaction {
            try sendChunkedWrite(cmd: .writeMacros, baseAddr: 0x0000, bytes: blob)
            for (slot, keyBytes) in sortedEntries {
                let baseAddr = UInt16(slot) << 8
                try sendChunkedWrite(cmd: .writeKeys, baseAddr: baseAddr, bytes: keyBytes)
            }
        }
    }

    func activateProfile(_ profile: GoPlayProfile, slot: UInt8) throws -> GoPlayProfile {
        guard Int(slot) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Profile index \(slot) out of range (0..4)")
        }
        var copy = profile
        copy.profileIndex = slot
        let bytes = try copy.toBytes()
        let normalized = try GoPlayProfile(bytes: bytes)
        try writeProfile(normalized)
        return normalized
    }

    func switchProfile(to index: UInt8) throws -> GoPlayProfile {
        guard Int(index) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Profile index \(index) out of range (0..4)")
        }
        let awake = try ensureAwakeIfDongle()
        guard awake else { throw GoPlayError.mouseAsleep }

        var resolved: GoPlayProfile? = nil
        if index > 0 {
            resolved = try readProfileLenient(slot: index)
        }
        if resolved == nil {
            let resp = try sendAndReceive(cmd: .readProfile, length: 0x38, addr: 0x0000)
            let payload = Array(resp[8..<GoPlayConstants.frameSize])
            resolved = GoPlayHIDClient.validateAndNormalizeProfilePayload(payload, slot: index)
        }

        guard let target = resolved else {
            throw GoPlayError.invalidProfileData("无法读取有效的鼠标配置基准数据。")
        }

        return try activateProfile(target, slot: index)
    }
}

public final class GoPlayHIDClient: GoPlayTransportClient {
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private var product: GoPlayProduct?
    private var deviceSummary: GoPlayDeviceSummary?
    private var scheduledRunLoop: CFRunLoop?
    private let inputBuffer: UnsafeMutablePointer<UInt8>
    private let callbackBox = HIDCallbackBox()

    public var isConnected: Bool {
        device != nil
    }

    public var currentDeviceSummary: GoPlayDeviceSummary? {
        deviceSummary
    }

    public var onHardwareEvent: ((GoPlayHardwareEvent, [UInt8]) -> Void)? {
        get { callbackBox.onHardwareEvent }
        set { callbackBox.onHardwareEvent = newValue }
    }

    public var onRawInputReport: (([UInt8]) -> Void)? {
        get { callbackBox.onRawInputReport }
        set { callbackBox.onRawInputReport = newValue }
    }

    public var onDeviceRemoved: (() -> Void)? {
        get { callbackBox.onDeviceRemoved }
        set { callbackBox.onDeviceRemoved = newValue }
    }

    public init() {
        self.inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: GoPlayConstants.frameSize)
        self.inputBuffer.initialize(repeating: 0, count: GoPlayConstants.frameSize)
    }

    deinit {
        disconnect()
        inputBuffer.deallocate()
    }

    private static func intProperty(_ device: IOHIDDevice, _ key: String) -> Int? {
        guard let ref = IOHIDDeviceGetProperty(device, key as CFString) else { return nil }
        return (ref as? NSNumber)?.intValue
    }

    private static func stringProperty(_ device: IOHIDDevice, _ key: String) -> String? {
        guard let ref = IOHIDDeviceGetProperty(device, key as CFString) else { return nil }
        return ref as? String
    }

    public static func enumerateDevices() -> [GoPlayDeviceSummary] {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [kIOHIDVendorIDKey: GoPlayConstants.vendorID]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)
        IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        defer { IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) }

        guard let devs = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice> else { return [] }
        var summaries: [GoPlayDeviceSummary] = []
        for dev in devs {
            let vid = intProperty(dev, kIOHIDVendorIDKey) ?? 0
            let pid = intProperty(dev, kIOHIDProductIDKey) ?? 0
            let maxIn = intProperty(dev, kIOHIDMaxInputReportSizeKey) ?? 0
            let maxOut = intProperty(dev, kIOHIDMaxOutputReportSizeKey) ?? 0
            guard let prod = GoPlayProduct.fromUSBPID(pid), maxOut >= GoPlayConstants.frameSize else {
                continue
            }
            let summary = GoPlayDeviceSummary(
                productName: stringProperty(dev, kIOHIDProductKey) ?? "HUAWEI Mouse",
                vendorID: vid,
                productID: pid,
                product: prod,
                transport: stringProperty(dev, kIOHIDTransportKey) ?? "USB",
                locationID: intProperty(dev, kIOHIDLocationIDKey) ?? 0,
                maxInputReportSize: maxIn,
                maxOutputReportSize: maxOut
            )
            summaries.append(summary)
        }
        return summaries.sorted { $0.locationID < $1.locationID }
    }

    public func connect(preferredLocationID: Int? = nil) throws -> GoPlayDeviceSummary {
        disconnect()

        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [kIOHIDVendorIDKey: GoPlayConstants.vendorID]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)
        IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))

        guard let devs = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>, !devs.isEmpty else {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            throw GoPlayError.deviceNotFound
        }

        var chosen: (IOHIDDevice, GoPlayDeviceSummary)?
        for dev in devs {
            let vid = Self.intProperty(dev, kIOHIDVendorIDKey) ?? 0
            let pid = Self.intProperty(dev, kIOHIDProductIDKey) ?? 0
            let maxIn = Self.intProperty(dev, kIOHIDMaxInputReportSizeKey) ?? 0
            let maxOut = Self.intProperty(dev, kIOHIDMaxOutputReportSizeKey) ?? 0
            let loc = Self.intProperty(dev, kIOHIDLocationIDKey) ?? 0
            guard let prod = GoPlayProduct.fromUSBPID(pid), maxOut >= GoPlayConstants.frameSize else {
                continue
            }
            let summary = GoPlayDeviceSummary(
                productName: Self.stringProperty(dev, kIOHIDProductKey) ?? "HUAWEI Mouse",
                vendorID: vid,
                productID: pid,
                product: prod,
                transport: Self.stringProperty(dev, kIOHIDTransportKey) ?? "USB",
                locationID: loc,
                maxInputReportSize: maxIn,
                maxOutputReportSize: maxOut
            )
            if preferredLocationID == loc {
                chosen = (dev, summary)
                break
            }
            if chosen == nil || !prod.isDongle {
                // Prefer wired USB if both wired and dongle are plugged in, unless preferredLocationID specifies otherwise
                chosen = (dev, summary)
            }
        }

        guard let (targetDevice, summary) = chosen else {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            throw GoPlayError.deviceNotFound
        }

        let openRet = IOHIDDeviceOpen(targetDevice, IOOptionBits(kIOHIDOptionsTypeNone))
        if openRet != kIOReturnSuccess {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            if openRet == kIOReturnNotPermitted {
                throw GoPlayError.notPermitted
            }
            throw GoPlayError.setReportFailed(openRet)
        }

        guard let rl = CFRunLoopGetCurrent() else {
            IOHIDDeviceClose(targetDevice, IOOptionBits(kIOHIDOptionsTypeNone))
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            throw GoPlayError.setReportFailed(kIOReturnError)
        }
        let boxPtr = Unmanaged.passUnretained(callbackBox).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(
            targetDevice,
            inputBuffer,
            GoPlayConstants.frameSize,
            sharedHIDInputCallback,
            boxPtr
        )
        IOHIDDeviceRegisterRemovalCallback(
            targetDevice,
            sharedHIDRemovalCallback,
            boxPtr
        )
        IOHIDDeviceScheduleWithRunLoop(targetDevice, rl, CFRunLoopMode.defaultMode.rawValue)

        self.manager = mgr
        self.device = targetDevice
        self.product = summary.product
        self.deviceSummary = summary
        self.scheduledRunLoop = rl
        self.callbackBox.expectedReportId = summary.product.controlReportID
        return summary
    }

    public func disconnect() {
        callbackBox.expectedCmd = nil
        callbackBox.matchedResponse = nil
        callbackBox.runLoopToStop = nil
        if let dev = device {
            IOHIDDeviceRegisterInputReportCallback(dev, inputBuffer, GoPlayConstants.frameSize, nil, nil)
            IOHIDDeviceRegisterRemovalCallback(dev, nil, nil)
            if let rl = scheduledRunLoop {
                IOHIDDeviceUnscheduleFromRunLoop(dev, rl, CFRunLoopMode.defaultMode.rawValue)
            }
            IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let mgr = manager {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil
        manager = nil
        product = nil
        deviceSummary = nil
        scheduledRunLoop = nil
    }

    public func sendAndReceive(
        cmd: GoPlayCommand,
        length: UInt8,
        addr: UInt16 = 0,
        payload: [UInt8] = [],
        useChecksum: Bool = true,
        timeoutMs: Int = 1000,
        retries: Int = 2
    ) throws -> [UInt8] {
        guard let dev = device, let prod = product else {
            throw GoPlayError.deviceNotFound
        }
        guard let currentRL = CFRunLoopGetCurrent() else {
            throw GoPlayError.setReportFailed(kIOReturnError)
        }
        let pumpRL = scheduledRunLoop ?? currentRL
        precondition(CFEqual(currentRL, pumpRL), "GoPlayHIDClient must be called on the same thread/CFRunLoop that called connect()")

        let reportId = prod.controlReportID
        let packet = GoPlayFrame.build(
            reportId: reportId,
            cmd: cmd.rawValue,
            length: length,
            addr: addr,
            payload: payload,
            useChecksum: useChecksum
        )

        var lastError: Error = GoPlayError.timeout
        for attempt in 0..<max(1, retries) {
            if attempt > 0 {
                Thread.sleep(forTimeInterval: 0.02)
            }

            callbackBox.expectedReportId = reportId
            callbackBox.expectedCmd = cmd.rawValue
            callbackBox.matchedResponse = nil
            callbackBox.runLoopToStop = currentRL

            let ret = packet.withUnsafeBytes { rawPtr -> IOReturn in
                guard let base = rawPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                    return kIOReturnBadArgument
                }
                return IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, CFIndex(reportId), base, packet.count)
            }

            if ret != kIOReturnSuccess {
                callbackBox.expectedCmd = nil
                callbackBox.runLoopToStop = nil
                if ret == kIOReturnNotPermitted {
                    throw GoPlayError.notPermitted
                }
                throw GoPlayError.setReportFailed(ret)
            }

            let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)
            while callbackBox.matchedResponse == nil {
                let remaining = deadline.timeIntervalSinceNow
                if remaining <= 0 { break }
                CFRunLoopRunInMode(.defaultMode, min(remaining, 0.05), true)
            }

            callbackBox.expectedCmd = nil
            callbackBox.runLoopToStop = nil

            guard let resp = callbackBox.matchedResponse else {
                lastError = GoPlayError.timeout
                continue
            }

            if resp.count >= 8 && (resp[7] == 0xFF || resp[7] == 0xFE) {
                lastError = GoPlayError.invalidStatus(resp[7])
                continue
            }
            return resp
        }

        throw lastError
    }

    public static func validateAndNormalizeProfilePayload(_ rawPayload: [UInt8], slot: UInt8) -> GoPlayProfile? {
        guard rawPayload.count == GoPlayConstants.maxPayloadSize,
              Int(slot) < GoPlayConstants.profileCount else {
            return nil
        }
        let hasNonZero = rawPayload.contains(where: { $0 != 0 })
        let hasNonFF = rawPayload.contains(where: { $0 != 0xFF })
        guard hasNonZero && hasNonFF else {
            return nil
        }
        guard GoPlayPollingRate(rawValue: rawPayload[11]) != nil,
              (0..<GoPlayConstants.dpiStageCount).contains(Int(rawPayload[12])),
              GoPlayLOD(rawValue: rawPayload[13]) != nil else {
            return nil
        }

        var hasEnabledStage = false
        for i in 0..<GoPlayConstants.dpiStageCount {
            let off = 14 + i * 9
            if rawPayload[off] == 1 {
                hasEnabledStage = true
                let rawX = UInt16(rawPayload[off + 2]) | (UInt16(rawPayload[off + 3]) << 8)
                let rawY = UInt16(rawPayload[off + 4]) | (UInt16(rawPayload[off + 5]) << 8)
                guard rawX <= 599, rawY <= 599 else {
                    return nil
                }
            }
        }
        guard hasEnabledStage else {
            return nil
        }

        var normalized = rawPayload
        normalized[0] = slot
        return try? GoPlayProfile(bytes: normalized)
    }

    public static func resolvedKeyCount(from deviceInfo: [UInt8]) -> Int {
        if deviceInfo.count > 5 && (5...16).contains(Int(deviceInfo[5])) {
            return Int(deviceInfo[5])
        }
        return 5
    }

    /// Extracts key bytes from a cmd 0x08 response frame.
    /// Per HUAWEI GoPlay.exe (0x519450), resp[8..9] are 2 header bytes and key data begins at resp[10].
    public static func extractCmd08KeyChunk(from resp: [UInt8], expectedLen: Int) -> [UInt8] {
        let start = 10
        guard resp.count > start else { return [] }
        let end = min(resp.count, start + expectedLen)
        return Array(resp[start..<end])
    }
}

/// Unified multi-transport client supporting USB Wired, NearLink Dongle (IOKit HID),
/// and Bluetooth LE (CoreBluetooth GATT) with automatic priority: Wired -> Dongle -> Bluetooth LE.
public final class GoPlayClient: GoPlayTransportClient {
    private let hidClient = GoPlayHIDClient()
    private let bleClient = GoPlayBLEClient()
    private var activeTransport: GoPlayTransportClient?

    public var onHardwareEvent: ((GoPlayHardwareEvent, [UInt8]) -> Void)? {
        didSet {
            hidClient.onHardwareEvent = onHardwareEvent
            bleClient.onHardwareEvent = onHardwareEvent
        }
    }

    public var onRawInputReport: (([UInt8]) -> Void)? {
        didSet {
            hidClient.onRawInputReport = onRawInputReport
            bleClient.onRawInputReport = onRawInputReport
        }
    }

    public var onDeviceRemoved: (() -> Void)? {
        didSet {
            hidClient.onDeviceRemoved = { [weak self] in
                guard let self, self.activeTransport === self.hidClient else { return }
                self.onDeviceRemoved?()
            }
            bleClient.onDeviceRemoved = { [weak self] in
                guard let self, self.activeTransport === self.bleClient else { return }
                self.onDeviceRemoved?()
            }
        }
    }

    public init() {}

    deinit {
        disconnect()
    }

    public var isConnected: Bool {
        activeTransport?.isConnected ?? false
    }

    public var currentDeviceSummary: GoPlayDeviceSummary? {
        activeTransport?.currentDeviceSummary
    }

    public var configCommitDelaySeconds: TimeInterval {
        activeTransport?.configCommitDelaySeconds ?? 0.005
    }

    public func enumerateConnectedBLEDevices() -> [GoPlayDeviceSummary] {
        bleClient.enumerateConnectedDevices()
    }

    public func connect(
        preferredLocationID: Int? = nil,
        allowBluetoothFallback: Bool = true,
        allowBluetoothActiveScan: Bool = false
    ) throws -> GoPlayDeviceSummary {
        disconnect()

        var hidError: Error?
        do {
            let summary = try hidClient.connect(preferredLocationID: preferredLocationID)
            // If a NearLink dongle is plugged in while the user switched the mouse to Bluetooth LE,
            // fall back seamlessly to a paired BLE mouse when Bluetooth is not denied/restricted.
            if summary.product.isDongle,
               allowBluetoothFallback,
               !GoPlayBluetoothAccessStatus.current().isDeniedOrRestricted {
                let awake = (try? hidClient.ensureAwakeIfDongle()) ?? false
                if !awake, let bleSummary = try? bleClient.connect(allowActiveScan: false) {
                    hidClient.disconnect()
                    activeTransport = bleClient
                    return bleSummary
                }
            }
            activeTransport = hidClient
            return summary
        } catch {
            hidError = error
        }

        if allowBluetoothFallback {
            let hidNotPermitted = (hidError as? GoPlayError) == .notPermitted
            let bleAuth = GoPlayBluetoothAccessStatus.current()
            if !bleAuth.isDeniedOrRestricted {
                do {
                    let summary = try bleClient.connect(allowActiveScan: allowBluetoothActiveScan)
                    activeTransport = bleClient
                    return summary
                } catch let bleErr as GoPlayError {
                    if hidNotPermitted {
                        throw GoPlayError.notPermitted
                    }
                    switch bleErr {
                    case .bluetoothUnauthorized, .bleOperationFailed:
                        throw bleErr
                    default:
                        throw hidError ?? bleErr
                    }
                } catch {
                    if hidNotPermitted {
                        throw GoPlayError.notPermitted
                    }
                    throw hidError ?? error
                }
            }
        }

        throw hidError ?? GoPlayError.deviceNotFound
    }

    public func disconnect() {
        hidClient.disconnect()
        bleClient.disconnect()
        activeTransport = nil
    }

    public func sendAndReceive(
        cmd: GoPlayCommand,
        length: UInt8,
        addr: UInt16 = 0,
        payload: [UInt8] = [],
        useChecksum: Bool = true,
        timeoutMs: Int = 1000,
        retries: Int = 2
    ) throws -> [UInt8] {
        guard let activeTransport else {
            throw GoPlayError.deviceNotFound
        }
        return try activeTransport.sendAndReceive(
            cmd: cmd,
            length: length,
            addr: addr,
            payload: payload,
            useChecksum: useChecksum,
            timeoutMs: timeoutMs,
            retries: retries
        )
    }

    public func fallbackFirmwareVersion() -> (version: String, raw: [UInt8])? {
        activeTransport?.fallbackFirmwareVersion()
    }

    public func fallbackBatteryInfo() -> GoPlayBatteryInfo? {
        activeTransport?.fallbackBatteryInfo()
    }
}
