import Foundation

/// Logical mouse button slots exposed in the HUAWEI GoPlay UI and CLI.
public enum GoPlayLogicalButton: Int, CaseIterable, Identifiable, Codable, Sendable {
    case primary = 0
    case secondary = 1
    case middle = 2
    case forward = 3
    case back = 4

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .primary: return "主键"
        case .secondary: return "次键"
        case .middle: return "中键"
        case .forward: return "前进"
        case .back: return "后退"
        }
    }

    /// Factory default 3-byte assignment verified from HUAWEI GoPlay.exe (0x6f2648).
    public var defaultCode: GoPlayKeyCode {
        switch self {
        case .primary: return .leftClick
        case .secondary: return .rightClick
        case .middle: return .middleClick
        case .forward: return .forward
        case .back: return .back
        }
    }
}

/// USB HID keyboard modifier bitmask (byte[1] when keycode byte[0] == 0x20).
public struct GoPlayKeyModifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let leftControl = GoPlayKeyModifiers(rawValue: 0x01)
    public static let leftShift = GoPlayKeyModifiers(rawValue: 0x02)
    public static let leftOption = GoPlayKeyModifiers(rawValue: 0x04)
    public static let leftCommand = GoPlayKeyModifiers(rawValue: 0x08)
    public static let rightControl = GoPlayKeyModifiers(rawValue: 0x10)
    public static let rightShift = GoPlayKeyModifiers(rawValue: 0x20)
    public static let rightOption = GoPlayKeyModifiers(rawValue: 0x40)
    public static let rightCommand = GoPlayKeyModifiers(rawValue: 0x80)

    public var hasControl: Bool { (rawValue & 0x11) != 0 }
    public var hasShift: Bool { (rawValue & 0x22) != 0 }
    public var hasOption: Bool { (rawValue & 0x44) != 0 }
    public var hasCommand: Bool { (rawValue & 0x88) != 0 }

    /// Standard macOS modifier glyph ordering: ⌃⌥⇧⌘
    public var macSymbolPrefix: String {
        var out = ""
        if hasControl { out += "⌃" }
        if hasOption { out += "⌥" }
        if hasShift { out += "⇧" }
        if hasCommand { out += "⌘" }
        return out
    }
}

/// Hardware macro trigger mode (byte[2] when keycode byte[0] == 0x70).
public enum GoPlayMacroPlayMode: UInt8, CaseIterable, Identifiable, Codable, Sendable {
    case playOnce = 0
    case repeatWhileHeld = 1
    case toggleRepeat = 2

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .playOnce: return "执行一次"
        case .repeatWhileHeld: return "按住重复"
        case .toggleRepeat: return "切换开关"
        }
    }

    public var tip: String {
        switch self {
        case .playOnce: return "按下宏按键会执行宏一次"
        case .repeatWhileHeld: return "按住宏按键时会持续重复执行宏"
        case .toggleRepeat: return "宏会持续重复直至再次按下按键将其关闭"
        }
    }
}

/// Exact 3-byte hardware key assignment code (cmd 0x07 / 0x08 / 0x09).
public struct GoPlayKeyCode: Hashable, Codable, Sendable {
    public let b0: UInt8
    public let b1: UInt8
    public let b2: UInt8

    public init(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        self.b0 = b0
        self.b1 = b1
        self.b2 = b2
    }

    public init?(bytes: [UInt8]) {
        guard bytes.count == 3 else { return nil }
        self.b0 = bytes[0]
        self.b1 = bytes[1]
        self.b2 = bytes[2]
    }

    public init?(hex6: String) {
        let cleaned = hex6
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "0x", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: " ", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else {
            return nil
        }
        self.b0 = UInt8((val >> 16) & 0xFF)
        self.b1 = UInt8((val >> 8) & 0xFF)
        self.b2 = UInt8(val & 0xFF)
    }

    public var bytes: [UInt8] { [b0, b1, b2] }

    public var hex6: String {
        String(format: "%02X%02X%02X", b0, b1, b2)
    }

    public var isLeftClick: Bool {
        b0 == 0x10 && b1 == 0x01 && b2 == 0x00
    }

    public var isDisabled: Bool {
        (b0 == 0xA0 && b1 == 0x00 && b2 == 0x00) || (b0 == 0x00 && b1 == 0x00 && b2 == 0x00)
    }

    // MARK: - Verified Hardware Key Constants

    public static let leftClick = GoPlayKeyCode(0x10, 0x01, 0x00)
    public static let rightClick = GoPlayKeyCode(0x10, 0x02, 0x00)
    public static let middleClick = GoPlayKeyCode(0x10, 0x04, 0x00)
    public static let back = GoPlayKeyCode(0x10, 0x08, 0x00)
    public static let forward = GoPlayKeyCode(0x10, 0x10, 0x00)

    public static let doubleClick = GoPlayKeyCode(0x14, 0x32, 0x02)
    public static let scrollUp = GoPlayKeyCode(0x12, 0x01, 0x00)
    public static let scrollDown = GoPlayKeyCode(0x12, 0xFF, 0xFF)
    public static let scrollLeft = GoPlayKeyCode(0x11, 0xFF, 0xFF)
    public static let scrollRight = GoPlayKeyCode(0x11, 0xFF, 0x01)

    public static let dpiUp = GoPlayKeyCode(0x13, 0x01, 0x00)
    public static let dpiDown = GoPlayKeyCode(0x13, 0x02, 0x00)
    public static let dpiCycle = GoPlayKeyCode(0x13, 0x03, 0x00)
    public static let dpiDefault = GoPlayKeyCode(0x13, 0x04, 0x00)
    public static let dpiSwitch = GoPlayKeyCode(0x13, 0x04, 0x01)

    public static let profileCycle = GoPlayKeyCode(0xA0, 0x02, 0x00)
    public static let doubleKeyMode = GoPlayKeyCode(0xE0, 0x00, 0x00)
    public static let disabled = GoPlayKeyCode(0xA0, 0x00, 0x00)

    public static let mediaPrev = GoPlayKeyCode(0x30, 0xB6, 0x00)
    public static let mediaNext = GoPlayKeyCode(0x30, 0xB5, 0x00)
    public static let mediaVolUp = GoPlayKeyCode(0x30, 0xE9, 0x00)
    public static let mediaVolDown = GoPlayKeyCode(0x30, 0xEA, 0x00)
    public static let mediaPlayPause = GoPlayKeyCode(0x30, 0xCD, 0x00)
    public static let mediaStop = GoPlayKeyCode(0x30, 0xB7, 0x00)
    public static let mediaMute = GoPlayKeyCode(0x30, 0xE2, 0x00)

    public static func keyboard(modifiers: GoPlayKeyModifiers = [], hidUsage: UInt8) -> GoPlayKeyCode {
        GoPlayKeyCode(0x20, modifiers.rawValue, hidUsage)
    }

    public static func sniperDpi(_ dpi: Int) -> GoPlayKeyCode {
        let raw = GoPlayDPIStage.encodeDPI(dpi)
        return GoPlayKeyCode(0xF0, UInt8(raw & 0xFF), UInt8((raw >> 8) & 0xFF))
    }

    public static func macro(index: UInt8, mode: GoPlayMacroPlayMode = .playOnce) -> GoPlayKeyCode {
        GoPlayKeyCode(0x70, index, mode.rawValue)
    }

    // MARK: - Human-Readable Display Labels

    public func displayName(macros: [GoPlayMacro] = []) -> String {
        if let preset = GoPlayPresetCommand.allCommands.first(where: { $0.code == self }) {
            return preset.shortLabel
        }

        switch (b0, b1, b2) {
        case (0x10, 0x01, 0x00): return "主键"
        case (0x10, 0x02, 0x00): return "次键"
        case (0x10, 0x04, 0x00): return "中键"
        case (0x10, 0x08, 0x00): return "后退"
        case (0x10, 0x10, 0x00): return "前进"
        case (0x14, 0x32, 0x02): return "双击"
        case (0x12, 0x01, 0x00): return "向上滚动"
        case (0x12, 0xFF, 0xFF): return "向下滚动"
        case (0x11, 0xFF, 0xFF): return "向左滚动"
        case (0x11, 0xFF, 0x01): return "向右滚动"
        case (0x13, 0x01, 0x00): return "DPI +"
        case (0x13, 0x02, 0x00): return "DPI -"
        case (0x13, 0x03, 0x00): return "DPI循环"
        case (0x13, 0x04, 0x00): return "默认DPI"
        case (0x13, 0x04, 0x01): return "切换DPI"
        case (0xA0, 0x02, 0x00): return "配置循环"
        case (0xE0, 0x00, 0x00): return "双键模式"
        case (0xA0, 0x00, 0x00), (0x00, 0x00, 0x00): return "禁用"
        case (0x30, 0xB6, 0x00): return "上一首"
        case (0x30, 0xB5, 0x00): return "下一首"
        case (0x30, 0xE9, 0x00): return "音量 +"
        case (0x30, 0xEA, 0x00): return "音量 -"
        case (0x30, 0xCD, 0x00): return "播放/暂停"
        case (0x30, 0xB7, 0x00): return "停止播放"
        case (0x30, 0xE2, 0x00): return "静音"
        default: break
        }

        if b0 == 0x20 {
            let mods = GoPlayKeyModifiers(rawValue: b1)
            let prefix = mods.macSymbolPrefix
            if b2 == 0 {
                return prefix.isEmpty ? "无按键" : prefix
            }
            let keyName = GoPlayHIDKeyMap.name(forHIDUsage: b2)
            return prefix + keyName
        }

        if b0 == 0xF0 {
            let raw = UInt16(b1) | (UInt16(b2) << 8)
            let dpi = GoPlayDPIStage.clampAndRoundDPI(GoPlayDPIStage.decodeDPI(raw))
            return "锁定 \(dpi)"
        }

        if b0 == 0x70 {
            let idx = Int(b1)
            if macros.indices.contains(idx) {
                return "宏: \(macros[idx].name)"
            }
            return "宏 #\(idx + 1)"
        }

        return "0x\(hex6)"
    }

    public func detailDescription(macros: [GoPlayMacro] = []) -> String {
        if let preset = GoPlayPresetCommand.allCommands.first(where: { $0.code == self }) {
            if let badge = preset.shortcutBadge, !badge.isEmpty {
                return "\(preset.title) (\(badge))"
            }
            return preset.title
        }
        if b0 == 0x70 {
            let idx = Int(b1)
            let mode = GoPlayMacroPlayMode(rawValue: b2)?.title ?? "执行一次"
            if macros.indices.contains(idx) {
                return "宏「\(macros[idx].name)」(\(mode))"
            }
            return "宏 #\(idx + 1) (\(mode))"
        }
        if b0 == 0xF0 {
            let raw = UInt16(b1) | (UInt16(b2) << 8)
            let dpi = GoPlayDPIStage.clampAndRoundDPI(GoPlayDPIStage.decodeDPI(raw))
            return "切换速率 \(dpi) DPI"
        }
        return displayName(macros: macros)
    }
}

/// Bidirectional mapping between USB HID Keyboard Usage IDs (page 0x07),
/// macOS Carbon virtual keyCodes (NSEvent.keyCode), and display names.
public enum GoPlayHIDKeyMap {
    public struct Entry: Hashable, Sendable {
        public let hidUsage: UInt8
        public let macKeyCode: UInt16?
        public let name: String

        public init(hidUsage: UInt8, macKeyCode: UInt16?, name: String) {
            self.hidUsage = hidUsage
            self.macKeyCode = macKeyCode
            self.name = name
        }
    }

    public static let entries: [Entry] = [
        // Letters A-Z (HID 0x04..0x1D)
        Entry(hidUsage: 0x04, macKeyCode: 0x00, name: "A"),
        Entry(hidUsage: 0x05, macKeyCode: 0x0B, name: "B"),
        Entry(hidUsage: 0x06, macKeyCode: 0x08, name: "C"),
        Entry(hidUsage: 0x07, macKeyCode: 0x02, name: "D"),
        Entry(hidUsage: 0x08, macKeyCode: 0x0E, name: "E"),
        Entry(hidUsage: 0x09, macKeyCode: 0x03, name: "F"),
        Entry(hidUsage: 0x0A, macKeyCode: 0x05, name: "G"),
        Entry(hidUsage: 0x0B, macKeyCode: 0x04, name: "H"),
        Entry(hidUsage: 0x0C, macKeyCode: 0x22, name: "I"),
        Entry(hidUsage: 0x0D, macKeyCode: 0x26, name: "J"),
        Entry(hidUsage: 0x0E, macKeyCode: 0x28, name: "K"),
        Entry(hidUsage: 0x0F, macKeyCode: 0x25, name: "L"),
        Entry(hidUsage: 0x10, macKeyCode: 0x2E, name: "M"),
        Entry(hidUsage: 0x11, macKeyCode: 0x2D, name: "N"),
        Entry(hidUsage: 0x12, macKeyCode: 0x1F, name: "O"),
        Entry(hidUsage: 0x13, macKeyCode: 0x23, name: "P"),
        Entry(hidUsage: 0x14, macKeyCode: 0x0C, name: "Q"),
        Entry(hidUsage: 0x15, macKeyCode: 0x0F, name: "R"),
        Entry(hidUsage: 0x16, macKeyCode: 0x01, name: "S"),
        Entry(hidUsage: 0x17, macKeyCode: 0x11, name: "T"),
        Entry(hidUsage: 0x18, macKeyCode: 0x20, name: "U"),
        Entry(hidUsage: 0x19, macKeyCode: 0x09, name: "V"),
        Entry(hidUsage: 0x1A, macKeyCode: 0x0D, name: "W"),
        Entry(hidUsage: 0x1B, macKeyCode: 0x07, name: "X"),
        Entry(hidUsage: 0x1C, macKeyCode: 0x10, name: "Y"),
        Entry(hidUsage: 0x1D, macKeyCode: 0x06, name: "Z"),

        // Digits 1-9, 0 (HID 0x1E..0x27)
        Entry(hidUsage: 0x1E, macKeyCode: 0x12, name: "1"),
        Entry(hidUsage: 0x1F, macKeyCode: 0x13, name: "2"),
        Entry(hidUsage: 0x20, macKeyCode: 0x14, name: "3"),
        Entry(hidUsage: 0x21, macKeyCode: 0x15, name: "4"),
        Entry(hidUsage: 0x22, macKeyCode: 0x17, name: "5"),
        Entry(hidUsage: 0x23, macKeyCode: 0x16, name: "6"),
        Entry(hidUsage: 0x24, macKeyCode: 0x1A, name: "7"),
        Entry(hidUsage: 0x25, macKeyCode: 0x1C, name: "8"),
        Entry(hidUsage: 0x26, macKeyCode: 0x19, name: "9"),
        Entry(hidUsage: 0x27, macKeyCode: 0x1D, name: "0"),

        // Control & Punctuation
        Entry(hidUsage: 0x28, macKeyCode: 0x24, name: "Return"),
        Entry(hidUsage: 0x29, macKeyCode: 0x35, name: "Esc"),
        Entry(hidUsage: 0x2A, macKeyCode: 0x33, name: "Delete"),
        Entry(hidUsage: 0x2B, macKeyCode: 0x30, name: "Tab"),
        Entry(hidUsage: 0x2C, macKeyCode: 0x31, name: "Space"),
        Entry(hidUsage: 0x2D, macKeyCode: 0x1B, name: "-"),
        Entry(hidUsage: 0x2E, macKeyCode: 0x18, name: "="),
        Entry(hidUsage: 0x2F, macKeyCode: 0x21, name: "["),
        Entry(hidUsage: 0x30, macKeyCode: 0x1E, name: "]"),
        Entry(hidUsage: 0x31, macKeyCode: 0x2A, name: "\\"),
        Entry(hidUsage: 0x33, macKeyCode: 0x29, name: ";"),
        Entry(hidUsage: 0x34, macKeyCode: 0x27, name: "'"),
        Entry(hidUsage: 0x35, macKeyCode: 0x32, name: "`"),
        Entry(hidUsage: 0x36, macKeyCode: 0x2B, name: ","),
        Entry(hidUsage: 0x37, macKeyCode: 0x2F, name: "."),
        Entry(hidUsage: 0x38, macKeyCode: 0x2C, name: "/"),
        Entry(hidUsage: 0x39, macKeyCode: 0x39, name: "CapsLock"),

        // Function Keys F1-F12 (HID 0x3A..0x45)
        Entry(hidUsage: 0x3A, macKeyCode: 0x7A, name: "F1"),
        Entry(hidUsage: 0x3B, macKeyCode: 0x78, name: "F2"),
        Entry(hidUsage: 0x3C, macKeyCode: 0x63, name: "F3"),
        Entry(hidUsage: 0x3D, macKeyCode: 0x76, name: "F4"),
        Entry(hidUsage: 0x3E, macKeyCode: 0x60, name: "F5"),
        Entry(hidUsage: 0x3F, macKeyCode: 0x61, name: "F6"),
        Entry(hidUsage: 0x40, macKeyCode: 0x62, name: "F7"),
        Entry(hidUsage: 0x41, macKeyCode: 0x64, name: "F8"),
        Entry(hidUsage: 0x42, macKeyCode: 0x65, name: "F9"),
        Entry(hidUsage: 0x43, macKeyCode: 0x6D, name: "F10"),
        Entry(hidUsage: 0x44, macKeyCode: 0x67, name: "F11"),
        Entry(hidUsage: 0x45, macKeyCode: 0x6F, name: "F12"),

        // Function Keys F13-F15 (HID 0x68..0x6A)
        Entry(hidUsage: 0x68, macKeyCode: 0x69, name: "F13"),
        Entry(hidUsage: 0x69, macKeyCode: 0x6B, name: "F14"),
        Entry(hidUsage: 0x6A, macKeyCode: 0x71, name: "F15"),

        // Navigation Cluster
        Entry(hidUsage: 0x49, macKeyCode: 0x72, name: "Insert"),
        Entry(hidUsage: 0x4A, macKeyCode: 0x73, name: "Home"),
        Entry(hidUsage: 0x4B, macKeyCode: 0x74, name: "PgUp"),
        Entry(hidUsage: 0x4C, macKeyCode: 0x75, name: "FwdDel"),
        Entry(hidUsage: 0x4D, macKeyCode: 0x77, name: "End"),
        Entry(hidUsage: 0x4E, macKeyCode: 0x79, name: "PgDn"),
        Entry(hidUsage: 0x4F, macKeyCode: 0x7C, name: "→"),
        Entry(hidUsage: 0x50, macKeyCode: 0x7B, name: "←"),
        Entry(hidUsage: 0x51, macKeyCode: 0x7D, name: "↓"),
        Entry(hidUsage: 0x52, macKeyCode: 0x7E, name: "↑"),

        // Numeric Keypad
        Entry(hidUsage: 0x54, macKeyCode: 0x4B, name: "Num /"),
        Entry(hidUsage: 0x55, macKeyCode: 0x43, name: "Num *"),
        Entry(hidUsage: 0x56, macKeyCode: 0x4E, name: "Num -"),
        Entry(hidUsage: 0x57, macKeyCode: 0x45, name: "Num +"),
        Entry(hidUsage: 0x58, macKeyCode: 0x4C, name: "Num Enter"),
        Entry(hidUsage: 0x59, macKeyCode: 0x53, name: "Num 1"),
        Entry(hidUsage: 0x5A, macKeyCode: 0x54, name: "Num 2"),
        Entry(hidUsage: 0x5B, macKeyCode: 0x55, name: "Num 3"),
        Entry(hidUsage: 0x5C, macKeyCode: 0x56, name: "Num 4"),
        Entry(hidUsage: 0x5D, macKeyCode: 0x57, name: "Num 5"),
        Entry(hidUsage: 0x5E, macKeyCode: 0x58, name: "Num 6"),
        Entry(hidUsage: 0x5F, macKeyCode: 0x59, name: "Num 7"),
        Entry(hidUsage: 0x60, macKeyCode: 0x5B, name: "Num 8"),
        Entry(hidUsage: 0x61, macKeyCode: 0x5C, name: "Num 9"),
        Entry(hidUsage: 0x62, macKeyCode: 0x52, name: "Num 0"),
        Entry(hidUsage: 0x63, macKeyCode: 0x41, name: "Num ."),
    ]

    private static let byMacKeyCode: [UInt16: Entry] = {
        var map: [UInt16: Entry] = [:]
        for entry in entries {
            if let kc = entry.macKeyCode {
                map[kc] = entry
            }
        }
        return map
    }()

    private static let byHIDUsage: [UInt8: Entry] = {
        var map: [UInt8: Entry] = [:]
        for entry in entries {
            map[entry.hidUsage] = entry
        }
        return map
    }()

    public static func hidUsage(forMacKeyCode keyCode: UInt16) -> UInt8? {
        byMacKeyCode[keyCode]?.hidUsage
    }

    public static func name(forHIDUsage usage: UInt8) -> String {
        if let entry = byHIDUsage[usage] {
            return entry.name
        }
        switch usage {
        case 0xE0: return "LCtrl"
        case 0xE1: return "LShift"
        case 0xE2: return "LOpt"
        case 0xE3: return "LCmd"
        case 0xE4: return "RCtrl"
        case 0xE5: return "RShift"
        case 0xE6: return "ROpt"
        case 0xE7: return "RCmd"
        default: return String(format: "Key(0x%02X)", usage)
        }
    }

    /// Maps macOS modifier keyCodes (from flagsChanged) to USB HID modifier bitmasks.
    public static func modifierBit(forMacKeyCode keyCode: UInt16) -> GoPlayKeyModifiers? {
        switch keyCode {
        case 59: return .leftControl
        case 62: return .rightControl
        case 56: return .leftShift
        case 60: return .rightShift
        case 58: return .leftOption
        case 61: return .rightOption
        case 55: return .leftCommand
        case 54: return .rightCommand
        default: return nil
        }
    }

    public static func modifierName(bit: UInt8) -> String {
        switch bit {
        case 0x01: return "左 Ctrl (⌃)"
        case 0x10: return "右 Ctrl (⌃)"
        case 0x02: return "左 Shift (⇧)"
        case 0x20: return "右 Shift (⇧)"
        case 0x04: return "左 Option (⌥)"
        case 0x40: return "右 Option (⌥)"
        case 0x08: return "左 Command (⌘)"
        case 0x80: return "右 Command (⌘)"
        default: return String(format: "修饰键(0x%02X)", bit)
        }
    }
}

/// Categorized preset command descriptor for Keyboard & System tabs.
public struct GoPlayPresetCommand: Identifiable, Hashable, Sendable {
    public enum Category: String, CaseIterable, Sendable {
        case keyboardEdit = "编辑"
        case keyboardWindow = "窗口与系统"
        case systemDevice = "设备"
        case systemMouse = "鼠标"
        case systemDPI = "DPI"
        case systemMedia = "媒体"
    }

    public let category: Category
    public let title: String
    public let subtitle: String?
    public let shortcutBadge: String?
    public let code: GoPlayKeyCode

    public var id: String { "\(category.rawValue)-\(code.hex6)-\(title)" }

    /// Label shown directly inside the mouse button callout box.
    public var shortLabel: String {
        if let shortcutBadge, !shortcutBadge.isEmpty {
            return "\(title) \(shortcutBadge)"
        }
        return title
    }

    public init(
        category: Category,
        title: String,
        subtitle: String? = nil,
        shortcutBadge: String? = nil,
        code: GoPlayKeyCode
    ) {
        self.category = category
        self.title = title
        self.subtitle = subtitle
        self.shortcutBadge = shortcutBadge
        self.code = code
    }

    public static let keyboardEditCommands: [GoPlayPresetCommand] = [
        GoPlayPresetCommand(category: .keyboardEdit, title: "复制", shortcutBadge: "⌘C", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x06)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "粘贴", shortcutBadge: "⌘V", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x19)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "剪切", shortcutBadge: "⌘X", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x1B)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "撤销", shortcutBadge: "⌘Z", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x1D)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "重做", shortcutBadge: "⇧⌘Z", code: .keyboard(modifiers: [.leftShift, .leftCommand], hidUsage: 0x1D)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "全选", shortcutBadge: "⌘A", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x04)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "保存", shortcutBadge: "⌘S", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x16)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "查找", shortcutBadge: "⌘F", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x09)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "放大", shortcutBadge: "⌘=", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x2E)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "缩小", shortcutBadge: "⌘-", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x2D)),
        GoPlayPresetCommand(category: .keyboardEdit, title: "重置缩放", shortcutBadge: "⌘0", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x27)),
    ]

    public static let keyboardWindowCommands: [GoPlayPresetCommand] = [
        GoPlayPresetCommand(category: .keyboardWindow, title: "切换应用", shortcutBadge: "⌘Tab", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x2B)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "聚焦搜索", shortcutBadge: "⌘Space", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x2C)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "调度中心", shortcutBadge: "⌃↑", code: .keyboard(modifiers: .leftControl, hidUsage: 0x52)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "左切桌面", shortcutBadge: "⌃←", code: .keyboard(modifiers: .leftControl, hidUsage: 0x50)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "右切桌面", shortcutBadge: "⌃→", code: .keyboard(modifiers: .leftControl, hidUsage: 0x4F)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "区域截图", shortcutBadge: "⇧⌘4", code: .keyboard(modifiers: [.leftShift, .leftCommand], hidUsage: 0x21)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "新建标签页", shortcutBadge: "⌘T", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x17)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "关闭标签页", shortcutBadge: "⌘W", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x1A)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "最小化窗口", shortcutBadge: "⌘M", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x10)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "隐藏应用", shortcutBadge: "⌘H", code: .keyboard(modifiers: .leftCommand, hidUsage: 0x0B)),
        GoPlayPresetCommand(category: .keyboardWindow, title: "锁定屏幕", shortcutBadge: "⌃⌘Q", code: .keyboard(modifiers: [.leftControl, .leftCommand], hidUsage: 0x14)),
    ]

    public static let systemDeviceCommands: [GoPlayPresetCommand] = [
        GoPlayPresetCommand(
            category: .systemDevice,
            title: "板载配置文件循环",
            subtitle: "在板载配置档位之间切换",
            code: .profileCycle
        ),
        GoPlayPresetCommand(
            category: .systemDevice,
            title: "启动双键模式",
            subtitle: "分配该指令后，可以通过按下鼠标组合键实现更多指令",
            code: .doubleKeyMode
        ),
        GoPlayPresetCommand(
            category: .systemDevice,
            title: "禁用按键",
            subtitle: "屏蔽当前按键输入响应",
            code: .disabled
        ),
    ]

    public static let systemMouseCommands: [GoPlayPresetCommand] = [
        GoPlayPresetCommand(category: .systemMouse, title: "主键", code: .leftClick),
        GoPlayPresetCommand(category: .systemMouse, title: "次键", code: .rightClick),
        GoPlayPresetCommand(category: .systemMouse, title: "中键", code: .middleClick),
        GoPlayPresetCommand(category: .systemMouse, title: "前进", code: .forward),
        GoPlayPresetCommand(category: .systemMouse, title: "后退", code: .back),
        GoPlayPresetCommand(category: .systemMouse, title: "双击", code: .doubleClick),
        GoPlayPresetCommand(category: .systemMouse, title: "向上滚动", code: .scrollUp),
        GoPlayPresetCommand(category: .systemMouse, title: "向下滚动", code: .scrollDown),
        GoPlayPresetCommand(category: .systemMouse, title: "向左滚动", code: .scrollLeft),
        GoPlayPresetCommand(category: .systemMouse, title: "向右滚动", code: .scrollRight),
    ]

    public static let systemDPICommands: [GoPlayPresetCommand] = [
        GoPlayPresetCommand(category: .systemDPI, title: "提高DPI档位", code: .dpiUp),
        GoPlayPresetCommand(category: .systemDPI, title: "降低DPI档位", code: .dpiDown),
        GoPlayPresetCommand(category: .systemDPI, title: "DPI档位循环", code: .dpiCycle),
        GoPlayPresetCommand(category: .systemDPI, title: "默认DPI档位", code: .dpiDefault),
    ]

    public static let systemMediaCommands: [GoPlayPresetCommand] = [
        GoPlayPresetCommand(category: .systemMedia, title: "播放/暂停", code: .mediaPlayPause),
        GoPlayPresetCommand(category: .systemMedia, title: "上一首", code: .mediaPrev),
        GoPlayPresetCommand(category: .systemMedia, title: "下一首", code: .mediaNext),
        GoPlayPresetCommand(category: .systemMedia, title: "提高音量", code: .mediaVolUp),
        GoPlayPresetCommand(category: .systemMedia, title: "降低音量", code: .mediaVolDown),
        GoPlayPresetCommand(category: .systemMedia, title: "静音", code: .mediaMute),
        GoPlayPresetCommand(category: .systemMedia, title: "停止播放", code: .mediaStop),
    ]

    public static let allCommands: [GoPlayPresetCommand] =
        keyboardEditCommands
        + keyboardWindowCommands
        + systemDeviceCommands
        + systemMouseCommands
        + systemDPICommands
        + systemMediaCommands
}

/// Hardware key table for a mouse profile (cmd 0x07 factory defaults + cmd 0x08/0x09 current keys).
public struct GoPlayKeyTable: Equatable, Sendable {
    public var rawBytes: [UInt8]
    public var defaultRawBytes: [UInt8]
    public let buttonSlotMap: [Int]

    public static let standardFiveButtonBytes: [UInt8] = [
        0x10, 0x01, 0x00, // 主键
        0x10, 0x02, 0x00, // 次键
        0x10, 0x04, 0x00, // 中键
        0x10, 0x10, 0x00, // 前进
        0x10, 0x08, 0x00, // 后退
    ]

    public init(rawBytes: [UInt8], defaultRawBytes: [UInt8] = []) {
        let validDefault = Self.isValidTableBytes(defaultRawBytes)
            ? Self.trimToMultipleOf3(defaultRawBytes)
            : Self.standardFiveButtonBytes

        let validCurrent: [UInt8]
        if Self.isValidTableBytes(rawBytes) {
            let trimmed = Self.trimToMultipleOf3(rawBytes)
            if trimmed.count < validDefault.count {
                validCurrent = trimmed + Array(validDefault[trimmed.count..<validDefault.count])
            } else {
                validCurrent = trimmed
            }
        } else {
            validCurrent = validDefault
        }

        self.defaultRawBytes = validDefault
        self.rawBytes = validCurrent
        self.buttonSlotMap = Self.buildSlotMap(defaultBytes: validDefault, keyBytesCount: validCurrent.count)
    }

    private static func trimToMultipleOf3(_ bytes: [UInt8]) -> [UInt8] {
        let usable = (bytes.count / 3) * 3
        return Array(bytes.prefix(usable))
    }

    private static func isValidTableBytes(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 15 else { return false }
        let trimmed = trimToMultipleOf3(bytes)
        let hasNonZero = trimmed.contains(where: { $0 != 0x00 })
        let hasNonFF = trimmed.contains(where: { $0 != 0xFF })
        return hasNonZero && hasNonFF
    }

    /// Maps each logical button (0..4) to its 3-byte hardware index using cmd 0x07 factory defaults
    /// (matching key_slot_init.asm @ 0x514570).
    private static func buildSlotMap(defaultBytes: [UInt8], keyBytesCount: Int) -> [Int] {
        let slotCount = max(5, min(defaultBytes.count / 3, keyBytesCount / 3))
        var map = [Int](repeating: -1, count: GoPlayLogicalButton.allCases.count)
        var usedSlots = Set<Int>()

        for btn in GoPlayLogicalButton.allCases {
            let target = btn.defaultCode.bytes
            for idx in 0..<slotCount where !usedSlots.contains(idx) {
                let off = idx * 3
                if off + 3 <= defaultBytes.count && Array(defaultBytes[off..<(off + 3)]) == target {
                    map[btn.rawValue] = idx
                    usedSlots.insert(idx)
                    break
                }
            }
        }

        for btn in GoPlayLogicalButton.allCases where map[btn.rawValue] == -1 {
            if btn.rawValue < slotCount && !usedSlots.contains(btn.rawValue) {
                map[btn.rawValue] = btn.rawValue
                usedSlots.insert(btn.rawValue)
            } else if let freeIdx = (0..<slotCount).first(where: { !usedSlots.contains($0) }) {
                map[btn.rawValue] = freeIdx
                usedSlots.insert(freeIdx)
            } else {
                map[btn.rawValue] = btn.rawValue
            }
        }

        return map
    }

    public func hardwareSlot(for button: GoPlayLogicalButton) -> Int {
        guard buttonSlotMap.indices.contains(button.rawValue) else {
            return button.rawValue
        }
        return buttonSlotMap[button.rawValue]
    }

    public func code(for button: GoPlayLogicalButton) -> GoPlayKeyCode {
        let slot = hardwareSlot(for: button)
        let off = slot * 3
        guard off + 3 <= rawBytes.count,
              let parsed = GoPlayKeyCode(bytes: Array(rawBytes[off..<(off + 3)])) else {
            return button.defaultCode
        }
        return parsed
    }

    public func defaultCode(for button: GoPlayLogicalButton) -> GoPlayKeyCode {
        let slot = hardwareSlot(for: button)
        let off = slot * 3
        guard off + 3 <= defaultRawBytes.count,
              let parsed = GoPlayKeyCode(bytes: Array(defaultRawBytes[off..<(off + 3)])) else {
            return button.defaultCode
        }
        return parsed
    }

    public func isCustomized(_ button: GoPlayLogicalButton) -> Bool {
        code(for: button) != defaultCode(for: button)
    }

    public var isAllDefault: Bool {
        !GoPlayLogicalButton.allCases.contains(where: { isCustomized($0) })
    }

    /// Left Click Protection (verified from 0x4d4a23..0x4d4b0b in HUAWEI GoPlay.exe):
    /// Refuse reassigning the last remaining Left Click button so the user is never stranded without click.
    public func canAssign(_ newCode: GoPlayKeyCode, to button: GoPlayLogicalButton) -> Bool {
        let current = code(for: button)
        if current.isLeftClick && !newCode.isLeftClick {
            return GoPlayLogicalButton.allCases.contains { other in
                other != button && code(for: other).isLeftClick
            }
        }
        return true
    }

    public func assigning(_ newCode: GoPlayKeyCode, to button: GoPlayLogicalButton) throws -> GoPlayKeyTable {
        guard canAssign(newCode, to: button) else {
            throw GoPlayError.invalidProfileData("为防止鼠标无法点击，至少需要保留一个“主键（左键）”。请先将其他按键设为“主键”后再修改此按键。")
        }
        var copy = self
        let slot = hardwareSlot(for: button)
        let off = slot * 3
        if off + 3 <= copy.rawBytes.count {
            copy.rawBytes.replaceSubrange(off..<(off + 3), with: newCode.bytes)
        }
        return copy
    }

    public func resetToDefaults() -> GoPlayKeyTable {
        var copy = self
        for btn in GoPlayLogicalButton.allCases {
            let slot = hardwareSlot(for: btn)
            let off = slot * 3
            if off + 3 <= copy.rawBytes.count {
                copy.rawBytes.replaceSubrange(off..<(off + 3), with: defaultCode(for: btn).bytes)
            }
        }
        return copy
    }

    /// Remaps all 3-byte hardware slots after deleting the macro at `deletedIndex`.
    /// Any slot bound to `deletedIndex` is restored to its factory default (or `.disabled` if unmapped),
    /// and any slot bound to a higher macro index is decremented by 1 while keeping its trigger mode.
    public func remappingAfterMacroDeletion(deletedIndex: Int) -> (table: GoPlayKeyTable, changed: Bool) {
        guard deletedIndex >= 0 else { return (self, false) }
        var copy = self
        var changed = false
        let slotCount = copy.rawBytes.count / 3
        for slotIdx in 0..<slotCount {
            let off = slotIdx * 3
            let b0 = copy.rawBytes[off]
            let b1 = copy.rawBytes[off + 1]
            guard b0 == 0x70 else { continue }
            let macroIdx = Int(b1)
            if macroIdx == deletedIndex {
                let replacement: [UInt8]
                if off + 3 <= copy.defaultRawBytes.count {
                    replacement = Array(copy.defaultRawBytes[off..<(off + 3)])
                } else if let button = GoPlayLogicalButton.allCases.first(where: { copy.hardwareSlot(for: $0) == slotIdx }) {
                    replacement = copy.defaultCode(for: button).bytes
                } else {
                    replacement = GoPlayKeyCode.disabled.bytes
                }
                copy.rawBytes.replaceSubrange(off..<(off + 3), with: replacement)
                changed = true
            } else if macroIdx > deletedIndex {
                copy.rawBytes[off + 1] = b1 - 1
                changed = true
            }
        }
        return (copy, changed)
    }

    /// Updates the trigger mode byte (`b2`) on any slot bound to `macroIndex`.
    public func updatingMacroPlayMode(macroIndex: Int, playMode: GoPlayMacroPlayMode) -> (table: GoPlayKeyTable, changed: Bool) {
        guard macroIndex >= 0 else { return (self, false) }
        var copy = self
        var changed = false
        let slotCount = copy.rawBytes.count / 3
        for slotIdx in 0..<slotCount {
            let off = slotIdx * 3
            if copy.rawBytes[off] == 0x70
                && Int(copy.rawBytes[off + 1]) == macroIndex
                && copy.rawBytes[off + 2] != playMode.rawValue {
                copy.rawBytes[off + 2] = playMode.rawValue
                changed = true
            }
        }
        return (copy, changed)
    }
}

// MARK: - Hardware Macro Model, Binary Encoder (cmd 0x15) & Local Store

public enum GoPlayMacroActionKind: UInt8, Codable, Equatable, Sendable {
    case mouseButton = 0x01
    case keyboardModifier = 0x09
    case keyboardKey = 0x0A
}

public struct GoPlayMacroAction: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var kind: GoPlayMacroActionKind
    public var code: UInt8
    public var isDown: Bool
    public var delayMs: UInt16

    public init(
        id: UUID = UUID(),
        kind: GoPlayMacroActionKind,
        code: UInt8,
        isDown: Bool,
        delayMs: UInt16
    ) {
        self.id = id
        self.kind = kind
        self.code = code
        self.isDown = isDown
        self.delayMs = delayMs
    }

    public var keyLabel: String {
        switch kind {
        case .mouseButton:
            switch code {
            case 0x01: return "鼠标左键"
            case 0x02: return "鼠标右键"
            case 0x04: return "鼠标中键"
            case 0x08: return "鼠标后退"
            case 0x10: return "鼠标前进"
            default: return String(format: "鼠标(0x%02X)", code)
            }
        case .keyboardModifier:
            return GoPlayHIDKeyMap.modifierName(bit: code)
        case .keyboardKey:
            return "键盘 \(GoPlayHIDKeyMap.name(forHIDUsage: code))"
        }
    }

    public var stateLabel: String {
        isDown ? "按下" : "抬起"
    }
}

public struct GoPlayMacro: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var playMode: GoPlayMacroPlayMode
    public var actions: [GoPlayMacroAction]

    public init(
        id: UUID = UUID(),
        name: String,
        playMode: GoPlayMacroPlayMode = .playOnce,
        actions: [GoPlayMacroAction]
    ) {
        self.id = id
        self.name = name
        self.playMode = playMode
        self.actions = actions
    }
}

/// Binary macro packer for cmd 0x15 (verified from macro_pack.asm & macro_action_enc.asm).
public enum GoPlayMacroBinary {
    public static let maxBlobBytes = 4096

    public static func encode(_ macros: [GoPlayMacro]) throws -> [UInt8] {
        let count = macros.count
        let headerBytes = 16
        let offsetTableBytes = count * 2

        var blob = [UInt8](repeating: 0, count: headerBytes + offsetTableBytes)
        blob[0] = 0xAA
        blob[1] = 0x55
        blob[4] = UInt8(count & 0xFF)
        blob[5] = UInt8((count >> 8) & 0xFF)

        for (i, macro) in macros.enumerated() {
            let currentOffset = blob.count
            guard currentOffset <= UInt16.max else {
                throw GoPlayError.invalidProfileData("宏数据超出硬件偏移上限。")
            }
            let offPos = headerBytes + i * 2
            blob[offPos] = UInt8(currentOffset & 0xFF)
            blob[offPos + 1] = UInt8((currentOffset >> 8) & 0xFF)

            let actionCount = min(macro.actions.count, Int(UInt16.max))
            blob.append(UInt8(actionCount & 0xFF))
            blob.append(UInt8((actionCount >> 8) & 0xFF))
            blob.append(0x00)
            blob.append(0x00)

            for idx in 0..<actionCount {
                let act = macro.actions[idx]
                blob.append(UInt8(act.delayMs & 0xFF))
                blob.append(UInt8((act.delayMs >> 8) & 0xFF))
                let typeByte = (act.kind.rawValue & 0x7F) | (act.isDown ? 0x80 : 0x00)
                blob.append(typeByte)
                blob.append(act.code)
            }
        }

        let totalSize = blob.count
        guard totalSize <= maxBlobBytes else {
            throw GoPlayError.invalidProfileData("宏总大小 \(totalSize) 字节超过鼠标存储上限（\(maxBlobBytes) 字节）。")
        }
        blob[2] = UInt8(totalSize & 0xFF)
        blob[3] = UInt8((totalSize >> 8) & 0xFF)
        return blob
    }
}

public final class GoPlayMacroStore {
    public let fileURL: URL

    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("HUAWEI GoPlay macOS", isDirectory: true)
            .appendingPathComponent("macros.json", isDirectory: false)
    }

    public init(fileURL: URL = GoPlayMacroStore.defaultFileURL()) {
        self.fileURL = fileURL
    }

    public func load() -> [GoPlayMacro] {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([GoPlayMacro].self, from: data) else {
            return []
        }
        return decoded
    }

    public func save(_ macros: [GoPlayMacro]) {
        let dir = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(macros)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Best-effort local persistence; ignore non-fatal disk errors so HID flow isn't blocked.
        }
    }
}
