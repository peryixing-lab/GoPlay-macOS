import GoPlayCore
import SwiftUI

struct PerformanceControlCardView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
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
                UnderlineTabButton(title: "移动速率", active: viewModel.performanceTab == .dpi) {
                    viewModel.performanceTab = .dpi
                }
                UnderlineTabButton(title: "回报率", active: viewModel.performanceTab == .pollingRate) {
                    viewModel.performanceTab = .pollingRate
                }
                UnderlineTabButton(title: "静默高度", active: viewModel.performanceTab == .lod) {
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
                        StageIndicatorDot(stageIndex: active, enabled: true, size: 7)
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
                                    StageIndicatorDot(stageIndex: idx, enabled: stage.enabled, size: 7)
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
                        StageIndicatorDot(stageIndex: idx, enabled: stage.enabled, size: 7)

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
}
