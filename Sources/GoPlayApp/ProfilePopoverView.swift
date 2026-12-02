import GoPlayCore
import SwiftUI

struct ProfileSelectorButton: View {
    @ObservedObject var viewModel: MouseViewModel
    @Binding var isPresented: Bool
    var compact: Bool

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: compact ? 6 : 8) {
                Text(viewModel.activeProfileDisplayName)
                    .font(.system(size: compact ? 13 : 14, weight: .medium))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 7 : 9)
            .background(Capsule().fill(GoPlayTheme.softBluePill))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .disabled(viewModel.isSaving || viewModel.isLoading)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ProfilePopoverContent(viewModel: viewModel)
        }
    }
}

struct ProfilePopoverContent: View {
    @ObservedObject var viewModel: MouseViewModel

    var body: some View {
        let listHeight = min(260, CGFloat(max(1, viewModel.savedProfiles.count)) * 40)

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("配置文件")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(GoPlayTheme.textPrimary)
                Spacer()
                Text("\(viewModel.savedProfiles.count) 个")
                    .font(.system(size: 11))
                    .foregroundStyle(GoPlayTheme.textSecondary)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 8)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(viewModel.savedProfiles) { profile in
                        profileRow(for: profile)
                    }
                }
            }
            .frame(height: listHeight)

            Divider()
                .overlay(GoPlayTheme.borderGray)
                .padding(.vertical, 6)

            if viewModel.isAddingProfile {
                HStack(spacing: 6) {
                    TextField("配置名称", text: $viewModel.newProfileNameDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12.5))
                        .onSubmit {
                            viewModel.commitAddProfile()
                        }

                    Button("添加") {
                        viewModel.commitAddProfile()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(GoPlayTheme.huaweiBlue)
                    .controlSize(.small)

                    Button {
                        viewModel.cancelAddProfile()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11))
                            .foregroundStyle(GoPlayTheme.textSecondary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 2)
            } else {
                Button {
                    viewModel.beginAddProfile()
                } label: {
                    Label("新建配置", systemImage: "plus.circle.fill")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(GoPlayTheme.huaweiBlue)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .frame(width: 252)
        .background(Color.white)
    }

    @ViewBuilder
    private func profileRow(for profile: GoPlaySavedProfile) -> some View {
        let isSelected = (viewModel.selectedProfile?.id == profile.id)
        let isOnlyOne = (viewModel.savedProfiles.count <= 1)

        if viewModel.renamingProfileID == profile.id {
            HStack(spacing: 6) {
                TextField("配置名称", text: $viewModel.renameDraftText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5))
                    .onSubmit {
                        viewModel.commitRenameProfile()
                    }

                Button {
                    viewModel.commitRenameProfile()
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(GoPlayTheme.huaweiBlue)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("确认重命名")

                Button {
                    viewModel.cancelRenameProfile()
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 15))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("取消")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(GoPlayTheme.softGrayPill)
            )
        } else {
            HStack(spacing: 6) {
                Button {
                    viewModel.selectProfile(profile)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "computermouse")
                            .font(.system(size: 13))
                            .foregroundStyle(isSelected ? GoPlayTheme.huaweiBlue : GoPlayTheme.textPrimary)
                        Text(profile.name)
                            .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(GoPlayTheme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.beginRenameProfile(profile)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 11.5))
                        .foregroundStyle(GoPlayTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("重命名")

                Button {
                    viewModel.deleteProfile(profile)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(isOnlyOne ? Color.gray.opacity(0.35) : GoPlayTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isOnlyOne)
                .help(isOnlyOne ? "至少保留 1 个配置" : "删除配置")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? GoPlayTheme.softBluePill : Color.clear)
            )
        }
    }
}
