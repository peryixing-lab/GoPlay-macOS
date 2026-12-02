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

public enum GoPlayProduct: Int, CaseIterable, Sendable {
    case wiredDA = 0x10DA
    case dongleDB = 0x10DB
    case wiredDC = 0x10DC
    case dongleDD = 0x10DD

    public var isDongle: Bool {
        switch self {
        case .dongleDB, .dongleDD:
            return true
        case .wiredDA, .wiredDC:
            return false
        }
    }

    /// From HUAWEI GoPlay.exe PID table (0x410da9..0x4113c1):
    /// 0x10DA/0x10DB -> CD28S (竞技版), 0x10DC/0x10DD -> CD28 (专业版).
    public var isCompetitiveEdition: Bool {
        switch self {
        case .wiredDA, .dongleDB:
            return true
        case .wiredDC, .dongleDD:
            return false
        }
    }

    public var modelDisplayName: String {
        isCompetitiveEdition ? "华为星跃鼠标 GT（竞技版）" : "华为星跃鼠标 GT（专业版）"
    }

    public var controlReportID: UInt8 {
        isDongle ? 0x05 : 0x04
    }

    public var modeName: String {
        isDongle ? "星闪接收器 (NearLink Dongle)" : "USB 有线"
    }

    public var shortModeName: String {
        isDongle ? "星闪" : "有线"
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

    public static func supportedRates(isDongle: Bool, current: GoPlayPollingRate? = nil) -> [GoPlayPollingRate] {
        var rates: [GoPlayPollingRate] = isDongle
            ? [.hz125, .hz250, .hz500, .hz1000, .hz2000, .hz4000]
            : [.hz125, .hz250, .hz500, .hz1000, .hz2000, .hz4000, .hz8000]
        if let current, !rates.contains(current) {
            rates.append(current)
        }
        return rates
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

    public var id: String {
        String(format: "%04X-%04X-%08X", vendorID, productID, locationID)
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
