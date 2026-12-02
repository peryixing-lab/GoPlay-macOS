import AppKit
import GoPlayCore
import SwiftUI
import UniformTypeIdentifiers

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

    // MARK: - Detail Screen (Screenshots 2-7)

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

            // Profile selector pill (Screenshot 2)
            ProfileSelectorButton(
                viewModel: viewModel,
                isPresented: $viewModel.showDetailProfilePopover,
                compact: true
            )

            // Refresh icon button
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

            // Settings & diagnostics popover button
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
                settingsPopoverContent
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
                performanceCardContent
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

    // MARK: Performance Card

    private var performanceCardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("性能")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Text("可设置鼠标的移动/切换速率、回报率、静默高度")
                    .font(.system(size: 12))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)

            // Underline tabs (Screenshot 2)
            HStack(spacing: 26) {
                underlineTab(title: "移动速率", active: viewModel.performanceTab == .dpi) {
                    viewModel.performanceTab = .dpi
                }
                underlineTab(title: "回报率", active: viewModel.performanceTab == .pollingRate) {
                    viewModel.performanceTab = .pollingRate
                }
                underlineTab(title: "静默高度", active: viewModel.performanceTab == .lod) {
                    viewModel.performanceTab = .lod
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)

            Divider().overlay(GoPlayTheme.borderGray)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let draft = viewModel.draftProfile {
                        switch viewModel.performanceTab {
                        case .dpi:
                            dpiCardTab(draft: draft)
                        case .pollingRate:
                            pollingRateCardTab(draft: draft)
                        case .lod:
                            lodCardTab(draft: draft)
                        }
                    } else {
                        cardEmptyState
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
        }
    }

    private func dpiCardTab(draft: GoPlayProfile) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // 当前速率
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text("当前速率")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(GoPlayTheme.textPrimary)
                    Spacer()
                }
                HStack(spacing: 5) {
                    Text("使用DPI切换按键在不同档位间切换")
                        .font(.system(size: 11.5))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                    Button {
                        viewModel.showDpiInfoPopover.toggle()
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $viewModel.showDpiInfoPopover, arrowEdge: .bottom) {
                        Text("点击下方“所有档位速率”中的档位可调节参数；通过此下拉框可直接选择鼠标当前激活的 DPI 档位。")
                            .font(.system(size: 12))
                            .padding(12)
                            .frame(width: 240)
                    }
                }

                // Active DPI dropdown pill (Screenshot 3)
                Button {
                    viewModel.showActiveDpiPopover.toggle()
                } label: {
                    let active = draft.activeDpiStage
                    HStack(spacing: 8) {
                        stageIndicatorDot(stageIndex: active, enabled: true, size: 7)
                        Text("档位\(active + 1)")
                            .font(.system(size: 13))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                        Spacer()
                        Image(systemName: "arrowtriangle.down.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(GoPlayTheme.softGrayPill))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $viewModel.showActiveDpiPopover, arrowEdge: .bottom) {
                    VStack(spacing: 4) {
                        ForEach(0..<GoPlayConstants.dpiStageCount, id: \.self) { idx in
                            let stage = draft.dpiStages[idx]
                            let isCurrent = (idx == draft.activeDpiStage)
                            let label = stage.enabled ? "档位\(idx + 1) (\(stage.dpiX))" : "档位\(idx + 1) (停用)"
                            Button {
                                viewModel.mutateDraft { profile in
                                    if !profile.dpiStages[idx].enabled {
                                        profile.dpiStages[idx].enabled = true
                                    }
                                    profile.activeDpiStage = idx
                                }
                                viewModel.selectedDpiStageIndex = idx
                                viewModel.showActiveDpiPopover = false
                            } label: {
                                HStack(spacing: 8) {
                                    stageIndicatorDot(stageIndex: idx, enabled: stage.enabled, size: 7)
                                    Text(label)
                                        .font(.system(size: 13, weight: isCurrent ? .medium : .regular))
                                        .foregroundStyle(GoPlayTheme.textPrimary)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isCurrent ? GoPlayTheme.softBluePill : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .frame(width: 196)
                    .background(Color.white)
                }
            }

            // 所有档位速率 (Screenshots 2 & 4)
            VStack(alignment: .leading, spacing: 10) {
                Text("所有档位速率")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)

                let enabledCount = draft.dpiStages.filter(\.enabled).count

                ForEach(0..<GoPlayConstants.dpiStageCount, id: \.self) { idx in
                    let stage = draft.dpiStages[idx]
                    let isSelected = (viewModel.selectedDpiStageIndex == idx)

                    HStack(spacing: 8) {
                        stageIndicatorDot(stageIndex: idx, enabled: stage.enabled, size: 7)

                        Text("档位\(idx + 1)")
                            .font(.system(size: 13))
                            .foregroundStyle(stage.enabled ? GoPlayTheme.textPrimary : GoPlayTheme.textSecondary)
                            .frame(width: 36, alignment: .leading)

                        Button {
                            viewModel.selectedDpiStageIndex = idx
                        } label: {
                            HStack {
                                if stage.enabled {
                                    Text(stage.xyIndependent ? "\(stage.dpiX) / \(stage.dpiY)" : "\(stage.dpiX)")
                                        .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                                        .foregroundStyle(GoPlayTheme.textPrimary)
                                        .monospacedDigit()
                                } else {
                                    Text("已停用")
                                        .font(.system(size: 12))
                                        .foregroundStyle(GoPlayTheme.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(isSelected ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
                            )
                        }
                        .buttonStyle(.plain)

                        // Three-dot menu matching Screenshot 2
                        Menu {
                            Button("设为当前档位") {
                                viewModel.mutateDraft { profile in
                                    if !profile.dpiStages[idx].enabled {
                                        profile.dpiStages[idx].enabled = true
                                    }
                                    profile.activeDpiStage = idx
                                }
                                viewModel.selectedDpiStageIndex = idx
                            }
                            Button(stage.enabled ? "停用此档位" : "启用此档位") {
                                viewModel.mutateDraft { profile in
                                    if stage.enabled && profile.dpiStages.filter(\.enabled).count <= 1 {
                                        return
                                    }
                                    profile.dpiStages[idx].enabled.toggle()
                                    if !profile.dpiStages[idx].enabled && profile.activeDpiStage == idx,
                                       let fallback = profile.dpiStages.firstIndex(where: { $0.enabled }) {
                                        profile.activeDpiStage = fallback
                                    }
                                }
                            }
                            .disabled(stage.enabled && enabledCount <= 1)

                            Button(stage.xyIndependent ? "关闭 X/Y 轴独立" : "开启 X/Y 轴独立") {
                                viewModel.mutateDraft { profile in
                                    profile.dpiStages[idx].xyIndependent.toggle()
                                    if !profile.dpiStages[idx].xyIndependent {
                                        profile.dpiStages[idx].dpiY = profile.dpiStages[idx].dpiX
                                    }
                                }
                                viewModel.selectedDpiStageIndex = idx
                            }
                            .disabled(!stage.enabled)
                        } label: {
                            Image(systemName: "ellipsis")
                                .rotationEffect(.degrees(90))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(GoPlayTheme.textPrimary)
                                .frame(width: 24, height: 28)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }

            // 切换速率 (DPI Sniper, Screenshot 4)
            VStack(alignment: .leading, spacing: 6) {
                Text("切换速率")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Text("按住快速锁定一个DPI")
                    .font(.system(size: 11.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)

                HStack {
                    Stepper(value: Binding(
                        get: { draft.sniperDpi },
                        set: { newVal in
                            viewModel.mutateDraft(immediate: false) { $0.sniperDpi = GoPlayDPIStage.clampAndRoundDPI(newVal) }
                        }
                    ), in: GoPlayConstants.minDPI...GoPlayConstants.maxDPI, step: GoPlayConstants.dpiStep) {
                        Text("\(draft.sniperDpi)")
                            .font(.system(size: 13))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                            .monospacedDigit()
                    }
                    .labelsHidden()

                    Text("\(draft.sniperDpi)")
                        .font(.system(size: 13))
                        .foregroundStyle(GoPlayTheme.textPrimary)
                        .monospacedDigit()

                    Spacer()

                    Button {
                        viewModel.showSniperKeyPopover.toggle()
                    } label: {
                        let keyTitle = viewModel.sniperKeyOptions.first(where: { $0.index == draft.sniperKeyIndex })?.label ?? "无"
                        HStack(spacing: 6) {
                            Text(keyTitle)
                                .font(.system(size: 13))
                                .foregroundStyle(GoPlayTheme.textPrimary)
                            Image(systemName: "arrowtriangle.down.fill")
                                .font(.system(size: 8))
                                .foregroundStyle(GoPlayTheme.textSecondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .popover(isPresented: $viewModel.showSniperKeyPopover, arrowEdge: .bottom) {
                        VStack(spacing: 4) {
                            ForEach(viewModel.sniperKeyOptions, id: \.index) { opt in
                                let isCurrent = (draft.sniperKeyIndex == opt.index)
                                Button {
                                    viewModel.mutateDraft { $0.sniperKeyIndex = opt.index }
                                    viewModel.showSniperKeyPopover = false
                                } label: {
                                    HStack {
                                        Text(opt.label)
                                            .font(.system(size: 13, weight: isCurrent ? .medium : .regular))
                                            .foregroundStyle(GoPlayTheme.textPrimary)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isCurrent ? GoPlayTheme.softBluePill : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                        .frame(width: 130)
                        .background(Color.white)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(GoPlayTheme.softGrayPill))
            }
        }
    }

    private func pollingRateCardTab(draft: GoPlayProfile) -> some View {
        let mode = viewModel.snapshot?.device.product.connectionMode ?? .dongle
        let rates = GoPlayPollingRate.supportedRates(mode: mode, current: draft.pollingRate)
        return VStack(alignment: .leading, spacing: 10) {
            Text("回报率（每秒）")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GoPlayTheme.textPrimary)

            if mode == .dongle {
                Text("接收器模式下回报率超1000时，建议使用随附适配器")
                    .font(.system(size: 11.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            } else if mode == .bluetooth {
                Text("蓝牙连接模式下硬件以 BLE 标准回报率（约 125 Hz）运行；高回报率需切换至星闪接收器或 USB 有线模式。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }

            ForEach(rates) { rate in
                let isSelected = (draft.pollingRate == rate)
                Button {
                    viewModel.mutateDraft { $0.pollingRate = rate }
                } label: {
                    HStack {
                        Text("\(rate.hz) Hz")
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(GoPlayTheme.huaweiBlue)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isSelected ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func lodCardTab(draft: GoPlayProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("智能追踪（静默高度）")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GoPlayTheme.textPrimary)
            Text("根据你的喜好设置抬起鼠标后的传感响应高度")
                .font(.system(size: 11.5))
                .foregroundStyle(GoPlayTheme.textSecondary)

            ForEach(GoPlayLOD.allCases) { lod in
                let isSelected = (draft.lod == lod)
                Button {
                    viewModel.mutateDraft { $0.lod = lod }
                } label: {
                    HStack {
                        Text(lod.displayName)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(GoPlayTheme.huaweiBlue)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isSelected ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Key Assignment Card (Screenshots 5-7)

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
                underlineTab(title: "键盘", active: viewModel.keyAssignTab == .keyboard) {
                    viewModel.keyAssignTab = .keyboard
                }
                underlineTab(title: "系统", active: viewModel.keyAssignTab == .system) {
                    viewModel.keyAssignTab = .system
                }
                underlineTab(title: "宏", active: viewModel.keyAssignTab == .macro) {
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

    private var cardEmptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(viewModel.errorMessage ?? "当前未连接鼠标，请通过 USB 有线、星闪接收器或系统蓝牙配对连接华为星跃鼠标。")
                .font(.system(size: 13))
                .foregroundStyle(GoPlayTheme.textSecondary)
            HStack(spacing: 8) {
                if viewModel.needsInputMonitoringAttention {
                    Button(viewModel.hasStaleInputMonitoringEntry ? "更新授权..." : "权限引导...") {
                        viewModel.reopenPermissionOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(GoPlayTheme.huaweiBlue)
                    Button("系统设置") {
                        viewModel.openInputMonitoringSettings()
                    }
                }
                if viewModel.bluetoothAccessStatus.isDeniedOrRestricted {
                    Button("蓝牙设置") {
                        viewModel.openBluetoothSettings()
                    }
                }
                Button("刷新") {
                    viewModel.refresh(forceResetDraft: true)
                }
            }
        }
        .padding(.top, 12)
    }

    // MARK: - Right Visual Canvas

    private var rightVisualCanvas: some View {
        ZStack {
            Color.white

            if let draft = viewModel.draftProfile {
                switch viewModel.detailSection {
                case .performance:
                    rightPerformanceCanvas(draft: draft)
                case .keyAssignment:
                    rightKeyAssignCanvas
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

            // Bottom-left / Bottom-center toast & bottom-right apply + status cluster
            VStack {
                if let err = viewModel.errorMessage {
                    toastPill(text: err, isError: true)
                        .padding(.top, 14)
                } else if let banner = viewModel.statusBanner {
                    toastPill(text: banner, isError: false)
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

    private func rightPerformanceCanvas(draft: GoPlayProfile) -> some View {
        VStack(spacing: 26) {
            switch viewModel.performanceTab {
            case .dpi:
                let idx = min(max(0, viewModel.selectedDpiStageIndex), GoPlayConstants.dpiStageCount - 1)
                let stage = draft.dpiStages[idx]

                Text("移动速率")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(GoPlayTheme.textPrimary)

                VStack(spacing: 18) {
                    HStack(spacing: 8) {
                        stageIndicatorDot(stageIndex: idx, enabled: stage.enabled, size: 8)
                        Text("档位\(idx + 1)")
                            .font(.system(size: 15))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                        if idx == draft.activeDpiStage {
                            Text("当前")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(GoPlayTheme.huaweiBlue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(GoPlayTheme.softBluePill))
                        }
                        if stage.xyIndependent {
                            Text("X 轴")
                                .font(.system(size: 12))
                                .foregroundStyle(GoPlayTheme.textSecondary)
                        }
                        Spacer()
                        Text("\(stage.dpiX)")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                            .monospacedDigit()
                    }

                    HuaweiDPISlider(
                        dpi: Binding(
                            get: { stage.dpiX },
                            set: { newVal in
                                viewModel.mutateDraft(immediate: false) { profile in
                                    profile.dpiStages[idx].dpiX = newVal
                                    if !profile.dpiStages[idx].xyIndependent {
                                        profile.dpiStages[idx].dpiY = newVal
                                    }
                                }
                            }
                        ),
                        disabled: !stage.enabled
                    )

                    if stage.xyIndependent {
                        HStack(spacing: 8) {
                            Text("Y 轴")
                                .font(.system(size: 13))
                                .foregroundStyle(GoPlayTheme.textSecondary)
                            Spacer()
                            Text("\(stage.dpiY)")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(GoPlayTheme.textPrimary)
                                .monospacedDigit()
                        }
                        .padding(.top, 4)

                        HuaweiDPISlider(
                            dpi: Binding(
                                get: { stage.dpiY },
                                set: { newVal in
                                    viewModel.mutateDraft(immediate: false) { profile in
                                        profile.dpiStages[idx].dpiY = newVal
                                    }
                                }
                            ),
                            disabled: !stage.enabled
                        )
                    }

                    HStack(spacing: 8) {
                        Button("-50") {
                            viewModel.mutateDraft { profile in
                                let next = GoPlayDPIStage.clampAndRoundDPI(profile.dpiStages[idx].dpiX - 50)
                                profile.dpiStages[idx].dpiX = next
                                if !profile.dpiStages[idx].xyIndependent { profile.dpiStages[idx].dpiY = next }
                            }
                        }
                        .disabled(!stage.enabled)

                        Button("+50") {
                            viewModel.mutateDraft { profile in
                                let next = GoPlayDPIStage.clampAndRoundDPI(profile.dpiStages[idx].dpiX + 50)
                                profile.dpiStages[idx].dpiX = next
                                if !profile.dpiStages[idx].xyIndependent { profile.dpiStages[idx].dpiY = next }
                            }
                        }
                        .disabled(!stage.enabled)

                        Spacer()

                        ForEach([800, 1600, 2200, 3200], id: \.self) { preset in
                            Button("\(preset)") {
                                viewModel.mutateDraft { profile in
                                    if !profile.dpiStages[idx].enabled { profile.dpiStages[idx].enabled = true }
                                    profile.dpiStages[idx].dpiX = preset
                                    if !profile.dpiStages[idx].xyIndependent { profile.dpiStages[idx].dpiY = preset }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: 440)

            case .pollingRate:
                let mode = viewModel.snapshot?.device.product.connectionMode ?? .dongle
                let rates = GoPlayPollingRate.supportedRates(mode: mode, current: draft.pollingRate)

                Text("回报率")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(GoPlayTheme.textPrimary)

                VStack(spacing: 20) {
                    HStack {
                        Text(mode == .bluetooth ? "板载配置档位" : "当前设置")
                            .font(.system(size: 15))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                        Spacer()
                        Text(draft.pollingRate.label)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(GoPlayTheme.huaweiBlue)
                            .monospacedDigit()
                    }

                    if rates.count > 1 {
                        HuaweiSteppedRateSlider(
                            selectedRate: Binding(
                                get: { draft.pollingRate },
                                set: { newRate in
                                    viewModel.mutateDraft(immediate: false) { $0.pollingRate = newRate }
                                }
                            ),
                            supportedRates: rates
                        )
                    } else {
                        HStack(spacing: 10) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(GoPlayTheme.huaweiBlue)
                            Text("蓝牙模式使用 BLE 标准回报率（约 125 Hz）。如需 250～8000 Hz 高回报率，请切换至星闪接收器或 USB 有线连接。")
                                .font(.system(size: 12.5))
                                .foregroundStyle(GoPlayTheme.textSecondary)
                                .lineSpacing(3)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(GoPlayTheme.softGrayPill))
                    }
                }
                .frame(maxWidth: 440)

            case .lod:
                Text("静默高度")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(GoPlayTheme.textPrimary)

                VStack(spacing: 16) {
                    HStack(spacing: 16) {
                        ForEach(GoPlayLOD.allCases) { lod in
                            let selected = (draft.lod == lod)
                            Button {
                                viewModel.mutateDraft { $0.lod = lod }
                            } label: {
                                VStack(spacing: 10) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(selected ? GoPlayTheme.huaweiBlue : GoPlayTheme.dotGray)
                                        .frame(width: 48, height: lodBarHeight(lod))
                                    Text(lod.shortName)
                                        .font(.system(size: 14, weight: selected ? .bold : .regular))
                                        .foregroundStyle(selected ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                                }
                                .frame(width: 110, height: 100, alignment: .bottom)
                                .padding(.bottom, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(selected ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("当前静默高度：\(draft.lod.displayName)")
                        .font(.system(size: 13))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                }
            }
        }
        .padding(.horizontal, 44)
    }

    // Screenshots 5-7: Mouse interactive button overlay
    private var rightKeyAssignCanvas: some View {
        VStack(spacing: 16) {
            ZStack {
                if let mouseImg = ResourceLoader.swiftUIImage(named: viewModel.effectiveFinish.imageName) {
                    mouseImg
                        .resizable()
                        .scaledToFit()
                        .frame(width: 330, height: 330)
                }

                // Target circular rings + button label boxes matching CD28_mousedevice.xml
                mouseButtonCallout(button: .primary, ringOffset: CGSize(width: -42, height: -56), boxOffset: CGSize(width: -134, height: -56))
                mouseButtonCallout(button: .secondary, ringOffset: CGSize(width: 42, height: -56), boxOffset: CGSize(width: 134, height: -56))
                mouseButtonCallout(button: .middle, ringOffset: CGSize(width: 0, height: -56), boxOffset: CGSize(width: 0, height: -138))
                mouseButtonCallout(button: .forward, ringOffset: CGSize(width: -74, height: 4), boxOffset: CGSize(width: -154, height: 4))
                mouseButtonCallout(button: .back, ringOffset: CGSize(width: -74, height: 52), boxOffset: CGSize(width: -154, height: 52))
            }
            .frame(width: 460, height: 390)

            HStack(spacing: 12) {
                Text("点击左侧指令直接分配，或拖拽指令到上方按键框")
                    .font(.system(size: 12.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)

                Button("恢复默认按键") {
                    viewModel.resetKeysToDefault()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled((viewModel.effectiveKeyTable?.isAllDefault ?? true) || viewModel.isSaving)
            }
        }
    }

    private func mouseButtonCallout(button: GoPlayLogicalButton, ringOffset: CGSize, boxOffset: CGSize) -> some View {
        let index = button.rawValue
        let selected = (viewModel.selectedMouseButtonIndex == index)
        let isDropTargeted = (viewModel.dropTargetButtonIndex == index)
        let customized = viewModel.isButtonCustomized(button)
        let assignedLabel = viewModel.keyDisplayLabel(for: button)

        return ZStack {
            Circle()
                .fill(selected || isDropTargeted ? GoPlayTheme.huaweiBlue.opacity(0.9) : Color.black.opacity(0.45))
                .frame(width: 16, height: 16)
                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                .offset(ringOffset)

            Button {
                viewModel.selectedMouseButtonIndex = index
            } label: {
                VStack(spacing: 2) {
                    Text(button.title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(selected || isDropTargeted ? GoPlayTheme.huaweiBlue : GoPlayTheme.textSecondary)
                    Text(assignedLabel)
                        .font(.system(size: 12, weight: (selected || customized || isDropTargeted) ? .semibold : .regular))
                        .foregroundStyle(selected || isDropTargeted ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 6)
                .frame(width: 88, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isDropTargeted ? GoPlayTheme.softBluePill : Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(
                            (selected || isDropTargeted) ? GoPlayTheme.huaweiBlue : (customized ? GoPlayTheme.huaweiBlue.opacity(0.5) : Color.gray.opacity(0.45)),
                            lineWidth: (selected || isDropTargeted) ? 1.8 : 1
                        )
                )
                .shadow(color: Color.black.opacity(selected ? 0.08 : 0.03), radius: 4, y: 1)
            }
            .buttonStyle(.plain)
            .offset(boxOffset)
            .help("\(button.title)：\(viewModel.currentCode(for: button).detailDescription(macros: viewModel.macros))")
            .onDrop(
                of: [UTType.plainText],
                isTargeted: Binding(
                    get: { viewModel.dropTargetButtonIndex == index },
                    set: { targeted in
                        if targeted {
                            viewModel.dropTargetButtonIndex = index
                        } else if viewModel.dropTargetButtonIndex == index {
                            viewModel.dropTargetButtonIndex = nil
                        }
                    }
                )
            ) { providers in
                guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) else {
                    return false
                }
                provider.loadObject(ofClass: NSString.self) { item, _ in
                    guard let str = item as? String else { return }
                    Task { @MainActor in
                        _ = viewModel.handleDropKeyPayload(str, onto: button)
                        viewModel.dropTargetButtonIndex = nil
                    }
                }
                return true
            }
        }
    }

    private var bottomRightStatusIcons: some View {
        HStack(spacing: 8) {
            if let snap = viewModel.snapshot {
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

                HStack(spacing: 4) {
                    Image(systemName: batteryIconName(for: snap.battery))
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

    private var settingsPopoverContent: some View {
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

    private func underlineTab(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                Rectangle()
                    .fill(active ? GoPlayTheme.huaweiBlue : Color.clear)
                    .frame(height: 2.5)
            }
            .fixedSize()
        }
        .buttonStyle(.plain)
    }

    private func toastPill(text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(GoPlayTheme.textPrimary)
            if isError {
                Button("重试") {
                    viewModel.retrySync()
                }
                .font(.system(size: 11.5, weight: .medium))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            Button {
                if isError { viewModel.errorMessage = nil } else { viewModel.statusBanner = nil }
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
                .fill(isError ? Color(red: 255 / 255, green: 242 / 255, blue: 242 / 255) : Color(red: 240 / 255, green: 252 / 255, blue: 245 / 255))
                .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
        )
    }

    private func lodBarHeight(_ lod: GoPlayLOD) -> CGFloat {
        switch lod {
        case .low: return 14
        case .middle: return 28
        case .high: return 44
        }
    }

    private var bluetoothPermissionLabel: String {
        switch viewModel.bluetoothAccessStatus {
        case .allowed: return "已授权"
        case .denied: return "已拒绝"
        case .restricted: return "受限制"
        case .notDetermined: return "未请求"
        }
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

    private func stageIndicatorDot(stageIndex: Int, enabled: Bool = true, size: CGFloat = 7) -> some View {
        let rgb = GoPlayConstants.dpiStageIndicatorColor(for: stageIndex)
        let fill = enabled
            ? Color(.sRGB, red: Double(rgb.r) / 255.0, green: Double(rgb.g) / 255.0, blue: Double(rgb.b) / 255.0, opacity: 1.0)
            : Color.gray.opacity(0.35)
        return Circle()
            .fill(fill)
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .stroke(
                        enabled && rgb.isLightColor ? Color.black.opacity(0.24) : Color.clear,
                        lineWidth: 1
                    )
            )
    }
}
