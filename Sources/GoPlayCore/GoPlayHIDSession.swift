import CoreFoundation
import Foundation

private func sharedWakeSourcePerform(_ info: UnsafeMutableRawPointer?) {
    // Intentionally empty: signalling this source wakes CFRunLoopRunInMode
    // so the session thread loop can drain pendingWork at top level.
}

/// Manages a single persistent `GoPlayClient` (supporting USB Wired, NearLink Dongle HID,
/// and Bluetooth LE GATT) on a dedicated `CFRunLoop` thread so the app receives unsolicited
/// hardware notifications (e.g., physical DPI switches) while executing synchronous commands without re-entrancy.
public final class GoPlayHIDSession: @unchecked Sendable {
    private let stateLock = NSLock()
    private let client = GoPlayClient()

    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var wakeSource: CFRunLoopSource?
    private var isStarted = false
    private var isStopped = false
    private var pendingWork: [() -> Void] = []

    private var hardwareEventHandler: ((GoPlayHardwareEvent, [UInt8]) -> Void)?
    private var rawInputReportHandler: (([UInt8]) -> Void)?
    private var deviceRemovedHandler: (() -> Void)?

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

    public init() {
        client.onHardwareEvent = { [weak self] event, bytes in
            guard let self else { return }
            self.onHardwareEvent?(event, bytes)
        }
        client.onRawInputReport = { [weak self] bytes in
            guard let self else { return }
            self.onRawInputReport?(bytes)
        }
        client.onDeviceRemoved = { [weak self] in
            guard let self else { return }
            // Schedule disconnect at top level rather than closing inside the removal callback itself.
            self.enqueue { [weak self] in
                self?.client.disconnect()
            }
            self.onDeviceRemoved?()
        }
    }

    deinit {
        stop()
    }

    public func start() {
        stateLock.lock()
        if isStarted {
            stateLock.unlock()
            return
        }
        isStarted = true
        isStopped = false
        stateLock.unlock()

        let readySemaphore = DispatchSemaphore(value: 0)
        let worker = Thread { [weak self] in
            guard let self else {
                readySemaphore.signal()
                return
            }
            self.runThreadMain(readySemaphore: readySemaphore)
        }
        worker.name = "com.local.huawei-goplay.hid-session"
        worker.qualityOfService = .userInitiated

        stateLock.lock()
        self.thread = worker
        stateLock.unlock()

        worker.start()
        _ = readySemaphore.wait(timeout: .now() + 2.0)
    }

    public func stop() {
        stateLock.lock()
        let wasStarted = isStarted
        let alreadyStopped = isStopped
        isStopped = true
        let rl = runLoop
        let src = wakeSource
        stateLock.unlock()

        guard wasStarted && !alreadyStopped else { return }
        if let src {
            CFRunLoopSourceSignal(src)
        }
        if let rl {
            CFRunLoopWakeUp(rl)
            CFRunLoopStop(rl)
        }
    }

    public func perform<T>(
        autoConnect: Bool = true,
        _ operation: @escaping (GoPlayClient) throws -> T,
        completion: @escaping (Result<T, Error>) -> Void
    ) {
        startIfNeeded()
        let scheduled = enqueue { [weak self] in
            guard let self else {
                completion(.failure(GoPlayError.deviceNotFound))
                return
            }
            do {
                if autoConnect && !self.client.isConnected {
                    _ = try self.client.connect()
                }
                let result = try operation(self.client)
                completion(.success(result))
            } catch let err as GoPlayError {
                switch err {
                case .notPermitted, .bluetoothUnauthorized, .bluetoothPoweredOff,
                     .bleOperationFailed, .deviceNotFound, .mouseAsleep, .setReportFailed, .timeout:
                    self.client.disconnect()
                case .invalidStatus, .invalidProfileData:
                    break
                }
                completion(.failure(err))
            } catch {
                completion(.failure(error))
            }
        }
        if !scheduled {
            completion(.failure(GoPlayError.deviceNotFound))
        }
    }

    public func connectIfNeeded(completion: ((Result<GoPlayDeviceSummary, Error>) -> Void)? = nil) {
        perform({ client in
            if let existing = client.currentDeviceSummary, client.isConnected {
                return existing
            }
            return try client.connect()
        }, completion: { result in
            completion?(result)
        })
    }

    private func startIfNeeded() {
        stateLock.lock()
        let needsStart = !isStarted || isStopped
        stateLock.unlock()
        if needsStart {
            start()
        }
    }

    @discardableResult
    private func enqueue(_ work: @escaping () -> Void) -> Bool {
        stateLock.lock()
        guard !isStopped else {
            stateLock.unlock()
            return false
        }
        pendingWork.append(work)
        let rl = runLoop
        let src = wakeSource
        stateLock.unlock()

        if let src {
            CFRunLoopSourceSignal(src)
        }
        if let rl {
            CFRunLoopWakeUp(rl)
        }
        return true
    }

    private func checkStopped() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isStopped
    }

    private func popWork() -> (() -> Void)? {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard !pendingWork.isEmpty else { return nil }
        return pendingWork.removeFirst()
    }

    private func runThreadMain(readySemaphore: DispatchSemaphore) {
        guard let rl = CFRunLoopGetCurrent() else {
            readySemaphore.signal()
            return
        }

        var ctx = CFRunLoopSourceContext()
        ctx.version = 0
        ctx.perform = sharedWakeSourcePerform
        let src = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &ctx)
        if let src {
            CFRunLoopAddSource(rl, src, .defaultMode)
        }

        stateLock.lock()
        self.runLoop = rl
        self.wakeSource = src
        stateLock.unlock()

        readySemaphore.signal()

        while !checkStopped() {
            while let work = popWork() {
                work()
                if checkStopped() {
                    break
                }
            }
            if checkStopped() {
                break
            }
            CFRunLoopRunInMode(.defaultMode, 10.0, true)
        }

        client.disconnect()

        stateLock.lock()
        pendingWork.removeAll()
        if let src = self.wakeSource {
            CFRunLoopRemoveSource(rl, src, .defaultMode)
        }
        self.wakeSource = nil
        self.runLoop = nil
        self.isStarted = false
        stateLock.unlock()
    }
}
