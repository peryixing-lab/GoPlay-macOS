import AppKit
import CoreBluetooth
import Foundation

public enum GoPlayBluetoothAccessStatus: String, Sendable {
    case allowed
    case denied
    case restricted
    case notDetermined

    public var isAllowed: Bool { self == .allowed }
    public var isDeniedOrRestricted: Bool { self == .denied || self == .restricted }

    public static func current() -> GoPlayBluetoothAccessStatus {
        switch CBManager.authorization {
        case .allowedAlways: return .allowed
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    @MainActor
    public static func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// CoreBluetooth GATT client implementing the reverse-engineered `evsBleCommunit.dll`
/// vendor service (`7060C04A-1C61-968C-1840-535522CF426D`) protocol for HUAWEI Mouse CD28 / CD28S.
public final class GoPlayBLEClient: NSObject, GoPlayTransportClient {
    private let bleQueue = DispatchQueue(label: "com.local.huawei-goplay.ble", qos: .userInitiated)
    private let stateLock = NSLock()

    private var centralManager: CBCentralManager?
    private var centralState: CBManagerState = .unknown
    private var peripheral: CBPeripheral?
    private var txCharacteristic: CBCharacteristic?
    private var rxCharacteristic: CBCharacteristic?
    private var batteryCharacteristic: CBCharacteristic?
    private var deviceSummary: GoPlayDeviceSummary?

    private var cachedStdMbbVersion: (version: String, raw: [UInt8])?
    private var cachedStandardBatteryLevel: UInt8?

    // Waiters signaled from bleQueue callbacks
    private var powerWaiter: DispatchSemaphore?
    private var connectWaiter: DispatchSemaphore?
    private var connectError: Error?
    private var servicesWaiter: DispatchSemaphore?
    private var servicesError: Error?
    private var characteristicsWaiter: DispatchSemaphore?
    private var characteristicsError: Error?
    private var notifyWaiter: DispatchSemaphore?
    private var notifyError: Error?
    private var writeWaiter: DispatchSemaphore?
    private var writeError: Error?
    private var batteryReadWaiter: DispatchSemaphore?
    private var scanWaiter: DispatchSemaphore?
    private var scannedPeripherals: [CBPeripheral] = []

    private var pendingTxPacket64: [UInt8]?
    private var pendingResponse64: [UInt8]?
    private var responseWaiter: DispatchSemaphore?

    private var awaitingStdMbbVersion = false
    private var pendingStdMbbResult: (version: String, raw: [UInt8])?
    private var stdMbbWaiter: DispatchSemaphore?

    private var hardwareEventHandler: ((GoPlayHardwareEvent, [UInt8]) -> Void)?
    private var rawInputReportHandler: (([UInt8]) -> Void)?
    private var deviceRemovedHandler: (() -> Void)?

    private static let vendorServiceCBUUIDs: [CBUUID] = GoPlayBLEConstants.vendorServiceUUIDStrings.map { CBUUID(string: $0) }
    private static let txCharacteristicCBUUIDs: Set<CBUUID> = Set(GoPlayBLEConstants.txCharacteristicUUIDStrings.map { CBUUID(string: $0) })
    private static let rxCharacteristicCBUUIDs: Set<CBUUID> = Set(GoPlayBLEConstants.rxCharacteristicUUIDStrings.map { CBUUID(string: $0) })
    private static let hidServiceCBUUID = CBUUID(string: GoPlayBLEConstants.hidServiceUUIDString)
    private static let batteryServiceCBUUID = CBUUID(string: GoPlayBLEConstants.batteryServiceUUIDString)
    private static let deviceInfoServiceCBUUID = CBUUID(string: "180A")
    private static let batteryLevelCBUUID = CBUUID(string: GoPlayBLEConstants.batteryLevelCharacteristicUUIDString)

    public override init() {
        super.init()
    }

    deinit {
        disconnect()
    }

    public var isConnected: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return peripheral != nil
            && peripheral?.state == .connected
            && txCharacteristic != nil
            && rxCharacteristic != nil
            && deviceSummary != nil
    }

    public var currentDeviceSummary: GoPlayDeviceSummary? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return deviceSummary
    }

    public var onHardwareEvent: ((GoPlayHardwareEvent, [UInt8]) -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return hardwareEventHandler
        }
        set {
            stateLock.lock()
            hardwareEventHandler = newValue
            stateLock.unlock()
        }
    }

    public var onRawInputReport: (([UInt8]) -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return rawInputReportHandler
        }
        set {
            stateLock.lock()
            rawInputReportHandler = newValue
            stateLock.unlock()
        }
    }

    public var onDeviceRemoved: (() -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return deviceRemovedHandler
        }
        set {
            stateLock.lock()
            deviceRemovedHandler = newValue
            stateLock.unlock()
        }
    }

    // MARK: - Central Manager Lifecycle

    private func ensureCentralPoweredOn(timeout: TimeInterval = 3.0) throws -> CBCentralManager {
        let auth = GoPlayBluetoothAccessStatus.current()
        if auth.isDeniedOrRestricted {
            throw GoPlayError.bluetoothUnauthorized
        }

        let manager: CBCentralManager
        var waiter: DispatchSemaphore?

        stateLock.lock()
        if let existing = centralManager, !(centralState == .unauthorized && auth.isAllowed) {
            manager = existing
            centralState = existing.state
            if centralState == .unknown || centralState == .resetting {
                let sem = DispatchSemaphore(value: 0)
                powerWaiter = sem
                waiter = sem
            }
        } else {
            let sem = DispatchSemaphore(value: 0)
            powerWaiter = sem
            waiter = sem
            let created = CBCentralManager(
                delegate: self,
                queue: bleQueue,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
            centralManager = created
            centralState = created.state
            manager = created
            if created.state != .unknown && created.state != .resetting {
                powerWaiter = nil
                waiter = nil
            }
        }
        stateLock.unlock()

        if let waiter {
            _ = waiter.wait(timeout: .now() + timeout)
            stateLock.lock()
            powerWaiter = nil
            stateLock.unlock()
        }

        stateLock.lock()
        let currentState = centralState
        stateLock.unlock()

        switch currentState {
        case .poweredOn:
            return manager
        case .poweredOff:
            throw GoPlayError.bluetoothPoweredOff
        case .unauthorized:
            throw GoPlayError.bluetoothUnauthorized
        case .unsupported:
            throw GoPlayError.bleOperationFailed("当前 Mac 不支持低功耗蓝牙 (BLE)。")
        case .unknown, .resetting:
            throw GoPlayError.bleOperationFailed("蓝牙适配器尚未就绪，请稍后重试。")
        @unknown default:
            throw GoPlayError.bleOperationFailed("未知蓝牙状态。")
        }
    }

    /// Discovers already-connected (system paired) HUAWEI BLE peripherals without triggering an active scan.
    public func enumerateConnectedDevices() -> [GoPlayDeviceSummary] {
        guard !GoPlayBluetoothAccessStatus.current().isDeniedOrRestricted else {
            return []
        }
        guard let manager = try? ensureCentralPoweredOn(timeout: 1.5) else {
            return []
        }
        let candidates = discoverCandidatePeripherals(using: manager, allowActiveScan: false)
        return candidates.map { p in
            let prod = GoPlayProduct.bluetoothProduct(bleName: p.name)
            return makeSummary(for: p, product: prod)
        }
    }

    private func discoverCandidatePeripherals(
        using manager: CBCentralManager,
        allowActiveScan: Bool
    ) -> [CBPeripheral] {
        var ordered: [CBPeripheral] = []
        var seen = Set<UUID>()

        func appendUnique(_ list: [CBPeripheral]) {
            for p in list where seen.insert(p.identifier).inserted {
                ordered.append(p)
            }
        }

        // 1. System-connected peripherals already advertising Huawei's vendor GATT service.
        let byVendor = manager.retrieveConnectedPeripherals(withServices: Self.vendorServiceCBUUIDs)
        appendUnique(byVendor)

        // 2. System-connected BLE peripherals advertising Battery / Device Info / HID services whose name matches HUAWEI CD28 / CD28S
        // (macOS often withholds HID 0x1812 from retrieveConnectedPeripherals while exposing 0x180F and 0x180A).
        let byStandardServices = manager.retrieveConnectedPeripherals(withServices: [
            Self.hidServiceCBUUID,
            Self.batteryServiceCBUUID,
            Self.deviceInfoServiceCBUUID,
        ]).filter { GoPlayBLEProtocol.isLikelyHuaweiMouseName($0.name) }
        appendUnique(byStandardServices)

        // 3. Optional brief scan for advertising peripherals exposing the Huawei vendor service.
        if ordered.isEmpty && allowActiveScan {
            let sem = DispatchSemaphore(value: 0)
            stateLock.lock()
            scannedPeripherals = []
            scanWaiter = sem
            stateLock.unlock()

            bleQueue.async {
                manager.scanForPeripherals(
                    withServices: Self.vendorServiceCBUUIDs,
                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
                )
            }
            _ = sem.wait(timeout: .now() + 1.2)
            bleQueue.async {
                manager.stopScan()
            }

            stateLock.lock()
            scanWaiter = nil
            let found = scannedPeripherals
            scannedPeripherals = []
            stateLock.unlock()

            appendUnique(found)
        }

        return ordered
    }

    private func makeSummary(for peripheral: CBPeripheral, product: GoPlayProduct) -> GoPlayDeviceSummary {
        let name = peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = (name?.isEmpty == false) ? name! : "HUAWEI Mouse CD28"
        let pid = product.isCompetitiveEdition ? 0x10DA : 0x10DC
        return GoPlayDeviceSummary(
            productName: displayName,
            vendorID: GoPlayConstants.vendorID,
            productID: pid,
            product: product,
            transport: "Bluetooth LE",
            locationID: Self.stableLocationID(for: peripheral.identifier),
            maxInputReportSize: GoPlayConstants.frameSize + 1,
            maxOutputReportSize: GoPlayConstants.frameSize + 1,
            peripheralIdentifier: peripheral.identifier.uuidString
        )
    }

    private static func stableLocationID(for uuid: UUID) -> Int {
        var hash: UInt32 = 2166136261
        for byte in uuid.uuidString.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16777619
        }
        return Int(hash & 0x7FFF_FFFF)
    }

    // MARK: - Connect & Disconnect

    public func connect(allowActiveScan: Bool = true) throws -> GoPlayDeviceSummary {
        disconnect()
        let manager = try ensureCentralPoweredOn()
        let candidates = discoverCandidatePeripherals(using: manager, allowActiveScan: allowActiveScan)
        guard !candidates.isEmpty else {
            throw GoPlayError.deviceNotFound
        }

        var lastError: Error = GoPlayError.deviceNotFound
        for candidate in candidates {
            do {
                return try connectToCandidate(candidate, using: manager)
            } catch {
                lastError = error
                bleQueue.async {
                    manager.cancelPeripheralConnection(candidate)
                }
            }
        }
        throw lastError
    }

    private func connectToCandidate(
        _ candidate: CBPeripheral,
        using manager: CBCentralManager
    ) throws -> GoPlayDeviceSummary {
        candidate.delegate = self

        // Step 1: Connect GATT link
        let connSem = DispatchSemaphore(value: 0)
        stateLock.lock()
        peripheral = candidate
        connectError = nil
        connectWaiter = connSem
        stateLock.unlock()

        bleQueue.async {
            manager.connect(candidate, options: nil)
        }
        let connWait = connSem.wait(timeout: .now() + 4.0)

        stateLock.lock()
        connectWaiter = nil
        let connErr = connectError
        stateLock.unlock()

        if connWait == .timedOut {
            throw GoPlayError.bleOperationFailed("连接蓝牙鼠标超时。")
        }
        if let connErr {
            throw GoPlayError.bleOperationFailed("连接蓝牙鼠标失败：\(connErr.localizedDescription)")
        }

        // Step 2: Discover vendor service (+ Battery service for fallback)
        try discoverServices(on: candidate, serviceUUIDs: Self.vendorServiceCBUUIDs + [Self.batteryServiceCBUUID])
        var vendorService = findVendorService(on: candidate)
        if vendorService == nil {
            // Fallback: full service discovery in case peripheral reports non-indexed custom UUIDs
            try discoverServices(on: candidate, serviceUUIDs: nil)
            vendorService = findVendorService(on: candidate)
        }
        guard let vendorService else {
            throw GoPlayError.bleOperationFailed("未在蓝牙设备中找到华为 GoPlay 厂商 GATT 服务。")
        }

        // Step 3: Discover TX & RX characteristics on vendor service
        try discoverCharacteristics(on: candidate, for: vendorService)
        let chars = vendorService.characteristics ?? []
        let tx = chars.first(where: { Self.txCharacteristicCBUUIDs.contains($0.uuid) })
            ?? chars.first(where: { $0.properties.contains(.writeWithoutResponse) || $0.properties.contains(.write) })
        let rx = chars.first(where: { Self.rxCharacteristicCBUUIDs.contains($0.uuid) })
            ?? chars.first(where: { $0.properties.contains(.notify) || $0.properties.contains(.indicate) })

        guard let tx, let rx else {
            throw GoPlayError.bleOperationFailed("未找到蓝牙 TX/RX 控制特征值。")
        }

        // Discover optional standard Battery Level characteristic (0x2A19)
        var batChar: CBCharacteristic?
        if let batService = candidate.services?.first(where: { $0.uuid == Self.batteryServiceCBUUID }) {
            if (try? discoverCharacteristics(on: candidate, for: batService)) != nil {
                batChar = batService.characteristics?.first(where: { $0.uuid == Self.batteryLevelCBUUID })
            }
        }

        stateLock.lock()
        txCharacteristic = tx
        rxCharacteristic = rx
        batteryCharacteristic = batChar
        cachedStdMbbVersion = nil
        cachedStandardBatteryLevel = nil
        stateLock.unlock()

        // Step 4: Enable RX notifications
        let notifySem = DispatchSemaphore(value: 0)
        stateLock.lock()
        notifyError = nil
        notifyWaiter = notifySem
        stateLock.unlock()

        bleQueue.async {
            candidate.setNotifyValue(true, for: rx)
        }
        let notifyWait = notifySem.wait(timeout: .now() + 3.0)

        stateLock.lock()
        notifyWaiter = nil
        let nErr = notifyError
        stateLock.unlock()

        if notifyWait == .timedOut {
            throw GoPlayError.bleOperationFailed("订阅蓝牙通知超时。")
        }
        if let nErr {
            throw GoPlayError.bleOperationFailed("订阅蓝牙通知失败：\(nErr.localizedDescription)")
        }

        // Step 5: Send [0x01, 0x00] handshake to enable GoPlay BLE communication (`TestDeviceIsConnected`)
        try writeRaw(GoPlayBLEConstants.handshakeEnablePacket, to: tx, on: candidate)
        Thread.sleep(forTimeInterval: 0.04)

        // Step 6: Best-effort StdMbb firmware version query ([0x2C, 0x06, 0x01])
        let stdVer = queryStdMbbVersion(tx: tx, on: candidate, timeout: 0.5)
        if let stdVer {
            stateLock.lock()
            cachedStdMbbVersion = stdVer
            stateLock.unlock()
        }

        // Optional best-effort read of standard GATT battery level (0x2A19) as fallback
        if let batChar {
            readStandardBatteryLevel(char: batChar, on: candidate, timeout: 0.4)
        }

        let product = GoPlayProduct.bluetoothProduct(
            bleName: candidate.name,
            firmwareVersion: stdVer?.version
        )
        let summary = makeSummary(for: candidate, product: product)

        stateLock.lock()
        deviceSummary = summary
        stateLock.unlock()

        return summary
    }

    private func discoverServices(on candidate: CBPeripheral, serviceUUIDs: [CBUUID]?) throws {
        let sem = DispatchSemaphore(value: 0)
        stateLock.lock()
        servicesError = nil
        servicesWaiter = sem
        stateLock.unlock()

        bleQueue.async {
            candidate.discoverServices(serviceUUIDs)
        }
        let res = sem.wait(timeout: .now() + 3.0)

        stateLock.lock()
        servicesWaiter = nil
        let err = servicesError
        stateLock.unlock()

        if res == .timedOut {
            throw GoPlayError.bleOperationFailed("发现蓝牙 GATT 服务超时。")
        }
        if let err {
            throw GoPlayError.bleOperationFailed("发现蓝牙 GATT 服务失败：\(err.localizedDescription)")
        }
    }

    private func discoverCharacteristics(on candidate: CBPeripheral, for service: CBService) throws {
        let sem = DispatchSemaphore(value: 0)
        stateLock.lock()
        characteristicsError = nil
        characteristicsWaiter = sem
        stateLock.unlock()

        bleQueue.async {
            candidate.discoverCharacteristics(nil, for: service)
        }
        let res = sem.wait(timeout: .now() + 3.0)

        stateLock.lock()
        characteristicsWaiter = nil
        let err = characteristicsError
        stateLock.unlock()

        if res == .timedOut {
            throw GoPlayError.bleOperationFailed("发现蓝牙 GATT 特征值超时。")
        }
        if let err {
            throw GoPlayError.bleOperationFailed("发现蓝牙 GATT 特征值失败：\(err.localizedDescription)")
        }
    }

    private func findVendorService(on candidate: CBPeripheral) -> CBService? {
        let valid = Set(Self.vendorServiceCBUUIDs)
        return candidate.services?.first(where: { valid.contains($0.uuid) })
    }

    private func writeRaw(_ bytes: [UInt8], to characteristic: CBCharacteristic, on peripheral: CBPeripheral) throws {
        let data = Data(bytes)
        let canWriteWithoutResp = characteristic.properties.contains(.writeWithoutResponse)
            && peripheral.maximumWriteValueLength(for: .withoutResponse) >= bytes.count
        let canWriteWithResp = characteristic.properties.contains(.write)

        // Match evsBleCommunit.dll (`BLUETOOTH_GATT_FLAG_WRITE_WITHOUT_RESPONSE = 0x20`) when MTU permits.
        let writeType: CBCharacteristicWriteType = canWriteWithoutResp
            ? .withoutResponse
            : (canWriteWithResp ? .withResponse : .withoutResponse)

        if writeType == .withoutResponse {
            bleQueue.sync {
                peripheral.writeValue(data, for: characteristic, type: .withoutResponse)
            }
            return
        }

        let sem = DispatchSemaphore(value: 0)
        stateLock.lock()
        writeError = nil
        writeWaiter = sem
        stateLock.unlock()

        bleQueue.async {
            peripheral.writeValue(data, for: characteristic, type: .withResponse)
        }
        let res = sem.wait(timeout: .now() + 2.0)

        stateLock.lock()
        writeWaiter = nil
        let err = writeError
        stateLock.unlock()

        if res == .timedOut {
            throw GoPlayError.timeout
        }
        if let err {
            throw GoPlayError.bleOperationFailed("写入蓝牙特征值失败：\(err.localizedDescription)")
        }
    }

    private func queryStdMbbVersion(
        tx: CBCharacteristic,
        on peripheral: CBPeripheral,
        timeout: TimeInterval
    ) -> (version: String, raw: [UInt8])? {
        let sem = DispatchSemaphore(value: 0)
        stateLock.lock()
        awaitingStdMbbVersion = true
        pendingStdMbbResult = nil
        stdMbbWaiter = sem
        stateLock.unlock()

        defer {
            stateLock.lock()
            awaitingStdMbbVersion = false
            stdMbbWaiter = nil
            stateLock.unlock()
        }

        guard (try? writeRaw(GoPlayBLEConstants.stdMbbVersionQueryPacket, to: tx, on: peripheral)) != nil else {
            return nil
        }
        _ = sem.wait(timeout: .now() + timeout)

        stateLock.lock()
        let result = pendingStdMbbResult
        pendingStdMbbResult = nil
        stateLock.unlock()
        return result
    }

    private func readStandardBatteryLevel(
        char: CBCharacteristic,
        on peripheral: CBPeripheral,
        timeout: TimeInterval
    ) {
        let sem = DispatchSemaphore(value: 0)
        stateLock.lock()
        batteryReadWaiter = sem
        stateLock.unlock()

        bleQueue.async {
            peripheral.readValue(for: char)
        }
        _ = sem.wait(timeout: .now() + timeout)

        stateLock.lock()
        batteryReadWaiter = nil
        stateLock.unlock()
    }

    public func disconnect() {
        stateLock.lock()
        let mgr = centralManager
        let periph = peripheral
        peripheral = nil
        txCharacteristic = nil
        rxCharacteristic = nil
        batteryCharacteristic = nil
        deviceSummary = nil
        pendingTxPacket64 = nil
        pendingResponse64 = nil
        awaitingStdMbbVersion = false
        pendingStdMbbResult = nil
        cachedStdMbbVersion = nil
        cachedStandardBatteryLevel = nil

        let waiters = [
            connectWaiter, servicesWaiter, characteristicsWaiter,
            notifyWaiter, writeWaiter, responseWaiter, stdMbbWaiter,
            batteryReadWaiter, scanWaiter,
        ]
        connectWaiter = nil
        servicesWaiter = nil
        characteristicsWaiter = nil
        notifyWaiter = nil
        writeWaiter = nil
        responseWaiter = nil
        stdMbbWaiter = nil
        batteryReadWaiter = nil
        scanWaiter = nil
        stateLock.unlock()

        for sem in waiters {
            sem?.signal()
        }

        if let mgr, let periph {
            bleQueue.async {
                periph.delegate = nil
                if periph.state == .connected || periph.state == .connecting {
                    mgr.cancelPeripheralConnection(periph)
                }
            }
        }
    }

    // MARK: - GoPlayTransportClient

    public func sendAndReceive(
        cmd: GoPlayCommand,
        length: UInt8,
        addr: UInt16 = 0,
        payload: [UInt8] = [],
        useChecksum: Bool = true,
        timeoutMs: Int = 1500,
        retries: Int = 2
    ) throws -> [UInt8] {
        stateLock.lock()
        let activePeripheral = peripheral
        let tx = txCharacteristic
        let summary = deviceSummary
        stateLock.unlock()

        guard let activePeripheral,
              activePeripheral.state == .connected,
              let tx,
              let summary else {
            throw GoPlayError.deviceNotFound
        }

        // HUAWEI GoPlay.exe (0x4f14e0): command 0xAA is Dongle-only and skipped over BLE.
        let reportId = summary.product.controlReportID
        let packet64 = GoPlayFrame.build(
            reportId: reportId,
            cmd: cmd.rawValue,
            length: length,
            addr: addr,
            payload: payload,
            useChecksum: useChecksum
        )
        let wirePacket = GoPlayBLEProtocol.wrapMousePacket(packet64)

        var lastError: Error = GoPlayError.timeout
        let effectiveTimeout = max(timeoutMs, 1200)

        for attempt in 0..<max(1, retries) {
            if attempt > 0 {
                Thread.sleep(forTimeInterval: 0.04)
            }

            let sem = DispatchSemaphore(value: 0)
            stateLock.lock()
            guard peripheral === activePeripheral, activePeripheral.state == .connected else {
                stateLock.unlock()
                throw GoPlayError.deviceNotFound
            }
            pendingTxPacket64 = packet64
            pendingResponse64 = nil
            responseWaiter = sem
            stateLock.unlock()

            do {
                try writeRaw(wirePacket, to: tx, on: activePeripheral)
            } catch {
                stateLock.lock()
                pendingTxPacket64 = nil
                responseWaiter = nil
                stateLock.unlock()
                lastError = error
                continue
            }

            let waitResult = sem.wait(timeout: .now() + Double(effectiveTimeout) / 1000.0)

            stateLock.lock()
            let resp = pendingResponse64
            pendingTxPacket64 = nil
            pendingResponse64 = nil
            responseWaiter = nil
            let stillConnected = (peripheral === activePeripheral && activePeripheral.state == .connected)
            stateLock.unlock()

            guard stillConnected else {
                throw GoPlayError.deviceNotFound
            }

            guard waitResult == .success, let resp else {
                lastError = GoPlayError.timeout
                continue
            }

            if resp.count >= 8 && (resp[7] == 0xFF || resp[7] == 0xFE) {
                lastError = GoPlayError.invalidStatus(resp[7])
                continue
            }
            return resp
        }

        throw lastError
    }

    public func fallbackFirmwareVersion() -> (version: String, raw: [UInt8])? {
        stateLock.lock()
        let cached = cachedStdMbbVersion
        let activePeripheral = peripheral
        let tx = txCharacteristic
        stateLock.unlock()

        if let cached, !cached.version.isEmpty {
            return cached
        }
        guard let activePeripheral, activePeripheral.state == .connected, let tx else {
            return nil
        }
        if let fetched = queryStdMbbVersion(tx: tx, on: activePeripheral, timeout: 0.8) {
            stateLock.lock()
            cachedStdMbbVersion = fetched
            stateLock.unlock()
            return fetched
        }
        return nil
    }

    public func fallbackBatteryInfo() -> GoPlayBatteryInfo? {
        stateLock.lock()
        let activePeripheral = peripheral
        let batChar = batteryCharacteristic
        var cachedLevel = cachedStandardBatteryLevel
        stateLock.unlock()

        if let activePeripheral, activePeripheral.state == .connected, let batChar {
            readStandardBatteryLevel(char: batChar, on: activePeripheral, timeout: 0.6)
            stateLock.lock()
            cachedLevel = cachedStandardBatteryLevel
            stateLock.unlock()
        }

        guard let level = cachedLevel else { return nil }
        return GoPlayBatteryInfo(
            percentage: Int(level),
            rawPercentage: level,
            powerState: 0,
            rawBytes: [level, 0x00]
        )
    }

    public var configCommitDelaySeconds: TimeInterval { 0.015 }
}

// MARK: - CBCentralManagerDelegate & CBPeripheralDelegate

extension GoPlayBLEClient: CBCentralManagerDelegate, CBPeripheralDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        stateLock.lock()
        centralState = central.state
        let waiter = (central.state != .unknown && central.state != .resetting) ? powerWaiter : nil
        if waiter != nil {
            powerWaiter = nil
        }
        let wasConnected = (peripheral != nil)
        stateLock.unlock()

        waiter?.signal()

        if central.state != .poweredOn && wasConnected {
            handleUnexpectedDisconnect()
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        stateLock.lock()
        if !scannedPeripherals.contains(where: { $0.identifier == peripheral.identifier }) {
            scannedPeripherals.append(peripheral)
        }
        let waiter = scanWaiter
        stateLock.unlock()
        waiter?.signal()
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        stateLock.lock()
        guard self.peripheral?.identifier == peripheral.identifier else {
            stateLock.unlock()
            return
        }
        connectError = nil
        let waiter = connectWaiter
        connectWaiter = nil
        stateLock.unlock()
        waiter?.signal()
    }

    public func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        stateLock.lock()
        guard self.peripheral?.identifier == peripheral.identifier else {
            stateLock.unlock()
            return
        }
        connectError = error ?? GoPlayError.bleOperationFailed("蓝牙连接失败。")
        let waiter = connectWaiter
        connectWaiter = nil
        stateLock.unlock()
        waiter?.signal()
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        stateLock.lock()
        let isActive = (self.peripheral?.identifier == peripheral.identifier)
        stateLock.unlock()
        guard isActive else { return }
        handleUnexpectedDisconnect()
    }

    private func handleUnexpectedDisconnect() {
        stateLock.lock()
        peripheral = nil
        txCharacteristic = nil
        rxCharacteristic = nil
        batteryCharacteristic = nil
        deviceSummary = nil
        pendingTxPacket64 = nil
        pendingResponse64 = nil
        let waiters = [
            connectWaiter, servicesWaiter, characteristicsWaiter,
            notifyWaiter, writeWaiter, responseWaiter, stdMbbWaiter, batteryReadWaiter,
        ]
        connectWaiter = nil
        servicesWaiter = nil
        characteristicsWaiter = nil
        notifyWaiter = nil
        writeWaiter = nil
        responseWaiter = nil
        stdMbbWaiter = nil
        batteryReadWaiter = nil
        let removedHandler = deviceRemovedHandler
        stateLock.unlock()

        for sem in waiters {
            sem?.signal()
        }
        removedHandler?()
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        stateLock.lock()
        servicesError = error
        let waiter = servicesWaiter
        servicesWaiter = nil
        stateLock.unlock()
        waiter?.signal()
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        stateLock.lock()
        characteristicsError = error
        let waiter = characteristicsWaiter
        characteristicsWaiter = nil
        stateLock.unlock()
        waiter?.signal()
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        stateLock.lock()
        notifyError = error
        let waiter = notifyWaiter
        notifyWaiter = nil
        stateLock.unlock()
        waiter?.signal()
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        stateLock.lock()
        writeError = error
        let waiter = writeWaiter
        writeWaiter = nil
        stateLock.unlock()
        waiter?.signal()
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard error == nil, let data = characteristic.value, !data.isEmpty else {
            if characteristic.uuid == Self.batteryLevelCBUUID {
                stateLock.lock()
                let waiter = batteryReadWaiter
                batteryReadWaiter = nil
                stateLock.unlock()
                waiter?.signal()
            }
            return
        }

        let bytes = [UInt8](data)

        if characteristic.uuid == Self.batteryLevelCBUUID {
            stateLock.lock()
            cachedStandardBatteryLevel = bytes[0]
            let waiter = batteryReadWaiter
            batteryReadWaiter = nil
            stateLock.unlock()
            waiter?.signal()
            return
        }

        stateLock.lock()
        let pendingTx = pendingTxPacket64
        let awaitingStd = awaitingStdMbbVersion
        stateLock.unlock()

        let frame = GoPlayBLEProtocol.classifyIncomingNotification(bytes, pendingTxPacket64: pendingTx)
        switch frame {
        case .mouseCommandResponse(let resp64):
            stateLock.lock()
            if pendingResponse64 == nil {
                pendingResponse64 = resp64
                let waiter = responseWaiter
                responseWaiter = nil
                stateLock.unlock()
                waiter?.signal()
            } else {
                stateLock.unlock()
            }

        case .stdMbbVersion(let version, let rawBytes):
            stateLock.lock()
            cachedStdMbbVersion = (version, rawBytes)
            let waiter = awaitingStd ? stdMbbWaiter : nil
            if awaitingStd {
                pendingStdMbbResult = (version, rawBytes)
                stdMbbWaiter = nil
            }
            stateLock.unlock()
            waiter?.signal()

        case .hardwareEvent(let event, let rawPayload):
            stateLock.lock()
            let rawHandler = rawInputReportHandler
            let eventHandler = hardwareEventHandler
            stateLock.unlock()
            rawHandler?(rawPayload)
            eventHandler?(event, rawPayload)

        case .unknown(let raw):
            stateLock.lock()
            let rawHandler = rawInputReportHandler
            stateLock.unlock()
            rawHandler?(raw)
        }
    }
}
