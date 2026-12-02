import AppKit
import GoPlayCore
import SwiftUI
import UniformTypeIdentifiers

struct KeyAssignVisualCanvasView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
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
}
