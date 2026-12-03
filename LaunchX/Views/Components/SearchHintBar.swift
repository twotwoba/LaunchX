import AppKit

/// 单个键帽：浅色底 + 细描边，对应 TinyCast 的 `.outline` keycap。
final class KeyCapChipView: NSView {

    private let label = NSTextField(labelWithString: "")

    var text: String {
        get { label.stringValue }
        set { label.stringValue = newValue }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = LaunchXTheme.Radius.keyCap
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1

        label.font = .systemFont(
            ofSize: LaunchXTheme.Typography.keyCap, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: LaunchXTheme.Size.keyCap),
            widthAnchor.constraint(greaterThanOrEqualToConstant: LaunchXTheme.Size.keyCap),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        refreshAppearanceDependentColors()
    }

    private func refreshAppearanceDependentColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = LaunchXTheme.Color.controlSurface.cgColor
            layer?.borderColor = LaunchXTheme.Color.border.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearanceDependentColors()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshAppearanceDependentColors()
    }
}

/// 面板右下角的快捷键提示：一个键帽 + 一段说明。
final class SearchHintBar: NSView {

    private let stackView = NSStackView()
    private let keyCap = KeyCapChipView()
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stackView.orientation = .horizontal
        stackView.alignment = .centerY
        stackView.spacing = 6
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        label.font = .systemFont(
            ofSize: LaunchXTheme.Typography.hint, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)

        stackView.addArrangedSubview(keyCap)
        stackView.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        setHint(key: "⌘K", text: "快捷操作")
    }

    func setHint(key: String, text: String) {
        keyCap.text = key
        label.stringValue = text
        invalidateIntrinsicContentSize()
    }
}
