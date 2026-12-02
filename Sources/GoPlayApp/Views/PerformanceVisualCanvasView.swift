import GoPlayCore
import SwiftUI

struct PerformanceVisualCanvasView: View {
    @ObservedObject var viewModel: MouseViewModel
    let draft: GoPlayProfile

    var body: some View {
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
                        StageIndicatorDot(stageIndex: idx, enabled: stage.enabled, size: 8)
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

    private func lodBarHeight(_ lod: GoPlayLOD) -> CGFloat {
        switch lod {
        case .low: return 14
        case .middle: return 28
        case .high: return 44
        }
    }
}
