import GoPlayCore
import SwiftUI

struct HomeView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer()
                deviceCard
                if viewModel.errorMessage != nil
                    || viewModel.hasStaleInputMonitoringEntry
                    || (!viewModel.accessStatus.isGranted && viewModel.snapshot == nil && !GoPlayHIDClient.enumerateDevices().isEmpty)
                    || (viewModel.bluetoothAccessStatus.isDeniedOrRestricted && viewModel.snapshot == nil) {
                    statusNoticeStrip
                } else if let banner = viewModel.statusBanner {
                    homeBannerStrip(text: banner)
                }
                Spacer()
            }
            .padding(24)
        }
    }

    private var deviceCard: some View {
        VStack(spacing: 0) {
            // Top title with green connected dot (Screenshot 1)
            HStack(spacing: 8) {
                Circle()
                    .fill(viewModel.snapshot?.isAwake == true ? GoPlayTheme.onlineGreen : Color.gray.opacity(0.45))
                    .frame(width: 9, height: 9)
                Text(viewModel.activeModelTitle)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.top, 26)
            .padding(.horizontal, 18)

            // Centered battery + dongle/USB status icons
            HStack(spacing: 10) {
                if let snap = viewModel.snapshot {
                    HStack(spacing: 4) {
                        Image(systemName: batteryIconName(for: snap.battery))
                            .font(.system(size: 16))
                            .foregroundStyle(snap.battery.isCharging ? GoPlayTheme.onlineGreen : GoPlayTheme.textPrimary)
                        Text("\(snap.battery.percentage)%")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                            .monospacedDigit()
                    }
                    .help("电池电量：\(snap.battery.percentage)%（\(snap.battery.stateDescription)）")

                    if snap.device.product.isBluetooth {
                        if let bleImg = ResourceLoader.swiftUIImage(named: "bluetooth_ico") {
                            bleImg
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: 18)
                                .help(snap.device.product.modeName)
                        } else {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 14))
                                .foregroundStyle(GoPlayTheme.huaweiBlue)
                                .help(snap.device.product.modeName)
                        }
                    } else if snap.device.product.isDongle, let dongleImg = ResourceLoader.swiftUIImage(named: "dongle_ico") {
                        dongleImg
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .help(snap.device.product.modeName)
                    } else {
                        Image(systemName: "cable.connector")
                            .font(.system(size: 14))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                            .help(snap.device.product.modeName)
                    }
                } else {
                    Image(systemName: "battery.0")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.gray.opacity(0.6))
                    if let dongleImg = ResourceLoader.swiftUIImage(named: "dongle_ico") {
                        dongleImg
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .opacity(0.45)
                    }
                }
            }
            .padding(.top, 14)

            // Official Mouse top-down PNG — click to enter Detail View
            Button {
                viewModel.currentScreen = .detail
            } label: {
                Group {
                    if let mouseImg = ResourceLoader.swiftUIImage(named: viewModel.effectiveFinish.imageName) {
                        mouseImg
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image(systemName: "computermouse.fill")
                            .resizable()
                            .scaledToFit()
                            .padding(40)
                            .foregroundStyle(GoPlayTheme.textSecondary)
                    }
                }
                .frame(width: 224, height: 238)
                .scaleEffect(viewModel.hoveringHomeCard ? 1.025 : 1.0)
                .animation(.easeOut(duration: 0.16), value: viewModel.hoveringHomeCard)
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                viewModel.hoveringHomeCard = hovering
            }
            .padding(.top, 10)
            .help("点击进入鼠标性能与按键设置")

            Spacer()

            // Bottom Profile Selector Pill (Screenshot 1)
            ProfileSelectorButton(
                viewModel: viewModel,
                isPresented: $viewModel.showHomeProfilePopover,
                compact: false
            )
            .padding(.bottom, 26)
        }
        .frame(width: 318, height: 446)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(viewModel.hoveringHomeCard ? 0.15 : 0.10), radius: 28, x: 0, y: 10)
        )
    }

    private var statusNoticeStrip: some View {
        HStack(spacing: 10) {
            Image(systemName: viewModel.needsInputMonitoringAttention ? "lock.shield.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
            Text(viewModel.errorMessage ?? "需要 macOS“输入监控”权限以通过 USB / 星闪接收器连接鼠标")
                .font(.system(size: 12))
                .foregroundStyle(GoPlayTheme.textSecondary)
                .lineLimit(2)

            if viewModel.needsInputMonitoringAttention {
                Button(viewModel.hasStaleInputMonitoringEntry ? "更新授权..." : "权限引导...") {
                    viewModel.reopenPermissionOnboarding()
                }
                .buttonStyle(.borderedProminent)
                .tint(GoPlayTheme.huaweiBlue)
                .controlSize(.small)

                Button("系统设置") {
                    viewModel.openInputMonitoringSettings()
                }
                .controlSize(.small)
            }

            if viewModel.bluetoothAccessStatus.isDeniedOrRestricted {
                Button("蓝牙设置") {
                    viewModel.openBluetoothSettings()
                }
                .controlSize(.small)
            }

            Button("刷新") {
                viewModel.refresh(forceResetDraft: true)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 255 / 255, green: 248 / 255, blue: 235 / 255))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
        .frame(maxWidth: 560)
    }

    private func homeBannerStrip(text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(GoPlayTheme.textPrimary)
            Button {
                viewModel.statusBanner = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color(red: 240 / 255, green: 252 / 255, blue: 245 / 255))
                .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
        )
    }

    private func batteryIconName(for battery: GoPlayBatteryInfo) -> String {
        if battery.isCharging { return "battery.100.bolt" }
        switch battery.percentage {
        case 80...100: return "battery.100"
        case 55..<80: return "battery.75"
        case 30..<55: return "battery.50"
        case 15..<30: return "battery.25"
        default: return "battery.0"
        }
    }
}
