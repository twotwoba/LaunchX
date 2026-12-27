import AppKit

// MARK: - 计算器函数 token 按钮

/// 科学函数 token 按钮:无边框胶囊形态(仿 CurrencyTagButton),refusesFirstResponder
/// 保证点击后输入框焦点不丢失,可继续输入表达式
final class CalculatorTokenButton: NSButton {
    /// 点击时回调携带的插入文本(如 "sin(")
    var insertText: String = ""

    /// 是否为强调样式(Rad/Deg 切换等独立按钮)
    var isEmphasized: Bool = false {
        didSet { refreshVisualState() }
    }

    init(title: String, insertText: String) {
        self.insertText = insertText
        super.init(frame: .zero)
        self.title = title
        toolTip = insertText
        isBordered = false
        refusesFirstResponder = true
        font = .systemFont(ofSize: 12, weight: .medium)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        refreshVisualState()
    }

    required init?(coder: NSCoder) {
        fatalError("CalculatorTokenButton 仅支持代码初始化")
    }

    /// 胶囊内边距(左右各 10pt)
    private static let horizontalPadding: CGFloat = 10
    /// 胶囊固定高度
    private static let capsuleHeight: CGFloat = 26

    override var intrinsicContentSize: NSSize {
        let textSize = attributedTitle.size()
        return NSSize(
            width: ceil(textSize.width) + Self.horizontalPadding * 2,
            height: Self.capsuleHeight)
    }

    /// 刷新按钮视觉(普通/强调态;颜色按指定外观解析,明暗切换后重算)
    func refreshVisualState() {
        let background =
            isEmphasized
            ? NSColor.controlAccentColor
            : NSColor.secondaryLabelColor.withAlphaComponent(0.15)
        let foreground = isEmphasized ? NSColor.white : NSColor.labelColor
        layer?.backgroundColor = Self.cgColor(background, appearance: effectiveAppearance)
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: font as Any,
                .foregroundColor: foreground,
            ])
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshVisualState()
    }

    /// 按指定外观解析颜色(cgColor 转换依赖当前绘制外观)
    private static func cgColor(_ color: NSColor, appearance: NSAppearance?) -> CGColor {
        var resolved = color.cgColor
        appearance?.performAsCurrentDrawingAppearance {
            resolved = color.cgColor
        }
        return resolved
    }
}

// MARK: - 计算器 token 流式容器

/// 科学函数 token 流式布局容器:按钮按可用宽度自动换行,高度随行数自适应(仿 CurrencyTagFlowView)
final class CalculatorTokenFlowView: NSView {
    /// 点击 token 回调(带回插入文本)
    var onTokenClicked: ((String) -> Void)?
    /// 点选角度单位回调(带回目标模式)
    var onAngleUnitSelected: ((CalculatorAngleMode) -> Void)?

    private var tokenButtons: [CalculatorTokenButton] = []
    /// Rad/Deg 双段开关(仅三角函数表达式显示)
    private(set) var angleUnitButtons: [CalculatorAngleMode: CalculatorTokenButton] = [:]
    /// 角度开关显隐(默认隐藏,不参与流式布局)
    private(set) var isAngleGroupHidden = true

    /// token 水平/行间距
    private static let hSpacing: CGFloat = 8
    private static let vSpacing: CGFloat = 8
    /// 双段开关组内间距
    private static let angleSegmentSpacing: CGFloat = 4

    /// 流式子项:普通 token 单粒;角度开关把 Rad/Deg 两粒胶囊并成一组,换行时不被拆开
    private struct FlowItem {
        let buttons: [CalculatorTokenButton]
        let spacing: CGFloat

        /// 组宽度(含组内间距)与组内最大高度
        var size: NSSize {
            let sizes = buttons.map { $0.intrinsicContentSize }
            let width = sizes.reduce(0) { $0 + $1.width }
                + CGFloat(max(0, buttons.count - 1)) * spacing
            return NSSize(width: width, height: sizes.map(\.height).max() ?? 0)
        }
    }

    /// 当前参与布局的子项(角度开关隐藏时排除)
    private var activeItems: [FlowItem] {
        var items = tokenButtons.map { FlowItem(buttons: [$0], spacing: 0) }
        if !isAngleGroupHidden {
            let group = [
                angleUnitButtons[.radians],
                angleUnitButtons[.degrees],
            ].compactMap { $0 }
            if !group.isEmpty {
                items.append(FlowItem(buttons: group, spacing: Self.angleSegmentSpacing))
            }
        }
        return items
    }

    /// 批量设置 token(标签 + 插入文本)
    func setTokens(_ tokens: [(label: String, insert: String)]) {
        tokenButtons.forEach { $0.removeFromSuperview() }
        tokenButtons = tokens.map { token in
            let button = CalculatorTokenButton(title: token.label, insertText: token.insert)
            button.target = self
            button.action = #selector(tokenClicked(_:))
            addSubview(button)
            return button
        }
        needsLayout = true
        invalidateIntrinsicContentSize()
    }

    /// Rad/Deg 双段开关:首次调用创建两粒胶囊,之后仅切换强调态(当前模式高亮)
    func setAngleUnit(_ mode: CalculatorAngleMode) {
        if angleUnitButtons.isEmpty {
            for unit in [CalculatorAngleMode.radians, .degrees] {
                let button = CalculatorTokenButton(
                    title: unit == .radians ? "Rad" : "Deg", insertText: "")
                button.toolTip = unit == .radians ? "Angle unit: Radians" : "Angle unit: Degrees"
                button.target = self
                button.action = #selector(angleUnitClicked(_:))
                addSubview(button)
                angleUnitButtons[unit] = button
            }
            needsLayout = true
            invalidateIntrinsicContentSize()
        }
        angleUnitButtons[.radians]?.isEmphasized = (mode == .radians)
        angleUnitButtons[.degrees]?.isEmphasized = (mode == .degrees)
    }

    /// 显隐角度开关(隐藏时不参与流式布局)
    func setAngleGroupHidden(_ hidden: Bool) {
        guard isAngleGroupHidden != hidden else { return }
        isAngleGroupHidden = hidden
        angleUnitButtons.values.forEach { $0.isHidden = hidden }
        needsLayout = true
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: NSSize {
        // 宽度交由外部约束决定,高度按当前宽度换行后自适应
        NSSize(width: NSView.noIntrinsicMetric, height: wrappedHeight(forWidth: bounds.width))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        invalidateIntrinsicContentSize()
    }

    override func layout() {
        super.layout()
        let totalHeight = placeItems(width: bounds.width)
        if abs(bounds.height - totalHeight) > 0.5 {
            invalidateIntrinsicContentSize()
        }
    }

    /// 换行测量:按可用宽度给子项定位,返回总高度与各子项位置(不落子视图帧)
    private func measureItems(width available: CGFloat)
        -> (totalHeight: CGFloat, placements: [(item: FlowItem, x: CGFloat, rowTop: CGFloat)])
    {
        let items = activeItems
        var xOffset: CGFloat = 0
        var rowTop: CGFloat = 0
        var rowHeight: CGFloat = 0
        var placements: [(item: FlowItem, x: CGFloat, rowTop: CGFloat)] = []

        for item in items {
            let size = item.size
            if xOffset > 0, xOffset + size.width > available + 0.5 {
                xOffset = 0
                rowTop += rowHeight + Self.vSpacing
                rowHeight = 0
            }
            placements.append((item, xOffset, rowTop))
            xOffset += size.width + Self.hSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return (rowTop + rowHeight, placements)
    }

    /// 落帧:把测量结果写到子视图(y 翻转为 AppKit 左下原点)
    @discardableResult
    private func placeItems(width available: CGFloat) -> CGFloat {
        let (totalHeight, placements) = measureItems(width: available)
        for placement in placements {
            // 组内从左到右排布;各粒等高,按行底边对齐
            var segmentX = placement.x
            let rowBottomY = totalHeight - placement.rowTop - placement.item.size.height
            for button in placement.item.buttons {
                let size = button.intrinsicContentSize
                button.frame = NSRect(
                    x: segmentX, y: rowBottomY, width: size.width, height: size.height)
                segmentX += size.width + placement.item.spacing
            }
        }
        return totalHeight
    }

    /// 不落子视图帧的纯高度计算(intrinsicContentSize 用)
    private func wrappedHeight(forWidth available: CGFloat) -> CGFloat {
        measureItems(width: available).totalHeight
    }

    @objc private func tokenClicked(_ sender: CalculatorTokenButton) {
        onTokenClicked?(sender.insertText)
    }

    @objc private func angleUnitClicked(_ sender: CalculatorTokenButton) {
        guard let unit = angleUnitButtons.first(where: { $0.value === sender })?.key else {
            return
        }
        onAngleUnitSelected?(unit)
    }
}

// MARK: - 计算历史行

/// 历史条目行:单行富文本「表达式 = 结果」左对齐展示;
/// 点表达式段回填输入框、点结果段复制,命中分区由 hitZone 纯函数判定
final class CalculatorHistoryRowView: NSView {
    /// 点击表达式回调(回填输入框)
    var onExpressionClicked: ((String) -> Void)?
    /// 点击结果回调(复制)
    var onResultClicked: ((String) -> Void)?

    /// 单行富文本(表达式 labelColor + 分隔 tertiary + 结果 secondary medium)
    let lineLabel = NSTextField(labelWithString: "")

    /// 条目表达式(回填用)
    private(set) var expression: String = ""
    /// 结果文本(复制用)
    private(set) var result: String = ""

    /// hover 高亮态:不盲信 enter/exit 事件,由 syncHoverWithCursor 按光标位置重算
    private var isHovered = false

    private static let rowHeight: CGFloat = 28
    /// 行左右内边距(标签铺满行宽,文本左对齐)
    static let horizontalPadding: CGFloat = 8
    private static let contentFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
    private static let resultFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    /// 表达式与结果的分隔文本(排版与命中判定共用同一常量)
    private static let separatorText = "  =  "

    /// 点击命中分区
    enum HitZone {
        case expression
        case result
    }

    /// 点击分区判定入参:三段文本的理论宽度(未截断)
    struct ZoneWidths {
        let expression: CGFloat
        let separator: CGFloat
        let result: CGFloat
    }

    init(entry: CalculatorHistoryEntry) {
        super.init(frame: .zero)
        self.expression = entry.expression
        self.result = entry.result

        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous

        lineLabel.attributedStringValue = Self.makeLineText(
            expression: entry.expression, result: entry.result)
        lineLabel.font = Self.contentFont
        // 表达式过长时中间省略:开头与结果两头都保得住
        lineLabel.lineBreakMode = .byTruncatingMiddle
        lineLabel.refusesFirstResponder = true

        addSubview(lineLabel)
        // 点击语义提示
        toolTip = "Click the expression to edit it, or the result to copy"

        // 分区点击(命中分区见 hitZone):表达式回填,结果复制
        let click = NSClickGestureRecognizer(target: self, action: #selector(rowClicked))
        addGestureRecognizer(click)
    }

    required init?(coder: NSCoder) {
        fatalError("CalculatorHistoryRowView 仅支持代码初始化")
    }

    /// 「表达式 = 结果」富文本(配色沿用旧三标签方案)
    private static func makeLineText(expression: String, result: String) -> NSAttributedString {
        let text = NSMutableAttributedString(
            string: expression,
            attributes: [.font: contentFont, .foregroundColor: NSColor.labelColor])
        text.append(NSAttributedString(
            string: separatorText,
            attributes: [.font: contentFont, .foregroundColor: NSColor.tertiaryLabelColor]))
        text.append(NSAttributedString(
            string: result,
            attributes: [.font: resultFont, .foregroundColor: NSColor.secondaryLabelColor]))
        return text
    }

    /// 三段文本宽度(NSTextField 未截断时的排版宽度,hitZone 判定基准)
    static func zoneWidths(expression: String, result: String) -> ZoneWidths {
        func width(_ string: String, font: NSFont) -> CGFloat {
            NSAttributedString(string: string, attributes: [.font: font]).size().width
        }
        return ZoneWidths(
            expression: width(expression, font: contentFont),
            separator: width(separatorText, font: contentFont),
            result: width(result, font: resultFont))
    }

    /// 点击分区判定(纯函数,便于单测):
    /// 未截断时以「 = 」中点分界,结果段命中复制,结果右侧空白归表达式(空白点击按回填处理,避免误复制);
    /// 中间省略时结果贴行尾,按行尾宽度反推命中区
    static func hitZone(x: CGFloat, widths: ZoneWidths, rowWidth: CGFloat) -> HitZone {
        let contentWidth = max(0, rowWidth - horizontalPadding * 2)
        let midX = x - horizontalPadding
        let expressionWidth = max(0, widths.expression)
        let separatorWidth = max(0, widths.separator)
        let resultWidth = max(0, widths.result)

        if expressionWidth + separatorWidth + resultWidth <= contentWidth {
            let boundary = expressionWidth + separatorWidth / 2
            let resultEnd = expressionWidth + separatorWidth + resultWidth
            return (midX >= boundary && midX < resultEnd) ? .result : .expression
        }
        // 截断态:结果贴行尾
        return midX >= contentWidth - resultWidth ? .result : .expression
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: Self.rowHeight)
    }

    override func layout() {
        super.layout()
        let bounds = self.bounds
        // 标签铺满行宽:文本左对齐,宽度不随文字理论宽度收紧
        // (旧实现按 intrinsicContentSize 收紧 + 头部截断,亚像素差即误吞结果开头数字)
        lineLabel.frame = NSRect(
            x: Self.horizontalPadding,
            y: (bounds.height - lineLabel.intrinsicContentSize.height) / 2,
            width: max(0, bounds.width - Self.horizontalPadding * 2),
            height: lineLabel.intrinsicContentSize.height)
    }

    /// 点击命中分区:结果段 → 复制,其余 → 回填表达式
    @objc private func rowClicked(_ sender: NSClickGestureRecognizer) {
        let x = sender.location(in: self).x
        let widths = Self.zoneWidths(expression: expression, result: result)
        if Self.hitZone(x: x, widths: widths, rowWidth: bounds.width) == .result {
            onResultClicked?(result)
        } else {
            onExpressionClicked?(expression)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self)
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) {
        // 滚动中滑入行的 enter 可能滞后,按光标实际位置重算
        syncHoverWithCursor()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateRowBackground()
    }

    /// 按当前光标位置重算 hover 高亮。
    /// 滚动时鼠标不动,AppKit 不会给滑走的行补发 mouseExited,导致多行同时高亮。
    func syncHoverWithCursor() {
        guard let window, window.isKeyWindow else {
            if isHovered {
                isHovered = false
                updateRowBackground()
            }
            return
        }

        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        // visibleRect 已按滚动裁剪,部分露出时不视为 hover
        let hovered = visibleRect.contains(point)

        if hovered != isHovered {
            isHovered = hovered
            updateRowBackground()
        }
    }

    private func updateRowBackground() {
        layer?.backgroundColor = isHovered ? LaunchXTheme.Color.rowHover.cgColor : nil
    }
}

// MARK: - 计算器面板

/// 计算器面板:输入表达式时替换结果列表展示——结果大字行 + 科学函数 token 流 + 持久化历史列表。
/// 所有子控件 refusesFirstResponder,点击不夺走输入框焦点。
final class CalculatorPanelView: NSView {
    // MARK: 回调
    var onInsertToken: ((String) -> Void)?
    var onAngleUnitSelected: ((CalculatorAngleMode) -> Void)?
    var onResultClick: (() -> Void)?
    var onHistoryExpressionClick: ((String) -> Void)?
    var onHistoryResultClick: ((String) -> Void)?
    var onClearHistory: (() -> Void)?

    // MARK: 子视图
    private let resultLabel = NSTextField(labelWithString: "")
    private let tokenFlowView = CalculatorTokenFlowView()
    private let historyHeaderLabel = NSTextField(labelWithString: "History")
    private let clearHistoryButton = NSButton(title: "Clear", target: nil, action: nil)
    private let historyEmptyLabel = NSTextField(labelWithString: "No calculations yet")
    private let historyScrollView = NSScrollView()
    private let historyStackView = NSStackView()

    /// 全部科学函数 token(标签 + 点击插入文本)
    private static let tokens: [(label: String, insert: String)] = [
        ("sin(", "sin("), ("cos(", "cos("), ("tan(", "tan("),
        ("asin(", "asin("), ("acos(", "acos("), ("atan(", "atan("),
        ("ln(", "ln("), ("log(", "log("), ("log₂(", "log2("),
        ("√(", "√("), ("^", "^"), ("π", "π"), ("e", "e"),
        ("!", "!"), ("%", "%"), ("ans", "ans"), ("(", "("), (")", ")"),
    ]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupSubviews()
    }

    required init?(coder: NSCoder) {
        fatalError("CalculatorPanelView 仅支持代码初始化")
    }

    // MARK: 公开更新

    /// 更新结果行:nil 显示占位符(未完成/非法表达式)
    func setResult(displayText: String?) {
        if let text = displayText {
            resultLabel.attributedStringValue = NSAttributedString(
                string: "= \(text)",
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 28, weight: .semibold),
                    .foregroundColor: NSColor.labelColor,
                ])
        } else {
            resultLabel.attributedStringValue = NSAttributedString(
                string: "= …",
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 28, weight: .semibold),
                    .foregroundColor: NSColor.tertiaryLabelColor,
                ])
        }
    }

    /// 更新 Rad/Deg 双段开关强调态(当前模式高亮)
    func setAngleUnit(_ mode: CalculatorAngleMode) {
        tokenFlowView.setAngleUnit(mode)
    }

    /// 显隐 Rad/Deg 双段开关(仅表达式含三角函数时显示)
    func setAngleUnitVisible(_ visible: Bool) {
        tokenFlowView.setAngleGroupHidden(!visible)
    }

    /// 重建历史列表(仅消费时更新,低频重建可接受)
    func setHistory(_ entries: [CalculatorHistoryEntry]) {
        historyStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        historyEmptyLabel.isHidden = !entries.isEmpty
        for entry in entries {
            let row = CalculatorHistoryRowView(entry: entry)
            row.onExpressionClicked = { [weak self] expression in
                self?.onHistoryExpressionClick?(expression)
            }
            row.onResultClicked = { [weak self] result in
                self?.onHistoryResultClick?(result)
            }
            historyStackView.addArrangedSubview(row)
            // 行宽填满栈(行 intrinsic 宽度为 noIntrinsicMetric,不约束会被压成零宽)
            row.widthAnchor.constraint(equalTo: historyStackView.widthAnchor).isActive = true
        }
    }

    // MARK: 布局搭建

    private func setupSubviews() {
        wantsLayer = true

        // 结果大字行(点击复制)
        setResult(displayText: nil)
        resultLabel.refusesFirstResponder = true
        resultLabel.lineBreakMode = .byTruncatingTail
        resultLabel.toolTip = "Click to copy"
        addSubview(resultLabel)
        let resultClick = NSClickGestureRecognizer(
            target: self, action: #selector(resultClicked))
        resultLabel.addGestureRecognizer(resultClick)

        // 科学函数 token 流
        tokenFlowView.setTokens(Self.tokens)
        tokenFlowView.onTokenClicked = { [weak self] text in
            self?.onInsertToken?(text)
        }
        tokenFlowView.onAngleUnitSelected = { [weak self] mode in
            self?.onAngleUnitSelected?(mode)
        }
        addSubview(tokenFlowView)

        // 历史区头部
        historyHeaderLabel.stringValue = "History"
        historyHeaderLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        historyHeaderLabel.textColor = .secondaryLabelColor
        historyHeaderLabel.refusesFirstResponder = true
        addSubview(historyHeaderLabel)

        clearHistoryButton.title = "Clear"
        clearHistoryButton.bezelStyle = .rounded
        clearHistoryButton.controlSize = .small
        clearHistoryButton.font = .systemFont(ofSize: 11, weight: .medium)
        clearHistoryButton.refusesFirstResponder = true
        clearHistoryButton.target = self
        clearHistoryButton.action = #selector(clearHistoryClicked)
        addSubview(clearHistoryButton)

        // 历史滚动区 + 竖向栈
        historyScrollView.hasVerticalScroller = false
        historyScrollView.drawsBackground = false
        historyScrollView.autohidesScrollers = true
        installHistoryStack()

        // 滚动时鼠标不动,tracking area 不会触发 enter/exit,需要手动同步行 hover
        historyScrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleHistoryScroll),
            name: NSView.boundsDidChangeNotification,
            object: historyScrollView.contentView)
        addSubview(historyScrollView)

        // 空历史占位
        historyEmptyLabel.stringValue = "No calculations yet"
        historyEmptyLabel.font = .systemFont(ofSize: 12, weight: .regular)
        historyEmptyLabel.textColor = .tertiaryLabelColor
        historyEmptyLabel.refusesFirstResponder = true
        addSubview(historyEmptyLabel)

        // 约束
        translatesAutoresizingMaskIntoConstraints = false
        resultLabel.translatesAutoresizingMaskIntoConstraints = false
        tokenFlowView.translatesAutoresizingMaskIntoConstraints = false
        historyHeaderLabel.translatesAutoresizingMaskIntoConstraints = false
        clearHistoryButton.translatesAutoresizingMaskIntoConstraints = false
        historyScrollView.translatesAutoresizingMaskIntoConstraints = false
        historyEmptyLabel.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            resultLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            resultLabel.topAnchor.constraint(equalTo: topAnchor),
            resultLabel.heightAnchor.constraint(equalToConstant: 36),

            tokenFlowView.leadingAnchor.constraint(equalTo: leadingAnchor),
            tokenFlowView.trailingAnchor.constraint(equalTo: trailingAnchor),
            tokenFlowView.topAnchor.constraint(equalTo: resultLabel.bottomAnchor, constant: 6),
            // token 流高度由 intrinsicContentSize 自适应(1~2 行)

            historyHeaderLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            historyHeaderLabel.topAnchor.constraint(
                equalTo: tokenFlowView.bottomAnchor, constant: 10),

            clearHistoryButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            clearHistoryButton.centerYAnchor.constraint(equalTo: historyHeaderLabel.centerYAnchor),

            historyScrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            historyScrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            historyScrollView.topAnchor.constraint(
                equalTo: historyHeaderLabel.bottomAnchor, constant: 6),
            historyScrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            historyEmptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            historyEmptyLabel.topAnchor.constraint(
                equalTo: historyHeaderLabel.bottomAnchor, constant: 20),
        ])
    }

    /// 安装历史栈为滚动区文档视图:宽度跟随滚动区,高度随内容自适应(不足时留白,超出时滚动)
    private func installHistoryStack() {
        historyStackView.orientation = .vertical
        historyStackView.spacing = 2
        historyStackView.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 4, right: 0)
        historyScrollView.documentView = historyStackView
        historyStackView.translatesAutoresizingMaskIntoConstraints = false

        let bottom = historyStackView.bottomAnchor.constraint(
            greaterThanOrEqualTo: historyScrollView.contentView.bottomAnchor)
        bottom.priority = .defaultLow  // 内容不足时允许留白,超出时产生滚动
        NSLayoutConstraint.activate([
            historyStackView.leadingAnchor.constraint(
                equalTo: historyScrollView.contentView.leadingAnchor),
            historyStackView.trailingAnchor.constraint(
                equalTo: historyScrollView.contentView.trailingAnchor),
            historyStackView.topAnchor.constraint(
                equalTo: historyScrollView.contentView.topAnchor),
            bottom,
        ])
    }

    // MARK: 滚动

    /// 滚动时按光标位置刷新可见行的 hover,清掉滑走行的残留高亮
    @objc private func handleHistoryScroll() {
        let visible = historyScrollView.contentView.documentVisibleRect
        for row in historyStackView.arrangedSubviews where visible.intersects(row.frame) {
            (row as? CalculatorHistoryRowView)?.syncHoverWithCursor()
        }
    }

    // MARK: 动作

    @objc private func resultClicked() {
        onResultClick?()
    }

    @objc private func clearHistoryClicked() {
        onClearHistory?()
    }
}
