import AppKit
import GoPlayCore
import SwiftUI

struct SettingsPopoverView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("设置与设备信息")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(GoPlayTheme.textPrimary)

            VStack(alignment: .leading, spacing: 6) {
                Text("鼠标外观配色")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textSecondary)
                Picker("鼠标外观", selection: $viewModel.mouseFinish) {
                    ForEach(MouseFinish.allCases) { finish in
                        Text(finish.displayName).tag(finish)
                    }
                }
                .labelsHidden()
                .frame(width: 220)
            }

            Divider()

            if let snap = viewModel.snapshot {
                VStack(alignment: .leading, spacing: 4) {
                    Text("型号：\(snap.modelDisplayName)")
                    Text("固件：\(snap.firmwareVersion)")
                    Text("连接：\(snap.device.product.modeName)")
                    Text("电量：\(snap.battery.percentage)%（\(snap.battery.stateDescription)）")
                }
                .font(.system(size: 12))
                .foregroundStyle(GoPlayTheme.textPrimary)
            } else {
                Text("当前未检测到唤醒的鼠标设备")
                    .font(.system(size: 12))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    let inputStatusText = viewModel.hasStaleInputMonitoringEntry
                        ? "旧签名需更新"
                        : (viewModel.accessStatus.isGranted ? "已授权" : viewModel.accessStatus.rawValue)
                    Text("输入监控权限：\(inputStatusText)")
                        .font(.system(size: 12))
                        .foregroundStyle((viewModel.accessStatus.isGranted && !viewModel.hasStaleInputMonitoringEntry) ? .green : .orange)
                    Spacer()
                    if !viewModel.accessStatus.isGranted || viewModel.hasStaleInputMonitoringEntry {
                        Button(viewModel.hasStaleInputMonitoringEntry ? "更新指引" : "权限引导") {
                            viewModel.reopenPermissionOnboarding()
                        }
                        .controlSize(.small)

                        Button("系统设置") {
                            viewModel.openInputMonitoringSettings()
                        }
                        .controlSize(.small)
                    }
                }

                HStack(spacing: 8) {
                    Text("蓝牙访问权限：\(bluetoothPermissionLabel)")
                        .font(.system(size: 12))
                        .foregroundStyle(viewModel.bluetoothAccessStatus.isAllowed ? .green : (viewModel.bluetoothAccessStatus.isDeniedOrRestricted ? .orange : GoPlayTheme.textSecondary))
                    Spacer()
                    if viewModel.bluetoothAccessStatus.isDeniedOrRestricted {
                        Button("蓝牙设置") {
                            viewModel.openBluetoothSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            DisclosureGroup("原始设备报文诊断", isExpanded: $viewModel.showDiagnostics) {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView {
                        Text(viewModel.diagnosticsSummary())
                            .font(.system(size: 10.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 120)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(GoPlayTheme.softGrayPill))

                    HStack {
                        Spacer()
                        Button(viewModel.copiedDiagnostics ? "已复制" : "复制报文") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(viewModel.diagnosticsSummary(), forType: .string)
                            viewModel.copiedDiagnostics = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                viewModel.copiedDiagnostics = false
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.top, 6)
            }
            .font(.system(size: 12, weight: .semibold))
        }
        .padding(16)
        .frame(width: 340)
    }

    private var bluetoothPermissionLabel: String {
        switch viewModel.bluetoothAccessStatus {
        case .allowed: return "已授权"
        case .denied: return "已拒绝"
        case .restricted: return "受限制"
        case .notDetermined: return "未请求"
        }
    }
}
