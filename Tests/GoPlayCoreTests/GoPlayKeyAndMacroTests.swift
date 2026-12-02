import Foundation
import GoPlayCore
import Testing

@Suite("Key Table, Key Mapping & Macro Binary Tests")
struct GoPlayKeyAndMacroTests {
    private static let reorderedSixButtonDefaults: [UInt8] = [
        0x10, 0x02, 0x00, // slot 0 = secondary
        0x10, 0x01, 0x00, // slot 1 = primary (left click)
        0x10, 0x04, 0x00, // slot 2 = middle
        0x10, 0x08, 0x00, // slot 3 = back
        0x10, 0x10, 0x00, // slot 4 = forward
        0x13, 0x03, 0x00, // slot 5 = bottom DPI cycle (extra slot)
    ]

    @Test("Key table HID command frames & cmd 0x08 response extraction")
    func keyCommandFrames() {
        let readDefKeys = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.readDefaultKeys.rawValue, length: 0x12, addr: 0x0000)
        #expect(readDefKeys[3] == 0x07 && readDefKeys[4] == 0x12)

        let writeKeys = GoPlayFrame.build(
            reportId: 0x05,
            cmd: GoPlayCommand.writeKeys.rawValue,
            length: 0x12,
            addr: 0x0200,
            payload: GoPlayKeyTable.standardFiveButtonBytes
        )
        #expect(writeKeys[3] == 0x09 && writeKeys[5] == 0x00 && writeKeys[6] == 0x02)
        #expect(Array(writeKeys[8..<11]) == [0x10, 0x01, 0x00])

        let writeMacroFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.writeMacros.rawValue, length: 0x10, addr: 0x0000)
        #expect(writeMacroFrame[3] == 0x15 && writeMacroFrame[4] == 0x10)

        var fake08Resp = [UInt8](repeating: 0, count: 64)
        fake08Resp[0] = 0x05
        fake08Resp[3] = 0x08
        fake08Resp[8] = 0xAA
        fake08Resp[9] = 0xBB
        fake08Resp.replaceSubrange(10..<25, with: GoPlayKeyTable.standardFiveButtonBytes)
        let extracted08 = GoPlayHIDClient.extractCmd08KeyChunk(from: fake08Resp, expectedLen: 15)
        #expect(extracted08 == GoPlayKeyTable.standardFiveButtonBytes)
    }

    @Test("KeyCode encoding, decoding & HID keymap lookup")
    func keyCodeAndHIDMap() {
        let copyShortcut = GoPlayKeyCode.keyboard(modifiers: .leftCommand, hidUsage: 0x06)
        #expect(copyShortcut.hex6 == "200806")
        #expect(copyShortcut.displayName().contains("⌘C"))

        let redoShortcut = GoPlayKeyCode.keyboard(modifiers: [.leftShift, .leftCommand], hidUsage: 0x1D)
        #expect(redoShortcut.hex6 == "200A1D")

        let missionControl = GoPlayKeyCode.keyboard(modifiers: .leftControl, hidUsage: 0x52)
        #expect(missionControl.hex6 == "200152")

        let parsedHex = GoPlayKeyCode(hex6: "30E200")
        #expect(parsedHex == .mediaMute && parsedHex?.displayName() == "静音")

        let sniperKey = GoPlayKeyCode.sniperDpi(900)
        #expect(sniperKey.bytes == [0xF0, 0x11, 0x00] && sniperKey.displayName() == "锁定 900")

        let unknownCode = GoPlayKeyCode(0x88, 0x12, 0x34)
        #expect(unknownCode.hex6 == "881234" && unknownCode.displayName() == "0x881234")

        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x00) == 0x04)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x08) == 0x06)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x09) == 0x19)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x06) == 0x1D)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x24) == 0x28)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x35) == 0x29)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x31) == 0x2C)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x7A) == 0x3A)
        #expect(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x7E) == 0x52)
    }

    @Test("Dynamic slot map, left-click protection & 6th extra slot preservation")
    func keyTableSlotMapAndLeftClickProtection() throws {
        var keyTable = GoPlayKeyTable(
            rawBytes: Self.reorderedSixButtonDefaults,
            defaultRawBytes: Self.reorderedSixButtonDefaults
        )
        #expect(keyTable.hardwareSlot(for: .primary) == 1)
        #expect(keyTable.hardwareSlot(for: .forward) == 4)
        #expect(keyTable.hardwareSlot(for: .back) == 3)

        #expect(!keyTable.canAssign(.rightClick, to: .primary))
        #expect(throws: GoPlayError.self) {
            _ = try keyTable.assigning(.rightClick, to: .primary)
        }

        let copyShortcut = GoPlayKeyCode.keyboard(modifiers: .leftCommand, hidUsage: 0x06)
        keyTable = try keyTable.assigning(copyShortcut, to: .forward)
        keyTable = try keyTable.assigning(.leftClick, to: .back)
        #expect(keyTable.canAssign(.rightClick, to: .primary))
        keyTable = try keyTable.assigning(.rightClick, to: .primary)
        #expect(Array(keyTable.rawBytes[15..<18]) == [0x13, 0x03, 0x00])

        let resetTable = keyTable.resetToDefaults()
        #expect(resetTable.rawBytes == Self.reorderedSixButtonDefaults && resetTable.isAllDefault)
    }

    @Test("Macro binary packing (0x55AA) & GoPlayMacroStore JSON round-trip")
    func macroBinaryAndStore() throws {
        let sampleMacro = GoPlayMacro(
            name: "测试宏",
            playMode: .repeatWhileHeld,
            actions: [
                GoPlayMacroAction(kind: .keyboardModifier, code: GoPlayKeyModifiers.leftCommand.rawValue, isDown: true, delayMs: 0),
                GoPlayMacroAction(kind: .keyboardKey, code: 0x06, isDown: true, delayMs: 25),
                GoPlayMacroAction(kind: .keyboardKey, code: 0x06, isDown: false, delayMs: 300),
                GoPlayMacroAction(kind: .keyboardModifier, code: GoPlayKeyModifiers.leftCommand.rawValue, isDown: false, delayMs: 15),
                GoPlayMacroAction(kind: .mouseButton, code: 0x01, isDown: true, delayMs: 50),
            ]
        )
        let macroBlob = try GoPlayMacroBinary.encode([sampleMacro])
        #expect(macroBlob.count == 42)
        #expect(Array(macroBlob[0..<6]) == [0xAA, 0x55, 0x2A, 0x00, 0x01, 0x00])
        #expect(Array(macroBlob[16..<18]) == [0x12, 0x00])
        #expect(Array(macroBlob[18..<22]) == [0x05, 0x00, 0x00, 0x00])
        #expect(Array(macroBlob[22..<26]) == [0x00, 0x00, 0x89, 0x08])
        #expect(Array(macroBlob[30..<34]) == [0x2C, 0x01, 0x0A, 0x06])
        #expect(Array(macroBlob[38..<42]) == [0x32, 0x00, 0x81, 0x01])

        let macroFileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("goplay-macro-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: macroFileURL) }
        let mStore = GoPlayMacroStore(fileURL: macroFileURL)
        mStore.save([sampleMacro])
        #expect(mStore.load() == [sampleMacro])
    }

    @Test("KeyTable remapping after deleting a middle macro preserves lower indices, decrements higher ones, and restores deleted slots")
    func keyTableRemappingAfterMacroDeletion() throws {
        var table = GoPlayKeyTable(
            rawBytes: Self.reorderedSixButtonDefaults,
            defaultRawBytes: Self.reorderedSixButtonDefaults
        )
        // Bind macro #0 (playOnce) to middle, macro #1 (toggleRepeat) to back, macro #2 (repeatWhileHeld) to forward
        table = try table.assigning(.macro(index: 0, mode: .playOnce), to: .middle)
        table = try table.assigning(.macro(index: 1, mode: .toggleRepeat), to: .back)
        table = try table.assigning(.macro(index: 2, mode: .repeatWhileHeld), to: .forward)
        // Also put macro #3 on extra slot 5 directly
        table.rawBytes.replaceSubrange(15..<18, with: GoPlayKeyCode.macro(index: 3, mode: .repeatWhileHeld).bytes)

        let (remapped, changed) = table.remappingAfterMacroDeletion(deletedIndex: 1)
        #expect(changed)
        // Lower index #0 untouched
        #expect(remapped.code(for: .middle) == .macro(index: 0, mode: .playOnce))
        // Deleted index #1 restored to factory default for .back (0x10 0x08 0x00)
        #expect(remapped.code(for: .back) == .back)
        // Higher index #2 decremented to #1 while preserving .repeatWhileHeld
        #expect(remapped.code(for: .forward) == .macro(index: 1, mode: .repeatWhileHeld))
        // Extra slot 5 decremented from #3 to #2
        #expect(Array(remapped.rawBytes[15..<18]) == GoPlayKeyCode.macro(index: 2, mode: .repeatWhileHeld).bytes)

        // Deleting an index above all bound macros should report changed == false
        let (unchangedTable, unchanged) = remapped.remappingAfterMacroDeletion(deletedIndex: 5)
        #expect(!unchanged)
        #expect(unchangedTable == remapped)
    }

    @Test("KeyTable updating macro play mode updates only matching macro index slots")
    func keyTableUpdatingMacroPlayMode() throws {
        var table = GoPlayKeyTable(
            rawBytes: GoPlayKeyTable.standardFiveButtonBytes,
            defaultRawBytes: GoPlayKeyTable.standardFiveButtonBytes
        )
        table = try table.assigning(.macro(index: 0, mode: .playOnce), to: .forward)
        table = try table.assigning(.macro(index: 1, mode: .playOnce), to: .back)

        let (updated, changed) = table.updatingMacroPlayMode(macroIndex: 1, playMode: .toggleRepeat)
        #expect(changed)
        #expect(updated.code(for: .forward) == .macro(index: 0, mode: .playOnce))
        #expect(updated.code(for: .back) == .macro(index: 1, mode: .toggleRepeat))

        let (noop, noopChanged) = updated.updatingMacroPlayMode(macroIndex: 1, playMode: .toggleRepeat)
        #expect(!noopChanged)
        #expect(noop == updated)
    }
}
