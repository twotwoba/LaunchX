import AppKit
import SwiftUI

/// 设置页面顶部样式常量
enum SettingsHeaderStyle {
    /// 图标尺寸（字体大小）
    static let iconSize: CGFloat = 20

    /// 图标固定 frame 尺寸（确保所有图标占用相同空间）
    static let iconFrameSize: CGFloat = 24

    /// 图标和标题之间的间距
    static let iconTitleSpacing: CGFloat = 12

    /// 标题字体
    static let titleFont: Font = .title3

    /// 标题字重
    static let titleFontWeight: Font.Weight = .semibold

    /// 水平内边距
    static let horizontalPadding: CGFloat = 20

    /// 顶部内边距
    static let topPadding: CGFloat = 16

    /// 底部内边距
    static let bottomPadding: CGFloat = 12
}

/// 扩展设置页顶部的图标，与侧边栏的扩展图标保持一致：
/// 优先级为「品牌 logo > 系统 App 图标 > 带颜色的渐变 SF Symbol 方块」，统一固定 frame 尺寸。
/// 用法：`ExtensionHeaderIcon(type: .reminders)`、`ExtensionHeaderIcon(type: .terminal, size: 20)`
struct ExtensionHeaderIcon: View {
    let type: AdvancedExtensionType
    var size: CGFloat = SettingsHeaderStyle.iconFrameSize

    var body: some View {
        Group {
            if let name = type.iconImageName, let logo = NSImage(named: name) {
                Image(nsImage: logo)
                    .resizable()
                    .scaledToFit()
            } else if let appIcon = type.systemAppBundleId.flatMap({
                AdvancedExtensionType.systemAppIcon(forBundleId: $0)
            }) {
                Image(nsImage: appIcon)
                    .resizable()
                    .scaledToFit()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [type.iconColor.opacity(0.82), type.iconColor],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: type.sfSymbolName)
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
            }
        }
        .frame(width: size, height: size)
    }
}

