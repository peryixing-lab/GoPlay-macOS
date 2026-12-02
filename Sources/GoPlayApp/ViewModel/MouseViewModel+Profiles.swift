import Foundation
import GoPlayCore

extension MouseViewModel {
    // MARK: - Profile Selection, Management & Menu Bar Quick Actions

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
}
