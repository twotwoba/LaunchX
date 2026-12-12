import AppKit
import SwiftUI

/// 应用目标选择器组件
/// 控制配置项同步到哪些 AI CLI；空间不足时自动换行
struct AppTargetPickerView: View {
    @Binding var apps: Set<AppTarget>
    var compact: Bool = false
    var allowedTargets: [AppTarget] = AppTarget.allCases

    var body: some View {
        FlowLayout(spacing: compact ? 4 : 8, lineSpacing: compact ? 4 : 6) {
            ForEach(allowedTargets, id: \.self) { app in
                appButton(for: app)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: allowedTargets) { _, newValue in
            let allowed = Set(newValue)
            apps = apps.intersection(allowed)
            if apps.isEmpty, let first = newValue.first {
                apps = [first]
            }
        }
    }

    @ViewBuilder
    private func appButton(for app: AppTarget) -> some View {
        let isActive = apps.contains(app)

        Button {
            if isActive {
                // 至少保留一个 app
                if apps.count > 1 {
                    apps.remove(app)
                }
            } else {
                apps.insert(app)
            }
        } label: {
            HStack(spacing: 4) {
                targetIcon(app, size: compact ? 12 : 14)
                if !compact {
                    Text(app.displayName)
                        .font(.caption2)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, compact ? 6 : 9)
            .frame(height: compact ? 24 : 30)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isActive ? Color.accentColor.opacity(0.15) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isActive ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(isActive ? Color.accentColor : .secondary)
        }
        .buttonStyle(.plain)
        .help("同步到 \(app.displayName)")
    }

    @ViewBuilder
    private func targetIcon(_ app: AppTarget, size: CGFloat) -> some View {
        if let name = app.iconImageName, let logo = NSImage(named: name) {
            Image(nsImage: logo)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: app.iconName)
                .font(.system(size: size * 0.82))
                .frame(width: size, height: size)
        }
    }
}

/// 自动换行的水平布局
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxLineWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + spacing + size.width > maxWidth {
                maxLineWidth = max(maxLineWidth, x)
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            if x > 0 { x += spacing }
            x += size.width
            lineHeight = max(lineHeight, size.height)
        }

        maxLineWidth = max(maxLineWidth, x)
        return CGSize(
            width: proposal.width.map { min($0, maxLineWidth) } ?? maxLineWidth,
            height: y + lineHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + spacing + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            if x > bounds.minX { x += spacing }
            subview.place(
                at: CGPoint(x: x, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            x += size.width
            lineHeight = max(lineHeight, size.height)
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State var apps: Set<AppTarget> = [.claude]
        var body: some View {
            VStack(spacing: 16) {
                AppTargetPickerView(apps: $apps)
                AppTargetPickerView(apps: $apps, compact: true)
                Text("Selected: \(apps.map(\.rawValue).sorted().joined(separator: ", "))")
            }
            .padding()
            .frame(width: 420)
        }
    }
    return PreviewWrapper()
}
