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
    @Published private(set) var accessStatus: GoPlayAccessStatus
    @Published private(set) var bluetoothAccessStatus: GoPlayBluetoothAccessStatus
    @Published private(set) var hasStaleInputMonitoringEntry: Bool = false
    @Published private(set) var snapshot: GoPlaySnapshot?
    @Published var draftProfile: GoPlayProfile?
    @Published var draftKeyTable: GoPlayKeyTable?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published private(set) var isSyncingProfile = false
    @Published private(set) var showSyncedBadge = false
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
    @Published private(set) var macros: [GoPlayMacro]
    @Published var showMacroEditor: Bool = false
    @Published var editingMacroID: UUID? = nil
    @Published var macroNameDraft: String = ""
    @Published var macroPlayModeDraft: GoPlayMacroPlayMode = .playOnce
    @Published var macroActionsDraft: [GoPlayMacroAction] = []
    @Published var isRecordingMacro: Bool = false
    @Published var macroRecordFixedDelay: Bool = false
    @Published var macroFixedDelayMs: Int = 30

    @Published private(set) var profileCollection: GoPlayProfileCollection
    private let profileStore: GoPlayProfileStore
    private let macroStore: GoPlayMacroStore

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

    private let hidSession = GoPlayHIDSession()
    private var liveSyncTimer: Timer?
    private var fullRefreshTimer: Timer?
    private var appActiveObserver: NSObjectProtocol?
    private var keyMonitor: Any?
    private var lastMacroEventTime: Date?

    private var syncGeneration: Int = 0
    private var keySyncGeneration: Int = 0
    private var pendingProfileSync: Bool = false
    private var pendingKeySync: Bool = false
    private var isLiveSyncing: Bool = false
    private var lastLivePollAt: Date = .distantPast
    private var lastReconnectAttemptAt: Date = .distantPast
    private var lastLocalWriteAt: Date = .distantPast
    private var lastBannerDpiStage: (profile: UInt8, stage: Int)?
    private var hardwareSyncWorkItem: DispatchWorkItem?
    private var profileSyncWorkItem: DispatchWorkItem?
    private var syncedBadgeWorkItem: DispatchWorkItem?
    private var statusBannerWorkItem: DispatchWorkItem?
    private var hasDismissedPermissionOnboarding: Bool = false

    private var isUserEditingInFlight: Bool {
        isSaving || pendingProfileSync || pendingKeySync || profileSyncWorkItem != nil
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

    private func persistProfiles() {
        profileStore.save(profileCollection)
    }

    private func startPollingTimers() {
        liveSyncTimer?.invalidate()
        liveSyncTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.canAttemptDeviceCommunication,
                      !self.isLoading,
                      !self.isLiveSyncing,
                      !self.isUserEditingInFlight else {
                    return
                }
                let now = Date()
                if self.snapshot == nil {
                    if now.timeIntervalSince(self.lastReconnectAttemptAt) >= 2.9 {
                        self.lastReconnectAttemptAt = now
                        self.refresh(forceResetDraft: true, silentTransientErrors: true)
                    }
                    return
                }
                let interval: TimeInterval = NSApp.isActive ? 0.9 : 2.9
                if now.timeIntervalSince(self.lastLivePollAt) >= interval {
                    self.syncLiveStateFromHardware(triggeredByHardwareEvent: false)
                }
            }
        }

        fullRefreshTimer?.invalidate()
        fullRefreshTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.canAttemptDeviceCommunication,
                      !self.isLoading,
                      !self.isLiveSyncing,
                      !self.isUserEditingInFlight else {
                    return
                }
                self.refresh(forceResetDraft: false, silentTransientErrors: true)
            }
        }
    }

    private func setupAppActivationObserver() {
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleAppDidBecomeActive()
            }
        }
    }

    private func handleAppDidBecomeActive() {
        let wasGranted = accessStatus.isGranted
        let wasBleAllowed = bluetoothAccessStatus.isAllowed
        let wasStale = hasStaleInputMonitoringEntry
        checkPermission()
        if !wasGranted && accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            hasStaleInputMonitoringEntry = false
            errorMessage = nil
            statusBanner = "输入监控权限已开启，正在连接鼠标..."
            refresh(forceResetDraft: true)
        } else if !wasBleAllowed && bluetoothAccessStatus.isAllowed {
            errorMessage = nil
            statusBanner = "蓝牙访问权限已开启，正在连接鼠标..."
            refresh(forceResetDraft: true)
        } else if wasStale && !isLoading {
            refresh(forceResetDraft: true)
        } else if canAttemptDeviceCommunication && snapshot != nil && !isUserEditingInFlight && !isLoading && !isLiveSyncing {
            syncLiveStateFromHardware(triggeredByHardwareEvent: false)
        } else if canAttemptDeviceCommunication && snapshot == nil && !isLoading {
            refresh(forceResetDraft: true)
        }
    }

    // MARK: - Permission Onboarding & System Settings

    func checkPermission() {
        accessStatus = GoPlayAccessStatus.current()
        bluetoothAccessStatus = GoPlayBluetoothAccessStatus.current()
    }

    func openBluetoothSettings() {
        GoPlayBluetoothAccessStatus.openBluetoothSettings()
    }

    func requestInputMonitoringPermission() {
        GoPlayAccessStatus.requestAccess()
        checkPermission()
        if accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            refresh(forceResetDraft: true)
        } else {
            statusBanner = "若系统未弹出授权框，请点击“系统设置”手动将 HUAWEI GoPlay 添加并启用。"
        }
    }

    func openInputMonitoringSettings() {
        hasOpenedPermissionSettings = true
        GoPlayAccessStatus.openInputMonitoringSettings()
    }

    func requestAndOpenInputMonitoringSettings() {
        GoPlayAccessStatus.requestAccess()
        checkPermission()
        if accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            errorMessage = nil
            refresh(forceResetDraft: true)
            return
        }
        hasOpenedPermissionSettings = true
        GoPlayAccessStatus.openInputMonitoringSettings()
    }

    func recheckPermissionFromOnboarding() {
        checkPermission()
        if accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            hasStaleInputMonitoringEntry = false
            errorMessage = nil
            statusBanner = "输入监控权限已就绪，正在读取鼠标配置..."
            refresh(forceResetDraft: true)
        } else {
            statusBanner = "尚未检测到权限生效；若已在系统设置中勾选，可点击“重新打开应用以生效”。"
        }
    }

    func dismissPermissionOnboarding() {
        hasDismissedPermissionOnboarding = true
        showPermissionOnboarding = false
        if canAttemptDeviceCommunication {
            refresh(forceResetDraft: true)
        }
    }

    func reopenPermissionOnboarding() {
        checkPermission()
        showSettingsPopover = false
        showPermissionOnboarding = true
    }

    func relaunchApp() {
        guard Bundle.main.bundlePath.hasSuffix(".app") else {
            recheckPermissionFromOnboarding()
            return
        }
        let appURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, error in
            if error == nil {
                Task { @MainActor in
                    NSApp.terminate(nil)
                }
            }
        }
    }

    // MARK: - HID Refresh & Real-Time Hardware Event Sync

    func refresh(forceResetDraft: Bool = false, silentTransientErrors: Bool = false) {
        guard !isLoading && !isSaving else { return }
        checkPermission()
        isLoading = true
        if !silentTransientErrors {
            errorMessage = nil
        }

        let readSyncGen = syncGeneration
        let readKeyGen = keySyncGeneration
        let allowActiveScan = !silentTransientErrors

        hidSession.perform(autoConnect: false, { client in
            if !client.isConnected {
                _ = try client.connect(
                    allowBluetoothFallback: true,
                    allowBluetoothActiveScan: allowActiveScan
                )
            }
            return try client.readSnapshot()
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoading = false
                switch result {
                case .success(let snap):
                    self.checkPermission()
                    self.hasStaleInputMonitoringEntry = false
                    if self.accessStatus.isGranted || snap.device.product.isBluetooth {
                        self.showPermissionOnboarding = false
                    }
                    let previousSnap = self.snapshot
                    self.snapshot = snap
                    self.lastLivePollAt = Date()
                    let matched = self.profileCollection.resolveSelectedProfile(hardwareActiveSlot: snap.activeProfileIndex)
                    if matched.rawBytes == nil || (forceResetDraft && matched.onboardSlot == snap.activeProfileIndex && !self.pendingProfileSync) {
                        self.profileCollection.updateRawBytes(for: matched.id, from: snap.profile)
                        if !snap.keyTable.rawBytes.isEmpty {
                            self.profileCollection.updateKeyTableBytes(for: matched.id, bytes: snap.keyTable.rawBytes)
                        }
                        self.persistProfiles()
                    }

                    let editingInFlight = self.isUserEditingInFlight
                    let hardwareProfileChanged = (previousSnap?.profile != snap.profile) || (previousSnap?.activeProfileIndex != snap.activeProfileIndex)
                    let hardwareKeysChanged = (previousSnap?.keyTable != snap.keyTable)

                    if !editingInFlight && (forceResetDraft || self.draftProfile == nil || (hardwareProfileChanged && self.syncGeneration == readSyncGen)) {
                        let stageOrProfileChanged = forceResetDraft
                            || self.draftProfile == nil
                            || previousSnap?.profile.activeDpiStage != snap.profile.activeDpiStage
                            || previousSnap?.activeProfileIndex != snap.activeProfileIndex
                        self.draftProfile = snap.profile
                        if stageOrProfileChanged {
                            self.selectedDpiStageIndex = snap.profile.activeDpiStage
                        }
                        if matched.rawBytes != snap.profile.rawBytes && matched.onboardSlot == snap.activeProfileIndex {
                            self.profileCollection.updateRawBytes(for: matched.id, from: snap.profile)
                            self.persistProfiles()
                        }
                        if !forceResetDraft,
                           let prev = previousSnap,
                           prev.profile.activeDpiStage != snap.profile.activeDpiStage,
                           self.lastBannerDpiStage?.stage != snap.profile.activeDpiStage,
                           Date().timeIntervalSince(self.lastLocalWriteAt) > 0.35 {
                            let stIdx = snap.profile.activeDpiStage
                            let stage = snap.profile.dpiStages[stIdx]
                            let dpiText = stage.xyIndependent ? "\(stage.dpiX)/\(stage.dpiY)" : "\(stage.dpiX)"
                            self.showAutoDismissStatusBanner("鼠标已切换至档位 \(stIdx + 1)（\(dpiText) DPI）")
                        }
                        self.lastBannerDpiStage = (snap.activeProfileIndex, snap.profile.activeDpiStage)
                    } else if forceResetDraft || self.lastBannerDpiStage == nil {
                        self.lastBannerDpiStage = (snap.activeProfileIndex, snap.profile.activeDpiStage)
                    }

                    if !self.pendingKeySync && !self.isSaving && (forceResetDraft || self.draftKeyTable == nil || (hardwareKeysChanged && self.keySyncGeneration == readKeyGen)) {
                        self.draftKeyTable = snap.keyTable
                    }

                    self.errorMessage = nil
                    if self.pendingProfileSync {
                        self.pendingProfileSync = false
                        self.flushAutoSyncProfile()
                    } else if self.pendingKeySync {
                        self.pendingKeySync = false
                        self.flushKeyTableSync()
                    }

                case .failure(let error):
                    self.checkPermission()
                    if let goErr = error as? GoPlayError, goErr == .notPermitted {
                        if self.accessStatus.isGranted {
                            self.hasStaleInputMonitoringEntry = true
                            self.errorMessage = "检测到系统保留了旧版签名的“输入监控”记录，请打开系统设置移除旧的 HUAWEI GoPlay 条目后重新添加。"
                        } else {
                            self.hasStaleInputMonitoringEntry = false
                            self.errorMessage = goErr.localizedDescription
                        }
                        if self.snapshot == nil && !self.hasDismissedPermissionOnboarding {
                            self.showPermissionOnboarding = true
                        }
                        return
                    }
                    self.hasStaleInputMonitoringEntry = false
                    let message = error.localizedDescription
                    if silentTransientErrors,
                       self.snapshot != nil,
                       let goErr = error as? GoPlayError,
                       goErr == .mouseAsleep || goErr == .timeout || goErr == .deviceNotFound {
                        return
                    }
                    if self.errorMessage != message {
                        self.errorMessage = message
                    }
                }
            }
        })
    }

    private func handleHardwareEvent(_ event: GoPlayHardwareEvent) {
        guard accessStatus.isGranted || isBluetoothConnected else { return }
        switch event {
        case .dpiButtonPressed:
            scheduleHardwareSync(after: 0.05, triggeredByHardwareEvent: true)

        case .profileButtonPressed:
            scheduleHardwareSync(after: 0.06, triggeredByHardwareEvent: true)

        case .stateChanged(let activeProfile, let activeDpiStage):
            if !isUserEditingInFlight,
               let stage = activeDpiStage,
               var prof = draftProfile,
               prof.dpiStages.indices.contains(stage),
               prof.dpiStages[stage].enabled,
               activeProfile == nil || activeProfile == Int(prof.profileIndex) {
                if prof.activeDpiStage != stage {
                    prof.activeDpiStage = stage
                    draftProfile = prof
                    selectedDpiStageIndex = stage
                    snapshot = snapshot?.updating(profile: prof)
                }
            }
            scheduleHardwareSync(after: 0.05, triggeredByHardwareEvent: true)

        case .batteryLevel(let pct):
            if let snap = snapshot {
                let nextBattery = snap.battery.updating(percentage: pct)
                snapshot = snap.updating(battery: nextBattery)
            }

        case .powerState(let state):
            if let snap = snapshot {
                let nextBattery = snap.battery.updating(powerState: state)
                snapshot = snap.updating(battery: nextBattery)
            }

        case .dongleLinkChanged(let isAwake):
            if isAwake {
                if snapshot == nil {
                    refresh(forceResetDraft: true)
                } else {
                    scheduleHardwareSync(after: 0.08, triggeredByHardwareEvent: false)
                }
            } else if let snap = snapshot {
                snapshot = snap.updating(isAwake: false)
            }
        }
    }

    private func handleDeviceRemoved() {
        hardwareSyncWorkItem?.cancel()
        hardwareSyncWorkItem = nil
        isLiveSyncing = false
        if snapshot != nil {
            statusBanner = "鼠标或接收器已断开，重新连接后将自动恢复。"
        }
    }

    private func scheduleHardwareSync(after delay: TimeInterval, triggeredByHardwareEvent: Bool) {
        hardwareSyncWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hardwareSyncWorkItem = nil
                self.syncLiveStateFromHardware(triggeredByHardwareEvent: triggeredByHardwareEvent)
            }
        }
        hardwareSyncWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func syncLiveStateFromHardware(triggeredByHardwareEvent: Bool) {
        guard accessStatus.isGranted || isBluetoothConnected,
              !isLoading,
              !isSaving,
              !isLiveSyncing,
              !isUserEditingInFlight else {
            return
        }
        guard let existingSnapshot = snapshot else {
            if triggeredByHardwareEvent {
                refresh(forceResetDraft: true)
            }
            return
        }

        isLiveSyncing = true
        lastLivePollAt = Date()
        let pollSyncGen = syncGeneration

        hidSession.perform({ client in
            try client.readLiveState()
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLiveSyncing = false

                switch result {
                case .success(let live):
                    guard !self.isUserEditingInFlight && self.syncGeneration == pollSyncGen else {
                        return
                    }

                    if live.device.id != existingSnapshot.device.id || live.device.product != existingSnapshot.device.product {
                        self.refresh(forceResetDraft: true, silentTransientErrors: true)
                        return
                    }

                    let activeSlotChanged = (live.activeProfileIndex != existingSnapshot.activeProfileIndex)
                    let profileChanged = (live.profile != existingSnapshot.profile) || (self.draftProfile != live.profile)
                    let stageChanged = (self.lastBannerDpiStage?.stage != live.profile.activeDpiStage)
                        || (existingSnapshot.profile.activeDpiStage != live.profile.activeDpiStage)

                    if activeSlotChanged {
                        let matched = self.profileCollection.resolveSelectedProfile(hardwareActiveSlot: live.activeProfileIndex)
                        self.profileCollection.updateRawBytes(for: matched.id, from: live.profile)
                        self.persistProfiles()
                        self.snapshot = self.snapshot?.updating(
                            profile: live.profile,
                            activeProfileIndex: live.activeProfileIndex,
                            isAwake: live.isAwake
                        )
                        self.draftProfile = live.profile
                        self.selectedDpiStageIndex = live.profile.activeDpiStage
                        self.lastBannerDpiStage = (live.activeProfileIndex, live.profile.activeDpiStage)
                        if Date().timeIntervalSince(self.lastLocalWriteAt) > 0.35 {
                            self.showAutoDismissStatusBanner("鼠标已切换至「\(matched.name)」")
                        }
                        self.refresh(forceResetDraft: true, silentTransientErrors: true)
                        return
                    }

                    if profileChanged || !existingSnapshot.isAwake {
                        self.snapshot = self.snapshot?.updating(
                            profile: live.profile,
                            activeProfileIndex: live.activeProfileIndex,
                            isAwake: live.isAwake
                        )
                    }
                    if profileChanged {
                        self.draftProfile = live.profile
                        if let sel = self.selectedProfile, sel.onboardSlot == live.activeProfileIndex {
                            self.profileCollection.updateRawBytes(for: sel.id, from: live.profile)
                            self.persistProfiles()
                        }
                        if stageChanged || self.selectedDpiStageIndex != live.profile.activeDpiStage {
                            self.selectedDpiStageIndex = live.profile.activeDpiStage
                        }
                        if stageChanged && Date().timeIntervalSince(self.lastLocalWriteAt) > 0.35 {
                            let stIdx = live.profile.activeDpiStage
                            let stage = live.profile.dpiStages[stIdx]
                            let dpiText = stage.xyIndependent ? "\(stage.dpiX)/\(stage.dpiY)" : "\(stage.dpiX)"
                            self.showAutoDismissStatusBanner("鼠标已切换至档位 \(stIdx + 1)（\(dpiText) DPI）")
                        }
                        self.lastBannerDpiStage = (live.activeProfileIndex, live.profile.activeDpiStage)
                    } else if stageChanged {
                        // Case where optimistic .stateChanged updated profile ahead of readLiveState confirmation.
                        self.selectedDpiStageIndex = live.profile.activeDpiStage
                        if Date().timeIntervalSince(self.lastLocalWriteAt) > 0.35 {
                            let stIdx = live.profile.activeDpiStage
                            let stage = live.profile.dpiStages[stIdx]
                            let dpiText = stage.xyIndependent ? "\(stage.dpiX)/\(stage.dpiY)" : "\(stage.dpiX)"
                            self.showAutoDismissStatusBanner("鼠标已切换至档位 \(stIdx + 1)（\(dpiText) DPI）")
                        }
                        self.lastBannerDpiStage = (live.activeProfileIndex, live.profile.activeDpiStage)
                    }

                case .failure(let error):
                    self.checkPermission()
                    if let goErr = error as? GoPlayError {
                        switch goErr {
                        case .notPermitted:
                            if self.accessStatus.isGranted {
                                self.hasStaleInputMonitoringEntry = true
                                self.errorMessage = "检测到系统保留了旧版签名的“输入监控”记录，请打开系统设置移除旧的 HUAWEI GoPlay 条目后重新添加。"
                            } else {
                                self.errorMessage = goErr.localizedDescription
                            }
                        case .bluetoothUnauthorized:
                            self.errorMessage = goErr.localizedDescription
                        case .mouseAsleep:
                            self.snapshot = existingSnapshot.updating(isAwake: false)
                        default:
                            break
                        }
                    }
                }
            }
        })
    }

    private func showAutoDismissStatusBanner(_ text: String, duration: TimeInterval = 2.2) {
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

    // MARK: - Direct Auto-Sync Engine (Profile Settings)

    func mutateDraft(immediate: Bool = true, _ update: (inout GoPlayProfile) -> Void) {
        guard var copy = draftProfile else { return }
        let oldSniperKey = copy.sniperKeyIndex
        let oldSniperDpi = copy.sniperDpi

        update(&copy)
        draftProfile = copy
        errorMessage = nil
        syncGeneration &+= 1

        // Keep key table in sync when Sniper Key / Sniper DPI changes on Performance tab.
        let sniperKeyChanged = (copy.sniperKeyIndex != oldSniperKey)
        let sniperDpiChangedWhileActive = (copy.sniperDpi != oldSniperDpi && (2...4).contains(Int(copy.sniperKeyIndex)))
        if sniperKeyChanged || sniperDpiChangedWhileActive, var keyTable = draftKeyTable {
            var didModifyKeyTable = false
            if sniperKeyChanged, (2...4).contains(Int(oldSniperKey)),
               let prevBtn = GoPlayLogicalButton(rawValue: Int(oldSniperKey)),
               keyTable.code(for: prevBtn).b0 == 0xF0 {
                if let restored = try? keyTable.assigning(keyTable.defaultCode(for: prevBtn), to: prevBtn) {
                    keyTable = restored
                    didModifyKeyTable = true
                }
            }
            if (2...4).contains(Int(copy.sniperKeyIndex)),
               let newBtn = GoPlayLogicalButton(rawValue: Int(copy.sniperKeyIndex)),
               keyTable.canAssign(.sniperDpi(copy.sniperDpi), to: newBtn) {
                if let assigned = try? keyTable.assigning(.sniperDpi(copy.sniperDpi), to: newBtn) {
                    keyTable = assigned
                    didModifyKeyTable = true
                }
            }
            if didModifyKeyTable {
                draftKeyTable = keyTable
                keySyncGeneration &+= 1
            }
        }

        scheduleAutoSyncProfile(immediate: immediate)
    }

    private func scheduleAutoSyncProfile(immediate: Bool) {
        profileSyncWorkItem?.cancel()
        profileSyncWorkItem = nil

        if immediate {
            flushAutoSyncProfile()
            return
        }

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.profileSyncWorkItem = nil
                self.flushAutoSyncProfile()
            }
        }
        profileSyncWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func flushAutoSyncProfile() {
        guard var toWrite = draftProfile else { return }
        guard snapshot != nil else {
            statusBanner = "请先连接鼠标以同步配置。"
            return
        }
        if isSaving || isLoading {
            pendingProfileSync = true
            return
        }

        if let slot = selectedProfile?.onboardSlot {
            toWrite.profileIndex = slot
        }

        let targetProfileID = selectedProfile?.id
        let writeGeneration = syncGeneration
        let writeKeyGen = keySyncGeneration
        let keyBytesToSync: [UInt8]? = {
            guard let snapKeys = snapshot?.keyTable.rawBytes,
                  let draftKeys = draftKeyTable?.rawBytes,
                  snapKeys != draftKeys else {
                return nil
            }
            return draftKeys
        }()

        isSaving = true
        isSyncingProfile = true
        showSyncedBadge = false
        errorMessage = nil

        hidSession.perform({ client in
            try client.writeProfile(toWrite)
            if let keyBytesToSync {
                try client.writeKeyTable(keyBytesToSync, profileIndex: toWrite.profileIndex)
            }
            return try client.readSnapshot()
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let updatedSnap):
                    if let id = targetProfileID {
                        self.profileCollection.updateRawBytes(for: id, from: updatedSnap.profile)
                        if !updatedSnap.keyTable.rawBytes.isEmpty {
                            self.profileCollection.updateKeyTableBytes(for: id, bytes: updatedSnap.keyTable.rawBytes)
                        }
                        self.persistProfiles()
                    }
                    self.snapshot = updatedSnap
                    self.lastLivePollAt = Date()
                    self.lastLocalWriteAt = Date()
                    self.lastBannerDpiStage = (updatedSnap.activeProfileIndex, updatedSnap.profile.activeDpiStage)
                    if self.syncGeneration == writeGeneration {
                        self.draftProfile = updatedSnap.profile
                    }
                    if self.keySyncGeneration == writeKeyGen {
                        self.draftKeyTable = updatedSnap.keyTable
                    }
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = nil

                    if self.pendingProfileSync || self.syncGeneration != writeGeneration {
                        self.pendingProfileSync = false
                        self.flushAutoSyncProfile()
                    } else if self.pendingKeySync || self.keySyncGeneration != writeKeyGen {
                        self.pendingKeySync = false
                        self.flushKeyTableSync()
                    } else {
                        self.triggerSyncedBadge()
                    }

                case .failure(let error):
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = error.localizedDescription
                }
            }
        })
    }

    private func triggerSyncedBadge() {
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

    func retrySync() {
        errorMessage = nil
        if snapshot == nil {
            refresh(forceResetDraft: true)
            return
        }
        flushAutoSyncProfile()
    }

    // MARK: - Key Assignment & Capture

    func currentCode(for button: GoPlayLogicalButton) -> GoPlayKeyCode {
        effectiveKeyTable?.code(for: button) ?? button.defaultCode
    }

    func keyDisplayLabel(for button: GoPlayLogicalButton) -> String {
        currentCode(for: button).displayName(macros: macros)
    }

    func isButtonCustomized(_ button: GoPlayLogicalButton) -> Bool {
        effectiveKeyTable?.isCustomized(button) ?? false
    }

    func assignKeyCode(_ code: GoPlayKeyCode, to button: GoPlayLogicalButton) {
        let baseTable = draftKeyTable ?? snapshot?.keyTable ?? GoPlayKeyTable(rawBytes: [])
        let oldCode = baseTable.code(for: button)
        let updatedTable: GoPlayKeyTable
        do {
            updatedTable = try baseTable.assigning(code, to: button)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        draftKeyTable = updatedTable
        keySyncGeneration &+= 1
        errorMessage = nil

        // If replacing a Sniper DPI slot (0xF0) with a normal binding, clear sniperKeyIndex in profile draft.
        var profileChangedForSniper = false
        if oldCode.b0 == 0xF0 && code.b0 != 0xF0, var prof = draftProfile {
            if Int(prof.sniperKeyIndex) == button.rawValue {
                prof.sniperKeyIndex = 5
                draftProfile = prof
                syncGeneration &+= 1
                profileChangedForSniper = true
            }
        }

        guard snapshot != nil else {
            statusBanner = "已选择「\(button.title) -> \(code.displayName(macros: macros))」（连接鼠标后生效）"
            return
        }

        if isSaving || isLoading {
            pendingKeySync = true
            if profileChangedForSniper {
                pendingProfileSync = true
            }
            return
        }

        flushKeyTableSync(uploadMacrosFirst: code.b0 == 0x70, alsoWriteProfile: profileChangedForSniper)
    }

    @discardableResult
    func handleDropKeyPayload(_ payload: String, onto button: GoPlayLogicalButton) -> Bool {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("goplay-key:") {
            let hex = String(trimmed.dropFirst("goplay-key:".count))
            guard let keyCode = GoPlayKeyCode(hex6: hex) else { return false }
            assignKeyCode(keyCode, to: button)
            selectedMouseButtonIndex = button.rawValue
            return true
        }
        if trimmed.hasPrefix("goplay-macro:") {
            let idStr = String(trimmed.dropFirst("goplay-macro:".count))
            guard let uuid = UUID(uuidString: idStr),
                  let idx = macros.firstIndex(where: { $0.id == uuid }) else {
                return false
            }
            let macro = macros[idx]
            let code = GoPlayKeyCode.macro(index: UInt8(idx), mode: macro.playMode)
            assignKeyCode(code, to: button)
            selectedMouseButtonIndex = button.rawValue
            return true
        }
        return false
    }

    func resetKeysToDefault() {
        let baseTable = draftKeyTable ?? snapshot?.keyTable ?? GoPlayKeyTable(rawBytes: [])
        let resetTable = baseTable.resetToDefaults()
        draftKeyTable = resetTable
        keySyncGeneration &+= 1
        errorMessage = nil

        var clearedSniper = false
        if var prof = draftProfile, prof.sniperKeyIndex != 5 {
            prof.sniperKeyIndex = 5
            draftProfile = prof
            syncGeneration &+= 1
            clearedSniper = true
        }

        guard snapshot != nil else {
            statusBanner = "已还原默认按键配置（连接鼠标后生效）"
            return
        }

        if isSaving || isLoading {
            pendingKeySync = true
            if clearedSniper { pendingProfileSync = true }
            return
        }

        flushKeyTableSync(uploadMacrosFirst: false, alsoWriteProfile: clearedSniper, customBanner: "已恢复全部按键默认功能。")
    }

    private func flushKeyTableSync(
        uploadMacrosFirst: Bool = false,
        alsoWriteProfile: Bool = false,
        customBanner: String? = nil
    ) {
        guard let tableToWrite = draftKeyTable else { return }
        guard snapshot != nil else { return }
        if isSaving || isLoading {
            pendingKeySync = true
            return
        }

        let targetSlot = selectedProfile?.onboardSlot ?? draftProfile?.profileIndex ?? snapshot?.activeProfileIndex ?? 0
        let targetProfileID = selectedProfile?.id
        let writeKeyGen = keySyncGeneration
        let writeProfGen = syncGeneration
        let macrosSnapshot = macros
        let needsMacrosUpload = uploadMacrosFirst || GoPlayLogicalButton.allCases.contains(where: { tableToWrite.code(for: $0).b0 == 0x70 })
        var profileToWrite = alsoWriteProfile ? draftProfile : nil
        profileToWrite?.profileIndex = targetSlot

        isSaving = true
        isSyncingProfile = true
        showSyncedBadge = false
        errorMessage = nil

        hidSession.perform({ client in
            if let profileToWrite {
                try client.writeProfile(profileToWrite)
            }
            if needsMacrosUpload {
                try client.writeMacrosAndKeyTable(
                    macros: macrosSnapshot,
                    keyBytes: tableToWrite.rawBytes,
                    profileIndex: targetSlot
                )
            } else {
                try client.writeKeyTable(tableToWrite.rawBytes, profileIndex: targetSlot)
            }
            return try client.readSnapshot()
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let updatedSnap):
                    if let id = targetProfileID {
                        self.profileCollection.updateRawBytes(for: id, from: updatedSnap.profile)
                        if !updatedSnap.keyTable.rawBytes.isEmpty {
                            self.profileCollection.updateKeyTableBytes(for: id, bytes: updatedSnap.keyTable.rawBytes)
                        }
                        self.persistProfiles()
                    }
                    self.snapshot = updatedSnap
                    self.lastLivePollAt = Date()
                    self.lastLocalWriteAt = Date()
                    self.lastBannerDpiStage = (updatedSnap.activeProfileIndex, updatedSnap.profile.activeDpiStage)
                    if self.syncGeneration == writeProfGen {
                        self.draftProfile = updatedSnap.profile
                    }
                    if self.keySyncGeneration == writeKeyGen {
                        self.draftKeyTable = updatedSnap.keyTable
                    }
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = nil
                    if let customBanner {
                        self.statusBanner = customBanner
                    }
                    if self.pendingProfileSync || self.syncGeneration != writeProfGen {
                        self.pendingProfileSync = false
                        self.flushAutoSyncProfile()
                    } else if self.pendingKeySync || self.keySyncGeneration != writeKeyGen {
                        self.pendingKeySync = false
                        self.flushKeyTableSync()
                    } else {
                        self.triggerSyncedBadge()
                    }

                case .failure(let error):
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = error.localizedDescription
                }
            }
        })
    }

    func toggleSingleKeyCapture() {
        if isCapturingSingleKey {
            stopSingleKeyCapture()
        } else {
            startSingleKeyCapture()
        }
    }

    func startSingleKeyCapture() {
        stopMacroRecording()
        stopSingleKeyCapture()
        isCapturingSingleKey = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isCapturingSingleKey else { return event }
            if let usage = GoPlayHIDKeyMap.hidUsage(forMacKeyCode: event.keyCode) {
                var mods = self.singleKeyModifiers
                let flags = event.modifierFlags
                if flags.contains(.control) { mods.insert(.leftControl) }
                if flags.contains(.shift) { mods.insert(.leftShift) }
                if flags.contains(.option) { mods.insert(.leftOption) }
                if flags.contains(.command) { mods.insert(.leftCommand) }

                let code = GoPlayKeyCode.keyboard(modifiers: mods, hidUsage: usage)
                self.capturedSingleKeyCode = code
                self.stopSingleKeyCapture()
                self.assignKeyCode(code, to: self.selectedMouseButton)
                return nil
            }
            return event
        }
    }

    func stopSingleKeyCapture() {
        if !isRecordingMacro, let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        isCapturingSingleKey = false
    }

    func toggleSingleKeyModifier(_ mod: GoPlayKeyModifiers) {
        if singleKeyModifiers.contains(mod) {
            singleKeyModifiers.remove(mod)
        } else {
            singleKeyModifiers.insert(mod)
        }
    }

    // MARK: - Macro Management & Recording

    func beginNewMacro() {
        stopSingleKeyCapture()
        stopMacroRecording()
        editingMacroID = nil
        macroNameDraft = "自定义宏 \(macros.count + 1)"
        macroPlayModeDraft = .playOnce
        macroActionsDraft = []
        showMacroEditor = true
    }

    func beginEditMacro(_ macro: GoPlayMacro) {
        stopSingleKeyCapture()
        stopMacroRecording()
        editingMacroID = macro.id
        macroNameDraft = macro.name
        macroPlayModeDraft = macro.playMode
        macroActionsDraft = macro.actions
        showMacroEditor = true
    }

    func cancelMacroEditor() {
        stopMacroRecording()
        showMacroEditor = false
        editingMacroID = nil
        macroActionsDraft = []
    }

    func toggleMacroRecording() {
        if isRecordingMacro {
            stopMacroRecording()
        } else {
            startMacroRecording()
        }
    }

    private func startMacroRecording() {
        stopSingleKeyCapture()
        stopMacroRecording()
        isRecordingMacro = true
        lastMacroEventTime = nil

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            guard let self, self.isRecordingMacro else { return event }

            let delay = self.nextRecordedDelayMs()
            switch event.type {
            case .keyDown, .keyUp:
                if event.isARepeat { return nil }
                guard let usage = GoPlayHIDKeyMap.hidUsage(forMacKeyCode: event.keyCode) else {
                    return event
                }
                self.macroActionsDraft.append(
                    GoPlayMacroAction(
                        kind: .keyboardKey,
                        code: usage,
                        isDown: event.type == .keyDown,
                        delayMs: delay
                    )
                )
                return nil

            case .flagsChanged:
                guard let modBit = GoPlayHIDKeyMap.modifierBit(forMacKeyCode: event.keyCode) else {
                    return event
                }
                let isDown: Bool
                switch event.keyCode {
                case 55, 54: isDown = event.modifierFlags.contains(.command)
                case 56, 60: isDown = event.modifierFlags.contains(.shift)
                case 58, 61: isDown = event.modifierFlags.contains(.option)
                case 59, 62: isDown = event.modifierFlags.contains(.control)
                default: isDown = false
                }
                self.macroActionsDraft.append(
                    GoPlayMacroAction(
                        kind: .keyboardModifier,
                        code: modBit.rawValue,
                        isDown: isDown,
                        delayMs: delay
                    )
                )
                return event

            default:
                return event
            }
        }
    }

    private func nextRecordedDelayMs() -> UInt16 {
        let now = Date()
        defer { lastMacroEventTime = now }
        guard let prev = lastMacroEventTime else { return 0 }
        if macroRecordFixedDelay {
            return UInt16(max(0, min(65535, macroFixedDelayMs)))
        }
        let elapsed = Int((now.timeIntervalSince(prev) * 1000.0).rounded())
        return UInt16(max(0, min(65535, elapsed)))
    }

    func stopMacroRecording() {
        if !isCapturingSingleKey, let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        isRecordingMacro = false
        lastMacroEventTime = nil
    }

    func addMacroMouseClickAction(buttonCode: UInt8) {
        let fixed = UInt16(max(10, min(5000, macroFixedDelayMs)))
        macroActionsDraft.append(
            GoPlayMacroAction(kind: .mouseButton, code: buttonCode, isDown: true, delayMs: fixed)
        )
        macroActionsDraft.append(
            GoPlayMacroAction(kind: .mouseButton, code: buttonCode, isDown: false, delayMs: fixed)
        )
    }

    func removeMacroAction(id: UUID) {
        macroActionsDraft.removeAll(where: { $0.id == id })
    }

    func clearMacroActions() {
        macroActionsDraft.removeAll()
    }

    func updateMacroActionDelay(id: UUID, delayMs: Int) {
        guard let idx = macroActionsDraft.firstIndex(where: { $0.id == id }) else { return }
        macroActionsDraft[idx].delayMs = UInt16(max(0, min(65535, delayMs)))
    }

    func saveMacroEditor() {
        stopMacroRecording()
        let trimmed = macroNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请输入宏名称。"
            return
        }
        guard !macroActionsDraft.isEmpty else {
            errorMessage = "宏动作列表为空，请先录制按键或插入鼠标点击。"
            return
        }

        let targetIdx: Int
        if let editID = editingMacroID, let existingIdx = macros.firstIndex(where: { $0.id == editID }) {
            macros[existingIdx].name = trimmed
            macros[existingIdx].playMode = macroPlayModeDraft
            macros[existingIdx].actions = macroActionsDraft
            targetIdx = existingIdx
        } else {
            let newMacro = GoPlayMacro(
                name: trimmed,
                playMode: macroPlayModeDraft,
                actions: macroActionsDraft
            )
            macros.append(newMacro)
            targetIdx = macros.count - 1
        }

        macroStore.save(macros)
        showMacroEditor = false
        editingMacroID = nil
        macroActionsDraft = []
        errorMessage = nil

        // Update play mode byte in any button already bound to this macro index.
        var tableChanged = false
        if var table = draftKeyTable {
            for btn in GoPlayLogicalButton.allCases {
                let code = table.code(for: btn)
                if code.b0 == 0x70 && Int(code.b1) == targetIdx && code.b2 != macroPlayModeDraft.rawValue {
                    if let updated = try? table.assigning(.macro(index: UInt8(targetIdx), mode: macroPlayModeDraft), to: btn) {
                        table = updated
                        tableChanged = true
                    }
                }
            }
            if tableChanged {
                draftKeyTable = table
                keySyncGeneration &+= 1
            }
        }

        syncMacrosToHardware(alsoWriteKeyTable: tableChanged, banner: "宏「\(trimmed)」已保存并同步到鼠标。")
    }

    func assignMacro(_ macro: GoPlayMacro, to button: GoPlayLogicalButton) {
        guard let idx = macros.firstIndex(where: { $0.id == macro.id }) else { return }
        let code = GoPlayKeyCode.macro(index: UInt8(idx), mode: macro.playMode)
        assignKeyCode(code, to: button)
    }

    func deleteMacro(_ macro: GoPlayMacro) {
        guard let deletedIdx = macros.firstIndex(where: { $0.id == macro.id }) else { return }
        macros.remove(at: deletedIdx)
        macroStore.save(macros)

        var tableChanged = false
        if var table = draftKeyTable {
            for btn in GoPlayLogicalButton.allCases {
                let code = table.code(for: btn)
                if code.b0 == 0x70 {
                    let macroSlot = Int(code.b1)
                    if macroSlot == deletedIdx {
                        if let restored = try? table.assigning(table.defaultCode(for: btn), to: btn) {
                            table = restored
                            tableChanged = true
                        }
                    } else if macroSlot > deletedIdx {
                        let mode = GoPlayMacroPlayMode(rawValue: code.b2) ?? .playOnce
                        if let shifted = try? table.assigning(.macro(index: UInt8(macroSlot - 1), mode: mode), to: btn) {
                            table = shifted
                            tableChanged = true
                        }
                    }
                }
            }
            if tableChanged {
                draftKeyTable = table
                keySyncGeneration &+= 1
            }
        }

        syncMacrosToHardware(alsoWriteKeyTable: tableChanged, banner: "已删除宏「\(macro.name)」。")
    }

    private func syncMacrosToHardware(alsoWriteKeyTable: Bool, banner: String) {
        guard snapshot != nil else {
            statusBanner = banner.replacingOccurrences(of: "并同步到鼠标", with: "（连接鼠标后同步）")
            return
        }
        guard !isSaving && !isLoading else {
            pendingKeySync = true
            return
        }

        let macrosSnapshot = macros
        let keyTableSnapshot = draftKeyTable
        let targetSlot = selectedProfile?.onboardSlot ?? draftProfile?.profileIndex ?? snapshot?.activeProfileIndex ?? 0
        let targetProfileID = selectedProfile?.id
        let writeKeyGen = keySyncGeneration

        isSaving = true
        isSyncingProfile = true
        errorMessage = nil

        hidSession.perform({ client in
            if alsoWriteKeyTable, let keyTableSnapshot {
                try client.writeMacrosAndKeyTable(
                    macros: macrosSnapshot,
                    keyBytes: keyTableSnapshot.rawBytes,
                    profileIndex: targetSlot
                )
            } else {
                try client.writeMacros(macrosSnapshot)
            }
            return try client.readSnapshot()
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let updatedSnap):
                    if let id = targetProfileID, alsoWriteKeyTable, !updatedSnap.keyTable.rawBytes.isEmpty {
                        self.profileCollection.updateKeyTableBytes(for: id, bytes: updatedSnap.keyTable.rawBytes)
                        self.persistProfiles()
                    }
                    self.snapshot = updatedSnap
                    self.lastLivePollAt = Date()
                    self.lastLocalWriteAt = Date()
                    if self.keySyncGeneration == writeKeyGen {
                        self.draftKeyTable = updatedSnap.keyTable
                    }
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.statusBanner = banner
                    self.triggerSyncedBadge()

                case .failure(let error):
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = error.localizedDescription
                }
            }
        })
    }

    // MARK: - Profile Selection & Management

    func selectProfile(_ target: GoPlaySavedProfile) {
        showHomeProfilePopover = false
        showDetailProfilePopover = false
        renamingProfileID = nil
        isAddingProfile = false

        guard !isLoading && !isSaving else { return }

        if let prev = selectedProfile, prev.rawBytes == nil, let snap = snapshot {
            profileCollection.updateRawBytes(for: prev.id, from: snap.profile)
            if prev.keyTableBytes == nil && !snap.keyTable.rawBytes.isEmpty {
                profileCollection.updateKeyTableBytes(for: prev.id, bytes: snap.keyTable.rawBytes)
            }
            persistProfiles()
        }

        let effectiveTarget = profileCollection.profiles.first(where: { $0.id == target.id }) ?? target

        guard let currentSnap = snapshot else {
            profileCollection.selectedProfileID = effectiveTarget.id
            persistProfiles()
            statusBanner = "已选中「\(effectiveTarget.name)」（连接鼠标后生效）"
            return
        }

        isSaving = true
        isSyncingProfile = true
        errorMessage = nil
        statusBanner = nil

        let cachedTargetProfile = effectiveTarget.decodedProfile()
        let savedTargetKeys = effectiveTarget.keyTableBytes
        let macrosSnapshot = macros
        let targetSlot = effectiveTarget.onboardSlot
        let targetName = effectiveTarget.name
        let targetID = effectiveTarget.id
        let fallbackProfile = currentSnap.profile

        hidSession.perform({ client -> (GoPlayProfile, GoPlaySnapshot) in
            let awake = try client.ensureAwakeIfDongle()
            guard awake else { throw GoPlayError.mouseAsleep }

            let profileToActivate: GoPlayProfile
            if let cached = cachedTargetProfile {
                profileToActivate = cached
            } else if targetSlot > 0, let slotProfile = try client.readProfileLenient(slot: targetSlot) {
                profileToActivate = slotProfile
            } else {
                profileToActivate = fallbackProfile
            }

            let written = try client.activateProfile(profileToActivate, slot: targetSlot)
            if let savedTargetKeys, savedTargetKeys.count >= 15, savedTargetKeys.count % 3 == 0 {
                let hasMacro = stride(from: 0, to: savedTargetKeys.count, by: 3).contains { savedTargetKeys[$0] == 0x70 }
                if hasMacro && !macrosSnapshot.isEmpty {
                    try client.writeMacrosAndKeyTable(macros: macrosSnapshot, keyBytes: savedTargetKeys, profileIndex: targetSlot)
                } else {
                    try client.writeKeyTable(savedTargetKeys, profileIndex: targetSlot)
                }
            }
            let updatedSnap = try client.readSnapshot()
            return (written, updatedSnap)
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let (written, updatedSnap)):
                    self.profileCollection.selectedProfileID = targetID
                    self.profileCollection.updateRawBytes(for: targetID, from: written)
                    if !updatedSnap.keyTable.rawBytes.isEmpty {
                        self.profileCollection.updateKeyTableBytes(for: targetID, bytes: updatedSnap.keyTable.rawBytes)
                    }
                    self.persistProfiles()
                    self.snapshot = updatedSnap
                    self.lastLivePollAt = Date()
                    self.lastLocalWriteAt = Date()
                    self.lastBannerDpiStage = (updatedSnap.activeProfileIndex, updatedSnap.profile.activeDpiStage)
                    self.draftProfile = updatedSnap.profile
                    self.draftKeyTable = updatedSnap.keyTable
                    self.selectedDpiStageIndex = updatedSnap.profile.activeDpiStage
                    self.syncGeneration &+= 1
                    self.keySyncGeneration &+= 1
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.statusBanner = "已切换到「\(targetName)」"

                case .failure(let error):
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = error.localizedDescription
                }
            }
        })
    }

    func beginAddProfile() {
        renamingProfileID = nil
        isAddingProfile = true
        newProfileNameDraft = "配置 \(savedProfiles.count + 1)"
    }

    func cancelAddProfile() {
        isAddingProfile = false
        newProfileNameDraft = ""
    }

    func commitAddProfile() {
        let sourceBytes = (try? draftProfile?.toBytes()) ?? snapshot?.profile.rawBytes ?? selectedProfile?.rawBytes
        let sourceKeys = draftKeyTable?.rawBytes ?? snapshot?.keyTable.rawBytes ?? selectedProfile?.keyTableBytes
        let created = profileCollection.addProfile(name: newProfileNameDraft, cloning: sourceBytes, cloningKeyTable: sourceKeys)
        isAddingProfile = false
        newProfileNameDraft = ""
        persistProfiles()
        if snapshot != nil {
            selectProfile(created)
        } else {
            statusBanner = "已新建配置「\(created.name)」"
        }
    }

    func beginRenameProfile(_ profile: GoPlaySavedProfile) {
        isAddingProfile = false
        renamingProfileID = profile.id
        renameDraftText = profile.name
    }

    func cancelRenameProfile() {
        renamingProfileID = nil
        renameDraftText = ""
    }

    func commitRenameProfile() {
        guard let id = renamingProfileID else { return }
        let trimmed = renameDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        if profileCollection.renameProfile(id: id, to: trimmed) {
            persistProfiles()
            statusBanner = "已重命名为「\(trimmed)」"
        }
        renamingProfileID = nil
        renameDraftText = ""
    }

    func deleteProfile(_ profile: GoPlaySavedProfile) {
        guard savedProfiles.count > 1 else {
            statusBanner = "至少需要保留 1 个配置文件。"
            return
        }
        let wasSelected = (selectedProfile?.id == profile.id)
        _ = profileCollection.deleteProfile(id: profile.id)
        if renamingProfileID == profile.id {
            renamingProfileID = nil
            renameDraftText = ""
        }
        persistProfiles()
        if wasSelected, let next = selectedProfile, snapshot != nil {
            selectProfile(next)
        } else {
            statusBanner = "已删除配置「\(profile.name)」"
        }
    }

    // MARK: - Menu Bar Quick Actions

    func quickSetActiveDPIStage(_ stageIndex: Int) {
        guard let snap = snapshot, !isSaving else { return }
        var updated = snap.profile
        guard (0..<GoPlayConstants.dpiStageCount).contains(stageIndex),
              updated.dpiStages[stageIndex].enabled else { return }
        updated.activeDpiStage = stageIndex
        selectedDpiStageIndex = stageIndex
        writeQuickProfile(updated, banner: "已切换至档位 \(stageIndex + 1) (\(updated.dpiStages[stageIndex].dpiX) DPI)。")
    }

    func quickSetPollingRate(_ rate: GoPlayPollingRate) {
        guard let snap = snapshot, !isSaving else { return }
        var updated = snap.profile
        updated.pollingRate = rate
        writeQuickProfile(updated, banner: "已切换回报率为 \(rate.label)。")
    }

    private func writeQuickProfile(_ profile: GoPlayProfile, banner: String) {
        var toWrite = profile
        if let slot = selectedProfile?.onboardSlot {
            toWrite.profileIndex = slot
        }
        let targetProfileID = selectedProfile?.id
        isSaving = true
        isSyncingProfile = true
        errorMessage = nil
        hidSession.perform({ client in
            try client.writeProfile(toWrite)
            return try client.readSnapshot()
        }, completion: { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let updatedSnap):
                    if let id = targetProfileID {
                        self.profileCollection.updateRawBytes(for: id, from: updatedSnap.profile)
                        self.persistProfiles()
                    }
                    self.snapshot = updatedSnap
                    self.lastLivePollAt = Date()
                    self.lastLocalWriteAt = Date()
                    self.lastBannerDpiStage = (updatedSnap.activeProfileIndex, updatedSnap.profile.activeDpiStage)
                    self.draftProfile = updatedSnap.profile
                    self.draftKeyTable = updatedSnap.keyTable
                    self.selectedDpiStageIndex = updatedSnap.profile.activeDpiStage
                    self.syncGeneration &+= 1
                    self.keySyncGeneration &+= 1
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.statusBanner = banner

                case .failure(let error):
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = error.localizedDescription
                }
            }
        })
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
