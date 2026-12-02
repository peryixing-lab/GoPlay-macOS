import AppKit
import GoPlayCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Keyboard Tab

struct KeyKeyboardTabView: View {
    @ObservedObject var viewModel: MouseViewModel

    private let modifierChoices: [(mod: GoPlayKeyModifiers, symbol: String, title: String)] = [
        (.leftCommand, "⌘", "Command"),
        (.leftControl, "⌃", "Control"),
        (.leftOption, "⌥", "Option"),
        (.leftShift, "⇧", "Shift"),
    ]

    var body: some View {
        let query = viewModel.commandSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let editList = GoPlayPresetCommand.keyboardEditCommands.filter { matches($0, query: query) }
        let windowList = GoPlayPresetCommand.keyboardWindowCommands.filter { matches($0, query: query) }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("单键配置")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Spacer()
                Text("当前目标：\(viewModel.selectedMouseButton.title)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(GoPlayTheme.huaweiBlue)
            }

            // Optional modifier toggles for custom keyboard combinations
            HStack(spacing: 6) {
                Text("修饰键:")
                    .font(.system(size: 11.5))
                    .foregroundStyle(GoPlayTheme.textSecondary)
                ForEach(modifierChoices, id: \.symbol) { item in
                    let active = viewModel.singleKeyModifiers.contains(item.mod)
                    Button {
                        viewModel.toggleSingleKeyModifier(item.mod)
                    } label: {
                        Text(item.symbol)
                            .font(.system(size: 12.5, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? Color.white : GoPlayTheme.textPrimary)
                            .frame(width: 28, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(active ? GoPlayTheme.huaweiBlue : GoPlayTheme.softGrayPill)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("组合 \(item.title)")
                }
                Spacer()
                if !viewModel.singleKeyModifiers.isEmpty {
                    Button("清除") {
                        viewModel.singleKeyModifiers = []
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(GoPlayTheme.textSecondary)
                }
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.toggleSingleKeyCapture()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.isCapturingSingleKey ? "keyboard.fill" : "keyboard")
                            .font(.system(size: 12))
                        Text(viewModel.capturedSingleKeySummary)
                            .font(.system(size: 12.5, weight: viewModel.isCapturingSingleKey ? .semibold : .regular))
                            .lineLimit(1)
                    }
                    .foregroundStyle(viewModel.isCapturingSingleKey ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(viewModel.isCapturingSingleKey ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
                    )
                    .overlay(
                        Capsule()
                            .stroke(viewModel.isCapturingSingleKey ? GoPlayTheme.huaweiBlue : Color.clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)

                if viewModel.isCapturingSingleKey {
                    Button("取消") {
                        viewModel.stopSingleKeyCapture()
                    }
                    .font(.system(size: 12))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if let captured = viewModel.capturedSingleKeyCode {
                KeyCommandRowView(
                    title: "已捕获按键：\(captured.displayName(macros: viewModel.macros))",
                    subtitle: "点击分配给当前按键，或拖拽到右侧按键框",
                    badge: captured.displayName(macros: viewModel.macros),
                    isSelected: viewModel.currentCode(for: viewModel.selectedMouseButton) == captured,
                    dragPayload: "goplay-key:\(captured.hex6)"
                ) {
                    viewModel.assignKeyCode(captured, to: viewModel.selectedMouseButton)
                }
            }

            Divider().overlay(GoPlayTheme.borderGray)

            Text("组合键配置")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GoPlayTheme.textPrimary)

            searchField(placeholder: "搜索指令...", text: $viewModel.commandSearchText)

            if !editList.isEmpty {
                sectionHeader("编辑")
                VStack(spacing: 6) {
                    ForEach(editList) { cmd in
                        KeyCommandRowView(
                            title: cmd.title,
                            subtitle: cmd.subtitle,
                            badge: cmd.shortcutBadge,
                            isSelected: viewModel.currentCode(for: viewModel.selectedMouseButton) == cmd.code,
                            dragPayload: "goplay-key:\(cmd.code.hex6)"
                        ) {
                            viewModel.assignKeyCode(cmd.code, to: viewModel.selectedMouseButton)
                        }
                    }
                }
            }

            if !windowList.isEmpty {
                sectionHeader("窗口与系统")
                VStack(spacing: 6) {
                    ForEach(windowList) { cmd in
                        KeyCommandRowView(
                            title: cmd.title,
                            subtitle: cmd.subtitle,
                            badge: cmd.shortcutBadge,
                            isSelected: viewModel.currentCode(for: viewModel.selectedMouseButton) == cmd.code,
                            dragPayload: "goplay-key:\(cmd.code.hex6)"
                        ) {
                            viewModel.assignKeyCode(cmd.code, to: viewModel.selectedMouseButton)
                        }
                    }
                }
            }

            if editList.isEmpty && windowList.isEmpty {
                Text("未找到匹配的键盘指令")
                    .font(.system(size: 12))
                    .foregroundStyle(GoPlayTheme.textSecondary)
                    .padding(.vertical, 6)
            }
        }
    }

    private func matches(_ cmd: GoPlayPresetCommand, query: String) -> Bool {
        guard !query.isEmpty else { return true }
        return cmd.title.localizedCaseInsensitiveContains(query)
            || (cmd.shortcutBadge?.localizedCaseInsensitiveContains(query) ?? false)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(GoPlayTheme.textSecondary)
            .padding(.top, 2)
    }
}

// MARK: - System Tab

struct KeySystemTabView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        let query = viewModel.systemSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let deviceList = GoPlayPresetCommand.systemDeviceCommands.filter { matches($0, query: query) }
        let mouseList = GoPlayPresetCommand.systemMouseCommands.filter { matches($0, query: query) }
        let dpiList = GoPlayPresetCommand.systemDPICommands.filter { matches($0, query: query) }
        let mediaList = GoPlayPresetCommand.systemMediaCommands.filter { matches($0, query: query) }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("系统功能")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Spacer()
                Text("当前目标：\(viewModel.selectedMouseButton.title)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(GoPlayTheme.huaweiBlue)
            }

            searchField(placeholder: "搜索系统、鼠标、DPI 或媒体指令...", text: $viewModel.systemSearchText)

            if !mouseList.isEmpty {
                commandGroup(title: "鼠标", items: mouseList)
            }
            if !dpiList.isEmpty {
                commandGroup(title: "DPI 控制", items: dpiList)
            }
            if !mediaList.isEmpty {
                commandGroup(title: "多媒体", items: mediaList)
            }
            if !deviceList.isEmpty {
                commandGroup(title: "设备", items: deviceList)
            }
        }
    }

    private func matches(_ cmd: GoPlayPresetCommand, query: String) -> Bool {
        guard !query.isEmpty else { return true }
        return cmd.title.localizedCaseInsensitiveContains(query)
            || (cmd.subtitle?.localizedCaseInsensitiveContains(query) ?? false)
    }

    private func commandGroup(title: String, items: [GoPlayPresetCommand]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(GoPlayTheme.textPrimary)
                .padding(.top, 4)

            ForEach(items) { cmd in
                KeyCommandRowView(
                    title: cmd.title,
                    subtitle: cmd.subtitle,
                    badge: nil,
                    isSelected: viewModel.currentCode(for: viewModel.selectedMouseButton) == cmd.code,
                    dragPayload: "goplay-key:\(cmd.code.hex6)"
                ) {
                    viewModel.assignKeyCode(cmd.code, to: viewModel.selectedMouseButton)
                }
            }
        }
    }
}

// MARK: - Macro Tab & Editor Overlay

struct KeyMacroTabView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        let query = viewModel.macroSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = viewModel.macros.enumerated().filter { _, macro in
            query.isEmpty || macro.name.localizedCaseInsensitiveContains(query)
        }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("宏指令")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Spacer()
                Text("当前目标：\(viewModel.selectedMouseButton.title)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(GoPlayTheme.huaweiBlue)
            }

            searchField(placeholder: "搜索宏...", text: $viewModel.macroSearchText)

            Button {
                viewModel.beginNewMacro()
            } label: {
                Label("新建宏", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(GoPlayTheme.huaweiBlue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(GoPlayTheme.huaweiBlue.opacity(0.45))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if filtered.isEmpty {
                Text(viewModel.macros.isEmpty ? "暂无宏指令，点击“新建宏”可录制键盘与鼠标连续操作并写入鼠标。" : "未找到匹配的宏指令。")
                    .font(.system(size: 12))
                    .foregroundStyle(GoPlayTheme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 8) {
                    ForEach(filtered, id: \.element.id) { idx, macro in
                        let assignedCode = viewModel.currentCode(for: viewModel.selectedMouseButton)
                        let isBound = (assignedCode.b0 == 0x70 && Int(assignedCode.b1) == idx)

                        HStack(spacing: 8) {
                            Button {
                                viewModel.assignMacro(macro, to: viewModel.selectedMouseButton)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(macro.name)
                                            .font(.system(size: 13, weight: isBound ? .semibold : .medium))
                                            .foregroundStyle(isBound ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(macro.playMode.title)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(GoPlayTheme.huaweiBlue)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.white))
                                    }
                                    Text("共 \(macro.actions.count) 步动作 · 点击或拖拽分配")
                                        .font(.system(size: 11))
                                        .foregroundStyle(GoPlayTheme.textSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                viewModel.beginEditMacro(macro)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 12))
                                    .foregroundStyle(GoPlayTheme.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("编辑宏")

                            Button {
                                viewModel.deleteMacro(macro)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .foregroundStyle(GoPlayTheme.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("删除宏")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isBound ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isBound ? GoPlayTheme.huaweiBlue.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                        .onDrag {
                            NSItemProvider(object: "goplay-macro:\(macro.id.uuidString)" as NSString)
                        }
                    }
                }
            }
        }
    }
}

struct MacroEditorOverlayView: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(viewModel.editingMacroID == nil ? "新建宏" : "编辑宏")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(GoPlayTheme.textPrimary)
                    Spacer()
                    Button {
                        viewModel.cancelMacroEditor()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    Text("宏名称")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(GoPlayTheme.textPrimary)
                    TextField("例如：一键连招", text: $viewModel.macroNameDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("触发模式")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(GoPlayTheme.textPrimary)
                    HStack(spacing: 8) {
                        ForEach(GoPlayMacroPlayMode.allCases) { mode in
                            let selected = (viewModel.macroPlayModeDraft == mode)
                            Button {
                                viewModel.macroPlayModeDraft = mode
                            } label: {
                                Text(mode.title)
                                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? .white : GoPlayTheme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule().fill(selected ? GoPlayTheme.huaweiBlue : GoPlayTheme.softGrayPill)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(viewModel.macroPlayModeDraft.tip)
                        .font(.system(size: 11))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                }

                Divider().overlay(GoPlayTheme.borderGray)

                HStack(spacing: 8) {
                    Button {
                        viewModel.toggleMacroRecording()
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(viewModel.isRecordingMacro ? Color.white : Color.red)
                                .frame(width: 8, height: 8)
                            Text(viewModel.isRecordingMacro ? "停止录制" : "录制键盘")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(viewModel.isRecordingMacro ? Color.white : GoPlayTheme.textPrimary)
                        .background(
                            Capsule().fill(viewModel.isRecordingMacro ? Color.red : GoPlayTheme.softGrayPill)
                        )
                    }
                    .buttonStyle(.plain)

                    Menu("插入鼠标动作") {
                        Button("鼠标左键点击") { viewModel.addMacroMouseClickAction(buttonCode: 0x01) }
                        Button("鼠标右键点击") { viewModel.addMacroMouseClickAction(buttonCode: 0x02) }
                        Button("鼠标中键点击") { viewModel.addMacroMouseClickAction(buttonCode: 0x04) }
                        Button("鼠标前进键点击") { viewModel.addMacroMouseClickAction(buttonCode: 0x10) }
                        Button("鼠标后退键点击") { viewModel.addMacroMouseClickAction(buttonCode: 0x08) }
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.small)

                    Spacer()

                    Toggle("固定延时", isOn: $viewModel.macroRecordFixedDelay)
                        .font(.system(size: 11.5))
                        .toggleStyle(.checkbox)

                    if viewModel.macroRecordFixedDelay {
                        Stepper("\(viewModel.macroFixedDelayMs)ms", value: $viewModel.macroFixedDelayMs, in: 5...2000, step: 10)
                            .font(.system(size: 11.5))
                            .fixedSize()
                    }

                    Button("清空") {
                        viewModel.clearMacroActions()
                    }
                    .controlSize(.small)
                    .disabled(viewModel.macroActionsDraft.isEmpty)
                }

                // Action sequence list
                ScrollView {
                    if viewModel.macroActionsDraft.isEmpty {
                        Text("点击“录制键盘”后直接敲击键盘，或点击“插入鼠标动作”添加步骤。")
                            .font(.system(size: 12))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 160)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(viewModel.macroActionsDraft) { action in
                                HStack(spacing: 10) {
                                    Text(action.stateLabel)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(action.isDown ? GoPlayTheme.huaweiBlue : GoPlayTheme.textSecondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(
                                            Capsule().fill(action.isDown ? GoPlayTheme.softBluePill : Color.white)
                                        )

                                    Text(action.keyLabel)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(GoPlayTheme.textPrimary)

                                    Spacer()

                                    HStack(spacing: 4) {
                                        Text("延时")
                                            .font(.system(size: 11))
                                            .foregroundStyle(GoPlayTheme.textSecondary)
                                        Text("\(action.delayMs) ms")
                                            .font(.system(size: 11.5))
                                            .monospacedDigit()
                                            .foregroundStyle(GoPlayTheme.textPrimary)
                                        Stepper("", value: Binding(
                                            get: { Int(action.delayMs) },
                                            set: { newVal in viewModel.updateMacroActionDelay(id: action.id, delayMs: newVal) }
                                        ), in: 0...10000, step: 10)
                                        .labelsHidden()
                                    }

                                    Button {
                                        viewModel.removeMacroAction(id: action.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(GoPlayTheme.textSecondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(GoPlayTheme.softGrayPill))
                            }
                        }
                        .padding(4)
                    }
                }
                .frame(height: 200)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(GoPlayTheme.borderGray, lineWidth: 1)
                )

                if let err = viewModel.errorMessage {
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundStyle(.red)
                }

                HStack {
                    Spacer()
                    Button("取消") {
                        viewModel.cancelMacroEditor()
                    }
                    .buttonStyle(.bordered)

                    Button("保存并同步到鼠标") {
                        viewModel.saveMacroEditor()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(GoPlayTheme.huaweiBlue)
                }
            }
            .padding(22)
            .frame(width: 560)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.22), radius: 28, y: 10)
            )
        }
    }
}

// MARK: - Shared Row & Search Helpers

private struct KeyCommandRowView: View {
    let title: String
    let subtitle: String?
    let badge: String?
    let isSelected: Bool
    let dragPayload: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                if let badge, !badge.isEmpty {
                    Text(badge)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white))
                }
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(GoPlayTheme.huaweiBlue)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? GoPlayTheme.softBluePill : GoPlayTheme.softGrayPill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? GoPlayTheme.huaweiBlue.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrag {
            NSItemProvider(object: dragPayload as NSString)
        }
    }
}

private func searchField(placeholder: String, text: Binding<String>) -> some View {
    HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
            .font(.system(size: 13))
            .foregroundStyle(GoPlayTheme.textSecondary)
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(Capsule().fill(GoPlayTheme.softGrayPill))
}
