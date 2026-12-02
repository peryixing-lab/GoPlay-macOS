import AppKit
import GoPlayCore
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: MouseViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let snap = viewModel.snapshot {
            Text("\(snap.modelDisplayName) · \(snap.device.product.shortModeName)")
            Text("电量：\(snap.battery.percentage)%（\(snap.battery.stateDescription)）")
            Text("固件：\(snap.firmwareVersion) · \(viewModel.activeProfileDisplayName)")
            Divider()

            Menu("配置：\(viewModel.activeProfileDisplayName)") {
                ForEach(viewModel.savedProfiles) { profile in
                    let isCurrent = (viewModel.selectedProfile?.id == profile.id)
                    let prefix = isCurrent ? "✓ " : "    "
                    Button("\(prefix)\(profile.name)") {
                        viewModel.selectProfile(profile)
                    }
                    .disabled(viewModel.isSaving || viewModel.isLoading)
                }
            }

            Divider()

            Text("DPI 档位")
            ForEach(0..<GoPlayConstants.dpiStageCount, id: \.self) { idx in
                let stage = snap.profile.dpiStages[idx]
                if stage.enabled {
                    let prefix = (idx == snap.profile.activeDpiStage) ? "✓ " : "    "
                    let dpiText = stage.xyIndependent ? "\(stage.dpiX)/\(stage.dpiY)" : "\(stage.dpiX)"
                    Button("\(prefix)档位 \(idx + 1)：\(dpiText) DPI") {
                        viewModel.quickSetActiveDPIStage(idx)
                    }
                    .disabled(viewModel.isSaving)
                }
            }

            Divider()
            Menu("回报率：\(snap.profile.pollingRate.label)") {
                let rates = GoPlayPollingRate.supportedRates(mode: snap.device.product.connectionMode, current: snap.profile.pollingRate)
                ForEach(rates) { rate in
                    let prefix = (rate == snap.profile.pollingRate) ? "✓ " : "    "
                    Button("\(prefix)\(rate.label)") {
                        viewModel.quickSetPollingRate(rate)
                    }
                    .disabled(viewModel.isSaving)
                }
            }
        } else {
            if viewModel.hasStaleInputMonitoringEntry {
                Text("“输入监控”旧签名授权需更新")
            } else if viewModel.bluetoothAccessStatus.isDeniedOrRestricted && !viewModel.accessStatus.isGranted {
                Text("需要“输入监控”或“蓝牙”权限")
            } else if !viewModel.accessStatus.isGranted && !GoPlayHIDClient.enumerateDevices().isEmpty {
                Text("需要“输入监控”权限")
            } else {
                Text("未检测到唤醒的华为鼠标")
            }
            if let err = viewModel.errorMessage {
                Text(err)
            }
        }

        Divider()

        Button("刷新状态") {
            viewModel.refresh(forceResetDraft: false)
        }
        .disabled(viewModel.isLoading || viewModel.isSaving)

        Button("打开设置窗口") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }

        Divider()

        Button("退出 HUAWEI GoPlay") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
