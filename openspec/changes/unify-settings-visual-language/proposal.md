## Why

设置窗口六个标签页长期由不同时期的功能需求各自实现，视觉语言已经分裂：

- 「通用 / 性能」使用卡片流（`SettingsCard` + `SettingsCardRow` + 左标签右控件），「搜索 / 高级扩展」用 `List(.bordered)`、`DisclosureGroup` 与裸 `Divider()` 分组，「工具管理」是斑马纹表格，「AI 管理」是右对齐 140pt 标签的表单。
- 三套侧边栏条目（`SidebarItem` / `AITargetSidebarItem` / `ExtensionSidebarItem`）实现近乎相同却各自维护；选中态、图标尺寸、内边距彼此漂移。
- 同义控件出现多种写法：开关有 `.checkbox` 与 `.switch` 混用，说明文字有 `.caption` 与 `.subheadline` 混用，分组有卡片、`Group + Divider`、`List` 三种。
- 参考页自身也不一致：性能页用系统 `Divider()` 与自绘 `StatRow`，权限区绕过 `SettingsCard` 另画一套圆角容器。

结果是同一窗口内切换标签页时，标题高度、左边缘、行高、分隔线位置都会跳动，难以让用户形成稳定的空间预期。

## What Changes

- **确立一套设置页视觉规范**（新增 capability `settings-visual-language`）：侧边栏 → 面板头 → 卡片流三层骨架；统一 20pt 面板内边距、16pt 卡片间距、12pt 卡片圆角、14pt 卡片内容内边距。
- **新增共享组件**：
  - `SettingsSidebarContainer` / `SettingsSidebarSectionHeader` / `SettingsSidebarItem` / `SettingsSidebarIcon` / `SettingsSidebarFooter`：合并三套侧边栏实现。
  - `SettingsPaneHeader`：图标 + 标题 + 药丸标记 + 说明行 + 右侧操作 + 分隔线，替代各页面手写头部。
  - `SettingsPaneScroll`：统一滚动容器与卡片间距。
  - `SettingsListRow`：图标 + 标题/副标题 + 悬停感知的右侧操作，用于 Provider / MCP / Skills / 书签 / 忽略应用 / 工具等列表。
  - `SettingsEmptyState` / `SettingsFootnote` / `SettingsSearchField`：统一空状态、提示与搜索框。
  - `SettingsCard` 扩展：`accessory`（标题右侧附件）、自定义 `header`（分区折叠卡）、`contentPadding`（列表卡）、`SettingsCardDivider(leadingInset:)`。
- **四个标签页重排版**（保留全部交互能力）：
  - 搜索：侧边栏换用共享条目与渐变图标；五个面板改为「面板头 + 卡片」；`List` / `DisclosureGroup` 改为卡片与列表行；新增「索引」卡片展示已索引文档/应用/文件与上次更新时间。
  - 工具管理：表格改为「分区卡片 + 保留列对齐」；去掉斑马纹，改用悬停高亮与卡片内分隔线；列宽收敛为 `ToolRowMetrics` 单一来源；拖拽高亮改为圆角虚线。
  - AI 管理：详情页头部、通用设置、页签与四个子列表卡片化；自绘 tabBar 改为原生分段控件；移除列表内的嵌套滚动。
  - 高级扩展：八个面板全部改为「面板头 + 卡片」；侧边栏与导出/导入底栏统一。
- **参考页保持不变**：通用与性能沿用原有布局与控件（性能页的统计行、分隔线与系统权限区均不回改）；仅将设置窗口由 700×520 调整为 780×560，以容纳 200pt 侧边栏。
- **添加操作收敛到卡片底部**：搜索范围、应用范围与三类排除卡片在内容底部提供「添加…」操作行，卡片标题行不再重复放置 `+` 按钮。
- **文案规范**：卡片行标签去掉尾部冒号；说明文字统一 `.caption`；统计值 `.monospacedDigit()`。

## Capabilities

### New Capabilities
- `settings-visual-language`: 设置页的骨架层级、间距/圆角/字号 token、行与控件规范、图标与颜色规范，以及各标签页对规范的符合性要求。

### Modified Capabilities
- `shared-ui-components`: 新增 `SettingsSidebar*` / `SettingsPaneHeader` / `SettingsListRow` / `SettingsEmptyState` / `SettingsFootnote` / `SettingsSearchField` 组件要求；`SettingsCard` 增加 accessory / 自定义 header / contentPadding。
- `claude-switcher-settings-ui`: Provider / MCP / Skills / 上下文列表改为卡片 + 列表行，移除嵌套滚动。
- `advanced-extensions-backup`: 导出/导入入口迁移到统一侧边栏底栏，行为不变。

## Impact

- **新增**
  - `LaunchX/Views/Components/SettingsSidebar.swift`
  - `LaunchX/Views/Components/SettingsPrimitives.swift`
  - `openspec/changes/unify-settings-visual-language/*`
- **修改（组件）**
  - `LaunchX/Views/Components/SettingsCard.swift`：新增 `SettingsCardHeaderRow` / `SettingsCardSurface` / `SettingsCardDivider(leadingInset:)` / `SettingsCardActionRow` / `SettingsMetrics`
  - `LaunchX/Views/Components/LaunchXTheme.swift`：新增设置页间距/圆角/侧边栏宽度 token
  - `LaunchX/Views/SettingsHeaderStyle.swift`：`ExtensionHeaderIcon` 支持自定义尺寸，SF Symbol 回退改为渐变圆角方块
- **修改（页面）**
  - `SettingsView.swift`（仅窗口尺寸）
  - `SearchSettingsView.swift`、`ToolsSettingsView.swift`、`ToolsSettings/ToolItemComponents.swift`
  - `AIManagement/AIManagementView.swift`、`AIManagement/AITargetSettingsView.swift`
  - `AdvancedExtensionsView.swift`、`ClipboardSettingsView.swift`、`SnippetSettingsView.swift`、`TerminalSettingsView.swift`
  - `AITranslateSettings/AITranslateSettingsView.swift`、`ModelConfigRow.swift`、`ServiceConfigRow.swift`
  - `Settings/Extensions/{BookmarkSearch,TwoFactorAuth,Reminders,Currency,SystemSettingsSearch}SettingsView.swift`
  - `ClaudeCodeSettings/{ProviderListView,McpServerListView,SkillListView,ContextPromptListView}.swift`
- **删除**：`SidebarItem`、`AITargetSidebarItem`、`ExtensionSidebarItem`、`ToolSectionHeader`、`StatRow`、`BrowserToggleRow`、`SetupStepRow`。`SettingsRow` 保留（规范引用，供后续 sheet 使用）。
- **行为**：无数据模型、持久化键、服务层改动；快捷键、拖拽、导入导出、权限跳转逻辑全部保持原样。
- **风险**：AI / 搜索面板外层滚动容器内的列表卡不再自带 `ScrollView`（避免嵌套滚动），长列表改为整页滚动。

### Rollback Plan

纯视图层改动，按 openspec 任务分组独立提交：基座 → 参考页 → 扩展 → 搜索 → AI → 工具。任一阶段可单独 `git revert`。

回滚全部改动只需还原上述页面文件并删除两个新增组件文件；`SettingsCard` 的扩展为增量 API，旧调用点（`SettingsCard("标题") { }`）保持兼容，还原基座不会破坏其他功能。
