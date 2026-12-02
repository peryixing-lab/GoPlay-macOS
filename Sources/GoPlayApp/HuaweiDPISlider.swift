import GoPlayCore
import SwiftUI

enum GoPlayTheme {
    static let huaweiBlue = Color(red: 10.0 / 255.0, green: 89.0 / 255.0, blue: 247.0 / 255.0)
    static let softBluePill = Color(red: 231.0 / 255.0, green: 238.0 / 255.0, blue: 249.0 / 255.0)
    static let softGrayPill = Color(red: 242.0 / 255.0, green: 243.0 / 255.0, blue: 245.0 / 255.0)
    static let trackGray = Color(red: 232.0 / 255.0, green: 234.0 / 255.0, blue: 238.0 / 255.0)
    static let dotGray = Color(red: 204.0 / 255.0, green: 208.0 / 255.0, blue: 214.0 / 255.0)
    static let onlineGreen = Color(red: 0.0 / 255.0, green: 200.0 / 255.0, blue: 150.0 / 255.0)
    static let textPrimary = Color(red: 26.0 / 255.0, green: 26.0 / 255.0, blue: 26.0 / 255.0)
    static let textSecondary = Color(red: 102.0 / 255.0, green: 102.0 / 255.0, blue: 102.0 / 255.0)
    static let borderGray = Color(red: 232.0 / 255.0, green: 232.0 / 255.0, blue: 235.0 / 255.0)
}

struct HuaweiDPISlider: View {
    @Binding var dpi: Int
    var disabled: Bool = false

    private let tickDPIs: [Int] = [100, 1000, 2000, 3000, 4000, 30000]
    private let fineDotDPIs: [Int] = [6000, 8000, 10000, 12000, 14000, 16000, 18000, 20000, 22000, 24000, 26000, 28000]

    var body: some View {
        let fraction = GoPlayDPIScale.sliderPosition(for: dpi)

        VStack(spacing: 10) {
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let trackHeight: CGFloat = 16
                let minFill = trackHeight
                let fillWidth = max(minFill, min(width, CGFloat(fraction) * width))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(GoPlayTheme.trackGray)
                        .frame(height: trackHeight)

                    // Subtle tick dots inside track matching Windows GoPlay slider
                    ForEach([3000, 4000] + fineDotDPIs, id: \.self) { tick in
                        let pos = CGFloat(GoPlayDPIScale.sliderPosition(for: tick)) * width
                        if pos > fillWidth + 6 && pos < width - 6 {
                            Circle()
                                .fill(GoPlayTheme.dotGray)
                                .frame(width: 4, height: 4)
                                .position(x: pos, y: trackHeight / 2)
                        }
                    }

                    Capsule()
                        .fill(disabled ? Color.gray.opacity(0.45) : GoPlayTheme.huaweiBlue)
                        .frame(width: fillWidth, height: trackHeight)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 11, height: 11)
                        .shadow(color: Color.black.opacity(0.15), radius: 1, y: 0.5)
                        .offset(x: max(2.5, fillWidth - 13.5))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard !disabled else { return }
                            let norm = Double(min(max(0, value.location.x / width), 1))
                            dpi = GoPlayDPIScale.dpi(for: norm)
                        }
                )
            }
            .frame(height: 18)

            // Scale labels positioned along the non-linear curve
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                ZStack(alignment: .leading) {
                    ForEach(tickDPIs, id: \.self) { tick in
                        let norm = CGFloat(GoPlayDPIScale.sliderPosition(for: tick))
                        let xPos = norm * width
                        Text("\(tick)")
                            .font(.system(size: 11))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                            .fixedSize()
                            .position(
                                x: clampedLabelX(xPos: xPos, tick: tick, totalWidth: width),
                                y: 8
                            )
                    }
                }
            }
            .frame(height: 16)
        }
    }

    private func clampedLabelX(xPos: CGFloat, tick: Int, totalWidth: CGFloat) -> CGFloat {
        if tick == 100 { return 12 }
        if tick == 30000 { return totalWidth - 18 }
        return min(max(xPos, 24), totalWidth - 28)
    }
}

struct HuaweiSteppedRateSlider: View {
    @Binding var selectedRate: GoPlayPollingRate
    let supportedRates: [GoPlayPollingRate]

    var body: some View {
        let currentIndex = supportedRates.firstIndex(of: selectedRate) ?? 0
        let count = max(supportedRates.count, 2)
        let fraction = Double(currentIndex) / Double(count - 1)

        VStack(spacing: 10) {
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let trackHeight: CGFloat = 16
                let fillWidth = max(trackHeight, min(width, CGFloat(fraction) * width))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(GoPlayTheme.trackGray)
                        .frame(height: trackHeight)

                    ForEach(0..<supportedRates.count, id: \.self) { idx in
                        let pos = CGFloat(Double(idx) / Double(count - 1)) * width
                        if pos > fillWidth + 6 && pos < width - 6 {
                            Circle()
                                .fill(GoPlayTheme.dotGray)
                                .frame(width: 4, height: 4)
                                .position(x: pos, y: trackHeight / 2)
                        }
                    }

                    Capsule()
                        .fill(GoPlayTheme.huaweiBlue)
                        .frame(width: fillWidth, height: trackHeight)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 11, height: 11)
                        .shadow(color: Color.black.opacity(0.15), radius: 1, y: 0.5)
                        .offset(x: max(2.5, fillWidth - 13.5))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let norm = min(max(0, value.location.x / width), 1)
                            let idx = Int((norm * Double(count - 1)).rounded())
                            if supportedRates.indices.contains(idx) {
                                selectedRate = supportedRates[idx]
                            }
                        }
                )
            }
            .frame(height: 18)

            HStack {
                ForEach(supportedRates) { rate in
                    Text("\(rate.hz)")
                        .font(.system(size: 11, weight: rate == selectedRate ? .semibold : .regular))
                        .foregroundStyle(rate == selectedRate ? GoPlayTheme.huaweiBlue : GoPlayTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
