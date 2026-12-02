import Foundation

public struct GoPlaySavedProfile: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var onboardSlot: UInt8
    public var rawBytes: [UInt8]?
    public var keyTableBytes: [UInt8]?

    public init(
        id: UUID = UUID(),
        name: String,
        onboardSlot: UInt8,
        rawBytes: [UInt8]? = nil,
        keyTableBytes: [UInt8]? = nil
    ) {
        self.id = id
        self.name = name
        self.onboardSlot = min(onboardSlot, UInt8(GoPlayConstants.profileCount - 1))
        if let rawBytes, rawBytes.count == GoPlayConstants.maxPayloadSize {
            var patched = rawBytes
            patched[0] = self.onboardSlot
            self.rawBytes = patched
        } else {
            self.rawBytes = nil
        }
        if let keyTableBytes, keyTableBytes.count >= 15, keyTableBytes.count % 3 == 0 {
            self.keyTableBytes = keyTableBytes
        } else {
            self.keyTableBytes = nil
        }
    }

    public func decodedProfile() -> GoPlayProfile? {
        guard var bytes = rawBytes, bytes.count == GoPlayConstants.maxPayloadSize else {
            return nil
        }
        bytes[0] = min(onboardSlot, UInt8(GoPlayConstants.profileCount - 1))
        return try? GoPlayProfile(bytes: bytes)
    }
}

public struct GoPlayProfileCollection: Codable, Equatable, Sendable {
    public var profiles: [GoPlaySavedProfile]
    public var selectedProfileID: UUID?

    public init(profiles: [GoPlaySavedProfile], selectedProfileID: UUID? = nil) {
        if profiles.isEmpty {
            let defaults = Self.defaultCollection()
            self.profiles = defaults.profiles
            self.selectedProfileID = defaults.selectedProfileID
        } else {
            self.profiles = profiles
            if let selectedProfileID, profiles.contains(where: { $0.id == selectedProfileID }) {
                self.selectedProfileID = selectedProfileID
            } else {
                self.selectedProfileID = profiles[0].id
            }
        }
    }

    public static func defaultCollection() -> GoPlayProfileCollection {
        let items = (0..<GoPlayConstants.profileCount).map { idx in
            GoPlaySavedProfile(
                name: GoPlayConstants.profileName(for: UInt8(idx)),
                onboardSlot: UInt8(idx),
                rawBytes: nil
            )
        }
        return GoPlayProfileCollection(profiles: items, selectedProfileID: items.first?.id)
    }

    public mutating func addProfile(
        name: String?,
        cloning sourceBytes: [UInt8]?,
        cloningKeyTable keyTableBytes: [UInt8]? = nil
    ) -> GoPlaySavedProfile {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName: String
        if trimmed.isEmpty {
            let existingNames = Set(profiles.map { $0.name })
            var num = profiles.count + 1
            while existingNames.contains("自定义配置 \(num)") {
                num += 1
            }
            resolvedName = "自定义配置 \(num)"
        } else {
            resolvedName = trimmed
        }

        let usedSlots = Set(profiles.map { $0.onboardSlot })
        let slot: UInt8
        if let freeSlot = (UInt8(0)..<UInt8(GoPlayConstants.profileCount)).first(where: { !usedSlots.contains($0) }) {
            slot = freeSlot
        } else {
            slot = UInt8(profiles.count % GoPlayConstants.profileCount)
        }

        var clonedBytes: [UInt8]? = nil
        if let sourceBytes, sourceBytes.count == GoPlayConstants.maxPayloadSize {
            var copy = sourceBytes
            copy[0] = slot
            clonedBytes = copy
        }

        let created = GoPlaySavedProfile(
            name: resolvedName,
            onboardSlot: slot,
            rawBytes: clonedBytes,
            keyTableBytes: keyTableBytes
        )
        profiles.append(created)
        selectedProfileID = created.id
        return created
    }

    public mutating func renameProfile(id: UUID, to newName: String) -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = profiles.firstIndex(where: { $0.id == id }) else {
            return false
        }
        profiles[idx].name = trimmed
        return true
    }

    public mutating func deleteProfile(id: UUID) -> Bool {
        guard profiles.count > 1, let idx = profiles.firstIndex(where: { $0.id == id }) else {
            return false
        }
        profiles.remove(at: idx)
        if selectedProfileID == id || selectedProfileID == nil {
            selectedProfileID = profiles[min(idx, profiles.count - 1)].id
        }
        return true
    }

    public mutating func updateRawBytes(for id: UUID, from profile: GoPlayProfile) {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        var copy = profile
        copy.profileIndex = profiles[idx].onboardSlot
        guard let bytes = try? copy.toBytes() else { return }
        profiles[idx].rawBytes = bytes
    }

    public mutating func updateKeyTableBytes(for id: UUID, bytes: [UInt8]) {
        guard let idx = profiles.firstIndex(where: { $0.id == id }),
              bytes.count >= 15,
              bytes.count % 3 == 0 else { return }
        profiles[idx].keyTableBytes = bytes
    }

    public mutating func remapSavedKeyTablesAfterMacroDeletion(
        deletedIndex: Int,
        defaultKeyTableRawBytes: [UInt8] = [],
        excludingProfileID: UUID? = nil
    ) -> [GoPlaySavedProfile] {
        updateSavedKeyTables(
            defaultKeyTableRawBytes: defaultKeyTableRawBytes,
            excludingProfileID: excludingProfileID
        ) { table in
            table.remappingAfterMacroDeletion(deletedIndex: deletedIndex)
        }
    }

    public mutating func updateSavedKeyTablesMacroPlayMode(
        macroIndex: Int,
        playMode: GoPlayMacroPlayMode,
        defaultKeyTableRawBytes: [UInt8] = [],
        excludingProfileID: UUID? = nil
    ) -> [GoPlaySavedProfile] {
        updateSavedKeyTables(
            defaultKeyTableRawBytes: defaultKeyTableRawBytes,
            excludingProfileID: excludingProfileID
        ) { table in
            table.updatingMacroPlayMode(macroIndex: macroIndex, playMode: playMode)
        }
    }

    private mutating func updateSavedKeyTables(
        defaultKeyTableRawBytes: [UInt8],
        excludingProfileID: UUID?,
        _ transform: (GoPlayKeyTable) -> (table: GoPlayKeyTable, changed: Bool)
    ) -> [GoPlaySavedProfile] {
        var modified: [GoPlaySavedProfile] = []
        for idx in profiles.indices {
            if profiles[idx].id == excludingProfileID { continue }
            guard let bytes = profiles[idx].keyTableBytes else { continue }
            let table = GoPlayKeyTable(rawBytes: bytes, defaultRawBytes: defaultKeyTableRawBytes)
            let (updated, changed) = transform(table)
            if changed {
                profiles[idx].keyTableBytes = updated.rawBytes
                modified.append(profiles[idx])
            }
        }
        return modified
    }

    public mutating func resolveSelectedProfile(hardwareActiveSlot: UInt8) -> GoPlaySavedProfile {
        if profiles.isEmpty {
            let defaults = Self.defaultCollection()
            profiles = defaults.profiles
            selectedProfileID = defaults.selectedProfileID
        }

        if let selectedProfileID,
           let current = profiles.first(where: { $0.id == selectedProfileID }),
           current.onboardSlot == hardwareActiveSlot {
            return current
        }

        if let matchedBySlot = profiles.first(where: { $0.onboardSlot == hardwareActiveSlot }) {
            selectedProfileID = matchedBySlot.id
            return matchedBySlot
        }

        if let selectedProfileID,
           let current = profiles.first(where: { $0.id == selectedProfileID }) {
            return current
        }

        selectedProfileID = profiles[0].id
        return profiles[0]
    }
}

public final class GoPlayProfileStore {
    public let fileURL: URL

    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("HUAWEI GoPlay macOS", isDirectory: true)
            .appendingPathComponent("profiles.json", isDirectory: false)
    }

    public init(fileURL: URL = GoPlayProfileStore.defaultFileURL()) {
        self.fileURL = fileURL
    }

    public func load() -> GoPlayProfileCollection {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(GoPlayProfileCollection.self, from: data),
              !decoded.profiles.isEmpty else {
            return .defaultCollection()
        }
        return GoPlayProfileCollection(profiles: decoded.profiles, selectedProfileID: decoded.selectedProfileID)
    }

    public func save(_ collection: GoPlayProfileCollection) {
        let dir = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(collection)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Best-effort local persistence; ignore non-fatal disk errors so HID flow isn't blocked.
        }
    }
}
