## 1. 基座：度量与卡片

- [x] 1.1 `SettingsCard.swift`: 新增 `SettingsMetrics`（panePadding 20 / cardGap 16 / cardRadius 12 / listRow 8·7）与 `EdgeInsets.settingsCardDefault`、`.settingsCardList`
- [x] 1.2 `SettingsCard.swift`: 抽出 `SettingsCardHeaderRow` 与 `SettingsCardSurface`，`SettingsCard` 改为组合两者，保持既有调用点零改动
- [x] 1.3 `SettingsCard.swift`: `SettingsCard` 新增 `accessory`、自定义 `header`、`contentPadding` 三种初始化
- [x] 1.4 `SettingsCard.swift`: `SettingsCardDivider` 支持 `leadingInset` / `trailingInset`；新增 `SettingsCardActionRow`（「+ 添加…」行）
- [x] 1.5 `LaunchXTheme.swift`: 新增 `Spacing.settingsPane` / `Spacing.cardGap` / `Radius.card` / `Size.sidebarWidth`
- [x] 1.6 `SettingsSidebar.swift`（新增）: `SettingsSidebarContainer` / `SectionHeader` / `Item` / `Icon` / `Footer`
- [x] 1.7 `SettingsPrimitives.swift`（新增）: `SettingsPaneHeader` / `SettingsPaneScroll` / `SettingsListRow` / `SettingsEmptyState` / `SettingsFootnote` / `SettingsSearchField`
- [x] 1.8 `SettingsHeaderStyle.swift`: `ExtensionHeaderIcon` 支持自定义尺寸，SF Symbol 回退改为渐变圆角方块

## 2. 窗口与参考页

- [x] 2.1 `SettingsView.swift`: 窗口 700×520 → 780×560（容纳 200pt 侧边栏）
- [x] 2.2 通用 / 性能两页保持原样：性能页保留 `StatRow`、系统 `Divider()`、内嵌优化建议与重置按钮；通用页系统权限区保留原有自绘卡片与 `PermissionBadge`
- [x] 2.3 通用页外边距与卡片间距恢复为 16 / 14，键盘映射提示字号恢复 `.system(size: 11)`

## 3. 高级扩展（8 个面板）

- [x] 3.1 `AdvancedExtensionsView.swift`: 侧边栏改 `SettingsSidebarContainer` + `SettingsSidebarItem`，删除 `ExtensionSidebarItem`
- [x] 3.2 `AdvancedExtensionsView.swift`: 导出/导入移入 `SettingsSidebarFooter`
- [x] 3.3 `ClipboardSettingsView.swift`: 快捷键 / 行为 / 存储 / 忽略应用 四张卡，忽略应用改为列表卡 + 空状态 + 添加行
- [x] 3.4 `SnippetSettingsView.swift`: 头部 + 搜索工具条 + 内滚列表卡 + 变量提示脚注；`SnippetRowView` 对齐列表行内边距与悬停色
- [x] 3.5 `TerminalSettingsView.swift`: 单卡单行，说明文字 `.subheadline` → `.caption`
- [x] 3.6 `AITranslateSettingsView.swift`: 快捷键 / AI 模型配置 / 翻译服务配置 三张卡
- [x] 3.7 `ModelConfigRow.swift` / `ServiceConfigRow.swift`: 改用 `SettingsListRow`，启用开关改 `.checkbox`
- [x] 3.8 `BookmarkSearchSettingsView.swift`: 通用 / 搜索浏览器 两张卡，浏览器改用 `SettingsCardRow` + `.checkbox`，删除 `BrowserToggleRow`
- [x] 3.9 `TwoFactorAuthSettingsView.swift`: 通用 / 权限状态 / 短信转发 三张卡，步骤行改 `SettingsListRow`，删除 `SetupStepRow`
- [x] 3.10 `RemindersSettingsView.swift`: 单卡权限行 + 授权按钮
- [x] 3.11 `CurrencySettingsView.swift`: 换算卡 + 使用说明卡（示例胶囊保留）
- [x] 3.12 `SystemSettingsSearchSettingsView.swift`: 改用 `SettingsPaneHeader` + `SettingsPaneScroll`

## 4. 搜索

- [x] 4.1 `SearchSettingsView.swift`: 侧边栏改共享组件 + `SettingsSidebarIcon`，删除 `SidebarItem`
- [x] 4.2 文档搜索：面板头 + 搜索范围卡（列表行 + 添加行 + 空状态）+ 索引卡（已索引内容 / 索引状态 + 重建 / 检查）+ 黄灯脚注
- [x] 4.3 应用搜索：面板头 + 应用搜索范围卡
- [x] 4.4 搜索排除：三张卡片替代 `List + DisclosureGroup`，每卡带计数药丸与添加操作行
- [x] 4.5 应用排除：面板头 + 搜索条 + 应用列表卡（列表行 + `.checkbox` + 核心应用禁用）+ 脚注
- [x] 4.6 搜索侧边栏宽度统一 180–200，分组标题改 `SettingsSidebarSectionHeader`
- [x] 4.7 搜索范围 / 应用范围 / 三类排除卡片去掉标题行的 `+`，添加操作只保留底部操作行（排除卡保留计数药丸）

## 5. AI 管理

- [x] 5.1 `AIManagementView.swift`: 侧边栏改共享组件（图标 / 格式副标题 / 安装状态点 / 底栏说明），删除 `AITargetSidebarItem`
- [x] 5.2 `AITargetSettingsView.swift`: 头部改 `SettingsPaneHeader`（徽标 + 配置路径 + 打开目录 + 总开关）
- [x] 5.3 `AITargetSettingsView.swift`: 快捷键 / 别名改为「通用」卡片
- [x] 5.4 `AITargetSettingsView.swift`: 删除自绘 tabBar，改原生分段 `Picker`
- [x] 5.5 `ProviderListView.swift`: 单卡 + accessory（从配置导入 / 添加），行改 `SettingsListRow`，空状态入卡
- [x] 5.6 `McpServerListView.swift`: 同 5.5
- [x] 5.7 `ContextPromptListView.swift`: 同 5.5（从预设 / 添加），行保留固定槽位防抖动
- [x] 5.8 `SkillListView.swift`: 分段 Picker 上移，卡片 accessory 承载刷新 / 导入 / 仓库，行改 `SettingsListRow`
- [x] 5.9 四个子列表移除内部 `ScrollView`，由外层 `SettingsPaneScroll` 承担滚动

## 6. 工具管理

- [x] 6.1 `ToolsSettingsView.swift`: 面板头（图标 / 标题 / 说明 / 添加菜单）+ 搜索条（`SettingsSearchField` + 计数）+ 分隔线
- [x] 6.2 新增 `ToolRowMetrics`，列图例与行共用列宽
- [x] 6.3 四个分类改为可折叠分区卡：`ToolSectionCardHeader`（箭头 + 标题 + 计数药丸）+ 添加按钮
- [x] 6.4 折叠态只渲染标题行，不渲染空卡片
- [x] 6.5 `ToolItemRow`: 去掉 `isEvenRow` 斑马纹与整块背景，改悬停 `rowHover`；启用开关 `.switch` → `.checkbox`；删除列保持常显
- [x] 6.6 列表为空时展示添加行；搜索无结果时展示「没有匹配的工具」
- [x] 6.7 拖拽高亮改圆角虚线；整体空状态改 `SettingsEmptyState`

## 7. 文档与验证

- [x] 7.1 `openspec/changes/unify-settings-visual-language/{proposal,design,tasks}.md`
- [x] 7.2 `openspec/changes/unify-settings-visual-language/specs/settings-visual-language/spec.md`
- [x] 7.3 `xcodebuild -project LaunchX.xcodeproj -target LaunchX -configuration Debug CODE_SIGNING_ALLOWED=NO build` 全绿
- [ ] 7.4 逐页手动走查：六个标签页头部对齐、深色/浅色、滚动与悬停、快捷键 popover、拖拽、空状态
- [ ] 7.5 `xcodebuild test -only-testing:LaunchXTests` 全绿（需先在 Xcode 生成 scheme）
