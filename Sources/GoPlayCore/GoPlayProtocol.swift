import Foundation

public enum GoPlayConstants {
    public static let vendorID: Int = 0x12D1
    public static let frameSize: Int = 64
    public static let maxPayloadSize: Int = 56
    public static let minDPI: Int = 100
    public static let maxDPI: Int = 30000
    public static let dpiStep: Int = 50
    public static let profileCount: Int = 5
    public static let dpiStageCount: Int = 4
    public static let profileNames: [String] = ["默认", "办公", "游戏配置1", "游戏配置2", "游戏配置3"]

    /// Fixed CD28 / CD28S DPI stage LED indicator colors verified from Skin/DPIControlUI/dpi_{red,yellow,blue,purple}.png
    /// and hardware LED behavior (Stage 1: Red, Stage 2: Green, Stage 3: Blue, Stage 4: White).
    public static let dpiStageIndicatorColors: [GoPlayRGB] = [
        GoPlayRGB(r: 229, g: 61, b: 36),
        GoPlayRGB(r: 0, g: 204, b: 146),
        GoPlayRGB(r: 72, g: 173, b: 221),
        GoPlayRGB(r: 255, g: 255, b: 255),
    ]
    public static let dpiStageColorNames: [String] = ["红光", "绿光", "蓝光", "白光"]

    public static func dpiStageIndicatorColor(for index: Int) -> GoPlayRGB {
        let count = dpiStageIndicatorColors.count
        let normalized = ((index % count) + count) % count
        return dpiStageIndicatorColors[normalized]
    }

    public static func profileName(for index: UInt8) -> String {
        let idx = Int(index)
        guard profileNames.indices.contains(idx) else { return "配置 \(idx + 1)" }
        return profileNames[idx]
    }
}

public enum GoPlayConnectionMode: String, Equatable, Sendable {
    case wired
    case dongle
    case bluetooth
}

public enum GoPlayProduct: Int, CaseIterable, Sendable {
    case wiredDA = 0x10DA
    case dongleDB = 0x10DB
    case wiredDC = 0x10DC
    case dongleDD = 0x10DD
    /// Synthetic non-USB identifiers for Bluetooth LE connections (mirrors Windows 0x112D1 internal BLE mode).
    case bluetoothCD28S = 0x110DA
    case bluetoothCD28 = 0x110DC

    public var connectionMode: GoPlayConnectionMode {
        switch self {
        case .wiredDA, .wiredDC:
            return .wired
        case .dongleDB, .dongleDD:
            return .dongle
        case .bluetoothCD28S, .bluetoothCD28:
            return .bluetooth
        }
    }

    public var isDongle: Bool {
        connectionMode == .dongle
    }

    public var isBluetooth: Bool {
        connectionMode == .bluetooth
    }

    /// From HUAWEI GoPlay.exe PID table (0x410da9..0x4113c1):
    /// 0x10DA/0x10DB -> CD28S (竞技版), 0x10DC/0x10DD -> CD28 (专业版).
    public var isCompetitiveEdition: Bool {
        switch self {
        case .wiredDA, .dongleDB, .bluetoothCD28S:
            return true
        case .wiredDC, .dongleDD, .bluetoothCD28:
            return false
        }
    }

    public var modelDisplayName: String {
        isCompetitiveEdition ? "华为星跃鼠标 GT（竞技版）" : "华为星跃鼠标 GT（专业版）"
    }

    /// Control report ID byte inside the 64-byte GoPlay command frame.
    /// Verified from HUAWEI GoPlay.exe 0x4f44a0..0x4f4568:
    /// Wired (mode 1) = 0x04, NearLink Dongle (mode 2) = 0x05, Bluetooth LE (mode 3) = 0x04.
    public var controlReportID: UInt8 {
        isDongle ? 0x05 : 0x04
    }

    public var modeName: String {
        switch connectionMode {
        case .dongle:
            return "星闪接收器 (NearLink Dongle)"
        case .wired:
            return "USB 有线"
        case .bluetooth:
            return "蓝牙连接 (Bluetooth LE)"
        }
    }

    public var shortModeName: String {
        switch connectionMode {
        case .dongle:
            return "星闪"
        case .wired:
            return "有线"
        case .bluetooth:
            return "蓝牙"
        }
    }

    /// Resolves CD28 (专业版) vs CD28S (竞技版) for Bluetooth LE peripherals.
    /// Note: CD28 hardware can report firmware strings starting with "CD28S", so the
    /// advertised BLE peripheral name ("HUAWEI Mouse CD28-xx" vs "CD28S") takes precedence.
    public static func bluetoothProduct(bleName: String?, firmwareVersion: String? = nil) -> GoPlayProduct {
        if let name = bleName?.uppercased() {
            if name.contains("CD28S") {
                return .bluetoothCD28S
            }
            if name.contains("CD28") {
                return .bluetoothCD28
            }
        }
        if let fw = firmwareVersion?.uppercased(), fw.contains("CD28S") {
            return .bluetoothCD28S
        }
        return .bluetoothCD28
    }

    /// USB product cases only (for IOKit USB HID PID matching).
    public static func fromUSBPID(_ pid: Int) -> GoPlayProduct? {
        switch pid {
        case 0x10DA: return .wiredDA
        case 0x10DB: return .dongleDB
        case 0x10DC: return .wiredDC
        case 0x10DD: return .dongleDD
        default: return nil
        }
    }
}

public enum GoPlayCommand: UInt8, Sendable {
    case beginConfig = 0x01
    case endConfig = 0x02
    case deviceInfo = 0x03
    case readProfile = 0x05
    case writeProfile = 0x06
    case readDefaultKeys = 0x07
    case readKeys = 0x08
    case writeKeys = 0x09
    case writeMacros = 0x15
    case battery = 0x1A
    case dongleOnlinePing = 0xAA
    case firmwareVersion = 0xF9
}

public enum GoPlayPollingRate: UInt8, CaseIterable, Identifiable, Sendable {
    case hz125 = 0
    case hz250 = 1
    case hz500 = 2
    case hz1000 = 3
    case hz2000 = 4
    case hz4000 = 5
    case hz8000 = 6

    public var id: UInt8 { rawValue }

    public var hz: Int {
        switch self {
        case .hz125: return 125
        case .hz250: return 250
        case .hz500: return 500
        case .hz1000: return 1000
        case .hz2000: return 2000
        case .hz4000: return 4000
        case .hz8000: return 8000
        }
    }

    public var label: String { "\(hz) Hz" }

    public init?(hz: Int) {
        guard let match = Self.allCases.first(where: { $0.hz == hz }) else { return nil }
        self = match
    }

    public static func supportedRates(
        mode: GoPlayConnectionMode,
        current: GoPlayPollingRate? = nil
    ) -> [GoPlayPollingRate] {
        var rates: [GoPlayPollingRate]
        switch mode {
        case .wired:
            rates = [.hz125, .hz250, .hz500, .hz1000, .hz2000, .hz4000, .hz8000]
        case .dongle:
            rates = [.hz125, .hz250, .hz500, .hz1000, .hz2000, .hz4000]
        case .bluetooth:
            rates = [.hz125]
        }
        if let current, !rates.contains(current) {
            rates.append(current)
            rates.sort { $0.rawValue < $1.rawValue }
        }
        return rates
    }

    public static func supportedRates(isDongle: Bool, current: GoPlayPollingRate? = nil) -> [GoPlayPollingRate] {
        supportedRates(mode: isDongle ? .dongle : .wired, current: current)
    }
}

public enum GoPlayLOD: UInt8, CaseIterable, Identifiable, Sendable {
    case low = 0
    case middle = 1
    case high = 2

    public var id: UInt8 { rawValue }

    public var displayName: String {
        switch self {
        case .low: return "低 (Low)"
        case .middle: return "中 (Middle)"
        case .high: return "高 (High)"
        }
    }

    public var shortName: String {
        switch self {
        case .low: return "低"
        case .middle: return "中"
        case .high: return "高"
        }
    }

    public var cliName: String {
        switch self {
        case .low: return "low"
        case .middle: return "middle"
        case .high: return "high"
        }
    }

    public init?(cliName: String) {
        switch cliName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "low", "0": self = .low
        case "middle", "mid", "1": self = .middle
        case "high", "2": self = .high
        default: return nil
        }
    }
}

public struct GoPlayRGB: Equatable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    public var isLightColor: Bool {
        (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) >= 210.0
    }

    public var hexString: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }
}

public struct GoPlayDPIStage: Equatable, Sendable {
    public var enabled: Bool
    public var xyIndependent: Bool
    public var dpiX: Int
    public var dpiY: Int
    public var color: GoPlayRGB

    public init(
        enabled: Bool,
        xyIndependent: Bool,
        dpiX: Int,
        dpiY: Int,
        color: GoPlayRGB
    ) {
        self.enabled = enabled
        self.xyIndependent = xyIndependent
        self.dpiX = Self.clampAndRoundDPI(dpiX)
        self.dpiY = Self.clampAndRoundDPI(xyIndependent ? dpiY : dpiX)
        self.color = color
    }

    public static func clampAndRoundDPI(_ dpi: Int) -> Int {
        let clamped = min(GoPlayConstants.maxDPI, max(GoPlayConstants.minDPI, dpi))
        let rounded = ((clamped + (GoPlayConstants.dpiStep / 2)) / GoPlayConstants.dpiStep) * GoPlayConstants.dpiStep
        return min(GoPlayConstants.maxDPI, max(GoPlayConstants.minDPI, rounded))
    }

    public static func decodeDPI(_ raw: UInt16) -> Int {
        (Int(raw) + 1) * GoPlayConstants.dpiStep
    }

    public static func encodeDPI(_ dpi: Int) -> UInt16 {
        let normalized = clampAndRoundDPI(dpi)
        return UInt16((normalized / GoPlayConstants.dpiStep) - 1)
    }

    public init(bytes: [UInt8]) throws {
        guard bytes.count == 9 else {
            throw GoPlayError.invalidProfileData("Expected 9 bytes for DPI stage, got \(bytes.count)")
        }
        let enabled = bytes[0] != 0
        let xyIndependent = bytes[1] != 0
        let rawX = UInt16(bytes[2]) | (UInt16(bytes[3]) << 8)
        let rawY = UInt16(bytes[4]) | (UInt16(bytes[5]) << 8)
        let x = Self.decodeDPI(rawX)
        let y = Self.decodeDPI(rawY)
        self.enabled = enabled
        self.xyIndependent = xyIndependent
        self.dpiX = x
        self.dpiY = xyIndependent ? y : x
        self.color = GoPlayRGB(r: bytes[6], g: bytes[7], b: bytes[8])
    }

    public func toBytes() -> [UInt8] {
        let normX = Self.clampAndRoundDPI(dpiX)
        let normY = Self.clampAndRoundDPI(xyIndependent ? dpiY : normX)
        let rawX = Self.encodeDPI(normX)
        let rawY = Self.encodeDPI(normY)
        return [
            enabled ? 1 : 0,
            xyIndependent ? 1 : 0,
            UInt8(rawX & 0xFF),
            UInt8((rawX >> 8) & 0xFF),
            UInt8(rawY & 0xFF),
            UInt8((rawY >> 8) & 0xFF),
            color.r,
            color.g,
            color.b,
        ]
    }
}

public enum GoPlayDPIScale {
    private static let splitPosition: Double = 0.65
    private static let splitDPI: Double = 4000.0
    private static let minDPI: Double = Double(GoPlayConstants.minDPI)
    private static let maxDPI: Double = Double(GoPlayConstants.maxDPI)

    public static func sliderPosition(for dpi: Int) -> Double {
        let clamped = Double(GoPlayDPIStage.clampAndRoundDPI(dpi))
        if clamped <= splitDPI {
            return ((clamped - minDPI) / (splitDPI - minDPI)) * splitPosition
        }
        return splitPosition + ((clamped - splitDPI) / (maxDPI - splitDPI)) * (1.0 - splitPosition)
    }

    public static func dpi(for position: Double) -> Int {
        let t = min(1.0, max(0.0, position))
        let rawDpi: Double
        if t <= splitPosition {
            rawDpi = minDPI + (t / splitPosition) * (splitDPI - minDPI)
        } else {
            rawDpi = splitDPI + ((t - splitPosition) / (1.0 - splitPosition)) * (maxDPI - splitDPI)
        }
        return GoPlayDPIStage.clampAndRoundDPI(Int(rawDpi.rounded()))
    }
}

public struct GoPlayProfile: Equatable, Sendable {
    public var rawBytes: [UInt8]
    public var profileIndex: UInt8
    public var ledRGB: GoPlayRGB
    public var pollingRate: GoPlayPollingRate
    public var activeDpiStage: Int
    public var lod: GoPlayLOD
    public var dpiStages: [GoPlayDPIStage]
    public var sniperKeyIndex: UInt8
    public var sniperDpi: Int

    public init(bytes: [UInt8]) throws {
        guard bytes.count == GoPlayConstants.maxPayloadSize else {
            throw GoPlayError.invalidProfileData("Expected 56 bytes for profile block, got \(bytes.count)")
        }
        let profileIdx = bytes[0]
        guard Int(profileIdx) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Invalid profileIndex \(profileIdx)")
        }
        guard let rate = GoPlayPollingRate(rawValue: bytes[11]) else {
            throw GoPlayError.invalidProfileData("Unsupported pollingRate raw byte \(bytes[11])")
        }
        let activeStage = Int(bytes[12])
        guard (0..<GoPlayConstants.dpiStageCount).contains(activeStage) else {
            throw GoPlayError.invalidProfileData("Invalid activeDpiStage \(activeStage)")
        }
        guard let lod = GoPlayLOD(rawValue: bytes[13]) else {
            throw GoPlayError.invalidProfileData("Unsupported LOD raw byte \(bytes[13])")
        }

        var stages: [GoPlayDPIStage] = []
        stages.reserveCapacity(GoPlayConstants.dpiStageCount)
        for i in 0..<GoPlayConstants.dpiStageCount {
            let off = 14 + i * 9
            let chunk = Array(bytes[off..<(off + 9)])
            stages.append(try GoPlayDPIStage(bytes: chunk))
        }

        let rawSniper = UInt16(bytes[51]) | (UInt16(bytes[52]) << 8)
        let decodedSniper = rawSniper == 0 ? 900 : GoPlayDPIStage.clampAndRoundDPI(GoPlayDPIStage.decodeDPI(rawSniper))

        self.rawBytes = bytes
        self.profileIndex = profileIdx
        self.ledRGB = GoPlayRGB(r: bytes[6], g: bytes[7], b: bytes[8])
        self.pollingRate = rate
        self.activeDpiStage = activeStage
        self.lod = lod
        self.dpiStages = stages
        self.sniperKeyIndex = bytes[50]
        self.sniperDpi = decodedSniper
    }

    public func toBytes() throws -> [UInt8] {
        guard rawBytes.count == GoPlayConstants.maxPayloadSize else {
            throw GoPlayError.invalidProfileData("Invalid backing buffer size \(rawBytes.count)")
        }
        guard Int(profileIndex) < GoPlayConstants.profileCount else {
            throw GoPlayError.invalidProfileData("Invalid profileIndex \(profileIndex)")
        }
        guard dpiStages.count == GoPlayConstants.dpiStageCount else {
            throw GoPlayError.invalidProfileData("Expected 4 DPI stages")
        }
        guard dpiStages.contains(where: { $0.enabled }) else {
            throw GoPlayError.invalidProfileData("至少需要保留 1 个启用的 DPI 档位")
        }
        guard (0..<GoPlayConstants.dpiStageCount).contains(activeDpiStage) else {
            throw GoPlayError.invalidProfileData("Invalid activeDpiStage \(activeDpiStage)")
        }

        var out = rawBytes
        out[0] = profileIndex
        out[6] = ledRGB.r
        out[7] = ledRGB.g
        out[8] = ledRGB.b
        out[11] = pollingRate.rawValue
        out[12] = UInt8(activeDpiStage)
        out[13] = lod.rawValue

        for i in 0..<GoPlayConstants.dpiStageCount {
            let off = 14 + i * 9
            let stageBytes = dpiStages[i].toBytes()
            out.replaceSubrange(off..<(off + 9), with: stageBytes)
        }

        let origRawSniper = UInt16(rawBytes[51]) | (UInt16(rawBytes[52]) << 8)
        let origSniperDpi = origRawSniper == 0 ? 900 : GoPlayDPIStage.clampAndRoundDPI(GoPlayDPIStage.decodeDPI(origRawSniper))
        if sniperKeyIndex != rawBytes[50] || sniperDpi != origSniperDpi {
            let encodedSniper = GoPlayDPIStage.encodeDPI(sniperDpi)
            out[50] = sniperKeyIndex
            out[51] = UInt8(encodedSniper & 0xFF)
            out[52] = UInt8((encodedSniper >> 8) & 0xFF)
            out[53] = UInt8(encodedSniper & 0xFF)
            out[54] = UInt8((encodedSniper >> 8) & 0xFF)
        }
        return out
    }
}

public struct GoPlayBatteryInfo: Equatable, Sendable {
    public let percentage: Int
    public let rawPercentage: UInt8
    public let powerState: UInt8
    public let rawBytes: [UInt8]

    public var isCharging: Bool {
        powerState == 1
    }

    public var stateDescription: String {
        switch powerState {
        case 0: return "电池供电"
        case 1: return "充电中 / 外接供电"
        default: return "状态(\(powerState))"
        }
    }

    public init(percentage: Int, rawPercentage: UInt8, powerState: UInt8, rawBytes: [UInt8]) {
        self.percentage = max(1, min(100, percentage))
        self.rawPercentage = rawPercentage
        self.powerState = powerState
        self.rawBytes = rawBytes
    }

    public func updating(percentage: Int? = nil, powerState: UInt8? = nil) -> GoPlayBatteryInfo {
        let nextPct = percentage.map { max(1, min(100, $0)) } ?? self.percentage
        let nextRawPct = percentage.map { UInt8(max(0, min(255, $0))) } ?? self.rawPercentage
        let nextState = powerState ?? self.powerState
        var nextRaw = self.rawBytes
        if nextRaw.count >= 2 {
            nextRaw[0] = nextRawPct
            nextRaw[1] = nextState
        }
        return GoPlayBatteryInfo(
            percentage: nextPct,
            rawPercentage: nextRawPct,
            powerState: nextState,
            rawBytes: nextRaw
        )
    }

    public init(respBytes: [UInt8]) {
        let rawPct = respBytes.count > 8 ? respBytes[8] : 0
        self.rawPercentage = rawPct
        self.percentage = max(1, min(100, Int(rawPct)))
        self.powerState = respBytes.count > 9 ? respBytes[9] : 0
        if respBytes.count >= 14 {
            self.rawBytes = Array(respBytes[8..<14])
        } else {
            self.rawBytes = []
        }
    }
}

public struct GoPlayDeviceSummary: Equatable, Sendable, Identifiable {
    public let productName: String
    public let vendorID: Int
    public let productID: Int
    public let product: GoPlayProduct
    public let transport: String
    public let locationID: Int
    public let maxInputReportSize: Int
    public let maxOutputReportSize: Int
    public let peripheralIdentifier: String?

    public init(
        productName: String,
        vendorID: Int,
        productID: Int,
        product: GoPlayProduct,
        transport: String,
        locationID: Int,
        maxInputReportSize: Int,
        maxOutputReportSize: Int,
        peripheralIdentifier: String? = nil
    ) {
        self.productName = productName
        self.vendorID = vendorID
        self.productID = productID
        self.product = product
        self.transport = transport
        self.locationID = locationID
        self.maxInputReportSize = maxInputReportSize
        self.maxOutputReportSize = maxOutputReportSize
        self.peripheralIdentifier = peripheralIdentifier
    }

    public var id: String {
        if let peripheralIdentifier, !peripheralIdentifier.isEmpty {
            return "BLE-\(peripheralIdentifier)"
        }
        return String(format: "%04X-%04X-%08X", vendorID, productID, locationID)
    }
}

public struct GoPlayLiveState: Equatable, Sendable {
    public let device: GoPlayDeviceSummary
    public let isAwake: Bool
    public let activeProfileIndex: UInt8
    public let profile: GoPlayProfile

    public init(
        device: GoPlayDeviceSummary,
        isAwake: Bool,
        activeProfileIndex: UInt8,
        profile: GoPlayProfile
    ) {
        self.device = device
        self.isAwake = isAwake
        self.activeProfileIndex = activeProfileIndex
        self.profile = profile
    }
}

public enum GoPlayHardwareEvent: Equatable, Sendable {
    case dpiButtonPressed
    case profileButtonPressed
    case stateChanged(activeProfile: Int?, activeDpiStage: Int?)
    case batteryLevel(Int)
    case powerState(UInt8)
    case dongleLinkChanged(isAwake: Bool)

    public static func parse(inputReport bytes: [UInt8]) -> GoPlayHardwareEvent? {
        guard bytes.count >= 3 else { return nil }
        let reportId = bytes[0]

        if reportId == 0x02 {
            let low = bytes[1]
            let high = bytes[2]
            let cmdWord = (UInt16(high) << 8) | UInt16(low)
            guard cmdWord != 0 else { return nil }

            if cmdWord == 0x0401 || cmdWord == 0x0402 {
                return .dpiButtonPressed
            }
            if cmdWord == 0x0403 || (0x0500...0x05FF).contains(cmdWord) || (0x0A00...0x0AFF).contains(cmdWord) {
                return .profileButtonPressed
            }
            if low == 0x0C && (high == 0x00 || high == 0x01 || high == 0xFF) {
                return .dongleLinkChanged(isAwake: high != 0)
            }
            if (0x0700...0x0764).contains(cmdWord) {
                return .batteryLevel(Int(cmdWord - 0x0700))
            }
            if (0x0D00...0x0DFF).contains(cmdWord) {
                return .powerState(UInt8(cmdWord - 0x0D00))
            }
            if high == 0x10 {
                let prof = Int(low & 0x0F)
                let validProf = (0..<GoPlayConstants.profileCount).contains(prof) ? prof : nil
                return .stateChanged(activeProfile: validProf, activeDpiStage: nil)
            }
            if high == 0x11 {
                let prof = Int(low & 0x0F)
                let stage = Int((low >> 4) & 0x0F)
                let validProf = (0..<GoPlayConstants.profileCount).contains(prof) ? prof : nil
                let validStage = (0..<GoPlayConstants.dpiStageCount).contains(stage) ? stage : nil
                return .stateChanged(activeProfile: validProf, activeDpiStage: validStage)
            }
            if (high & 0x80) != 0 {
                let prof = Int(high & 0x0F)
                let subType = (high & 0x70) >> 4
                let validProf = (0..<GoPlayConstants.profileCount).contains(prof) ? prof : nil
                let validStage: Int? = {
                    guard subType == 2 && (low & 0x80) == 0 else { return nil }
                    let s = Int(low & 0x7F)
                    return (0..<GoPlayConstants.dpiStageCount).contains(s) ? s : nil
                }()
                if validProf != nil || validStage != nil {
                    return .stateChanged(activeProfile: validProf, activeDpiStage: validStage)
                }
            }
            return nil
        }

        if reportId == 0x03 {
            let val = bytes[1]
            let tag = bytes[2]
            if tag == 0x04 {
                if val == 0x01 || val == 0x02 {
                    return .dpiButtonPressed
                }
                if val == 0x03 {
                    return .profileButtonPressed
                }
            }
            if tag == 0x05 {
                let validProf = (0..<GoPlayConstants.profileCount).contains(Int(val)) ? Int(val) : nil
                return validProf != nil
                    ? .stateChanged(activeProfile: validProf, activeDpiStage: nil)
                    : .profileButtonPressed
            }
            if tag == 0x07 && val <= 100 {
                return .batteryLevel(Int(val))
            }
            if tag == 0x0D {
                return .powerState(val)
            }
            if tag == 0x08 {
                return .dongleLinkChanged(isAwake: val == 0xFF)
            }
            return nil
        }

        return nil
    }
}

public struct GoPlaySnapshot: Equatable, Sendable {
    public let device: GoPlayDeviceSummary
    public let isAwake: Bool
    public let battery: GoPlayBatteryInfo
    public let firmwareVersion: String
    public let firmwareRawBytes: [UInt8]
    public let deviceInfoRawBytes: [UInt8]
    public let defaultKeyTableRawBytes: [UInt8]
    public let keyTableRawBytes: [UInt8]
    public let keyTable: GoPlayKeyTable
    public let activeProfileIndex: UInt8
    public let profile: GoPlayProfile
    public let capturedAt: Date

    public init(
        device: GoPlayDeviceSummary,
        isAwake: Bool,
        battery: GoPlayBatteryInfo,
        firmwareVersion: String,
        firmwareRawBytes: [UInt8],
        deviceInfoRawBytes: [UInt8],
        defaultKeyTableRawBytes: [UInt8] = [],
        keyTableRawBytes: [UInt8] = [],
        activeProfileIndex: UInt8,
        profile: GoPlayProfile,
        capturedAt: Date = Date()
    ) {
        self.device = device
        self.isAwake = isAwake
        self.battery = battery
        self.firmwareVersion = firmwareVersion
        self.firmwareRawBytes = firmwareRawBytes
        self.deviceInfoRawBytes = deviceInfoRawBytes
        self.defaultKeyTableRawBytes = defaultKeyTableRawBytes
        self.keyTableRawBytes = keyTableRawBytes
        self.keyTable = GoPlayKeyTable(rawBytes: keyTableRawBytes, defaultRawBytes: defaultKeyTableRawBytes)
        self.activeProfileIndex = activeProfileIndex
        self.profile = profile
        self.capturedAt = capturedAt
    }

    public init(
        device: GoPlayDeviceSummary,
        isAwake: Bool,
        battery: GoPlayBatteryInfo,
        firmwareVersion: String,
        firmwareRawBytes: [UInt8],
        deviceInfoRawBytes: [UInt8],
        defaultKeyTableRawBytes: [UInt8],
        keyTableRawBytes: [UInt8],
        keyTable: GoPlayKeyTable,
        activeProfileIndex: UInt8,
        profile: GoPlayProfile,
        capturedAt: Date = Date()
    ) {
        self.device = device
        self.isAwake = isAwake
        self.battery = battery
        self.firmwareVersion = firmwareVersion
        self.firmwareRawBytes = firmwareRawBytes
        self.deviceInfoRawBytes = deviceInfoRawBytes
        self.defaultKeyTableRawBytes = defaultKeyTableRawBytes
        self.keyTableRawBytes = keyTableRawBytes
        self.keyTable = keyTable
        self.activeProfileIndex = activeProfileIndex
        self.profile = profile
        self.capturedAt = capturedAt
    }

    public func updating(
        profile: GoPlayProfile? = nil,
        activeProfileIndex: UInt8? = nil,
        battery: GoPlayBatteryInfo? = nil,
        isAwake: Bool? = nil
    ) -> GoPlaySnapshot {
        GoPlaySnapshot(
            device: device,
            isAwake: isAwake ?? self.isAwake,
            battery: battery ?? self.battery,
            firmwareVersion: firmwareVersion,
            firmwareRawBytes: firmwareRawBytes,
            deviceInfoRawBytes: deviceInfoRawBytes,
            defaultKeyTableRawBytes: defaultKeyTableRawBytes,
            keyTableRawBytes: keyTableRawBytes,
            keyTable: keyTable,
            activeProfileIndex: activeProfileIndex ?? self.activeProfileIndex,
            profile: profile ?? self.profile,
            capturedAt: Date()
        )
    }

    public var modelDisplayName: String {
        device.product.modelDisplayName
    }
}

public enum GoPlayFrame {
    public static func checksum16(_ packet: [UInt8]) -> UInt16 {
        guard packet.count >= 4 else { return 0 }
        var sum: UInt32 = 0
        for i in 3..<packet.count {
            sum &+= UInt32(packet[i])
        }
        return UInt16(sum & 0xFFFF)
    }

    public static func build(
        reportId: UInt8,
        cmd: UInt8,
        length: UInt8,
        addr: UInt16 = 0,
        payload: [UInt8] = [],
        useChecksum: Bool = true
    ) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: GoPlayConstants.frameSize)
        buf[0] = reportId
        buf[3] = cmd
        buf[4] = length
        buf[5] = UInt8(addr & 0xFF)
        buf[6] = UInt8((addr >> 8) & 0xFF)
        buf[7] = 0x00

        let copyCount = min(payload.count, GoPlayConstants.maxPayloadSize)
        if copyCount > 0 {
            buf.replaceSubrange(8..<(8 + copyCount), with: payload[0..<copyCount])
        }

        if useChecksum {
            let sum = checksum16(buf)
            buf[1] = UInt8(sum & 0xFF)
            buf[2] = UInt8((sum >> 8) & 0xFF)
        }
        return buf
    }

    public static func hexString(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    public static func asciiString(_ bytes: [UInt8]) -> String {
        let trimmed = bytes.prefix(while: { $0 != 0 })
        return String(trimmed.map { ($0 >= 0x20 && $0 <= 0x7E) ? Character(UnicodeScalar($0)) : "." })
    }
}

// MARK: - Bluetooth LE GATT Framing (Reverse-Engineered from evsBleCommunit.dll & HUAWEI GoPlay.exe)

public enum GoPlayBLEConstants {
    /// Vendor GATT Service & TX/RX Characteristics from evsBleCommunit.dll (.rdata 0x10024fb4..0x10024fe3).
    public static let primaryServiceUUIDString = "7060C04A-1C61-968C-1840-535522CF426D"
    public static let primaryTxCharacteristicUUIDString = "7060C14A-1C61-968C-1840-535522CF426D"
    public static let primaryRxCharacteristicUUIDString = "7060C24A-1C61-968C-1840-535522CF426D"

    /// Byte-reversed fallback UUIDs in case a firmware revision advertises reversed 128-bit order.
    public static let alternateServiceUUIDString = "6D42CF22-5553-4018-968C-1C617060C04A"
    public static let alternateTxCharacteristicUUIDString = "6D42CF22-5553-4018-968C-1C617060C14A"
    public static let alternateRxCharacteristicUUIDString = "6D42CF22-5553-4018-968C-1C617060C24A"

    /// Standard BLE GATT Services used for connected HID peripheral discovery & battery fallback.
    public static let hidServiceUUIDString = "1812"
    public static let batteryServiceUUIDString = "180F"
    public static let batteryLevelCharacteristicUUIDString = "2A19"

    /// Handshake written to TX immediately after enabling RX notifications (`TestDeviceIsConnected`).
    public static let handshakeEnablePacket: [UInt8] = [0x01, 0x00]

    /// Service multiplexer prefix bytes on the vendor GATT channel.
    public static let mouseServiceID: UInt8 = 0x2E
    public static let stdMbbServiceID: UInt8 = 0x2C
    public static let stdMbbVersionQueryPacket: [UInt8] = [0x2C, 0x06, 0x01]

    public static let vendorServiceUUIDStrings: [String] = [
        primaryServiceUUIDString,
        alternateServiceUUIDString,
    ]

    public static let txCharacteristicUUIDStrings: [String] = [
        primaryTxCharacteristicUUIDString,
        alternateTxCharacteristicUUIDString,
    ]

    public static let rxCharacteristicUUIDStrings: [String] = [
        primaryRxCharacteristicUUIDString,
        alternateRxCharacteristicUUIDString,
    ]
}

public enum GoPlayBLEIncomingFrame: Equatable, Sendable {
    case mouseCommandResponse([UInt8])
    case hardwareEvent(GoPlayHardwareEvent, rawPayload: [UInt8])
    case stdMbbVersion(String, rawBytes: [UInt8])
    case unknown([UInt8])
}

public enum GoPlayBLEProtocol {
    /// Prepends the 0x2E BleMouse service ID to a 64-byte GoPlay command packet (total 65 bytes).
    public static func wrapMousePacket(_ packet64: [UInt8]) -> [UInt8] {
        var wrapped: [UInt8] = []
        wrapped.reserveCapacity(packet64.count + 1)
        wrapped.append(GoPlayBLEConstants.mouseServiceID)
        wrapped.append(contentsOf: packet64)
        return wrapped
    }

    /// Matches an incoming 64-byte BLE response (with leading 0x2E stripped) against the pending TX packet.
    /// Exact predicate from evsBleCommunit.dll (0x100140d0): bytes [0], [3], [5], [6] must match
    /// (except cmd 0xF9 firmware version where bytes [4..17] carry the ASCII version string).
    public static func matchesMouseResponse(_ response64: [UInt8], to txPacket64: [UInt8]) -> Bool {
        guard response64.count == GoPlayConstants.frameSize,
              txPacket64.count == GoPlayConstants.frameSize else {
            return false
        }
        guard response64[0] == txPacket64[0] && response64[3] == txPacket64[3] else {
            return false
        }
        if txPacket64[3] == GoPlayCommand.firmwareVersion.rawValue {
            return true
        }
        return response64[5] == txPacket64[5]
            && response64[6] == txPacket64[6]
    }

    /// Parses a BleStdMbb (`0x2C`) firmware version notification (`bytes[4...]` null-terminated ASCII).
    public static func parseStdMbbVersionResponse(_ bytes: [UInt8]) -> String? {
        guard bytes.count > 4, bytes[0] == GoPlayBLEConstants.stdMbbServiceID else {
            return nil
        }
        let slice = Array(bytes[4...])
        let str = GoPlayFrame.asciiString(slice).trimmingCharacters(in: .whitespacesAndNewlines)
        return str.isEmpty ? nil : str
    }

    /// Classifies a raw notification from the BLE RX characteristic (`7060C24A-...`).
    public static func classifyIncomingNotification(
        _ raw: [UInt8],
        pendingTxPacket64: [UInt8]?
    ) -> GoPlayBLEIncomingFrame {
        guard let serviceID = raw.first else {
            return .unknown(raw)
        }

        if serviceID == GoPlayBLEConstants.mouseServiceID {
            let payload = Array(raw.dropFirst())
            if let tx = pendingTxPacket64, matchesMouseResponse(payload, to: tx) {
                return .mouseCommandResponse(payload)
            }
            // In BLE mode, `[0x03, 0xFF/0x00, 0x08]` notifies charging state (HUAWEI GoPlay.exe 0x5085ec..0x5089c5).
            if payload.count >= 3 && payload[0] == 0x03 && payload[2] == 0x08 {
                let chargingState: UInt8 = (payload[1] == 0xFF) ? 1 : 0
                return .hardwareEvent(.powerState(chargingState), rawPayload: payload)
            }
            if let event = GoPlayHardwareEvent.parse(inputReport: payload) {
                return .hardwareEvent(event, rawPayload: payload)
            }
            return .unknown(raw)
        }

        if serviceID == GoPlayBLEConstants.stdMbbServiceID {
            if let version = parseStdMbbVersionResponse(raw) {
                return .stdMbbVersion(version, rawBytes: raw)
            }
            return .unknown(raw)
        }

        return .unknown(raw)
    }

    /// Checks whether a BLE peripheral advertised name matches a HUAWEI CD28 / CD28S mouse.
    public static func isLikelyHuaweiMouseName(_ name: String?) -> Bool {
        guard let upper = name?.uppercased(), !upper.isEmpty else { return false }
        if upper.contains("CD28") {
            return true
        }
        return upper.contains("HUAWEI") && (upper.contains("MOUSE") || upper.contains("GOPLAY"))
    }
}
