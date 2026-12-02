import AppKit
import GoPlayCore
import SwiftUI

struct DashboardView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        Group {
            switch viewModel.currentScreen {
            case .home:
                HomeView(viewModel: viewModel)
            case .detail:
                detailView
            }
        }
        .background(Color.white)
        .overlay {
            if viewModel.showMacroEditor {
                MacroEditorOverlayView(viewModel: viewModel)
            }
        }
        .overlay {
            if viewModel.showPermissionOnboarding {
                OnboardingPermissionView(viewModel: viewModel)
            }
        }
    }

    // MARK: - Detail Screen

    private var detailView: some View {
        VStack(spacing: 0) {
            detailTopHeader
            Divider().overlay(GoPlayTheme.borderGray)

            HStack(spacing: 0) {
                leftIconRail
                floatingControlCard
                    .padding(.vertical, 24)
                    .padding(.leading, 8)
                rightVisualCanvas
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .background(Color.white)
    }

    private var detailTopHeader: some View {
        HStack(spacing: 12) {
            Button {
                viewModel.currentScreen = .home
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("返回设备主页")

            Text(viewModel.activeModelTitle)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(GoPlayTheme.textPrimary)

            Spacer()

            ProfileSelectorButton(
                viewModel: viewModel,
                isPresented: $viewModel.showDetailProfilePopover,
                compact: true
            )

            Button {
                viewModel.refresh(forceResetDraft: true)
            } label: {
                Group {
                    if viewModel.isLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .regular))
                    }
                }
                .foregroundStyle(GoPlayTheme.textPrimary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isLoading || viewModel.isSaving)
            .help("刷新鼠标状态")

            Rectangle()
                .fill(GoPlayTheme.borderGray)
                .frame(width: 1, height: 18)

            Button {
                viewModel.showSettingsPopover.toggle()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $viewModel.showSettingsPopover, arrowEdge: .bottom) {
                SettingsPopoverView(viewModel: viewModel)
            }
            .help("设备信息、外观配色与设备诊断")
        }
        .padding(.horizontal, 20)
        .frame(height: 54)
        .background(Color.white)
    }

    private var leftIconRail: some View {
        VStack(spacing: 16) {
            Spacer()

            railButton(
                symbol: "slider.horizontal.3",
                active: viewModel.detailSection == .performance,
                tooltip: "性能设置"
            ) {
                viewModel.detailSection = .performance
            }

            railButton(
                symbol: "computermouse",
                active: viewModel.detailSection == .keyAssignment,
                tooltip: "按键分配"
            ) {
                viewModel.detailSection = .keyAssignment
            }

            Spacer()
        }
        .frame(width: 72)
    }

    private func railButton(symbol: String, active: Bool, tooltip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(active ? Color.white : GoPlayTheme.textPrimary)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(active ? GoPlayTheme.huaweiBlue : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }

    // MARK: - Left-Center Floating Control Card

    private var floatingControlCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch viewModel.detailSection {
            case .performance:
                PerformanceControlCardView(viewModel: viewModel)
            case .keyAssignment:
                keyAssignmentCardContent
            }
        }
        .frame(width: 348)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.09), radius: 22, x: 0, y: 6)
        )
    }

    private var keyAssignmentCardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("按键分配")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Text("可将键盘、系统、连续性指令分配至鼠标按键")
                    .font(.system(size: 12))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)

            HStack(spacing: 28) {
                UnderlineTabButton(title: "键盘", active: viewModel.keyAssignTab == .keyboard) {
                    viewModel.keyAssignTab = .keyboard
                }
                UnderlineTabButton(title: "系统", active: viewModel.keyAssignTab == .system) {
                    viewModel.keyAssignTab = .system
                }
                UnderlineTabButton(title: "宏", active: viewModel.keyAssignTab == .macro) {
                    viewModel.keyAssignTab = .macro
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)

            Divider().overlay(GoPlayTheme.borderGray)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch viewModel.keyAssignTab {
                    case .keyboard:
                        KeyKeyboardTabView(viewModel: viewModel)
                    case .system:
                        KeySystemTabView(viewModel: viewModel)
                    case .macro:
                        KeyMacroTabView(viewModel: viewModel)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
        }
    }

    // MARK: - Right Visual Canvas

    private var rightVisualCanvas: some View {
        ZStack {
            Color.white

            if let draft = viewModel.draftProfile {
                switch viewModel.detailSection {
                case .performance:
                    PerformanceVisualCanvasView(viewModel: viewModel, draft: draft)
                case .keyAssignment:
                    KeyAssignVisualCanvasView(viewModel: viewModel)
                }
            } else {
                VStack(spacing: 12) {
                    if let mouseImg = ResourceLoader.swiftUIImage(named: viewModel.effectiveFinish.imageName) {
                        mouseImg
                            .resizable()
                            .scaledToFit()
                            .frame(width: 240, height: 240)
                            .opacity(0.45)
                    }
                    Text(viewModel.isLoading ? "正在读取鼠标数据..." : "请先连接鼠标并完成刷新")
                        .font(.system(size: 14))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                }
            }

            VStack {
                if let err = viewModel.errorMessage {
                    ToastPillView(
                        text: err,
                        isError: true,
                        onRetry: { viewModel.retrySync() },
                        onDismiss: { viewModel.errorMessage = nil }
                    )
                    .padding(.top, 14)
                } else if let banner = viewModel.statusBanner {
                    ToastPillView(
                        text: banner,
                        isError: false,
                        onDismiss: { viewModel.statusBanner = nil }
                    )
                    .padding(.top, 14)
                }
                Spacer()
                HStack(spacing: 14) {
                    Spacer()
                    if viewModel.isSaving || viewModel.isSyncingProfile {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("正在同步到鼠标...")
                                .font(.system(size: 11.5))
                                .foregroundStyle(GoPlayTheme.textSecondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(GoPlayTheme.softGrayPill))
                    } else if viewModel.showSyncedBadge {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.green)
                            Text("已同步")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(GoPlayTheme.textSecondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color(red: 240 / 255, green: 252 / 255, blue: 245 / 255)))
                    }

                    bottomRightStatusIcons
                }
                .padding(.trailing, 24)
                .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var bottomRightStatusIcons: some View {
        HStack(spacing: 8) {
            if let snap = viewModel.snapshot {
                ConnectionModeIconView(product: snap.device.product)

                HStack(spacing: 4) {
                    Image(systemName: goPlayBatteryIconName(for: snap.battery))
                        .font(.system(size: 16))
                        .foregroundStyle(snap.battery.isCharging ? GoPlayTheme.onlineGreen : GoPlayTheme.textPrimary)
                    Text("\(snap.battery.percentage)%")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                        .monospacedDigit()
                }
                .help("电量：\(snap.battery.percentage)%（\(snap.battery.stateDescription)）")
            }
        }
    }
}
