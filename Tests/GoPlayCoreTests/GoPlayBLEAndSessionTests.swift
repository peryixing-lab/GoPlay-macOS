import Foundation
import GoPlayCore
import Testing

@Suite("BLE GATT Framing & HID Session Lifecycle Tests")
struct GoPlayBLEAndSessionTests {
    @Test("BLE UUIDs, handshake packets, model detection & polling rate rules")
    func bleConstantsAndModelDetection() {
        #expect(GoPlayBLEConstants.primaryServiceUUIDString == "7060C04A-1C61-968C-1840-535522CF426D")
        #expect(GoPlayBLEConstants.primaryTxCharacteristicUUIDString == "7060C14A-1C61-968C-1840-535522CF426D")
        #expect(GoPlayBLEConstants.primaryRxCharacteristicUUIDString == "7060C24A-1C61-968C-1840-535522CF426D")
        #expect(GoPlayBLEConstants.handshakeEnablePacket == [0x01, 0x00])
        #expect(GoPlayBLEConstants.stdMbbVersionQueryPacket == [0x2C, 0x06, 0x01])

        // CD28 Pro can report firmware "CD28S 1.0.0.97", so advertised name takes precedence.
        #expect(GoPlayProduct.bluetoothProduct(bleName: "HUAWEI Mouse CD28-80", firmwareVersion: "CD28S 1.0.0.97") == .bluetoothCD28)
        #expect(GoPlayProduct.bluetoothProduct(bleName: "HUAWEI Mouse CD28S-01", firmwareVersion: "CD28S 1.0.0.97") == .bluetoothCD28S)
        #expect(GoPlayProduct.bluetoothProduct(bleName: "HUAWEI Mouse", firmwareVersion: "CD28S 1.0.0.97") == .bluetoothCD28S)

        #expect(GoPlayProduct.bluetoothCD28.controlReportID == 0x04)
        #expect(GoPlayProduct.bluetoothCD28.isBluetooth && !GoPlayProduct.bluetoothCD28.isDongle)
        #expect(GoPlayProduct.bluetoothCD28S.controlReportID == 0x04 && GoPlayProduct.bluetoothCD28S.isCompetitiveEdition)
        #expect(GoPlayProduct.fromUSBPID(0x10DD) == .dongleDD && GoPlayProduct.fromUSBPID(0x110DC) == nil)

        #expect(GoPlayPollingRate.supportedRates(mode: .bluetooth) == [.hz125])
        #expect(GoPlayPollingRate.supportedRates(mode: .bluetooth, current: .hz1000) == [.hz125, .hz1000])
        #expect(GoPlayPollingRate.supportedRates(mode: .wired).contains(.hz8000))
        #expect(!GoPlayPollingRate.supportedRates(mode: .dongle).contains(.hz8000))
    }

    @Test("BLE 0x2E packet framing, response matching, Synchro events & StdMbb notifications")
    func bleFramingAndClassification() {
        let bleTx = GoPlayFrame.build(reportId: 0x04, cmd: GoPlayCommand.readProfile.rawValue, length: 0x38, addr: 0x0100)
        let bleWrapped = GoPlayBLEProtocol.wrapMousePacket(bleTx)
        #expect(bleWrapped.count == 65 && bleWrapped[0] == 0x2E && bleWrapped[1] == 0x04 && bleWrapped[4] == 0x05)

        var bleResp64 = bleTx
        bleResp64[8] = 0x02
        let bleRxMatching = [UInt8(0x2E)] + bleResp64
        #expect(GoPlayBLEProtocol.classifyIncomingNotification(bleRxMatching, pendingTxPacket64: bleTx) == .mouseCommandResponse(bleResp64))

        var bleWrongAddr = bleResp64
        bleWrongAddr[6] = 0x02
        if case .mouseCommandResponse = GoPlayBLEProtocol.classifyIncomingNotification([0x2E] + bleWrongAddr, pendingTxPacket64: bleTx) {
            Issue.record("BLE response with mismatched addr must not match pending TX")
        }

        let bleFwTx = GoPlayFrame.build(reportId: 0x04, cmd: GoPlayCommand.firmwareVersion.rawValue, length: 0x00, addr: 0x0000, useChecksum: false)
        var bleFwResp = [UInt8](repeating: 0, count: 64)
        bleFwResp[0] = 0x04
        bleFwResp[3] = 0xF9
        let fwAscii = Array("CD28S 1.0.0.97".utf8)
        bleFwResp.replaceSubrange(4..<(4 + fwAscii.count), with: fwAscii)
        #expect(GoPlayBLEProtocol.classifyIncomingNotification([0x2E] + bleFwResp, pendingTxPacket64: bleFwTx) == .mouseCommandResponse(bleFwResp))

        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification([0x2E, 0x03, 0x01, 0x04], pendingTxPacket64: nil)
                == .hardwareEvent(.dpiButtonPressed, rawPayload: [0x03, 0x01, 0x04])
        )
        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification([0x2E, 0x03, 0x02, 0x05], pendingTxPacket64: nil)
                == .hardwareEvent(.stateChanged(activeProfile: 2, activeDpiStage: nil), rawPayload: [0x03, 0x02, 0x05])
        )
        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification([0x2E, 0x03, 0x55, 0x07], pendingTxPacket64: nil)
                == .hardwareEvent(.batteryLevel(85), rawPayload: [0x03, 0x55, 0x07])
        )
        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification([0x2E, 0x03, 0xFF, 0x08], pendingTxPacket64: nil)
                == .hardwareEvent(.powerState(1), rawPayload: [0x03, 0xFF, 0x08])
        )
        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification([0x2E, 0x03, 0x00, 0x08], pendingTxPacket64: nil)
                == .hardwareEvent(.powerState(0), rawPayload: [0x03, 0x00, 0x08])
        )
        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification([0x2E, 0x03, 0x01, 0x0D], pendingTxPacket64: nil)
                == .hardwareEvent(.powerState(1), rawPayload: [0x03, 0x01, 0x0D])
        )

        let stdMbbPacket: [UInt8] = [0x2C, 0x06, 0x01, 0x00] + Array("CD28 1.0.0.97\0".utf8)
        #expect(
            GoPlayBLEProtocol.classifyIncomingNotification(stdMbbPacket, pendingTxPacket64: nil)
                == .stdMbbVersion("CD28 1.0.0.97", rawBytes: stdMbbPacket)
        )
        #expect(GoPlayBLEProtocol.isLikelyHuaweiMouseName("HUAWEI Mouse CD28-80"))
        #expect(GoPlayBLEProtocol.isLikelyHuaweiMouseName("HUAWEI Mouse CD28S"))
        #expect(!GoPlayBLEProtocol.isLikelyHuaweiMouseName("Magic Mouse"))
        #expect(!GoPlayBLEProtocol.isLikelyHuaweiMouseName(nil))
    }

    @Test("GoPlayHIDSession start / perform / stop lifecycle")
    func hidSessionLifecycle() {
        let session = GoPlayHIDSession()
        session.start()
        defer { session.stop() }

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
        #expect(waitResult == .success)
        #expect(workerThreadName == "com.local.huawei-goplay.hid-session")
    }
}
