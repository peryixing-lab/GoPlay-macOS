import Foundation
import GoPlayCore

func printUsage() {
    print("""
    HUAWEI GoPlay macOS CLI (CD28 / CD28S)

    Usage:
      goplay-cli [probe | status]
      goplay-cli set-active-dpi <1-4>
      goplay-cli set-dpi <stage 1-4> <dpiX> [dpiY]
      goplay-cli set-rate <125|250|500|1000|2000|4000|8000>
      goplay-cli set-lod <low|middle|high>
      goplay-cli set-profile <1-5>
      goplay-cli set-key <button 1-5> <hex6|default>
      goplay-cli reset-keys
      goplay-cli watch
      goplay-cli self-test
      goplay-cli --help
    """)
}

func printSnapshot(_ snap: GoPlaySnapshot) {
    let profile = snap.profile
    let localMacros = GoPlayMacroStore().load()
    print("设备型号   : \(snap.modelDisplayName)")
    print(String(
        format: "USB 标识   : %@ (VID=0x%04X PID=0x%04X, ReportID=0x%02X)",
        snap.device.productName,
        snap.device.vendorID,
        snap.device.productID,
        snap.device.product.controlReportID
    ))
    print("连接模式   : \(snap.device.product.modeName)")
    print("在线状态   : \(snap.isAwake ? "已连接 / 唤醒" : "休眠 / 未连接")")
    print("固件版本   : \(snap.firmwareVersion)")
    print("电池电量   : \(snap.battery.percentage)% (\(snap.battery.stateDescription))")
    print("当前配置   : \(GoPlayConstants.profileName(for: snap.activeProfileIndex)) (index=\(snap.activeProfileIndex))")
    print("回报率     : \(profile.pollingRate.label)")
    print("静默高度   : \(profile.lod.displayName)")
    print("切换速率   : \(profile.sniperDpi) DPI (按键索引=\(profile.sniperKeyIndex == 5 ? "无" : String(profile.sniperKeyIndex)))")
    print("指示灯 RGB : \(profile.ledRGB.hexString)")
    print("DPI 档位   :")
    for (idx, stage) in profile.dpiStages.enumerated() {
        let marker = (idx == profile.activeDpiStage) ? "*" : " "
        let status = stage.enabled ? "启用" : "停用"
        let dpiText = stage.xyIndependent
            ? "\(stage.dpiX) / \(stage.dpiY) DPI (X/Y 独立)"
            : "\(stage.dpiX) DPI"
        let ledRGB = GoPlayConstants.dpiStageIndicatorColor(for: idx)
        let ledName = GoPlayConstants.dpiStageColorNames[idx % GoPlayConstants.dpiStageColorNames.count]
        print("  [\(marker)] 档位 \(idx + 1) | \(status) | \(dpiText) | 指示灯 \(ledName) (\(ledRGB.hexString))")
    }
    print("按键分配   :")
    for btn in GoPlayLogicalButton.allCases {
        let code = snap.keyTable.code(for: btn)
        let customTag = snap.keyTable.isCustomized(btn) ? " *" : ""
        print("  [\(btn.rawValue + 1)] \(btn.title): \(code.detailDescription(macros: localMacros)) [\(code.hex6)]\(customTag)")
    }
    print("\n--- 原始诊断报文 ---")
    print("0x1A Battery    : \(GoPlayFrame.hexString(snap.battery.rawBytes))")
    print("0xF9 Firmware   : \(GoPlayFrame.hexString(snap.firmwareRawBytes))")
    print("0x05 Profile    : \(GoPlayFrame.hexString(profile.rawBytes))")
    print("0x03 DeviceInfo : \(GoPlayFrame.hexString(snap.deviceInfoRawBytes))")
    print("0x07 DefaultKeys: \(snap.defaultKeyTableRawBytes.isEmpty ? "(空/未返回)" : GoPlayFrame.hexString(snap.defaultKeyTableRawBytes))")
    print("0x08 Keys       : \(snap.keyTableRawBytes.isEmpty ? "(空/未返回)" : GoPlayFrame.hexString(snap.keyTableRawBytes))")
}

func runSelfTest() -> Int32 {
    print("Running GoPlayCore offline self-tests...")

    // 1. Frame checksum & layout tests (matches live TX frames observed earlier)
    let pingFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.dongleOnlinePing.rawValue, length: 0x00, addr: 0x0000)
    assert(pingFrame.count == 64, "Frame must be 64 bytes")
    assert(Array(pingFrame[0..<8]) == [0x05, 0xAA, 0x00, 0xAA, 0x00, 0x00, 0x00, 0x00], "Ping frame header mismatch")

    let batFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.battery.rawValue, length: 0x06, addr: 0x0000)
    assert(Array(batFrame[0..<8]) == [0x05, 0x20, 0x00, 0x1A, 0x06, 0x00, 0x00, 0x00], "Battery frame header mismatch")

    let fwFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.firmwareVersion.rawValue, length: 0x00, addr: 0x0000, useChecksum: false)
    assert(Array(fwFrame[0..<8]) == [0x05, 0x00, 0x00, 0xF9, 0x00, 0x00, 0x00, 0x00], "Firmware frame header mismatch")

    let readProf2 = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.readProfile.rawValue, length: 0x38, addr: 0x0100)
    assert(Array(readProf2[0..<8]) == [0x05, 0x3E, 0x00, 0x05, 0x38, 0x00, 0x01, 0x00], "ReadProfile frame header mismatch")

    // 2. DPI encoding/decoding tests: (raw + 1) * 50
    let dpiCases: [(dpi: Int, expectedRaw: UInt16)] = [
        (100, 1),
        (400, 7),
        (800, 15),
        (1600, 31),
        (3200, 63),
        (30000, 599),
    ]
    for (dpi, expectedRaw) in dpiCases {
        let encoded = GoPlayDPIStage.encodeDPI(dpi)
        assert(encoded == expectedRaw, "encodeDPI(\(dpi)) got \(encoded), expected \(expectedRaw)")
        let decoded = GoPlayDPIStage.decodeDPI(encoded)
        assert(decoded == dpi, "decodeDPI(\(encoded)) got \(decoded), expected \(dpi)")
    }
    assert(GoPlayDPIStage.clampAndRoundDPI(1224) == 1200, "Rounding 1224 -> 1200 failed")
    assert(GoPlayDPIStage.clampAndRoundDPI(1225) == 1250, "Rounding 1225 -> 1250 failed")
    assert(GoPlayDPIStage.clampAndRoundDPI(50) == 100, "Clamping low DPI failed")
    assert(GoPlayDPIStage.clampAndRoundDPI(50000) == 30000, "Clamping high DPI failed")

    // 3. 56-byte Profile parsing & round-trip preservation using live CD28S 1.0.0.97 header bytes
    var sample56 = [UInt8](repeating: 0, count: 56)
    let liveHeader: [UInt8] = [0x02, 0x00, 0x03, 0x01, 0x00, 0x01, 0x00, 0xB4, 0xFF, 0x1E, 0x01, 0x03, 0x03, 0x01]
    sample56.replaceSubrange(0..<14, with: liveHeader)
    let stageSamples: [[UInt8]] = [
        [1, 0, 0x07, 0x00, 0x07, 0x00, 0xFF, 0x00, 0x00], // 400 DPI
        [1, 0, 0x0F, 0x00, 0x0F, 0x00, 0x00, 0xFF, 0x00], // 800 DPI
        [1, 0, 0x1F, 0x00, 0x1F, 0x00, 0x00, 0x00, 0xFF], // 1600 DPI
        [1, 1, 0x3F, 0x00, 0x1F, 0x00, 0xFF, 0x00, 0xFF], // 3200 / 1600 X/Y independent
    ]
    for (i, st) in stageSamples.enumerated() {
        let off = 14 + i * 9
        sample56.replaceSubrange(off..<(off + 9), with: st)
    }
    sample56.replaceSubrange(50..<56, with: [0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0x01])

    do {
        var profile = try GoPlayProfile(bytes: sample56)
        assert(profile.profileIndex == 2, "Profile index mismatch")
        assert(profile.ledRGB == GoPlayRGB(r: 0x00, g: 0xB4, b: 0xFF), "LED RGB mismatch")
        assert(profile.pollingRate == .hz1000, "Polling rate mismatch")
        assert(profile.activeDpiStage == 3, "Active DPI stage mismatch")
        assert(profile.lod == .middle, "LOD mismatch")
        assert(profile.dpiStages[0].dpiX == 400 && !profile.dpiStages[0].xyIndependent)
        assert(profile.dpiStages[1].dpiX == 800)
        assert(profile.dpiStages[2].dpiX == 1600)
        assert(profile.dpiStages[3].dpiX == 3200 && profile.dpiStages[3].dpiY == 1600 && profile.dpiStages[3].xyIndependent)

        let roundTrip = try profile.toBytes()
        assert(roundTrip == sample56, "Profile round-trip bytes did not match verbatim")

        // Mutate DPI and polling rate, verify untouched bytes [1..5], [9..10], [50..55] remain preserved
        profile.pollingRate = .hz4000
        profile.lod = .high
        profile.dpiStages[2].dpiX = 2400
        profile.dpiStages[2].dpiY = 2400
        let modified = try profile.toBytes()
        assert(Array(modified[1..<6]) == Array(sample56[1..<6]), "Bytes 1..5 were altered")
        assert(Array(modified[9..<11]) == Array(sample56[9..<11]), "Bytes 9..10 were altered")
        assert(Array(modified[50..<56]) == Array(sample56[50..<56]), "Bytes 50..55 were altered")
        assert(modified[11] == GoPlayPollingRate.hz4000.rawValue)
        assert(modified[13] == GoPlayLOD.high.rawValue)

        let reparsed = try GoPlayProfile(bytes: modified)
        assert(reparsed.pollingRate == .hz4000)
        assert(reparsed.lod == .high)
        assert(reparsed.dpiStages[2].dpiX == 2400)

        // 4. Model detection & profile naming & non-linear DPI scale tests
        assert(GoPlayProduct.dongleDD.modelDisplayName == "华为星跃鼠标 GT（专业版）", "PID 0x10DD model name mismatch")
        assert(GoPlayProduct.dongleDB.modelDisplayName == "华为星跃鼠标 GT（竞技版）", "PID 0x10DB model name mismatch")
        assert(GoPlayConstants.profileName(for: 2) == "游戏配置1", "Profile 2 name mismatch")

        for dpi in [100, 800, 1300, 1800, 2200, 4000, 30000] {
            let pos = GoPlayDPIScale.sliderPosition(for: dpi)
            let rtDpi = GoPlayDPIScale.dpi(for: pos)
            assert(rtDpi == dpi, "GoPlayDPIScale round-trip failed for \(dpi): got \(rtDpi)")
        }

        // 5. Sniper DPI write encoding test
        var sniperProf = try GoPlayProfile(bytes: sample56)
        sniperProf.sniperKeyIndex = 4
        sniperProf.sniperDpi = 900
        let sniperOut = try sniperProf.toBytes()
        assert(sniperOut[50] == 4 && sniperOut[51] == 0x11 && sniperOut[52] == 0x00, "Sniper DPI bytes mismatch")

        // 6. Lenient payload normalization & invalid flash guard
        func require(_ condition: Bool, _ message: String) throws {
            if !condition {
                throw GoPlayError.invalidProfileData(message)
            }
        }

        // sample56 has byte[0] == 0x02; normalizing for slot 0 must succeed with profileIndex == 0
        let normalizedSlot0 = GoPlayHIDClient.validateAndNormalizeProfilePayload(sample56, slot: 0)
        try require(normalizedSlot0 != nil, "Mismatched byte[0] payload failed normalization for slot 0")
        try require(normalizedSlot0?.profileIndex == 0, "Normalized slot 0 profileIndex should be 0")

        let allZeros = [UInt8](repeating: 0x00, count: GoPlayConstants.maxPayloadSize)
        try require(GoPlayHIDClient.validateAndNormalizeProfilePayload(allZeros, slot: 1) == nil, "All-zero block must be rejected")

        let allFF = [UInt8](repeating: 0xFF, count: GoPlayConstants.maxPayloadSize)
        try require(GoPlayHIDClient.validateAndNormalizeProfilePayload(allFF, slot: 1) == nil, "All-0xFF block must be rejected")

        var allDisabled = sample56
        for i in 0..<GoPlayConstants.dpiStageCount {
            allDisabled[14 + i * 9] = 0
        }
        try require(GoPlayHIDClient.validateAndNormalizeProfilePayload(allDisabled, slot: 2) == nil, "Block with zero enabled stages must be rejected")

        // 7. GoPlayProfileCollection & GoPlayProfileStore round-trip + CRUD invariants
        var collection = GoPlayProfileCollection.defaultCollection()
        try require(collection.profiles.count == 5, "Default collection must contain 5 profiles")

        let sixth = collection.addProfile(name: "FPS 竞技", cloning: sample56)
        try require(collection.profiles.count == 6, "Expected 6 profiles after adding")
        try require((0..<UInt8(GoPlayConstants.profileCount)).contains(sixth.onboardSlot), "Assigned onboardSlot out of range")
        try require(sixth.rawBytes?.count == GoPlayConstants.maxPayloadSize, "Cloned rawBytes length mismatch")
        try require(sixth.rawBytes?[0] == sixth.onboardSlot, "Cloned rawBytes[0] not patched with onboardSlot")
        try require(collection.selectedProfileID == sixth.id, "Newly added profile should become selected")

        try require(collection.renameProfile(id: sixth.id, to: "CS2 专享"), "Rename with valid name should succeed")
        try require(collection.profiles.last?.name == "CS2 专享", "Renamed profile name mismatch")
        try require(!collection.renameProfile(id: sixth.id, to: "   \n  "), "Rename with whitespace-only name must fail")
        try require(collection.profiles.last?.name == "CS2 专享", "Failed rename mutated name")

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("goplay-profile-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let store = GoPlayProfileStore(fileURL: tempURL)
        store.save(collection)
        let reloaded = store.load()
        try require(reloaded == collection, "JSON save/load round-trip mismatch")

        while collection.profiles.count > 1 {
            let removeID = collection.profiles[0].id
            try require(collection.deleteProfile(id: removeID), "Delete should succeed while count > 1")
        }
        try require(collection.profiles.count == 1, "Collection should stop at 1 profile")
        try require(!collection.deleteProfile(id: collection.profiles[0].id), "Cannot delete last remaining profile")

        // 8. Key assignment protocol (cmd 0x07 / 0x08 / 0x09 / 0x15) tests
        let readDefKeys = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.readDefaultKeys.rawValue, length: 0x12, addr: 0x0000)
        try require(readDefKeys[3] == 0x07 && readDefKeys[4] == 0x12, "cmd 0x07 frame header mismatch")

        let writeKeys = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.writeKeys.rawValue, length: 0x12, addr: 0x0200, payload: GoPlayKeyTable.standardFiveButtonBytes)
        try require(writeKeys[3] == 0x09 && writeKeys[5] == 0x00 && writeKeys[6] == 0x02, "cmd 0x09 frame header mismatch")
        try require(Array(writeKeys[8..<11]) == [0x10, 0x01, 0x00], "cmd 0x09 payload mismatch")

        let writeMacroFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.writeMacros.rawValue, length: 0x10, addr: 0x0000)
        try require(writeMacroFrame[3] == 0x15 && writeMacroFrame[4] == 0x10, "cmd 0x15 frame header mismatch")

        // cmd 0x08 response has 2 header bytes at resp[8..9]; actual key table begins at resp[10]
        var fake08Resp = [UInt8](repeating: 0, count: 64)
        fake08Resp[0] = 0x05
        fake08Resp[3] = 0x08
        fake08Resp[8] = 0xAA // 2-byte header that MUST be skipped
        fake08Resp[9] = 0xBB
        fake08Resp.replaceSubrange(10..<25, with: GoPlayKeyTable.standardFiveButtonBytes)
        let extracted08 = GoPlayHIDClient.extractCmd08KeyChunk(from: fake08Resp, expectedLen: 15)
        try require(extracted08 == GoPlayKeyTable.standardFiveButtonBytes, "cmd 0x08 did not skip 2 header bytes at resp[8..9]")

        // KeyCode encode/decode & lossless raw round-trip
        let copyShortcut = GoPlayKeyCode.keyboard(modifiers: .leftCommand, hidUsage: 0x06)
        try require(copyShortcut.hex6 == "200806", "⌘C hex6 mismatch: \(copyShortcut.hex6)")
        try require(copyShortcut.displayName().contains("⌘C"), "⌘C displayName mismatch: \(copyShortcut.displayName())")
        let redoShortcut = GoPlayKeyCode.keyboard(modifiers: [.leftShift, .leftCommand], hidUsage: 0x1D)
        try require(redoShortcut.hex6 == "200A1D", "⇧⌘Z hex6 mismatch: \(redoShortcut.hex6)")
        let missionControl = GoPlayKeyCode.keyboard(modifiers: .leftControl, hidUsage: 0x52)
        try require(missionControl.hex6 == "200152", "⌃↑ hex6 mismatch: \(missionControl.hex6)")
        let parsedHex = GoPlayKeyCode(hex6: "30E200")
        try require(parsedHex == .mediaMute && parsedHex?.displayName() == "静音", "Media mute hex6 decode failed")
        let sniperKey = GoPlayKeyCode.sniperDpi(900)
        try require(sniperKey.bytes == [0xF0, 0x11, 0x00] && sniperKey.displayName() == "锁定 900", "Sniper DPI code mismatch")
        let unknownCode = GoPlayKeyCode(0x88, 0x12, 0x34)
        try require(unknownCode.hex6 == "881234" && unknownCode.displayName() == "0x881234", "Unknown lossless raw code mismatch")

        // HID keymap spot checks (macOS virtual keyCode -> USB HID usage)
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x00) == 0x04, "A keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x08) == 0x06, "C keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x09) == 0x19, "V keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x06) == 0x1D, "Z keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x24) == 0x28, "Return keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x35) == 0x29, "Esc keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x31) == 0x2C, "Space keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x7A) == 0x3A, "F1 keyCode map mismatch")
        try require(GoPlayHIDKeyMap.hidUsage(forMacKeyCode: 0x7E) == 0x52, "Up arrow keyCode map mismatch")

        // GoPlayKeyTable slot mapping with 6 keys (preserving extra slot 5 = DPI loop 13 03 00) & reordered cmd 0x07
        let reorderedDefaults: [UInt8] = [
            0x10, 0x02, 0x00, // slot 0 = secondary
            0x10, 0x01, 0x00, // slot 1 = primary (left click)
            0x10, 0x04, 0x00, // slot 2 = middle
            0x10, 0x08, 0x00, // slot 3 = back
            0x10, 0x10, 0x00, // slot 4 = forward
            0x13, 0x03, 0x00, // slot 5 = bottom DPI cycle (extra button)
        ]
        var keyTable = GoPlayKeyTable(rawBytes: reorderedDefaults, defaultRawBytes: reorderedDefaults)
        try require(keyTable.hardwareSlot(for: .primary) == 1, "Dynamic slot map should locate primary at slot 1")
        try require(keyTable.hardwareSlot(for: .forward) == 4, "Dynamic slot map should locate forward at slot 4")
        try require(keyTable.hardwareSlot(for: .back) == 3, "Dynamic slot map should locate back at slot 3")

        // Left Click Protection: cannot remove the last Left Click
        try require(!keyTable.canAssign(.rightClick, to: .primary), "Should forbid removing last Left Click")
        var leftClickBlocked = false
        do {
            _ = try keyTable.assigning(.rightClick, to: .primary)
        } catch {
            leftClickBlocked = true
        }
        try require(leftClickBlocked, "assigning non-left-click to sole left-click button must throw")

        // Assign Copy (⌘C) to Forward, assign Left Click to Back, then Primary CAN be changed, while extra slot 5 stays untouched!
        keyTable = try keyTable.assigning(copyShortcut, to: .forward)
        keyTable = try keyTable.assigning(.leftClick, to: .back)
        try require(keyTable.canAssign(.rightClick, to: .primary), "Should allow changing primary once another button has Left Click")
        keyTable = try keyTable.assigning(.rightClick, to: .primary)
        try require(Array(keyTable.rawBytes[15..<18]) == [0x13, 0x03, 0x00], "Extra slot 5 must remain untouched after button edits")

        let resetTable = keyTable.resetToDefaults()
        try require(resetTable.rawBytes == reorderedDefaults && resetTable.isAllDefault, "resetToDefaults failed")

        // GoPlaySavedProfile.keyTableBytes persistence round-trip
        var keySavedCol = GoPlayProfileCollection.defaultCollection()
        keySavedCol.updateKeyTableBytes(for: keySavedCol.profiles[0].id, bytes: keyTable.rawBytes)
        let clonedWithKeys = keySavedCol.addProfile(name: "带按键", cloning: sample56, cloningKeyTable: keyTable.rawBytes)
        try require(clonedWithKeys.keyTableBytes == keyTable.rawBytes, "Cloned keyTableBytes mismatch")
        let keyStoreURL = FileManager.default.temporaryDirectory.appendingPathComponent("goplay-keyprof-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: keyStoreURL) }
        let ks = GoPlayProfileStore(fileURL: keyStoreURL)
        ks.save(keySavedCol)
        try require(ks.load() == keySavedCol, "keyTableBytes JSON round-trip mismatch")

        // 9. Macro binary packing (cmd 0x15) & GoPlayMacroStore tests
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
        // Header (16) + OffsetTable (2) + ActionHeader (4) + 5 * 4 = 42 bytes
        try require(macroBlob.count == 42, "Macro blob size mismatch: \(macroBlob.count)")
        try require(Array(macroBlob[0..<6]) == [0xAA, 0x55, 0x2A, 0x00, 0x01, 0x00], "Macro header mismatch")
        try require(Array(macroBlob[16..<18]) == [0x12, 0x00], "Macro offset table mismatch")
        try require(Array(macroBlob[18..<22]) == [0x05, 0x00, 0x00, 0x00], "Macro action header mismatch")
        // Action 0: modifier 0x09 | 0x80 = 0x89, code = 0x08, delay = 0
        try require(Array(macroBlob[22..<26]) == [0x00, 0x00, 0x89, 0x08], "Macro action 0 mismatch")
        // Action 2: key 0x0A up (bit7=0 -> 0x0A), code = 0x06, delay = 300 (0x012C -> 2C 01)
        try require(Array(macroBlob[30..<34]) == [0x2C, 0x01, 0x0A, 0x06], "Macro action 2 mismatch")
        // Action 4: mouse 0x01 down (0x81), code = 0x01, delay = 50 (0x32)
        try require(Array(macroBlob[38..<42]) == [0x32, 0x00, 0x81, 0x01], "Macro action 4 mismatch")

        let macroFileURL = FileManager.default.temporaryDirectory.appendingPathComponent("goplay-macro-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: macroFileURL) }
        let mStore = GoPlayMacroStore(fileURL: macroFileURL)
        mStore.save([sampleMacro])
        try require(mStore.load() == [sampleMacro], "Macro JSON save/load round-trip mismatch")

        // 10. DPI stage indicator colors & White Stage 4 luminance checks
        let expectedColors = [
            GoPlayRGB(r: 229, g: 61, b: 36),
            GoPlayRGB(r: 0, g: 204, b: 146),
            GoPlayRGB(r: 72, g: 173, b: 221),
            GoPlayRGB(r: 255, g: 255, b: 255),
        ]
        for idx in 0..<GoPlayConstants.dpiStageCount {
            let color = GoPlayConstants.dpiStageIndicatorColor(for: idx)
            try require(color == expectedColors[idx], "Indicator color mismatch at stage \(idx + 1)")
            try require(color.isLightColor == (idx == 3), "Stage \(idx + 1) light color flag mismatch")
        }
        try require(GoPlayConstants.dpiStageIndicatorColor(for: 3).hexString == "#FFFFFF", "Stage 4 must be #FFFFFF")

        // 11. Unsolicited HID hardware event parsing tests (Report ID 0x02 & 0x03)
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x00, 0x00]) == nil, "Zero report 0x02 must be nil")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x01, 0x04]) == .dpiButtonPressed, "0x0401 parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x02, 0x04]) == .dpiButtonPressed, "0x0402 parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x03, 0x04]) == .profileButtonPressed, "0x0403 parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x32, 0x11]) == .stateChanged(activeProfile: 2, activeDpiStage: 3), "0x1132 parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x01, 0x10]) == .stateChanged(activeProfile: 1, activeDpiStage: nil), "0x1001 parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x55, 0x07]) == .batteryLevel(85), "0x0755 battery parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x01, 0x0D]) == .powerState(1), "0x0D01 power state parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x0C, 0x01]) == .dongleLinkChanged(isAwake: true), "0x010C wake parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x03, 0xFF, 0x08]) == .dongleLinkChanged(isAwake: true), "Report 0x03 dongle link parse mismatch")
        try require(GoPlayHardwareEvent.parse(inputReport: [0x02, 0xE9, 0x00]) == nil, "Standard USB Consumer usage 0x00E9 must be ignored")

        // 12. GoPlayHIDSession start / perform / stop lifecycle check
        let session = GoPlayHIDSession()
        session.start()
        let sem = DispatchSemaphore(value: 0)
        var workerThreadName = ""
        session.perform(autoConnect: false, { _ in
            Thread.current.name ?? ""
        }, completion: { result in
            if case .success(let name) = result {
                workerThreadName = name
            }
            sem.signal()
        })
        let waitResult = sem.wait(timeout: .now() + 2.0)
        try require(waitResult == .success, "GoPlayHIDSession enqueued task timed out")
        try require(workerThreadName == "com.local.huawei-goplay.hid-session", "Unexpected session thread name: \(workerThreadName)")
        session.stop()
    } catch {
        fputs("Self-test failed with unexpected error: \(error)\n", stderr)
        return 1
    }

    print("All GoPlayCore offline self-tests PASSED.")
    return 0
}

func withConnectedClient<T>(_ body: (GoPlayHIDClient, GoPlayDeviceSummary) throws -> T) -> T? {
    let access = GoPlayAccessStatus.current()
    let client = GoPlayHIDClient()
    do {
        let summary = try client.connect()
        defer { client.disconnect() }
        return try body(client, summary)
    } catch let err as GoPlayError {
        fputs("错误: \(err.localizedDescription)\n", stderr)
        if case .notPermitted = err {
            fputs("""
            当前 TCC 输入监控状态: \(access.rawValue)
            请在 系统设置 -> 隐私与安全性 -> 输入监控 中允许当前终端应用后重试。
            """, stderr)
        }
        return nil
    } catch {
        fputs("错误: \(error.localizedDescription)\n", stderr)
        return nil
    }
}

private var watchShouldStop: sig_atomic_t = 0

func runWatchCommand() -> Int32 {
    let client = GoPlayHIDClient()
    let access = GoPlayAccessStatus.current()
    do {
        let summary = try client.connect()
        defer { client.disconnect() }

        let initial = try client.readSnapshot()
        let stageIdx = initial.profile.activeDpiStage
        let stageDpi = initial.profile.dpiStages[stageIdx].dpiX
        print("已连接 \(summary.productName) (\(summary.product.modeName))，正在监听鼠标事件 (Ctrl+C 退出)...")
        print("初始状态: 配置 \(initial.activeProfileIndex + 1) | 档位 \(stageIdx + 1) (\(stageDpi) DPI)")
        fflush(stdout)

        var pendingLiveRead = false
        var lastKnownProfile = initial.activeProfileIndex
        var lastKnownStage = stageIdx

        client.onRawInputReport = { bytes in
            print("  [RAW] \(GoPlayFrame.hexString(bytes))")
            fflush(stdout)
        }
        client.onHardwareEvent = { event, _ in
            print("  [EVENT] \(event)")
            fflush(stdout)
            switch event {
            case .dpiButtonPressed, .profileButtonPressed, .stateChanged, .dongleLinkChanged(isAwake: true):
                pendingLiveRead = true
            case .batteryLevel, .powerState, .dongleLinkChanged(isAwake: false):
                break
            }
        }
        client.onDeviceRemoved = {
            print("\n设备已断开连接。")
            fflush(stdout)
            watchShouldStop = 1
        }

        watchShouldStop = 0
        let prevHandler = signal(SIGINT) { _ in
            watchShouldStop = 1
        }
        defer { _ = signal(SIGINT, prevHandler) }

        var lastPoll = Date()
        while watchShouldStop == 0 {
            CFRunLoopRunInMode(.defaultMode, 0.25, true)
            let now = Date()
            if pendingLiveRead || now.timeIntervalSince(lastPoll) >= 1.5 {
                if pendingLiveRead {
                    pendingLiveRead = false
                    Thread.sleep(forTimeInterval: 0.05)
                }
                lastPoll = Date()
                if let live = try? client.readLiveState() {
                    let sIdx = live.profile.activeDpiStage
                    if live.activeProfileIndex != lastKnownProfile || sIdx != lastKnownStage {
                        lastKnownProfile = live.activeProfileIndex
                        lastKnownStage = sIdx
                        let st = live.profile.dpiStages[sIdx]
                        print("  [SYNC] 配置 \(live.activeProfileIndex + 1) | 档位 \(sIdx + 1) (\(st.dpiX) DPI)")
                        fflush(stdout)
                    }
                }
            }
        }
        return 0
    } catch let err as GoPlayError {
        fputs("错误: \(err.localizedDescription)\n", stderr)
        if case .notPermitted = err {
            fputs("""
            当前 TCC 输入监控状态: \(access.rawValue)
            请在 系统设置 -> 隐私与安全性 -> 输入监控 中允许当前终端应用后重试。
            """, stderr)
        }
        return 2
    } catch {
        fputs("错误: \(error.localizedDescription)\n", stderr)
        return 2
    }
}

func main() -> Int32 {
    let args = Array(CommandLine.arguments.dropFirst())
    let cmd = args.first ?? "probe"

    switch cmd {
    case "--help", "-h", "help":
        printUsage()
        return 0

    case "self-test":
        return runSelfTest()

    case "probe", "status":
        print("=== HUAWEI GoPlay macOS CLI ===")
        print("输入监控权限 (TCC ListenEvent): \(GoPlayAccessStatus.current().rawValue)")
        let devices = GoPlayHIDClient.enumerateDevices()
        if devices.isEmpty {
            fputs("未发现兼容的华为鼠标设备 (VID=0x12D1, PID=0x10DA..0x10DD)。\n", stderr)
            return 1
        }
        print("发现 \(devices.count) 个控制接口:")
        for d in devices {
            print(String(format: "  - %@ | VID=0x%04X PID=0x%04X | %@ | In=%d Out=%d",
                         d.productName, d.vendorID, d.productID, d.product.modeName, d.maxInputReportSize, d.maxOutputReportSize))
        }
        print("")
        let ok = withConnectedClient { client, _ in
            let snap = try client.readSnapshot()
            printSnapshot(snap)
            return true
        }
        return (ok == true) ? 0 : 2

    case "set-active-dpi":
        guard args.count == 2, let stageNum = Int(args[1]), (1...4).contains(stageNum) else {
            fputs("用法: goplay-cli set-active-dpi <1-4>\n", stderr)
            return 1
        }
        let ok = withConnectedClient { client, _ in
            let snap = try client.readSnapshot()
            var profile = snap.profile
            let targetIdx = stageNum - 1
            guard profile.dpiStages[targetIdx].enabled else {
                throw GoPlayError.invalidProfileData("档位 \(stageNum) 当前处于停用状态，请先启用或选择其他档位。")
            }
            profile.activeDpiStage = targetIdx
            try client.writeProfile(profile)
            print("已将当前激活 DPI 档位切换为档位 \(stageNum) (\(profile.dpiStages[targetIdx].dpiX) DPI)。")
            return true
        }
        return (ok == true) ? 0 : 2

    case "set-dpi":
        guard args.count == 3 || args.count == 4,
              let stageNum = Int(args[1]), (1...4).contains(stageNum),
              let rawX = Int(args[2]) else {
            fputs("用法: goplay-cli set-dpi <stage 1-4> <dpiX> [dpiY]\n", stderr)
            return 1
        }
        let rawY = (args.count == 4) ? Int(args[3]) : nil
        if args.count == 4 && rawY == nil {
            fputs("无效的 dpiY 值。\n", stderr)
            return 1
        }
        let ok = withConnectedClient { client, _ in
            let snap = try client.readSnapshot()
            var profile = snap.profile
            let idx = stageNum - 1
            let normX = GoPlayDPIStage.clampAndRoundDPI(rawX)
            let normY = rawY.map { GoPlayDPIStage.clampAndRoundDPI($0) } ?? normX
            profile.dpiStages[idx].enabled = true
            profile.dpiStages[idx].dpiX = normX
            profile.dpiStages[idx].dpiY = normY
            profile.dpiStages[idx].xyIndependent = (rawY != nil && normY != normX)
            try client.writeProfile(profile)
            if profile.dpiStages[idx].xyIndependent {
                print("已设置档位 \(stageNum) DPI 为 X=\(normX), Y=\(normY)。")
            } else {
                print("已设置档位 \(stageNum) DPI 为 \(normX)。")
            }
            return true
        }
        return (ok == true) ? 0 : 2

    case "set-rate":
        guard args.count == 2, let hz = Int(args[1]), let rate = GoPlayPollingRate(hz: hz) else {
            fputs("用法: goplay-cli set-rate <125|250|500|1000|2000|4000|8000>\n", stderr)
            return 1
        }
        let ok = withConnectedClient { client, summary in
            let supported = GoPlayPollingRate.supportedRates(isDongle: summary.product.isDongle)
            guard supported.contains(rate) else {
                throw GoPlayError.invalidProfileData("\(summary.product.modeName) 不支持 \(rate.label) 回报率。")
            }
            let snap = try client.readSnapshot()
            var profile = snap.profile
            profile.pollingRate = rate
            try client.writeProfile(profile)
            print("已设置回报率为 \(rate.label)。")
            return true
        }
        return (ok == true) ? 0 : 2

    case "set-lod":
        guard args.count == 2, let lod = GoPlayLOD(cliName: args[1]) else {
            fputs("用法: goplay-cli set-lod <low|middle|high>\n", stderr)
            return 1
        }
        let ok = withConnectedClient { client, _ in
            let snap = try client.readSnapshot()
            var profile = snap.profile
            profile.lod = lod
            try client.writeProfile(profile)
            print("已设置静默高度 LOD 为 \(lod.displayName)。")
            return true
        }
        return (ok == true) ? 0 : 2

    case "set-profile":
        guard args.count == 2, let num = Int(args[1]), (1...GoPlayConstants.profileCount).contains(num) else {
            fputs("用法: goplay-cli set-profile <1-5>\n", stderr)
            return 1
        }
        let ok = withConnectedClient { client, _ in
            let switched = try client.switchProfile(to: UInt8(num - 1))
            print("已切换到配置 \(num)（回报率 \(switched.pollingRate.label)，激活 DPI 档位 \(switched.activeDpiStage + 1)）。")
            return true
        }
        return (ok == true) ? 0 : 2

    case "set-key":
        guard args.count == 3,
              let btnNum = Int(args[1]),
              let button = GoPlayLogicalButton(rawValue: btnNum - 1) else {
            fputs("用法: goplay-cli set-key <button 1-5> <hex6|default>\n", stderr)
            return 1
        }
        let codeArg = args[2]
        let ok = withConnectedClient { client, _ in
            let snap = try client.readSnapshot()
            let targetCode: GoPlayKeyCode
            if codeArg.lowercased() == "default" {
                targetCode = snap.keyTable.defaultCode(for: button)
            } else if let parsed = GoPlayKeyCode(hex6: codeArg) {
                targetCode = parsed
            } else {
                throw GoPlayError.invalidProfileData("无效的 6 位十六进制键值: \(codeArg)（示例：200806 为 ⌘C，130300 为 DPI 循环）")
            }
            let updated = try snap.keyTable.assigning(targetCode, to: button)
            try client.writeKeyTable(updated.rawBytes, profileIndex: snap.activeProfileIndex)
            print("已将按键 \(btnNum)（\(button.title)）设置为 \(targetCode.detailDescription()) [\(targetCode.hex6)]。")
            return true
        }
        return (ok == true) ? 0 : 2

    case "reset-keys":
        let ok = withConnectedClient { client, _ in
            let snap = try client.readSnapshot()
            let reset = snap.keyTable.resetToDefaults()
            try client.writeKeyTable(reset.rawBytes, profileIndex: snap.activeProfileIndex)
            print("已恢复当前配置（配置 \(snap.activeProfileIndex + 1)）的全部按键默认功能。")
            return true
        }
        return (ok == true) ? 0 : 2

    case "watch":
        return runWatchCommand()

    default:
        fputs("未知命令: \(cmd)\n", stderr)
        printUsage()
        return 1
    }
}

exit(main())
