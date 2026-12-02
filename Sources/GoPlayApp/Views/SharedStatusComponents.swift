import GoPlayCore
import SwiftUI

func goPlayBatteryIconName(for battery: GoPlayBatteryInfo) -> String {
    if battery.isCharging { return "battery.100.bolt" }
    switch battery.percentage {
    case 80...100: return "battery.100"
    case 55..<80: return "battery.75"
    case 30..<55: return "battery.50"
    case 15..<30: return "battery.25"
    default: return "battery.0"
    }
}

struct ConnectionModeIconView: View {
    let product: GoPlayProduct

    var body: some View {
        if product.isBluetooth {
            if let bleImg = ResourceLoader.swiftUIImage(named: "bluetooth_ico") {
                bleImg
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .help(product.modeName)
            } else {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 14))
                    .foregroundStyle(GoPlayTheme.huaweiBlue)
                    .help(product.modeName)
            }
        } else if product.isDongle, let dongleImg = ResourceLoader.swiftUIImage(named: "dongle_ico") {
            dongleImg
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .help(product.modeName)
        } else {
            Image(systemName: "cable.connector")
                .font(.system(size: 14))
                .foregroundStyle(GoPlayTheme.textPrimary)
                .help(product.modeName)
        }
    }
}

struct StageIndicatorDot: View {
    let stageIndex: Int
    var enabled: Bool = true
    var size: CGFloat = 7

    var body: some View {
        let rgb = GoPlayConstants.dpiStageIndicatorColor(for: stageIndex)
        let fill = enabled
            ? Color(.sRGB, red: Double(rgb.r) / 255.0, green: Double(rgb.g) / 255.0, blue: Double(rgb.b) / 255.0, opacity: 1.0)
            : Color.gray.opacity(0.35)
        Circle()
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

struct UnderlineTabButton: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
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
}

struct ToastPillView: View {
    let text: String
    let isError: Bool
    var onRetry: (() -> Void)? = nil
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(GoPlayTheme.textPrimary)
            if isError, let onRetry {
                Button("重试", action: onRetry)
                    .font(.system(size: 11.5, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
            Button(action: onDismiss) {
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
}
