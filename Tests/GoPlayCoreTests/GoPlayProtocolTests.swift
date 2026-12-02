import Foundation
import GoPlayCore
import Testing

@Suite("Protocol, Frame, Profile & Hardware Event Tests")
struct GoPlayProtocolTests {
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
        sample56.replaceSubrange(50..<56, with: [0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0x01])
        return sample56
    }

    @Test("64-byte HID frame construction & checksums")
    func frameConstruction() {
        let pingFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.dongleOnlinePing.rawValue, length: 0x00, addr: 0x0000)
        #expect(pingFrame.count == 64)
        #expect(Array(pingFrame[0..<8]) == [0x05, 0xAA, 0x00, 0xAA, 0x00, 0x00, 0x00, 0x00])

        let batFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.battery.rawValue, length: 0x06, addr: 0x0000)
        #expect(Array(batFrame[0..<8]) == [0x05, 0x20, 0x00, 0x1A, 0x06, 0x00, 0x00, 0x00])

        let fwFrame = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.firmwareVersion.rawValue, length: 0x00, addr: 0x0000, useChecksum: false)
        #expect(Array(fwFrame[0..<8]) == [0x05, 0x00, 0x00, 0xF9, 0x00, 0x00, 0x00, 0x00])

        let readProf2 = GoPlayFrame.build(reportId: 0x05, cmd: GoPlayCommand.readProfile.rawValue, length: 0x38, addr: 0x0100)
        #expect(Array(readProf2[0..<8]) == [0x05, 0x3E, 0x00, 0x05, 0x38, 0x00, 0x01, 0x00])
    }

    @Test("DPI encoding, decoding, clamping & rounding")
    func dpiEncodingAndRounding() {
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
            #expect(encoded == expectedRaw)
            #expect(GoPlayDPIStage.decodeDPI(encoded) == dpi)
        }
        #expect(GoPlayDPIStage.clampAndRoundDPI(1224) == 1200)
        #expect(GoPlayDPIStage.clampAndRoundDPI(1225) == 1250)
        #expect(GoPlayDPIStage.clampAndRoundDPI(50) == 100)
        #expect(GoPlayDPIStage.clampAndRoundDPI(50000) == 30000)
    }

    @Test("56-byte profile parsing, mutation & unknown-byte preservation")
    func profileRoundTrip() throws {
        let sample56 = Self.makeSample56()
        var profile = try GoPlayProfile(bytes: sample56)
        #expect(profile.profileIndex == 2)
        #expect(profile.ledRGB == GoPlayRGB(r: 0x00, g: 0xB4, b: 0xFF))
        #expect(profile.pollingRate == .hz1000)
        #expect(profile.activeDpiStage == 3)
        #expect(profile.lod == .middle)
        #expect(profile.dpiStages[0].dpiX == 400 && !profile.dpiStages[0].xyIndependent)
        #expect(profile.dpiStages[1].dpiX == 800)
        #expect(profile.dpiStages[2].dpiX == 1600)
        #expect(profile.dpiStages[3].dpiX == 3200 && profile.dpiStages[3].dpiY == 1600 && profile.dpiStages[3].xyIndependent)

        #expect(try profile.toBytes() == sample56)

        profile.pollingRate = .hz4000
        profile.lod = .high
        profile.dpiStages[2].dpiX = 2400
        profile.dpiStages[2].dpiY = 2400
        let modified = try profile.toBytes()
        #expect(Array(modified[1..<6]) == Array(sample56[1..<6]))
        #expect(Array(modified[9..<11]) == Array(sample56[9..<11]))
        #expect(Array(modified[50..<56]) == Array(sample56[50..<56]))
        #expect(modified[11] == GoPlayPollingRate.hz4000.rawValue)
        #expect(modified[13] == GoPlayLOD.high.rawValue)

        let reparsed = try GoPlayProfile(bytes: modified)
        #expect(reparsed.pollingRate == .hz4000)
        #expect(reparsed.lod == .high)
        #expect(reparsed.dpiStages[2].dpiX == 2400)
    }

    @Test("Model detection, profile naming & non-linear DPI slider curve")
    func modelNamesAndDPIScale() {
        #expect(GoPlayProduct.dongleDD.modelDisplayName == "华为星跃鼠标 GT（专业版）")
        #expect(GoPlayProduct.dongleDB.modelDisplayName == "华为星跃鼠标 GT（竞技版）")
        #expect(GoPlayConstants.profileName(for: 2) == "游戏配置1")

        for dpi in [100, 800, 1300, 1800, 2200, 4000, 30000] {
            let pos = GoPlayDPIScale.sliderPosition(for: dpi)
            #expect(GoPlayDPIScale.dpi(for: pos) == dpi)
        }
    }

    @Test("Sniper DPI encoding in profile bytes[50..52]")
    func sniperDPIEncoding() throws {
        var sniperProf = try GoPlayProfile(bytes: Self.makeSample56())
        sniperProf.sniperKeyIndex = 4
        sniperProf.sniperDpi = 900
        let sniperOut = try sniperProf.toBytes()
        #expect(sniperOut[50] == 4 && sniperOut[51] == 0x11 && sniperOut[52] == 0x00)
    }

    @Test("Fixed DPI stage indicator colors & light luminance check")
    func indicatorColors() {
        let expectedColors = [
            GoPlayRGB(r: 229, g: 61, b: 36),
            GoPlayRGB(r: 0, g: 204, b: 146),
            GoPlayRGB(r: 72, g: 173, b: 221),
            GoPlayRGB(r: 255, g: 255, b: 255),
        ]
        for idx in 0..<GoPlayConstants.dpiStageCount {
            let color = GoPlayConstants.dpiStageIndicatorColor(for: idx)
            #expect(color == expectedColors[idx])
            #expect(color.isLightColor == (idx == 3))
        }
        #expect(GoPlayConstants.dpiStageIndicatorColor(for: 3).hexString == "#FFFFFF")
    }

    @Test("Unsolicited HID hardware event parsing (Report ID 0x02 & 0x03)")
    func hidHardwareEventParsing() {
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x00, 0x00]) == nil)
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x01, 0x04]) == .dpiButtonPressed)
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x02, 0x04]) == .dpiButtonPressed)
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x03, 0x04]) == .profileButtonPressed)
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x32, 0x11]) == .stateChanged(activeProfile: 2, activeDpiStage: 3))
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x01, 0x10]) == .stateChanged(activeProfile: 1, activeDpiStage: nil))
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x55, 0x07]) == .batteryLevel(85))
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x01, 0x0D]) == .powerState(1))
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0x0C, 0x01]) == .dongleLinkChanged(isAwake: true))
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x03, 0xFF, 0x08]) == .dongleLinkChanged(isAwake: true))
        #expect(GoPlayHardwareEvent.parse(inputReport: [0x02, 0xE9, 0x00]) == nil)
    }
}
