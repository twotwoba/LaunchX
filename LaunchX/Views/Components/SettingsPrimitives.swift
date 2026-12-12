import SwiftUI

/// 设置面板顶部：图标 + 标题（可带药丸标记）+ 一行说明 + 右侧操作，底部带分隔线。
struct SettingsPaneHeader<Leading: View, Trailing: View>: View {
    private let title: String
    private let badge: String?
    private let subtitle: String?
    private let subtitleIsMonospaced: Bool
    private let showsDivider: Bool
    private let leading: () -> Leading
    private let trailing: () -> Trailing

    init(
        title: String,
        badge: String? = nil,
        subtitle: String? = nil,
        subtitleIsMonospaced: Bool = false,
        showsDivider: Bool = true,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.badge = badge
        self.subtitle = subtitle
        self.subtitleIsMonospaced = subtitleIsMonospaced
        self.showsDivider = showsDivider
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: SettingsHeaderStyle.iconTitleSpacing) {
                leading()

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(SettingsHeaderStyle.titleFont)
                            .fontWeight(SettingsHeaderStyle.titleFontWeight)
                            .lineLimit(1)

                        if let badge {
                            Text(badge)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                    }

                    if let subtitle {
                        Text(subtitle)
                            .font(
                                subtitleIsMonospaced
                                    ? .system(size: 10, design: .monospaced) : .caption
                            )
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 12)

                trailing()
            }
            .padding(.horizontal, SettingsHeaderStyle.horizontalPadding)
            .padding(.top, SettingsHeaderStyle.topPadding)
            .padding(.bottom, SettingsHeaderStyle.bottomPadding)

            if showsDivider {
                Divider()
            }
        }
    }
}

extension SettingsPaneHeader where Trailing == EmptyView {
    init(
        title: String,
        badge: String? = nil,
        subtitle: String? = nil,
        subtitleIsMonospaced: Bool = false,
        showsDivider: Bool = true,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.init(
            title: title,
            badge: badge,
            subtitle: subtitle,
            subtitleIsMonospaced: subtitleIsMonospaced,
            showsDivider: showsDivider,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

/// 设置面板内容区：统一外边距与卡片间距的滚动容器。
struct SettingsPaneScroll<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                content()
            }
            .padding(SettingsMetrics.panePadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 列表行：图标 + 标题/副标题 + 右侧操作；操作区可获得悬停状态，用于悬停显隐。
struct SettingsListRow<Leading: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let isEmphasized: Bool
    private let isDimmed: Bool
    private let leading: () -> Leading
    private let trailing: (Bool) -> Trailing

    @State private var isHovered = false

    init(
        title: String,
        subtitle: String? = nil,
        isEmphasized: Bool = false,
        isDimmed: Bool = false,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder trailing: @escaping (_ isHovered: Bool) -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isEmphasized = isEmphasized
        self.isDimmed = isDimmed
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 10) {
            leading()

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isDimmed ? Color.secondary : Color.primary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            trailing(isHovered)
        }
        .padding(.horizontal, SettingsMetrics.listRowHorizontal)
        .padding(.vertical, SettingsMetrics.listRowVertical)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(background)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }

    private var background: Color {
        if isEmphasized {
            return Color.accentColor.opacity(0.06)
        }
        return isHovered ? Color(nsColor: LaunchXTheme.Color.rowHover) : Color.clear
    }
}

extension SettingsListRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isEmphasized: Bool = false,
        isDimmed: Bool = false,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isEmphasized: isEmphasized,
            isDimmed: isDimmed,
            leading: leading,
            trailing: { _ in EmptyView() }
        )
    }
}

/// 卡片 / 面板内的空状态。
struct SettingsEmptyState<Actions: View>: View {
    private let systemImage: String
    private let title: String
    private let message: String?
    private let actions: () -> Actions

    init(
        systemImage: String,
        title: String,
        message: String? = nil,
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actions = actions
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.secondary.opacity(0.7))
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            actions()
                .padding(.top, 4)
        }
        .padding(.vertical, 26)
        .frame(maxWidth: .infinity)
    }
}

extension SettingsEmptyState where Actions == EmptyView {
    init(systemImage: String, title: String, message: String? = nil) {
        self.init(
            systemImage: systemImage,
            title: title,
            message: message,
            actions: { EmptyView() }
        )
    }
}

/// 面板内提示文字：统一 .caption 字号与图标语义色。
struct SettingsFootnote: View {
    enum Kind {
        case info
        case tip
        case warning
    }

    private let kind: Kind
    private let text: String

    init(_ text: String, kind: Kind = .info) {
        self.text = text
        self.kind = kind
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: iconName)
                .font(.system(size: 11))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var iconName: String {
        switch kind {
        case .info: return "info.circle"
        case .tip: return "lightbulb"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch kind {
        case .info: return .blue
        case .tip: return .yellow
        case .warning: return .orange
        }
    }
}

/// 设置页统一搜索框。
struct SettingsSearchField: View {
    @Binding var text: String
    private let placeholder: String

    init(_ placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: LaunchXTheme.Color.controlSurface))
        )
    }
}
