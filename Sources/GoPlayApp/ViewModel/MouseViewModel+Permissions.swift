import AppKit
import Foundation
import GoPlayCore

extension MouseViewModel {
    // MARK: - App Activation & Permission Onboarding

    func setupAppActivationObserver() {
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleAppDidBecomeActive()
            }
        }
    }

    func handleAppDidBecomeActive() {
        let wasGranted = accessStatus.isGranted
        let wasBleAllowed = bluetoothAccessStatus.isAllowed
        let wasStale = hasStaleInputMonitoringEntry
        checkPermission()
        refreshUSBDevicePresence()

        if !wasGranted && accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            hasStaleInputMonitoringEntry = false
            errorMessage = nil
            statusBanner = "输入监控权限已开启，正在连接鼠标..."
            refresh(forceResetDraft: true)
        } else if !wasBleAllowed && bluetoothAccessStatus.isAllowed {
            errorMessage = nil
            statusBanner = "蓝牙访问权限已开启，正在连接鼠标..."
            refresh(forceResetDraft: true)
        } else if wasStale && !isLoading {
            refresh(forceResetDraft: true)
        } else if canAttemptDeviceCommunication && snapshot != nil && !isUserEditingInFlight && !isLoading && !isLiveSyncing {
            syncLiveStateFromHardware(triggeredByHardwareEvent: false)
        } else if canAttemptDeviceCommunication && snapshot == nil && !isLoading {
            refresh(forceResetDraft: true)
        }
    }

    func checkPermission() {
        accessStatus = GoPlayAccessStatus.current()
        bluetoothAccessStatus = GoPlayBluetoothAccessStatus.current()
    }

    func openBluetoothSettings() {
        GoPlayBluetoothAccessStatus.openBluetoothSettings()
    }

    func requestInputMonitoringPermission() {
        GoPlayAccessStatus.requestAccess()
        checkPermission()
        if accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            refresh(forceResetDraft: true)
        } else {
            statusBanner = "若系统未弹出授权框，请点击“系统设置”手动将 HUAWEI GoPlay 添加并启用。"
        }
    }

    func openInputMonitoringSettings() {
        hasOpenedPermissionSettings = true
        GoPlayAccessStatus.openInputMonitoringSettings()
    }

    func requestAndOpenInputMonitoringSettings() {
        GoPlayAccessStatus.requestAccess()
        checkPermission()
        if accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            errorMessage = nil
            refresh(forceResetDraft: true)
            return
        }
        hasOpenedPermissionSettings = true
        GoPlayAccessStatus.openInputMonitoringSettings()
    }

    func recheckPermissionFromOnboarding() {
        checkPermission()
        if accessStatus.isGranted {
            showPermissionOnboarding = false
            hasOpenedPermissionSettings = false
            hasStaleInputMonitoringEntry = false
            errorMessage = nil
            statusBanner = "输入监控权限已就绪，正在读取鼠标配置..."
            refresh(forceResetDraft: true)
        } else {
            statusBanner = "尚未检测到权限生效；若已在系统设置中勾选，可点击“重新打开应用以生效”。"
        }
    }

    func dismissPermissionOnboarding() {
        hasDismissedPermissionOnboarding = true
        showPermissionOnboarding = false
        if canAttemptDeviceCommunication {
            refresh(forceResetDraft: true)
        }
    }

    func reopenPermissionOnboarding() {
        checkPermission()
        showSettingsPopover = false
        showPermissionOnboarding = true
    }

    func relaunchApp() {
        guard Bundle.main.bundlePath.hasSuffix(".app") else {
            recheckPermissionFromOnboarding()
            return
        }
        let appURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, error in
            if error == nil {
                Task { @MainActor in
                    NSApp.terminate(nil)
                }
            }
        }
    }
}
