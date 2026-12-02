import AppKit
import GoPlayCore
import SwiftUI

struct OnboardingPermissionView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    if let icon = ResourceLoader.swiftUIImage(named: "app_icon") {
                        icon
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                    } else {
                        Image(systemName: "computermouse.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(GoPlayTheme.huaweiBlue)
                            .frame(width: 52, height: 52)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.hasStaleInputMonitoringEntry ? "更新「输入监控」授权" : "开启「输入监控」权限")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                        Text(viewModel.hasStaleInputMonitoringEntry
                             ? "检测到旧版签名授权已失效，按下方步骤重新添加一次后，后续更新将持久保留"
                             : "通过 USB 有线或星闪接收器连接华为星跃鼠标需要此系统授权")
                            .font(.system(size: 12.5))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                    }

                    Spacer()
                }

                Text(viewModel.hasStaleInputMonitoringEntry
                     ? "旧版应用使用临时签名（Ad-hoc），每次重新安装都会改变签名指纹导致 macOS 撤销权限。当前版本已改用持久化本地签名：请先移除旧条目并重新添加一次，此后覆盖更新将不再失效。"
                     : "由于华为星跃接收器及有线接口包含键盘控制 HID 集合，macOS 要求应用获得“输入监控”权限后才能通过 USB 通道读写配置；纯蓝牙模式仅需“蓝牙”权限即可直接连接。本应用仅与您的华为鼠标本地通信，不收集或上传任何键盘输入内容。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)
                    .lineSpacing(3)

                VStack(alignment: .leading, spacing: 12) {
                    stepRow(
                        number: "1",
                        title: "点击下方“前往系统设置”",
                        detail: "系统会自动打开“隐私与安全性 -> 输入监控”页面。"
                    )
                    stepRow(
                        number: "2",
                        title: viewModel.hasStaleInputMonitoringEntry ? "移除旧条目并重新添加 HUAWEI GoPlay" : "开启 HUAWEI GoPlay 权限开关",
                        detail: viewModel.hasStaleInputMonitoringEntry
                            ? "选中列表中的 HUAWEI GoPlay 点击左下角“-”移除，再点击“+”重新选择 /Applications/HUAWEI GoPlay.app 并开启开关。"
                            : "若列表中尚未出现本应用，可点击左下角“+”将 HUAWEI GoPlay 添加并开启。"
                    )
                    stepRow(
                        number: "3",
                        title: "返回本应用自动连接",
                        detail: "macOS 权限授权后若尚未立即生效，可按提示点击“重新打开应用以生效”。"
                    )
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(GoPlayTheme.softGrayPill)
                )

                HStack(spacing: 8) {
                    Circle()
                        .fill((viewModel.accessStatus.isGranted && !viewModel.hasStaleInputMonitoringEntry) ? GoPlayTheme.onlineGreen : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(statusText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle((viewModel.accessStatus.isGranted && !viewModel.hasStaleInputMonitoringEntry) ? GoPlayTheme.textPrimary : Color.orange)
                    Spacer()
                }

                if let banner = viewModel.statusBanner {
                    Text(banner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(GoPlayTheme.huaweiBlue)
                }

                HStack(spacing: 10) {
                    Button("稍后设置") {
                        viewModel.dismissPermissionOnboarding()
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button("重新检测") {
                        viewModel.recheckPermissionFromOnboarding()
                    }
                    .buttonStyle(.bordered)

                    if (viewModel.hasOpenedPermissionSettings || viewModel.hasStaleInputMonitoringEntry) && (!viewModel.accessStatus.isGranted || viewModel.hasStaleInputMonitoringEntry) && Bundle.main.bundlePath.hasSuffix(".app") {
                        Button("重新打开应用以生效") {
                            viewModel.relaunchApp()
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        viewModel.requestAndOpenInputMonitoringSettings()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 12))
                            Text("前往系统设置")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(GoPlayTheme.huaweiBlue)
                }
            }
            .padding(24)
            .frame(width: 520)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.22), radius: 30, y: 12)
            )
        }
    }

    private var statusText: String {
        if viewModel.hasStaleInputMonitoringEntry {
            return "当前权限状态：旧签名记录已失效（需先“-”移除再“+”重新添加）"
        }
        switch viewModel.accessStatus {
        case .granted:
            return "当前权限状态：已授权"
        case .denied:
            return "当前权限状态：未允许（请在系统设置中勾选开启）"
        case .unknown:
            return "当前权限状态：等待首次授权"
        }
    }

    private func stepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(GoPlayTheme.huaweiBlue))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }
        }
    }
}
