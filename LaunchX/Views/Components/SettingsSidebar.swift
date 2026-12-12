import SwiftUI

/// 设置页左侧边栏容器：统一背景、顶部留白与宽度约束。
struct SettingsSidebarContainer<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

/// 侧边栏分组标题。
struct SettingsSidebarSectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 6)
    }
}

/// 侧边栏图标：20×20 渐变圆角方块 + 白色 SF Symbol，与扩展 / AI 的品牌图标视觉权重一致。
struct SettingsSidebarIcon: View {
    let systemName: String
    var color: Color = .accentColor
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.82), color],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: systemName)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
    }
}

/// 侧边栏条目：图标槽 + 标题（可带副标题）+ 右侧状态槽，三套页面共用一套选中样式。
struct SettingsSidebarItem<Leading: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let isSelected: Bool
    private let action: () -> Void
    private let leading: () -> Leading
    private let trailing: () -> Trailing

    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.action = action
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                leading()

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(
                            .system(
                                size: subtitle == nil ? 13 : 12,
                                weight: subtitle == nil ? .regular : .medium)
                        )
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                trailing()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .padding(.horizontal, 8)
    }
}

extension SettingsSidebarItem where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

/// 侧边栏底部区域：分隔线 + 统一内边距。
struct SettingsSidebarFooter<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .padding(.horizontal, 8)
            content()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
    }
}
