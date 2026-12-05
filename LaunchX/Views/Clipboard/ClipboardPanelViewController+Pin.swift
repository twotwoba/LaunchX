import Cocoa

// MARK: - 贴图入口与行右键菜单

extension ClipboardPanelViewController: NSMenuDelegate {

    // MARK: - 贴图

    /// ⌘P：把选中项里的图片贴到屏幕上。
    func pinSelectedItems() {
        let selected = getSelectedItems()
        guard !selected.isEmpty else {
            NSSound.beep()
            return
        }
        pinImages(in: selected)
    }

    private func pinImages(in items: [ClipboardItem]) {
        let images = items.filter { $0.contentType == .image }
        guard !images.isEmpty else {
            NSSound.beep()
            return
        }

        for item in images {
            PinImageManager.shared.pin(item)
        }

        if !ClipboardPanelManager.shared.isPinned {
            ClipboardPanelManager.shared.hidePanel()
        }
    }

    // MARK: - 右键菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === tableView.menu else { return }

        menu.removeAllItems()
        menu.autoenablesItems = false

        // 只在真实的行上弹菜单；空白区域不展示上一选中项的菜单。
        let clickedRow = tableView.clickedRow
        guard clickedRow >= 0 else {
            contextMenuRow = -1
            return
        }

        contextMenuRow = clickedRow
        if !tableView.selectedRowIndexes.contains(clickedRow) {
            tableView.selectRowIndexes(
                IndexSet(integer: clickedRow), byExtendingSelection: false)
        }

        let items = contextItems()
        guard !items.isEmpty else { return }

        let imageItems = items.filter { $0.contentType == .image }

        menu.addItem(menuItem("粘贴", action: #selector(contextPaste)))
        menu.addItem(menuItem("粘贴为纯文本", action: #selector(contextPasteAsPlainText)))

        if !imageItems.isEmpty {
            menu.addItem(.separator())
            let title =
                imageItems.count > 1 ? "贴到屏幕上（\(imageItems.count) 张）" : "贴到屏幕上"
            menu.addItem(menuItem(title, action: #selector(contextPin)))
            if items.count == 1, imageItems.count == 1 {
                menu.addItem(menuItem("复制图片", action: #selector(contextCopyImage)))
            }
        }

        menu.addItem(.separator())
        menu.addItem(menuItem("删除", action: #selector(contextDelete)))
    }

    /// 右键目标项：优先当前多选，其次右键所在行。
    private func contextItems() -> [ClipboardItem] {
        let selected = getSelectedItems()
        if !selected.isEmpty { return selected }
        guard contextMenuRow >= 0, contextMenuRow < filteredItems.count else { return [] }
        return [filteredItems[contextMenuRow]]
    }

    private func menuItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = true
        return item
    }

    // MARK: - 菜单动作

    @objc private func contextPaste() {
        guard let item = contextItems().first else { return }
        pasteItem(item)
    }

    @objc private func contextPasteAsPlainText() {
        guard let item = contextItems().first else { return }
        pasteItemAsPlainText(item)
    }

    @objc private func contextPin() {
        pinImages(in: contextItems())
    }

    @objc private func contextCopyImage() {
        guard let item = contextItems().first, item.contentType == .image else { return }
        ClipboardService.shared.copyToClipboard(item)
    }

    @objc private func contextDelete() {
        let items = contextItems()
        guard !items.isEmpty else { return }
        ClipboardService.shared.removeItems(items)
    }
}
