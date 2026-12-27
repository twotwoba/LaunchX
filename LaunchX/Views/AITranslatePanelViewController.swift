import AppKit
import Combine
import Foundation

/// AI 翻译面板视图控制器
class AITranslatePanelViewController: NSViewController {

    // MARK: - UI 组件

    var containerView: NSView?
    private var visualEffectView: NSVisualEffectView?
    private var glassEffectView: NSView?
    /// KVO 系统外观变化（AppKit 没有对应通知，官方推荐 KVO effectiveAppearance）
    private var appearanceObservation: NSKeyValueObservation?
    private var titleBar: NSView?
    private var titleLabel: NSTextField?

    private var pinButton: NSButton?

    private var inputScrollView: NSScrollView?
    private var inputTextView: NSTextView?
    private var inputPlaceholder: NSTextField?
    private var inputHeightConstraint: NSLayoutConstraint?

    private var resultScrollView: NSScrollView?
    private var resultStackView: NSStackView?
    private var resultHeightConstraint: NSLayoutConstraint?

    private var loadingIndicator: NSProgressIndicator?

    // 是否有翻译结果
    private var hasTranslationResult: Bool = false

    /// 内容高度变化回调
    var onContentHeightChanged: ((CGFloat) -> Void)?

    // MARK: - 状态

    private var settings = AITranslateSettings.load()
    private var fromLang: TranslateLanguage = TranslateLanguage.auto
    private var toLang: TranslateLanguage = TranslateLanguage.auto
    private var cancellables = Set<AnyCancellable>()

    // 输入框高度限制
    private let inputMinHeight: CGFloat = 60
    private let inputMaxHeight: CGFloat = 120

    // MARK: - 生命周期

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        view.wantsLayer = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupBindings()
        loadSettings()

        // 监听液态玻璃设置变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLiquidGlassSettingDidChange),
            name: NSNotification.Name("enableLiquidGlassDidChange"),
            object: nil
        )

        // 监听透明度滑块变化，重应用面板底色配方
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLiquidGlassSettingDidChange),
            name: PanelGlassStyle.didChangeNotification,
            object: nil
        )

        // KVO 系统外观变化：面板常驻后台时也能收到亮/暗切换并重应用配方
        // （KVO 回调由 AppKit 在主线程派发）
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: []) {
            [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.handleLiquidGlassSettingDidChange()
            }
        }
    }

    /// 处理液态玻璃设置变化（同时响应透明度滑块与系统外观变化）
    @objc private func handleLiquidGlassSettingDidChange() {
        let useLiquidGlass =
            UserDefaults.standard.object(forKey: "enableLiquidGlass") as? Bool ?? true

        if #available(macOS 26.0, *) {
            glassEffectView?.isHidden = !useLiquidGlass
            visualEffectView?.isHidden = useLiquidGlass

            // 重应用玻璃配方（亮/暗外观 + 透明度滑块）
            if useLiquidGlass, let glass = glassEffectView as? NSGlassEffectView {
                PanelGlassStyle.apply(to: glass, appearance: NSApp.effectiveAppearance)
            }
        } else {
            // 旧版本系统：仅使用 VisualEffectView，通过切换材质模拟
            glassEffectView?.isHidden = true
            visualEffectView?.isHidden = false
        }
        // 非玻璃路径：毛玻璃材质 + 透明度（滑块对 hudWindow 模式同样生效）
        if let vev = visualEffectView, !vev.isHidden {
            PanelGlassStyle.apply(to: vev, appearance: NSApp.effectiveAppearance)
        }
    }

    deinit {
        // 清理 Combine 订阅
        cancellables.removeAll()

        // 移除所有通知观察者
        NotificationCenter.default.removeObserver(self)

        // 清理 NSTextView delegate
        inputTextView?.delegate = nil
    }

    // MARK: - UI 设置

    private func setupUI() {
        let container = NSView(frame: view.bounds)
        container.wantsLayer = true
        container.layer?.cornerRadius = LaunchXTheme.Radius.panel
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        container.autoresizingMask = [.width, .height]
        view.addSubview(container)
        self.containerView = container

        // 1. 创建传统毛玻璃层
        let vev = NSVisualEffectView(frame: container.bounds)
        vev.material = .hudWindow
        vev.autoresizingMask = [.width, .height]
        vev.blendingMode = .behindWindow
        vev.state = .active
        vev.wantsLayer = true
        vev.layer?.cornerRadius = LaunchXTheme.Radius.panel
        vev.layer?.cornerCurve = .continuous
        vev.layer?.masksToBounds = true
        vev.layer?.borderWidth = 0
        container.addSubview(vev)
        self.visualEffectView = vev

        // 2. 在 macOS 26+ 上预创建液态玻璃层
        if #available(macOS 26.0, *) {
            let gev = NSGlassEffectView(frame: container.bounds)
            gev.autoresizingMask = [.width, .height]
            gev.wantsLayer = true
            gev.layer?.cornerRadius = LaunchXTheme.Radius.panel
            gev.layer?.cornerCurve = .continuous
            gev.layer?.masksToBounds = true
            gev.layer?.borderWidth = 0
            container.addSubview(gev)
            self.glassEffectView = gev
            // 共享玻璃配方：亮色 clear+染色 / 暗色 regular（透明度统一由设置控制）
            PanelGlassStyle.apply(to: gev, appearance: NSApp.effectiveAppearance)
        }

        setupTitleBar()
        setupInputArea()
        setupResultArea()
        setupLoadingIndicator()

        // 初始同步状态
        handleLiquidGlassSettingDidChange()
    }

    private func setupTitleBar() {
        guard let containerView = containerView else { return }

        let bar = NSView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(bar)
        self.titleBar = bar

        // 标题
        let label = NSTextField(labelWithString: "AI 翻译")
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(label)
        self.titleLabel = label

        // 固定按钮
        let btn = NSButton()
        btn.image = NSImage(systemSymbolName: "pin", accessibilityDescription: "固定")
        btn.bezelStyle = .inline
        btn.isBordered = false
        btn.target = self
        btn.action = #selector(togglePin)
        btn.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(btn)
        self.pinButton = btn

        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: containerView.topAnchor),
            bar.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),

            label.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 16),

            btn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            btn.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            btn.widthAnchor.constraint(equalToConstant: 24),
            btn.heightAnchor.constraint(equalToConstant: 24),
        ])
    }

    private func setupInputArea() {
        guard let containerView = containerView, let titleBar = titleBar else { return }

        // 输入滚动视图
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.backgroundColor = .clear
        scroll.drawsBackground = false
        scroll.horizontalScrollElasticity = .none
        scroll.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(scroll)
        self.inputScrollView = scroll

        // 输入区卡片背景
        let card = RoundedCardView()
        card.cornerRadiusValue = LaunchXTheme.Radius.row
        card.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(card, positioned: .below, relativeTo: scroll)

        // 输入文本视图
        let tv = NSTextView()
        tv.minSize = NSSize(width: 0, height: inputMinHeight)
        tv.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.containerSize = NSSize(
            width: 0, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainerInset = NSSize(width: 8, height: 8)
        tv.font = .systemFont(ofSize: 15)
        tv.textColor = .labelColor
        tv.backgroundColor = .clear
        tv.drawsBackground = false
        tv.isRichText = false
        tv.allowsUndo = true
        tv.delegate = self
        scroll.documentView = tv
        self.inputTextView = tv

        // 占位符
        let placeholder = NSTextField(labelWithString: "输入文本，⏎ 翻译，↑↓ 翻看历史记录")
        placeholder.font = .systemFont(ofSize: 15)
        placeholder.textColor = NSColor.placeholderTextColor
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(placeholder)
        self.inputPlaceholder = placeholder

        let constraint = scroll.heightAnchor.constraint(equalToConstant: inputMinHeight)
        self.inputHeightConstraint = constraint

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: titleBar.bottomAnchor, constant: 4),
            scroll.leadingAnchor.constraint(
                equalTo: containerView.leadingAnchor, constant: 16),
            scroll.trailingAnchor.constraint(
                equalTo: containerView.trailingAnchor, constant: -16),
            constraint,

            card.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: -4),
            card.trailingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: 4),
            card.topAnchor.constraint(equalTo: scroll.topAnchor, constant: -6),
            card.bottomAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 6),

            placeholder.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 8),
            placeholder.leadingAnchor.constraint(
                equalTo: scroll.leadingAnchor, constant: 8),
        ])
    }

    private func setupResultArea() {
        guard let containerView = containerView, let inputScrollView = inputScrollView else { return }

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.backgroundColor = .clear
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(scroll)
        self.resultScrollView = scroll

        // 使用 flipped view 让内容从顶部开始
        let flippedContainer = FlippedView()
        flippedContainer.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.setHuggingPriority(.required, for: .vertical)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setHuggingPriority(.defaultLow, for: .horizontal)
        flippedContainer.addSubview(stack)
        self.resultStackView = stack

        // 让 flippedContainer 自动适应 stackView 的高度，确保点击事件能穿透到子视图
        NSLayoutConstraint.activate([
            stack.bottomAnchor.constraint(equalTo: flippedContainer.bottomAnchor)
        ])

        scroll.documentView = flippedContainer

        // 初始状态下结果区域高度为 0（优先级低于底部约束，这样展开时可以正常工作）
        let constraint = scroll.heightAnchor.constraint(equalToConstant: 0)
        constraint.priority = .defaultHigh
        self.resultHeightConstraint = constraint

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: inputScrollView.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            scroll.bottomAnchor.constraint(
                equalTo: containerView.bottomAnchor, constant: -8),

            stack.topAnchor.constraint(equalTo: flippedContainer.topAnchor),
            stack.leadingAnchor.constraint(equalTo: flippedContainer.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: flippedContainer.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: flippedContainer.widthAnchor),

            flippedContainer.widthAnchor.constraint(equalTo: scroll.widthAnchor),
        ])

        // 初始激活高度约束
        constraint.isActive = true

        // 初始状态隐藏结果区域
        scroll.isHidden = true
    }

    private func setupLoadingIndicator() {
        guard let containerView = containerView, let titleBar = titleBar, let pinButton = pinButton
        else { return }

        let indicator = NSProgressIndicator()
        indicator.style = .spinning
        indicator.controlSize = .small
        indicator.isHidden = true
        indicator.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(indicator)
        self.loadingIndicator = indicator

        NSLayoutConstraint.activate([
            indicator.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            indicator.trailingAnchor.constraint(equalTo: pinButton.leadingAnchor, constant: -8),
            indicator.widthAnchor.constraint(equalToConstant: 16),
            indicator.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    // MARK: - 数据绑定

    private func setupBindings() {
        AITranslateService.shared.$isTranslating
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isTranslating in
                self?.updateLoadingState(isTranslating)
            }
            .store(in: &cancellables)
    }

    private func loadSettings() {
        settings = AITranslateSettings.load()
        fromLang = settings.defaultFromLang
        toLang = settings.defaultToLang
        updateServicesDisplay()
    }

    /// 刷新设置（面板显示时调用）
    func reloadSettings() {
        settings = AITranslateSettings.load()
        // 不再自动显示服务列表，等有翻译结果时再显示
    }

    /// 重置面板状态（清空输入和结果）
    func resetPanelState() {
        // 清空输入
        if let tv = inputTextView {
            tv.string = ""
        }
        if let placeholder = inputPlaceholder {
            placeholder.isHidden = false
        }
        updateInputHeight()

        // 清空结果
        if let stack = resultStackView {
            for view in stack.arrangedSubviews {
                stack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
        }

        // 收起结果区域
        hasTranslationResult = false
        collapseResultArea()
    }

    /// 收起结果区域
    private func collapseResultArea() {
        if let scrollView = resultScrollView {
            scrollView.isHidden = true
        }
        if let constraint = resultHeightConstraint {
            constraint.isActive = true
        }
        view.layoutSubtreeIfNeeded()

        // 调整窗口为紧凑高度
        if let window = view.window {
            let compactHeight: CGFloat = 180
            var frame = window.frame
            if frame.height > compactHeight {
                frame.origin.y += (frame.height - compactHeight)
                frame.size.height = compactHeight
                window.setFrame(frame, display: true, animate: true)
            }
        }
    }

    // MARK: - 公开方法

    func setInputText(_ text: String) {
        inputTextView?.string = text
        inputPlaceholder?.isHidden = !text.isEmpty
        updateInputHeight()
    }

    func focusInput() {
        if let tv = inputTextView {
            view.window?.makeFirstResponder(tv)
        }
    }

    func performTranslation() {
        guard let tv = inputTextView else { return }
        let text = tv.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        translate(text: text)
    }

    func updatePinnedState(_ isPinned: Bool) {
        let imageName = isPinned ? "pin.fill" : "pin"
        if let btn = pinButton {
            btn.image = NSImage(systemSymbolName: imageName, accessibilityDescription: "固定")
        }
    }

    // MARK: - 输入框高度自适应

    private func updateInputHeight() {
        guard let tv = inputTextView,
            let layoutManager = tv.layoutManager,
            let textContainer = tv.textContainer
        else { return }

        layoutManager.ensureLayout(for: textContainer)
        let textHeight = layoutManager.usedRect(for: textContainer).height
        let newHeight = min(max(textHeight + 16, inputMinHeight), inputMaxHeight)

        if let constraint = inputHeightConstraint {
            if constraint.constant != newHeight {
                constraint.constant = newHeight
                view.layoutSubtreeIfNeeded()
                updateContentHeight()
            }
        }
    }

    // MARK: - 翻译逻辑

    private func translate(text: String) {
        // 重新加载设置确保最新
        settings = AITranslateSettings.load()

        guard
            let modelConfig = settings.modelConfigs.first(where: { $0.isDefault })
                ?? settings.modelConfigs.first
        else {
            showError("请先在设置中配置 AI 模型")
            return
        }

        let isSingleWord = AITranslateService.shared.isSingleWord(text)
        let detectedLang = AITranslateService.shared.detectLanguage(text)
        let isEnglishToChineseWord = isSingleWord && detectedLang == .english

        // 根据是否为单词决定显示哪些服务
        showServicesWithLoading(showWordTranslate: isEnglishToChineseWord)

        // 开始新的翻译会话
        AITranslateService.shared.startNewTranslation(
            text: text, fromLang: fromLang, toLang: toLang)

        // 执行 AI 翻译
        if let aiConfig = settings.serviceConfigs.first(where: {
            $0.serviceType == .aiTranslate && $0.isEnabled
        }) {
            translateWithService(
                text: text, serviceConfig: aiConfig, modelConfig: modelConfig,
                isWordMode: isEnglishToChineseWord)
        }

        // 只有英文单词才执行单词翻译
        if isEnglishToChineseWord {
            if let wordConfig = settings.serviceConfigs.first(where: {
                $0.serviceType == .wordTranslate && $0.isEnabled
            }) {
                translateWithService(
                    text: text, serviceConfig: wordConfig, modelConfig: modelConfig,
                    isWordMode: false)
            }
        }
    }

    private func translateWithService(
        text: String,
        serviceConfig: TranslateServiceConfig,
        modelConfig: AIModelConfig,
        isWordMode: Bool = false
    ) {
        var effectiveServiceConfig = serviceConfig

        // 单词模式下，AI 翻译使用特殊的例句 prompt
        if isWordMode && serviceConfig.serviceType == .aiTranslate {
            effectiveServiceConfig = TranslateServiceConfig(
                id: serviceConfig.id,
                name: serviceConfig.name,
                serviceType: serviceConfig.serviceType,
                systemPrompt:
                    "You are a language learning assistant. When given an English word, provide 2-3 example sentences showing how native speakers use this word in daily life or popular TV shows/movies. Format: just the English sentences with Chinese translations, no explanations needed. Keep it concise.",
                userPromptTemplate:
                    "Give me 2-3 natural example sentences for the word \"{text}\" as used by native English speakers in daily conversation or TV shows/movies. Include Chinese translation for each sentence.",
                modelConfigId: serviceConfig.modelConfigId,
                isEnabled: serviceConfig.isEnabled
            )
        }
        // 其他情况使用用户配置的 prompt

        AITranslateService.shared.translate(
            text: text,
            fromLang: fromLang,
            toLang: toLang,
            serviceConfig: effectiveServiceConfig,
            modelConfig: modelConfig
        ) { [weak self] result in
            guard let self = self else { return }

            switch result {
            case .success(let translation):
                self.updateServiceResult(
                    serviceConfig: serviceConfig, content: translation, isError: false)
            case .failure(let error):
                self.updateServiceResult(
                    serviceConfig: serviceConfig, content: error.localizedDescription, isError: true
                )
            }
        }
    }

    // MARK: - 服务显示

    private func updateServicesDisplay() {
        guard let stack = resultStackView else { return }

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let enabledServices = settings.serviceConfigs.filter { $0.isEnabled }

        if enabledServices.isEmpty {
            let emptyLabel = NSTextField(labelWithString: "暂无启用的翻译服务")
            emptyLabel.font = .systemFont(ofSize: 13)
            emptyLabel.textColor = .secondaryLabelColor
            emptyLabel.translatesAutoresizingMaskIntoConstraints = false

            let wrapper = NSView()
            wrapper.translatesAutoresizingMaskIntoConstraints = false
            wrapper.addSubview(emptyLabel)
            NSLayoutConstraint.activate([
                emptyLabel.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 16),
                emptyLabel.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 16),
                emptyLabel.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -16),
            ])
            stack.addArrangedSubview(wrapper)
            return
        }

        for (index, service) in enabledServices.enumerated() {
            let serviceView = createServiceRowView(service: service, isLoading: false, content: nil)
            stack.addArrangedSubview(serviceView)
            serviceView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

            if index < enabledServices.count - 1 {
                let separator = createSeparator()
                stack.addArrangedSubview(separator)
                separator.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive =
                    true
            }
        }
    }

    private func showServicesWithLoading(showWordTranslate: Bool) {
        guard let stack = resultStackView else { return }

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        // 根据参数过滤要显示的服务
        var enabledServices = settings.serviceConfigs.filter { config in
            guard config.isEnabled else { return false }
            if config.serviceType == .wordTranslate && !showWordTranslate {
                return false
            }
            return true
        }

        // 固定顺序：单词翻译在前，AI翻译在后
        enabledServices.sort { s1, s2 in
            if s1.serviceType == .wordTranslate && s2.serviceType != .wordTranslate {
                return true
            }
            if s1.serviceType != .wordTranslate && s2.serviceType == .wordTranslate {
                return false
            }
            return false
        }

        for (index, service) in enabledServices.enumerated() {
            let serviceView = createServiceRowView(service: service, isLoading: true, content: nil)
            serviceView.identifier = NSUserInterfaceItemIdentifier("service_\(service.id)")
            stack.addArrangedSubview(serviceView)
            serviceView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

            if index < enabledServices.count - 1 {
                let separator = createSeparator()
                stack.addArrangedSubview(separator)
                separator.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive =
                    true
            }
        }

        // 展开结果区域
        hasTranslationResult = true
        expandResultArea()
    }

    /// 展开结果区域
    private func expandResultArea() {
        if let scrollView = resultScrollView {
            scrollView.isHidden = false
        }
        if let constraint = resultHeightConstraint {
            constraint.isActive = false
        }
        view.layoutSubtreeIfNeeded()

        // 延迟计算内容高度，等布局完成
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.updateContentHeight()
        }
    }

    /// 计算并更新内容高度
    private func updateContentHeight() {
        view.layoutSubtreeIfNeeded()

        // 计算各部分高度
        let titleBarHeight: CGFloat = 44
        let inputHeight: CGFloat = inputHeightConstraint?.constant ?? 60
        let padding: CGFloat = 30  // 上下间距

        // 计算结果区域的实际内容高度
        var resultContentHeight: CGFloat = 0
        if let stack = resultStackView {
            for subview in stack.arrangedSubviews {
                resultContentHeight += subview.fittingSize.height
            }
        }

        // 给结果区域一些额外空间
        resultContentHeight += 16

        let totalHeight =
            titleBarHeight + inputHeight + resultContentHeight + padding

        // 回调通知面板调整高度
        onContentHeightChanged?(totalHeight)
    }

    private func updateServiceResult(
        serviceConfig: TranslateServiceConfig, content: String, isError: Bool
    ) {
        guard let stack = resultStackView else { return }
        let identifier = NSUserInterfaceItemIdentifier("service_\(serviceConfig.id)")

        for (index, subview) in stack.arrangedSubviews.enumerated() {
            if subview.identifier == identifier {
                stack.removeArrangedSubview(subview)
                subview.removeFromSuperview()

                let newView = createServiceRowView(
                    service: serviceConfig, isLoading: false, content: content, isError: isError)
                newView.identifier = identifier
                stack.insertArrangedSubview(newView, at: index)
                newView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                break
            }
        }

        // 内容更新后重新计算高度
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.updateContentHeight()
        }
    }

    private func createServiceRowView(
        service: TranslateServiceConfig, isLoading: Bool, content: String?, isError: Bool = false
    ) -> NSView {
        return TranslateCellView(
            service: service,
            isLoading: isLoading,
            content: content,
            isError: isError
        )
    }

    private func createSeparator() -> NSView {
        let separator = NSView()
        separator.wantsLayer = true
        separator.layer?.backgroundColor = LaunchXTheme.Color.separator.cgColor
        separator.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            separator.heightAnchor.constraint(equalToConstant: 1)
        ])
        return separator
    }

    private func showError(_ message: String) {
        guard let stack = resultStackView else { return }

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let errorLabel = NSTextField(labelWithString: message)
        errorLabel.font = .systemFont(ofSize: 13)
        errorLabel.textColor = .systemRed
        errorLabel.translatesAutoresizingMaskIntoConstraints = false

        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(errorLabel)
        NSLayoutConstraint.activate([
            errorLabel.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 16),
            errorLabel.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 16),
            errorLabel.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -16),
        ])
        stack.addArrangedSubview(wrapper)
    }

    private func updateLoadingState(_ isLoading: Bool) {
        guard let indicator = loadingIndicator else { return }
        indicator.isHidden = !isLoading
        if isLoading {
            indicator.startAnimation(nil)
        } else {
            indicator.stopAnimation(nil)
        }
    }

    // MARK: - 操作

    @objc private func togglePin() {
        AITranslatePanelManager.shared.togglePinned()
    }

}

// MARK: - FlippedView

/// 用于让 NSScrollView 的内容从顶部开始排列
class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - NSTextViewDelegate

extension AITranslatePanelViewController: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        if let tv = inputTextView {
            inputPlaceholder?.isHidden = !tv.string.isEmpty
        }
        updateInputHeight()

        if AITranslateService.shared.currentHistoryIndex >= 0 {
            AITranslateService.shared.resetHistoryNavigation()
        }
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            performTranslation()
            AITranslateService.shared.resetHistoryNavigation()
            return true
        }

        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            AITranslatePanelManager.shared.forceHidePanel()
            return true
        }

        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            if let item = AITranslateService.shared.navigateHistory(direction: 1) {
                if let tv = inputTextView {
                    tv.string = item.sourceText
                }
                inputPlaceholder?.isHidden = true
                updateInputHeight()
                // 显示历史记录中的翻译结果
                showHistoryTranslationResult(item)
            }
            return true
        }

        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            if let item = AITranslateService.shared.navigateHistory(direction: -1) {
                if let tv = inputTextView {
                    tv.string = item.sourceText
                }
                inputPlaceholder?.isHidden = true
                updateInputHeight()
                // 显示历史记录中的翻译结果
                showHistoryTranslationResult(item)
            } else {
                if let tv = inputTextView {
                    tv.string = ""
                }
                inputPlaceholder?.isHidden = false
                updateInputHeight()
                // 清空结果区域
                collapseResultArea()
            }
            return true
        }

        return false
    }

    /// 显示历史记录中的翻译结果
    func showHistoryTranslationResult(_ item: TranslateHistoryItem) {
        guard let stack = resultStackView else { return }

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let settings = AITranslateSettings.load()

        // 如果有多个服务结果，显示所有结果
        if let serviceResults = item.serviceResults, !serviceResults.isEmpty {
            // 固定顺序：单词翻译在前，AI翻译在后
            let sortedResults: [TranslateServiceResult] = serviceResults.sorted { r1, r2 in
                if r1.serviceType == TranslateServiceType.wordTranslate
                    && r2.serviceType != TranslateServiceType.wordTranslate
                {
                    return true
                }
                if r1.serviceType != TranslateServiceType.wordTranslate
                    && r2.serviceType == TranslateServiceType.wordTranslate
                {
                    return false
                }
                return false
            }

            for (index, result) in sortedResults.enumerated() {
                // 找到对应的服务配置
                if let serviceConfig: TranslateServiceConfig = settings.serviceConfigs.first(
                    where: {
                        $0.serviceType == result.serviceType && $0.isEnabled
                    })
                {
                    // 对于单词翻译，在翻译结果前加上原始单词
                    var displayText: String = result.translatedText
                    if result.serviceType == TranslateServiceType.wordTranslate {
                        displayText = "「\(item.sourceText)」\n\n\(result.translatedText)"
                    }

                    let serviceView = createServiceRowView(
                        service: serviceConfig, isLoading: false, content: displayText)
                    serviceView.identifier = NSUserInterfaceItemIdentifier(
                        "service_\(serviceConfig.id)")
                    stack.addArrangedSubview(serviceView)
                    serviceView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

                    // 添加分隔线
                    if index < sortedResults.count - 1 {
                        let separator = createSeparator()
                        stack.addArrangedSubview(separator)
                        separator.widthAnchor.constraint(equalTo: stack.widthAnchor)
                            .isActive = true
                    }
                }
            }
        } else {
            // 向后兼容：旧的历史记录格式
            if let serviceConfig = settings.serviceConfigs.first(where: {
                $0.serviceType == item.serviceType && $0.isEnabled
            }) {
                // 对于单词翻译，在翻译结果前加上原始单词
                var displayText: String = item.translatedText
                if item.serviceType == TranslateServiceType.wordTranslate {
                    displayText = "「\(item.sourceText)」\n\n\(item.translatedText)"
                }

                let serviceView = createServiceRowView(
                    service: serviceConfig, isLoading: false, content: displayText)
                serviceView.identifier = NSUserInterfaceItemIdentifier(
                    "service_\(serviceConfig.id)")
                stack.addArrangedSubview(serviceView)
                serviceView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive =
                    true
            } else {
                // 如果找不到对应的服务配置，使用默认显示
                let defaultConfig = TranslateServiceConfig.defaultAITranslate
                var displayText: String = item.translatedText
                if item.serviceType == TranslateServiceType.wordTranslate {
                    displayText = "「\(item.sourceText)」\n\n\(item.translatedText)"
                }

                let serviceView = createServiceRowView(
                    service: defaultConfig, isLoading: false, content: displayText)
                stack.addArrangedSubview(serviceView)
                serviceView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive =
                    true
            }
        }

        // 展开结果区域
        hasTranslationResult = true
        expandResultArea()
    }
}
