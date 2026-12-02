import AppKit
import Foundation
import GoPlayCore

extension MouseViewModel {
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

    func flushKeyTableSync(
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
                    self.drainPendingSyncWork(
                        expectedProfileGen: writeProfGen,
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

        let playModeDraft = macroPlayModeDraft
        let keyTablesBySlot = applyMacroKeyTableUpdate(
            draftTransform: { $0.updatingMacroPlayMode(macroIndex: targetIdx, playMode: playModeDraft) },
            collectionTransform: { defaultBytes, excludedID in
                profileCollection.updateSavedKeyTablesMacroPlayMode(
                    macroIndex: targetIdx,
                    playMode: playModeDraft,
                    defaultKeyTableRawBytes: defaultBytes,
                    excludingProfileID: excludedID
                )
            }
        )

        syncMacrosToHardware(keyTablesBySlot: keyTablesBySlot, banner: "宏「\(trimmed)」已保存并同步到鼠标。")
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

        let keyTablesBySlot = applyMacroKeyTableUpdate(
            draftTransform: { $0.remappingAfterMacroDeletion(deletedIndex: deletedIdx) },
            collectionTransform: { defaultBytes, excludedID in
                profileCollection.remapSavedKeyTablesAfterMacroDeletion(
                    deletedIndex: deletedIdx,
                    defaultKeyTableRawBytes: defaultBytes,
                    excludingProfileID: excludedID
                )
            }
        )

        syncMacrosToHardware(keyTablesBySlot: keyTablesBySlot, banner: "已删除宏「\(macro.name)」。")
    }

    private func applyMacroKeyTableUpdate(
        draftTransform: (GoPlayKeyTable) -> (table: GoPlayKeyTable, changed: Bool),
        collectionTransform: (_ defaultBytes: [UInt8], _ excludedID: UUID?) -> [GoPlaySavedProfile]
    ) -> [UInt8: [UInt8]] {
        let defaultBytes = snapshot?.defaultKeyTableRawBytes ?? []
        let activeSlot = selectedProfile?.onboardSlot ?? draftProfile?.profileIndex ?? snapshot?.activeProfileIndex ?? 0
        var draftChanged = false

        if let table = draftKeyTable {
            let (updated, changed) = draftTransform(table)
            if changed {
                draftKeyTable = updated
                keySyncGeneration &+= 1
                if let selID = selectedProfile?.id {
                    profileCollection.updateKeyTableBytes(for: selID, bytes: updated.rawBytes)
                }
                draftChanged = true
            }
        }

        let modifiedOtherProfiles = collectionTransform(
            defaultBytes,
            draftKeyTable != nil ? selectedProfile?.id : nil
        )
        if draftChanged || !modifiedOtherProfiles.isEmpty {
            persistProfiles()
        }

        var keyTablesBySlot: [UInt8: [UInt8]] = [:]
        for prof in modifiedOtherProfiles {
            if draftKeyTable != nil && prof.onboardSlot == activeSlot {
                continue
            }
            if keyTablesBySlot[prof.onboardSlot] == nil, let bytes = prof.keyTableBytes {
                keyTablesBySlot[prof.onboardSlot] = bytes
            }
        }
        if draftChanged, let updatedDraft = draftKeyTable {
            keyTablesBySlot[activeSlot] = updatedDraft.rawBytes
        }
        return keyTablesBySlot
    }

    func syncMacrosToHardware(keyTablesBySlot: [UInt8: [UInt8]], banner: String) {
        guard snapshot != nil else {
            statusBanner = banner.replacingOccurrences(of: "并同步到鼠标", with: "（连接鼠标后同步）")
            return
        }
        guard !isSaving && !isLoading else {
            pendingMacroUpload = true
            for (slot, bytes) in keyTablesBySlot {
                pendingMacroKeyTablesBySlot[slot] = bytes
            }
            pendingMacroBanner = banner
            return
        }

        let macrosSnapshot = macros
        let targetProfileID = selectedProfile?.id
        let writeKeyGen = keySyncGeneration
        let writeProfGen = syncGeneration

        isSaving = true
        isSyncingProfile = true
        showSyncedBadge = false
        errorMessage = nil

        hidSession.perform({ client in
            if !keyTablesBySlot.isEmpty {
                try client.writeMacrosAndKeyTables(
                    macros: macrosSnapshot,
                    keyTablesBySlot: keyTablesBySlot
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
                    if let id = targetProfileID,
                       keyTablesBySlot[updatedSnap.activeProfileIndex] != nil,
                       !updatedSnap.keyTable.rawBytes.isEmpty {
                        self.profileCollection.updateKeyTableBytes(for: id, bytes: updatedSnap.keyTable.rawBytes)
                        self.persistProfiles()
                    }
                    self.snapshot = updatedSnap
                    self.lastLivePollAt = Date()
                    self.lastLocalWriteAt = Date()
                    self.lastBannerDpiStage = (updatedSnap.activeProfileIndex, updatedSnap.profile.activeDpiStage)
                    if self.keySyncGeneration == writeKeyGen {
                        self.draftKeyTable = updatedSnap.keyTable
                    }
                    self.isSaving = false
                    self.isSyncingProfile = false
                    self.statusBanner = banner
                    self.drainPendingSyncWork(
                        expectedProfileGen: writeProfGen,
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
}
