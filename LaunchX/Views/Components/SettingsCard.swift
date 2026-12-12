import SwiftUI

/// 设置页统一度量：所有设置面板共用同一套外边距、卡片圆角与行内边距。
enum SettingsMetrics {
    /// 面板内容区外边距
    static let panePadding: CGFloat = 20
    /// 卡片之间的垂直间距
    static let cardGap: CGFloat = 16
    /// 卡片圆角
    static let cardRadius: CGFloat = 12
    /// 列表卡中行的水平内边距（与卡片内容内边距相加为 14，和 SettingsCardRow 文本起点对齐）
    static let listRowHorizontal: CGFloat = 8
    /// 列表卡中行的垂直内边距
    static let listRowVertical: CGFloat = 7
}

extension EdgeInsets {
    /// 普通卡片：文本行默认内边距
    static let settingsCardDefault = EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14)
    /// 列表卡片：为行内悬停背景留出左右空间
    static let settingsCardList = EdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6)
}

/// 设置页的轻量分组卡片：极淡底色 + 细描边，替代系统 GroupBox。
struct SettingsCard<Content: View>: View {
    private let headerView: AnyView?
    private let accessoryView: AnyView?
    private let contentPadding: EdgeInsets
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.headerView = title.map { AnyView(SettingsCardTitle(text: $0)) }
        self.accessoryView = nil
        self.contentPadding = .settingsCardDefault
        self.content = content()
    }

    init(_ title: String?, contentPadding: EdgeInsets, @ViewBuilder content: () -> Content) {
        self.headerView = title.map { AnyView(SettingsCardTitle(text: $0)) }
        self.accessoryView = nil
        self.contentPadding = contentPadding
        self.content = content()
    }

    init(contentPadding: EdgeInsets, @ViewBuilder content: () -> Content) {
        self.headerView = nil
        self.accessoryView = nil
        self.contentPadding = contentPadding
        self.content = content()
    }

    init<Accessory: View>(
        _ title: String?,
        contentPadding: EdgeInsets = .settingsCardDefault,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.headerView = title.map { AnyView(SettingsCardTitle(text: $0)) }
        self.accessoryView = AnyView(accessory())
        self.contentPadding = contentPadding
        self.content = content()
    }

    init<Header: View, Accessory: View>(
        contentPadding: EdgeInsets = .settingsCardDefault,
        @ViewBuilder header: () -> Header,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.headerView = AnyView(header())
        self.accessoryView = AnyView(accessory())
        self.contentPadding = contentPadding
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if headerView != nil || accessoryView != nil {
                SettingsCardHeaderRow {
                    if let headerView {
                        headerView
                    }
                } accessory: {
                    if let accessoryView {
                        accessoryView
                    }
                }
            }

            SettingsCardSurface(contentPadding: contentPadding) {
                content
            }
        }
    }
}

/// 卡片标题行：左侧标题（或自定义头部）+ 右侧附件，位于圆角容器之外。
struct SettingsCardHeaderRow<Header: View, Accessory: View>: View {
    private let header: () -> Header
    private let accessory: () -> Accessory

    init(
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.header = header
        self.accessory = accessory
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            header()
            Spacer(minLength: 8)
            accessory()
        }
        .frame(minHeight: 18)
    }
}

extension SettingsCardHeaderRow where Accessory == EmptyView {
    init(@ViewBuilder header: @escaping () -> Header) {
        self.init(header: header, accessory: { EmptyView() })
    }
}

/// 卡片圆角容器本体：极淡底色 + 细描边。需要自行控制标题行时可直接使用。
struct SettingsCardSurface<Content: View>: View {
    private let contentPadding: EdgeInsets
    private let content: () -> Content

    init(contentPadding: EdgeInsets = .settingsCardDefault, @ViewBuilder content: @escaping () -> Content) {
        self.contentPadding = contentPadding
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(contentPadding)
        .background(
            RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                .fill(Color(nsColor: LaunchXTheme.Color.cardFill))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                .strokeBorder(Color(nsColor: LaunchXTheme.Color.cardStroke), lineWidth: 1)
        )
    }
}

/// 卡片标题：与面板内容左边缘对齐，弱化字重。
private struct SettingsCardTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.leading, 2)
    }
}

/// 卡片内的一行：左侧标题（可带副标题），右侧控件。
struct SettingsCardRow<Content: View>: View {
    private let title: String
    private let subtitle: String?
    private let content: Content

    init(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            content
        }
        .padding(.vertical, 9)
    }
}

/// 卡片内的可点击操作行（如「添加文件夹…」），交互与列表行保持一致。
struct SettingsCardActionRow: View {
    let title: String
    var systemImage: String
    let action: () -> Void

    @State private var isHovered = false

    init(_ title: String, systemImage: String = "plus", action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .medium))
                Text(title)
                    .font(.system(size: 13))
                Spacer(minLength: 8)
            }
            .foregroundStyle(isHovered ? Color.accentColor : Color.secondary)
            .padding(.horizontal, SettingsMetrics.listRowHorizontal)
            .padding(.vertical, SettingsMetrics.listRowVertical)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isHovered
                            ? Color(nsColor: LaunchXTheme.Color.rowHover) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// 卡片内分隔线。列表卡传入 `leadingInset`，让分隔线从文字起始处开始。
struct SettingsCardDivider: View {
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: LaunchXTheme.Color.cardStroke))
            .frame(height: 1)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
    }
}
