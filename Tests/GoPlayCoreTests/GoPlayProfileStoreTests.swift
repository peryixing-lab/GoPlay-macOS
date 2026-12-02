import Foundation
import GoPlayCore
import Testing

@Suite("Profile Validation, Persistence & Cross-Profile Macro Remapping Tests")
struct GoPlayProfileStoreTests {
    private static func makeSample56() -> [UInt8] {
        var sample56 = [UInt8](repeating: 0, count: 56)
        let liveHeader: [UInt8] = [0x02, 0x00, 0x03, 0x01, 0x00, 0x01, 0x00, 0xB4, 0xFF, 0x1E, 0x01, 0x03, 0x03, 0x01]
        sample56.replaceSubrange(0..<14, with: liveHeader)
        let stageSamples: [[UInt8]] = [
            [1, 0, 0x07, 0x00, 0x07, 0x00, 0xFF, 0x00, 0x00],
            [1, 0, 0x0F, 0x00, 0x0F, 0x00, 0x00, 0xFF, 0x00],
            [1, 0, 0x1F, 0x00, 0x1F, 0x00, 0x00, 0x00, 0xFF],
            [1, 1, 0x3F, 0x00, 0x1F, 0x00, 0xFF, 0x00, 0xFF],
        ]
        for (i, st) in stageSamples.enumerated() {
            let off = 14 + i * 9
            sample56.replaceSubrange(off..<(off + 9), with: st)
        }
        return sample56
    }

    @Test("Lenient profile payload normalization & invalid flash guards")
    func payloadValidationAndNormalization() {
        let sample56 = Self.makeSample56()
        let normalizedSlot0 = GoPlayHIDClient.validateAndNormalizeProfilePayload(sample56, slot: 0)
        #expect(normalizedSlot0 != nil)
        #expect(normalizedSlot0?.profileIndex == 0)

        let allZeros = [UInt8](repeating: 0x00, count: GoPlayConstants.maxPayloadSize)
        #expect(GoPlayHIDClient.validateAndNormalizeProfilePayload(allZeros, slot: 1) == nil)

        let allFF = [UInt8](repeating: 0xFF, count: GoPlayConstants.maxPayloadSize)
        #expect(GoPlayHIDClient.validateAndNormalizeProfilePayload(allFF, slot: 1) == nil)

        var allDisabled = sample56
        for i in 0..<GoPlayConstants.dpiStageCount {
            allDisabled[14 + i * 9] = 0
        }
        #expect(GoPlayHIDClient.validateAndNormalizeProfilePayload(allDisabled, slot: 2) == nil)
    }

    @Test("GoPlayProfileCollection CRUD & GoPlayProfileStore JSON round-trip")
    func profileCollectionCRUDAndStore() throws {
        let sample56 = Self.makeSample56()
        var collection = GoPlayProfileCollection.defaultCollection()
        #expect(collection.profiles.count == 5)

        let sixth = collection.addProfile(name: "FPS 竞技", cloning: sample56)
        #expect(collection.profiles.count == 6)
        #expect((0..<UInt8(GoPlayConstants.profileCount)).contains(sixth.onboardSlot))
        #expect(sixth.rawBytes?.count == GoPlayConstants.maxPayloadSize)
        #expect(sixth.rawBytes?[0] == sixth.onboardSlot)
        #expect(collection.selectedProfileID == sixth.id)

        let renamedValid = collection.renameProfile(id: sixth.id, to: "CS2 专享")
        #expect(renamedValid)
        #expect(collection.profiles.last?.name == "CS2 专享")
        let renamedBlank = collection.renameProfile(id: sixth.id, to: "   \n  ")
        #expect(!renamedBlank)
        #expect(collection.profiles.last?.name == "CS2 专享")

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("goplay-profile-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let store = GoPlayProfileStore(fileURL: tempURL)
        store.save(collection)
        #expect(store.load() == collection)

        while collection.profiles.count > 1 {
            let removeID = collection.profiles[0].id
            let deleted = collection.deleteProfile(id: removeID)
            #expect(deleted)
        }
        #expect(collection.profiles.count == 1)
        let deletedLast = collection.deleteProfile(id: collection.profiles[0].id)
        #expect(!deletedLast)
    }

    @Test("keyTableBytes cloning & JSON persistence round-trip")
    func profileKeyTableBytesRoundTrip() throws {
        let sample56 = Self.makeSample56()
        var keyTable = GoPlayKeyTable(rawBytes: GoPlayKeyTable.standardFiveButtonBytes)
        keyTable = try keyTable.assigning(.keyboard(modifiers: .leftCommand, hidUsage: 0x06), to: .forward)

        var col = GoPlayProfileCollection.defaultCollection()
        col.updateKeyTableBytes(for: col.profiles[0].id, bytes: keyTable.rawBytes)
        let cloned = col.addProfile(name: "带按键", cloning: sample56, cloningKeyTable: keyTable.rawBytes)
        #expect(cloned.keyTableBytes == keyTable.rawBytes)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("goplay-keyprof-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = GoPlayProfileStore(fileURL: url)
        store.save(col)
        #expect(store.load() == col)
    }

    @Test("Cross-profile macro deletion & play-mode updates synchronize inactive saved profiles")
    func crossProfileMacroRemapping() throws {
        var col = GoPlayProfileCollection.defaultCollection()
        let activeID = col.profiles[0].id
        let inactiveID = col.profiles[1].id
        let untouchedID = col.profiles[2].id
        // profiles[3] has nil keyTableBytes

        var activeTable = GoPlayKeyTable(rawBytes: GoPlayKeyTable.standardFiveButtonBytes)
        activeTable = try activeTable.assigning(.macro(index: 0, mode: .playOnce), to: .forward)
        col.updateKeyTableBytes(for: activeID, bytes: activeTable.rawBytes)

        var inactiveTable = GoPlayKeyTable(rawBytes: GoPlayKeyTable.standardFiveButtonBytes)
        inactiveTable = try inactiveTable.assigning(.macro(index: 0, mode: .playOnce), to: .middle)
        inactiveTable = try inactiveTable.assigning(.macro(index: 2, mode: .repeatWhileHeld), to: .forward)
        col.updateKeyTableBytes(for: inactiveID, bytes: inactiveTable.rawBytes)

        col.updateKeyTableBytes(for: untouchedID, bytes: GoPlayKeyTable.standardFiveButtonBytes)

        // Update macro #2 play mode across non-excluded profiles
        let modeModified = col.updateSavedKeyTablesMacroPlayMode(
            macroIndex: 2,
            playMode: .toggleRepeat,
            excludingProfileID: activeID
        )
        #expect(modeModified.map(\.id) == [inactiveID])
        let inactiveAfterMode = GoPlayKeyTable(rawBytes: col.profiles[1].keyTableBytes ?? [])
        #expect(inactiveAfterMode.code(for: .forward) == .macro(index: 2, mode: .toggleRepeat))

        // Delete macro #0: excluding activeID prevents double-shifting active profile, while updating inactiveID
        let modifiedAfterDelete = col.remapSavedKeyTablesAfterMacroDeletion(
            deletedIndex: 0,
            excludingProfileID: activeID
        )
        #expect(modifiedAfterDelete.map(\.id) == [inactiveID])

        // Verify inactiveID: macro #0 restored to .middleClick, macro #2 shifted to #1 preserving .toggleRepeat
        let inactiveAfterDelete = GoPlayKeyTable(rawBytes: col.profiles[1].keyTableBytes ?? [])
        #expect(inactiveAfterDelete.code(for: .middle) == .middleClick)
        #expect(inactiveAfterDelete.code(for: .forward) == .macro(index: 1, mode: .toggleRepeat))

        // Verify activeID (excluded) and untouchedID / nil profile remained unchanged
        #expect(col.profiles[0].keyTableBytes == activeTable.rawBytes)
        #expect(col.profiles[2].keyTableBytes == GoPlayKeyTable.standardFiveButtonBytes)
        #expect(col.profiles[3].keyTableBytes == nil)

        // Persist and reload from JSON to ensure updated keyTables survive serialization
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("goplay-cross-macro-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = GoPlayProfileStore(fileURL: url)
        store.save(col)
        #expect(store.load() == col)
    }
}
