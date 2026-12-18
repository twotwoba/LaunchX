import AppKit

// MARK: - Keyboard Handling

extension SearchPanelViewController {
    // MARK: - Keyboard Handling

    func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        // 快捷操作模式下优先处理
        if isInQuickActionsMode {
            if let reminderView = reminderActionView {
                reminderView.keyDown(with: event)
                return nil
            }
            return handleQuickActionsKeyEvent(event)
        }

        // 检查输入法是否正在组合输入（如中文输入法）
        var isComposing = false
        if let fieldEditor = searchField.currentEditor() as? NSTextView {
            isComposing = fieldEditor.markedRange().length > 0
        }

        switch Int(event.keyCode) {
        case 51:  // Delete - IDE 项目模式、文件夹打开模式、网页直达 Query 模式、实用工具模式、书签模式、2FA 模式、表情包模式或收藏模式下，输入框为空时退出
            if isComposing { return event }
            // URL 模式和 Base64 模式使用独立文本框，delete 键由文本框处理，不退出
            if isInUtilityMode
                && (currentUtilityIdentifier == "url" || currentUtilityIdentifier == "base64")
            {
                return event
            }
            if (isInIDEProjectMode || isInFolderOpenMode || isInWebLinkQueryMode || isInUtilityMode
                || isInBookmarkMode || isIn2FAMode || activeAITarget != nil)
                && searchField.stringValue.isEmpty
            {
                if isInIDEProjectMode {
                    exitIDEProjectMode()
                } else if isInFolderOpenMode {
                    exitFolderOpenMode()
                } else if isInWebLinkQueryMode {
                    exitWebLinkQueryMode()
                } else if isInUtilityMode {
                    exitUtilityMode()
                } else if isInBookmarkMode {
                    exitBookmarkMode()
                } else if isIn2FAMode {
                    exit2FAMode()
                } else if activeAITarget != nil {
                    exitAIMode()
                }
                return nil
            }
            return event
        case 48:  // Tab - 进入 IDE 项目模式、文件夹打开模式、网页直达 Query 模式或书签模式
            if isComposing { return event }
            // 计算器面板模式:结果列表已被面板替换,Tab 不对隐藏列表项生效
            if isCalculatorModeActive {
                return nil
            }
            if !isInIDEProjectMode && !isInFolderOpenMode && !isInWebLinkQueryMode
                && !isInBookmarkMode && !isIn2FAMode && activeAITarget == nil
            {
                // 检查当前选中项是否有扩展功能
                guard results.indices.contains(selectedIndex) else {
                    // 没有选中任何项目，忽略 Tab 键
                    return nil
                }
                let item = results[selectedIndex]

                // 检查是否为书签入口
                if item.isBookmarkEntry {
                    enterBookmarkMode()
                    return nil
                }

                // 检查是否为 2FA 入口
                if item.is2FAEntry {
                    enter2FAMode()
                    return nil
                }

                // 检查是否为 Claude Code 入口
                if item.isClaudeCodeEntry {
                    enterClaudeCodeMode()
                    return nil
                }

                // 检查是否为 Codex 入口
                if item.isCodexEntry {
                    enterCodexMode()
                    return nil
                }

                // 新 AI CLI 入口
                if let target = item.aiEntryTarget {
                    enterAIMode(target)
                    return nil
                }

                // 检查是否为 IDE（有项目列表扩展）
                if let ideType = IDEType.detect(from: item.path) {
                    let projects = IDERecentProjectsService.shared.getRecentProjects(
                        for: ideType, limit: 20)
                    if !projects.isEmpty {
                        // 进入 IDE 项目模式
                        if tryEnterIDEProjectMode() {
                            return nil
                        }
                    }
                }

                // 检查是否为文件夹（有打开方式扩展）
                let isApp = item.path.hasSuffix(".app")
                if item.isDirectory && !isApp {
                    let openers = IDERecentProjectsService.shared.getAvailableFolderOpeners()
                    if !openers.isEmpty {
                        // 进入文件夹打开模式
                        if tryEnterFolderOpenMode() {
                            return nil
                        }
                    }
                }

                // 检查是否为网页直达且支持 query 扩展
                if item.isWebLink && item.supportsQueryExtension {
                    if tryEnterWebLinkQueryMode(for: item) {
                        return nil
                    }
                }

                // 检查是否为实用工具
                if item.isUtility {
                    if tryEnterUtilityMode(for: item) {
                        return nil
                    }
                }

                // 当前选中项没有扩展功能，忽略 Tab 键（阻止焦点切换）
                return nil
            }
            // 已经在扩展模式中，忽略 Tab 键
            return nil
        case 125:  // Down arrow
            if isComposing { return event }  // 让输入法处理
            // 计算器面板模式:终端式回溯历史表达式(↓ 更新,越过最新回到原文)
            if isCalculatorModeActive {
                recallHistoryStep(older: false)
                return nil
            }
            moveSelectionDown()
            return nil
        case 126:  // Up arrow
            if isComposing { return event }  // 让输入法处理
            // 计算器面板模式:终端式回溯历史表达式(↑ 更旧)
            if isCalculatorModeActive {
                recallHistoryStep(older: true)
                return nil
            }
            moveSelectionUp()
            return nil
        case 123:  // Left arrow
            if isComposing { return event }
            return event
        case 124:  // Right arrow
            if isComposing { return event }
            return event
        case 53:  // Escape
            if isComposing { return event }  // 让输入法取消
            // 如果在 IDE 项目模式或文件夹打开模式，先退出该模式
            if isInIDEProjectMode {
                exitIDEProjectMode()
                return nil
            }
            if isInFolderOpenMode {
                exitFolderOpenMode()
                return nil
            }
            if isInWebLinkQueryMode {
                exitWebLinkQueryMode()
                return nil
            }
            if isInUtilityMode {
                exitUtilityMode()
                return nil
            }
            if activeAITarget != nil {
                exitAIMode()
                return nil
            }
            PanelManager.shared.hidePanel()
            return nil
        case 36:  // Return
            if isComposing { return event }  // 让输入法确认输入

            // 计算器有结果:⏎ 把结果带回输入框续算(面板保持),⌘⏎ 复制并收起(ans 均更新)
            if calculatorResult != nil {
                if event.modifierFlags.contains(.command) {
                    consumeCalculatorResult()
                    PanelManager.shared.hidePanel()
                } else {
                    carryCalculatorResult()
                }
                return nil
            }

            // 汇率预览有结果时，回车复制换算结果
            if let conversion = currencyConversion {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(conversion.copyText, forType: .string)

                // 复制后退出
                PanelManager.shared.hidePanel()
                return nil
            }

            // 币种胶囊模式下无换算结果(如行情未返回)时,回车不误开列表项,仅收起面板
            if isCurrencyTagModeActive {
                PanelManager.shared.hidePanel()
                return nil
            }

            // 计算器面板模式:结果列表已被面板替换,未出结果时不误触隐藏的列表项
            if isCalculatorModeActive {
                return nil
            }

            openSelected()
            return nil
        default:
            // 汇率预览有结果时，"=" 将换算数值带回输入框继续计算
            if event.characters == "=", let conversion = currencyConversion {
                searchField.stringValue = conversion.fillValue
                clearInlinePreview()
                // 触发一次搜索（与计算器回填行为保持一致）
                performSearch(conversion.fillValue)
                return nil
            }
            // 输入 '=' 且计算器有结果:与 ⏎ 同义,带回结果续算(提交历史 + ans)
            if event.characters == "=" && calculatorResult != nil {
                carryCalculatorResult()
                return nil
            }
            // Ctrl+N / Ctrl+P / Ctrl+F / Ctrl+B
            if event.modifierFlags.contains(.control) {
                if event.keyCode == 45 {  // N - 下
                    moveSelectionDown()
                    return nil
                } else if event.keyCode == 35 {  // P - 上
                    moveSelectionUp()
                    return nil
                } else if event.keyCode == 3 {  // F - 右
                    // 右移光标
                } else if event.keyCode == 11 {  // B - 左
                    // 左移光标
                }
            }
            // Cmd+K - 快捷操作面板
            if event.modifierFlags.contains(.command) && event.keyCode == 40 {
                if isInQuickActionsMode {
                    hideQuickActions()
                } else {
                    tryShowQuickActions()
                }
                return nil
            }
            // Cmd+, - 打开设置（菜单栏图标被隐藏时的设置入口兜底）
            if event.modifierFlags.contains(.command) && event.keyCode == 43 {
                PanelManager.shared.hidePanel()
                // 打开设置时恢复权限检查（与菜单栏入口行为一致）
                PermissionService.shared.startPeriodicCheck()
                NSApp.activate(ignoringOtherApps: true)
                NotificationCenter.default.post(name: .openSettingsNotification, object: nil)
                return nil
            }
            // 注：此处曾有另两段与上方重复的 '=' 处理死代码（同层 switch 内不可达），已合并为上面一段
            return event
        }
    }

    func moveSelectionDown() {
        guard !results.isEmpty else { return }
        var newIndex = selectedIndex + 1
        // 跳过分组标题
        while newIndex < results.count && results[newIndex].isSectionHeader {
            newIndex += 1
        }
        if newIndex < results.count {
            let oldIndex = selectedIndex
            selectedIndex = newIndex
            tableView.selectRowIndexes(
                IndexSet(integer: selectedIndex), byExtendingSelection: false)
            scrollToKeepSelectionCentered()
            // 只刷新变化的行而不是全量 reloadData
            let columnIndexes = IndexSet(integer: 0)
            tableView.reloadData(
                forRowIndexes: IndexSet([oldIndex, newIndex]), columnIndexes: columnIndexes)
            updateShortcutHint()
        }
    }

    func moveSelectionUp() {
        guard !results.isEmpty else { return }
        var newIndex = selectedIndex - 1
        // 跳过分组标题
        while newIndex >= 0 && results[newIndex].isSectionHeader {
            newIndex -= 1
        }
        if newIndex >= 0 {
            let oldIndex = selectedIndex
            selectedIndex = newIndex
            tableView.selectRowIndexes(
                IndexSet(integer: selectedIndex), byExtendingSelection: false)
            scrollToKeepSelectionCentered()
            // 只刷新变化的行而不是全量 reloadData
            let columnIndexes = IndexSet(integer: 0)
            tableView.reloadData(
                forRowIndexes: IndexSet([oldIndex, newIndex]), columnIndexes: columnIndexes)
            updateShortcutHint()
        }
    }

}
