import AppKit
import Foundation
import GoPlayCore
import SwiftUI

enum AppScreen {
    case home
    case detail
}

enum DetailSection {
    case performance
    case keyAssignment
}

enum PerformanceTab {
    case dpi
    case pollingRate
    case lod
}

enum KeyAssignTab {
    case keyboard
    case system
    case macro
}

enum MouseFinish: String, CaseIterable, Identifiable {
    case black
    case white
    case gray
    case silver

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .black: return "曜石黑 (专业版)"
        case .white: return "皓月白 (专业版)"
        case .gray: return "星际灰 (竞技版)"
        case .silver: return "冰霜银 (竞技版)"
        }
    }

    var imageName: String {
        switch self {
        case .black: return "CD28_Black"
        case .white: return "CD28_White"
        case .gray: return "CD28S_Gray"
        case .silver: return "CD28S_Silver"
        }
    }
}

@MainActor
final class MouseViewModel: ObservableObject {
    @Published var accessStatus: GoPlayAccessStatus
    @Published var bluetoothAccessStatus: GoPlayBluetoothAccessStatus
    @Published var hasStaleInputMonitoringEntry: Bool = false
    @Published var hasUSBOrDongleDevice: Bool = false
    @Published var snapshot: GoPlaySnapshot?
    @Published var draftProfile: GoPlayProfile?
    @Published var draftKeyTable: GoPlayKeyTable?
    @Published var isLoading = false
    @Published var isSaving = false
    @Published var isSyncingProfile = false
    @Published var showSyncedBadge = false
    @Published var errorMessage: String?
    @Published var statusBanner: String?

    // First-launch Input Monitoring permission onboarding
    @Published var showPermissionOnboarding: Bool
    @Published var hasOpenedPermissionSettings: Bool = false

    // Navigation & UI state (all kept in ObservableObject, zero @State in Views)
    @Published var currentScreen: AppScreen = .home {
        didSet {
            if currentScreen != .detail {
                stopSingleKeyCapture()
                stopMacroRecording()
            }
        }
    }

    @Published var detailSection: DetailSection = .performance {
        didSet {
            if detailSection != .keyAssignment {
                stopSingleKeyCapture()
            }
        }
    }

    @Published var performanceTab: PerformanceTab = .dpi
    @Published var keyAssignTab: KeyAssignTab = .keyboard {
        didSet {
            if keyAssignTab != .keyboard {
                stopSingleKeyCapture()
            }
        }
    }

    @Published var selectedDpiStageIndex: Int = 0
    @Published var selectedMouseButtonIndex: Int = 0
    @Published var dropTargetButtonIndex: Int? = nil
    @Published var hoveringHomeCard: Bool = false

    @Published var showSettingsPopover: Bool = false
    @Published var showDpiInfoPopover: Bool = false
    @Published var showDiagnostics: Bool = false
    @Published var copiedDiagnostics: Bool = false

    @Published var showHomeProfilePopover: Bool = false
    @Published var showDetailProfilePopover: Bool = false
    @Published var showActiveDpiPopover: Bool = false
    @Published var showSniperKeyPopover: Bool = false
    @Published var renamingProfileID: UUID? = nil
    @Published var renameDraftText: String = ""
    @Published var isAddingProfile: Bool = false
    @Published var newProfileNameDraft: String = ""

    // Key assignment & single-key capture
    @Published var commandSearchText: String = ""
    @Published var systemSearchText: String = ""
    @Published var macroSearchText: String = ""
    @Published var isCapturingSingleKey: Bool = false
    @Published var capturedSingleKeyCode: GoPlayKeyCode? = nil
    @Published var singleKeyModifiers: GoPlayKeyModifiers = []

    // Macros & macro editor modal
    @Published var macros: [GoPlayMacro]
    @Published var showMacroEditor: Bool = false
    @Published var editingMacroID: UUID? = nil
    @Published var macroNameDraft: String = ""
    @Published var macroPlayModeDraft: GoPlayMacroPlayMode = .playOnce
    @Published var macroActionsDraft: [GoPlayMacroAction] = []
    @Published var isRecordingMacro: Bool = false
    @Published var macroRecordFixedDelay: Bool = false
    @Published var macroFixedDelayMs: Int = 30

    @Published var profileCollection: GoPlayProfileCollection
    let profileStore: GoPlayProfileStore
    let macroStore: GoPlayMacroStore

    @Published var mouseFinish: MouseFinish = .black {
        didSet {
            UserDefaults.standard.set(mouseFinish.rawValue, forKey: Self.finishDefaultsKey)
            hasUserSelectedFinish = true
        }
    }

    private var hasUserSelectedFinish: Bool
    private static let finishDefaultsKey = "com.local.huawei-goplay.mouseFinish"

    let sniperKeyOptions: [(index: UInt8, label: String)] = [
        (5, "无"),
        (3, "前进键"),
        (4, "后退键"),
        (2, "中键"),
    ]

    let hidSession = GoPlayHIDSession()
    let usbProbeQueue = DispatchQueue(label: "com.local.huawei-goplay.usb-probe", qos: .utility)
    var isProbingUSBPresence = false

    var liveSyncTimer: Timer?
    var fullRefreshTimer: Timer?
    var appActiveObserver: NSObjectProtocol?
    var keyMonitor: Any?
    var lastMacroEventTime: Date?

    var syncGeneration: Int = 0
    var keySyncGeneration: Int = 0
    var pendingProfileSync: Bool = false
    var pendingKeySync: Bool = false
    var pendingMacroUpload: Bool = false
    var pendingMacroKeyTablesBySlot: [UInt8: [UInt8]] = [:]
    var pendingMacroBanner: String? = nil
    var isLiveSyncing: Bool = false
    var lastLivePollAt: Date = .distantPast
    var lastReconnectAttemptAt: Date = .distantPast
    var lastLocalWriteAt: Date = .distantPast
    var lastBannerDpiStage: (profile: UInt8, stage: Int)?
    var hardwareSyncWorkItem: DispatchWorkItem?
    var profileSyncWorkItem: DispatchWorkItem?
    var syncedBadgeWorkItem: DispatchWorkItem?
    var statusBannerWorkItem: DispatchWorkItem?
    var hasDismissedPermissionOnboarding: Bool = false

    var isUserEditingInFlight: Bool {
        isSaving || pendingProfileSync || pendingKeySync || pendingMacroUpload || profileSyncWorkItem != nil
    }

    init() {
        let store = GoPlayProfileStore()
        let mStore = GoPlayMacroStore()
        self.profileStore = store
        self.macroStore = mStore
        self.profileCollection = store.load()
        self.macros = mStore.load()

        let currentAccess = GoPlayAccessStatus.current()
        let currentBleAccess = GoPlayBluetoothAccessStatus.current()
        self.accessStatus = currentAccess
        self.bluetoothAccessStatus = currentBleAccess
        // Defer Input Monitoring onboarding until an initial refresh actually fails due to .notPermitted
        // (so Bluetooth LE connections work out of the box even when a USB/NearLink dongle is plugged in).
        self.showPermissionOnboarding = false

        if let savedRaw = UserDefaults.standard.string(forKey: Self.finishDefaultsKey),
           let savedFinish = MouseFinish(rawValue: savedRaw) {
            self.mouseFinish = savedFinish
            self.hasUserSelectedFinish = true
        } else {
            self.mouseFinish = .black
            self.hasUserSelectedFinish = false
        }

        hidSession.onHardwareEvent = { [weak self] event, _ in
            Task { @MainActor [weak self] in
                self?.handleHardwareEvent(event)
            }
        }
        hidSession.onDeviceRemoved = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleDeviceRemoved()
            }
        }
        hidSession.start()

        setupAppActivationObserver()
        refreshUSBDevicePresence()
        refresh(forceResetDraft: true)
        startPollingTimers()
    }

    deinit {
        liveSyncTimer?.invalidate()
        fullRefreshTimer?.invalidate()
        hardwareSyncWorkItem?.cancel()
        profileSyncWorkItem?.cancel()
        syncedBadgeWorkItem?.cancel()
        statusBannerWorkItem?.cancel()
        hidSession.stop()
        if let appActiveObserver {
            NotificationCenter.default.removeObserver(appActiveObserver)
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    // MARK: - Computed Properties

    var isBluetoothConnected: Bool {
        snapshot?.device.product.isBluetooth == true
    }

    var canAttemptDeviceCommunication: Bool {
        accessStatus.isGranted
            || isBluetoothConnected
            || (snapshot == nil && !bluetoothAccessStatus.isDeniedOrRestricted)
    }

    var needsInputMonitoringAttention: Bool {
        (!accessStatus.isGranted && !isBluetoothConnected) || hasStaleInputMonitoringEntry
    }

    var savedProfiles: [GoPlaySavedProfile] {
        profileCollection.profiles
    }

    var selectedProfile: GoPlaySavedProfile? {
        if let id = profileCollection.selectedProfileID,
           let match = profileCollection.profiles.first(where: { $0.id == id }) {
            return match
        }
        return profileCollection.profiles.first
    }

    var selectedMouseButton: GoPlayLogicalButton {
        GoPlayLogicalButton(rawValue: selectedMouseButtonIndex) ?? .primary
    }

    var effectiveKeyTable: GoPlayKeyTable? {
        draftKeyTable ?? snapshot?.keyTable
    }

    var activeModelTitle: String {
        snapshot?.modelDisplayName ?? "华为星跃鼠标 GT（专业版）"
    }

    var activeProfileDisplayName: String {
        selectedProfile?.name ?? GoPlayConstants.profileName(for: snapshot?.activeProfileIndex ?? 0)
    }

    var effectiveFinish: MouseFinish {
        if hasUserSelectedFinish {
            return mouseFinish
        }
        if let snap = snapshot, snap.device.product.isCompetitiveEdition {
            return .gray
        }
        return .black
    }

    var menuBarSymbolName: String {
        guard let snap = snapshot else { return "computermouse" }
        return snap.battery.isCharging ? "computermouse.fill" : "computermouse"
    }

    var menuBarLabelText: String {
        guard let snap = snapshot else { return "--" }
        return snap.battery.isCharging ? "\(snap.battery.percentage)%⚡" : "\(snap.battery.percentage)%"
    }

    var capturedSingleKeySummary: String {
        if isCapturingSingleKey {
            let prefix = singleKeyModifiers.macSymbolPrefix
            return prefix.isEmpty ? "请按下任意键盘按键..." : "已选 \(prefix) · 请按下键盘按键..."
        }
        if let captured = capturedSingleKeyCode {
            return "已捕获：\(captured.displayName(macros: macros))（点击重新录入）"
        }
        return "点击此处，按下键盘按键直接绑定"
    }

    // MARK: - Shared Helpers

    func persistProfiles() {
        profileStore.save(profileCollection)
    }

    /// Probes USB / NearLink HID presence on a background utility queue so SwiftUI renders never block on IOKit.
    func refreshUSBDevicePresence() {
        guard !isProbingUSBPresence else { return }
        isProbingUSBPresence = true
        usbProbeQueue.async { [weak self] in
            let detected = !GoPlayHIDClient.enumerateDevices().isEmpty
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isProbingUSBPresence = false
                if self.hasUSBOrDongleDevice != detected {
                    self.hasUSBOrDongleDevice = detected
                }
            }
        }
    }

    func showAutoDismissStatusBanner(_ text: String, duration: TimeInterval = 2.2) {
        statusBannerWorkItem?.cancel()
        statusBanner = text
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.statusBanner == text {
                    self.statusBanner = nil
                }
            }
        }
        statusBannerWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func triggerSyncedBadge() {
        syncedBadgeWorkItem?.cancel()
        showSyncedBadge = true
        let badgeWork = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.showSyncedBadge = false
            }
        }
        syncedBadgeWorkItem = badgeWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: badgeWork)
    }

    // MARK: - Diagnostics

    func diagnosticsSummary() -> String {
        guard let snap = snapshot else { return "暂无已连接设备诊断信息。" }
        let buttonLines = GoPlayLogicalButton.allCases
            .map { btn in
                let code = snap.keyTable.code(for: btn)
                return "  - \(btn.title): \(code.displayName(macros: macros)) [\(code.hex6)]"
            }
            .joined(separator: "\n")
        let transportLine: String
        if snap.device.product.isBluetooth {
            transportLine = "BLE: \(snap.device.productName) UUID=\(snap.device.peripheralIdentifier ?? "N/A")"
        } else {
            transportLine = "USB: \(snap.device.productName) VID=\(String(format: "0x%04X", snap.device.vendorID)) PID=\(String(format: "0x%04X", snap.device.productID))"
        }
        return """
        Model: \(snap.modelDisplayName)
        \(transportLine)
        Mode: \(snap.device.product.modeName) (ReportID=\(String(format: "0x%02X", snap.device.product.controlReportID)))
        Firmware: \(snap.firmwareVersion)
        Battery: \(snap.battery.percentage)% (state=\(snap.battery.powerState))
        ActiveProfile: \(activeProfileDisplayName) (slot=\(snap.activeProfileIndex))
        Buttons:
        \(buttonLines)
        0x1A Battery    : \(GoPlayFrame.hexString(snap.battery.rawBytes))
        0xF9 Firmware   : \(GoPlayFrame.hexString(snap.firmwareRawBytes))
        0x05 Profile    : \(GoPlayFrame.hexString(snap.profile.rawBytes))
        0x03 DeviceInfo : \(GoPlayFrame.hexString(snap.deviceInfoRawBytes))
        0x07 DefaultKeys: \(snap.defaultKeyTableRawBytes.isEmpty ? "(空)" : GoPlayFrame.hexString(snap.defaultKeyTableRawBytes))
        0x08 Keys       : \(snap.keyTableRawBytes.isEmpty ? "(空)" : GoPlayFrame.hexString(snap.keyTableRawBytes))
        """
    }
}
