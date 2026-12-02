import AppKit
import Foundation
import GoPlayCore

extension MouseViewModel {
    // MARK: - Polling, Hardware Events & Auto-Sync Engine

    func startPollingTimers() {
        liveSyncTimer?.invalidate()
        liveSyncTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let now = Date()
                if self.snapshot == nil {
                    guard !self.isLoading,
                          !self.isLiveSyncing,
                          !self.isUserEditingInFlight else {
                        return
                    }
                    if now.timeIntervalSince(self.lastReconnectAttemptAt) >= 2.9 {
                        self.lastReconnectAttemptAt = now
                        self.refreshUSBDevicePresence()
                        if self.canAttemptDeviceCommunication {
                            self.refresh(forceResetDraft: true, silentTransientErrors: true)
                        }
                    }
                    return
                }
                guard self.canAttemptDeviceCommunication,
                      !self.isLoading,
                      !self.isLiveSyncing,
                      !self.isUserEditingInFlight else {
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
                    if !snap.device.product.isBluetooth {
                        if !self.hasUSBOrDongleDevice {
                            self.hasUSBOrDongleDevice = true
                        }
                    } else {
                        self.refreshUSBDevicePresence()
                    }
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
                    self.drainPendingSyncWork(triggerBadgeIfIdle: false)

                case .failure(let error):
                    self.checkPermission()
                    self.refreshUSBDevicePresence()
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

    func handleHardwareEvent(_ event: GoPlayHardwareEvent) {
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

    func handleDeviceRemoved() {
        hardwareSyncWorkItem?.cancel()
        hardwareSyncWorkItem = nil
        isLiveSyncing = false
        refreshUSBDevicePresence()
        if snapshot != nil {
            statusBanner = "鼠标或接收器已断开，重新连接后将自动恢复。"
        }
    }

    func scheduleHardwareSync(after delay: TimeInterval, triggeredByHardwareEvent: Bool) {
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

    func scheduleAutoSyncProfile(immediate: Bool) {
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

    func flushAutoSyncProfile() {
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

                    self.drainPendingSyncWork(
                        expectedProfileGen: writeGeneration,
                        expectedKeyGen: writeKeyGen,
                        triggerBadgeIfIdle: true
                    )

                case .failure(let error):
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.errorMessage = error.localizedDescription
                }
            }
        })
    }

    func drainPendingSyncWork(
        expectedProfileGen: Int? = nil,
        expectedKeyGen: Int? = nil,
        triggerBadgeIfIdle: Bool
    ) {
        if pendingMacroUpload {
            pendingMacroUpload = false
            let queuedTables = pendingMacroKeyTablesBySlot
            pendingMacroKeyTablesBySlot.removeAll()
            let queuedBanner = pendingMacroBanner ?? "宏配置已同步到鼠标。"
            pendingMacroBanner = nil
            syncMacrosToHardware(keyTablesBySlot: queuedTables, banner: queuedBanner)
        } else if pendingProfileSync || (expectedProfileGen.map { syncGeneration != $0 } ?? false) {
            pendingProfileSync = false
            flushAutoSyncProfile()
        } else if pendingKeySync || (expectedKeyGen.map { keySyncGeneration != $0 } ?? false) {
            pendingKeySync = false
            flushKeyTableSync()
        } else if triggerBadgeIfIdle {
            triggerSyncedBadge()
        }
    }

    func retrySync() {
        errorMessage = nil
        if snapshot == nil {
            refresh(forceResetDraft: true)
            return
        }
        flushAutoSyncProfile()
    }
}
