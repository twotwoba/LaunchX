## ADDED Requirements

### Requirement: Settings Page Skeleton
搜索、工具管理、AI 管理与高级扩展四个标签页 MUST 采用「侧边栏 → 面板头 → 卡片流」三段骨架（工具管理无侧边栏，为「面板头 → 搜索条 → 卡片流」）：面板头固定在滚动区外，内容区滚动，卡片垂直堆叠。

#### Scenario: Pane header stays fixed while content scrolls
- **WHEN** 用户在任一含面板头的设置页滚动内容
- **THEN** 面板头（图标、标题、说明、右侧操作、分隔线）保持在可视区域顶部不动

#### Scenario: Detail pane aligns with panel header
- **WHEN** 某个设置页同时存在侧边栏与详情区
- **THEN** 详情区卡片容器的左边缘与面板头图标的左边缘对齐

#### Scenario: Split view sidebar width is consistent
- **WHEN** 依次打开「搜索」「AI 管理」「高级扩展」标签页
- **THEN** 三个侧边栏的宽度 MUST 落在 180–200pt 区间，且背景均为 `controlBackgroundColor`

#### Scenario: Reference tabs keep their existing layout
- **WHEN** 打开「通用」或「性能」标签页
- **THEN** 两页 MUST 保留原有布局（16pt 外边距、14pt 卡片间距、原有统计行与系统权限区），不受本规范约束

### Requirement: Settings Spacing Tokens
统一后的四个标签页的外边距、卡片间距与圆角 MUST 取自统一常量，不得在各页面硬编码。

#### Scenario: Pane padding and card gap are uniform
- **WHEN** 搜索 / 工具管理 / AI 管理 / 高级扩展任一页面渲染卡片流
- **THEN** 内容区外边距 MUST 为 20pt，卡片之间间距 MUST 为 16pt

#### Scenario: Card chrome is uniform
- **WHEN** 任意设置卡片渲染
- **THEN** 圆角 MUST 为 12pt（`.continuous`），填充 MUST 为 `LaunchXTheme.Color.cardFill`，描边 MUST 为 `cardStroke` 1pt

#### Scenario: Card row text aligns with list row text
- **WHEN** 同一页中同时出现普通卡片行与列表卡行
- **THEN** 两类行的文本左边缘 MUST 对齐（卡片内边距 14pt 或 6+8pt）

### Requirement: Settings Row Forms
设置页 MUST 只使用两种行形态：表单行（左标签右控件）与列表行（图标 + 标题/副标题 + 右侧操作）。

#### Scenario: Form row layout
- **WHEN** 渲染一个表单行
- **THEN** 标签 MUST 左对齐、13pt 主色；可选副标题 MUST 为 `.caption` 次要色；控件 MUST 右对齐；垂直内边距 MUST 为 9pt

#### Scenario: Form row labels have no trailing colon
- **WHEN** 渲染任一卡片行标签
- **THEN** 标签文本 MUST NOT 以冒号结尾

#### Scenario: List row hover actions
- **WHEN** 用户在列表行上移动指针
- **THEN** 行背景 MUST 显示 `LaunchXTheme.Color.rowHover`（圆角 6pt），按需显隐的操作按钮 MUST 出现，且缺省状态下以等宽占位保持布局不抖动

#### Scenario: List row separators are inset
- **WHEN** 列表卡内相邻行之间渲染分隔线
- **THEN** 分隔线 MUST 从文本起始处开始（leading 8pt），而非卡片边缘

### Requirement: Settings Control Roles
统一后的四个标签页的开关与按钮 MUST 按角色统一，而不是按页面统一；「通用 / 性能」保留既有控件形态。

#### Scenario: Card option uses checkbox
- **WHEN** 开关位于卡片行内，用于启用某个选项
- **THEN** MUST 使用 `.toggleStyle(.checkbox)`

#### Scenario: Panel master switch uses switch
- **WHEN** 开关位于面板头部，用于启用整个功能
- **THEN** MUST 使用 `.toggleStyle(.switch)`

#### Scenario: Primary action is limited
- **WHEN** 页面需要展示按钮
- **THEN** 头部与卡片附件 MUST 使用 `.bordered`（`controlSize: .small`）；图标操作 MUST 使用 `.borderless` 12pt 次要色，破坏性操作 `red.opacity(0.7)`；`.borderedProminent` 仅用于空状态主 CTA 或当前项「启用」

#### Scenario: Segmented control is native
- **WHEN** 页面需要在多个子视图间切换（AI 四个页签、Skills 已安装/发现）
- **THEN** MUST 使用 `Picker` + `.pickerStyle(.segmented)`，MUST NOT 自绘 tabBar

### Requirement: Settings Sidebar Components
三套侧边栏实现 MUST 收敛为共享组件。

#### Scenario: Sidebar item uses shared component
- **WHEN** 搜索 / AI 管理 / 高级扩展渲染侧边栏条目
- **THEN** MUST 使用 `SettingsSidebarItem`，选中态 MUST 为 `accentColor.opacity(0.2)` 圆角 6pt，外层水平内边距 MUST 为 8pt

#### Scenario: Sidebar icon is a gradient tile
- **WHEN** 侧边栏条目展示功能图标
- **THEN** 图标 MUST 渲染为 20×20 圆角渐变方块（白色 SF Symbol 11pt semibold）；品牌 logo 与系统 App 图标 MUST 放入同尺寸容器

#### Scenario: Sidebar footer groups secondary actions
- **WHEN** 侧边栏存在导出/导入或说明性文字
- **THEN** MUST 放入 `SettingsSidebarFooter`（分隔线 + 12/10pt 内边距）

### Requirement: Settings Empty States and Hints
空状态、提示与搜索框 MUST 使用共享组件，字号与图标语义保持一致。

#### Scenario: Empty state inside a card
- **WHEN** 卡片内没有内容
- **THEN** MUST 渲染 `SettingsEmptyState`（30pt 图标、`.subheadline` 标题、`.caption` 说明），垂直内边距 26pt，不使用撑满容器的 `Spacer`

#### Scenario: Footnote semantics
- **WHEN** 页面需要提示、技巧或警告
- **THEN** MUST 使用 `SettingsFootnote`，图标分别为 `info.circle`（蓝）、`lightbulb`（黄）、`exclamationmark.triangle.fill`（橙），文字 `.caption` 次要色；MUST NOT 使用 `.subheadline` 作为说明文字

#### Scenario: Search field style
- **WHEN** 页面提供过滤输入框
- **THEN** MUST 使用 `SettingsSearchField`（`controlSurface` 背景、圆角 8pt、内边距 8/6pt）

### Requirement: Tools Management Column Alignment
工具管理 MUST 保留表格列对齐，同时使用卡片分组。

#### Scenario: Column widths come from a single source
- **WHEN** 渲染列图例与工具行
- **THEN** 两者 MUST 使用 `ToolRowMetrics` 中的同一组列宽与列间距

#### Scenario: Section renders as a card
- **WHEN** 渲染「自定义」「网页直达」「实用工具」「系统命令」任一分类
- **THEN** MUST 渲染为分区卡片：标题行（折叠箭头 + 名称 + 计数药丸 + 可选添加按钮）+ 卡片表面；行间分隔线 MUST 内缩 8pt

#### Scenario: Collapsed section omits card surface
- **WHEN** 用户折叠某个分类
- **THEN** MUST 只保留标题行，MUST NOT 渲染空卡片容器

#### Scenario: Rows highlight on hover instead of zebra striping
- **WHEN** 指针悬停在工具行上
- **THEN** 行背景 MUST 显示 `rowHover`；MUST NOT 使用奇偶行斑马纹

#### Scenario: Drag target affordance
- **WHEN** 用户拖动文件到工具管理页
- **THEN** MUST 显示圆角 12pt 的 accent 虚线描边

### Requirement: No Nested Scrolling
含外层滚动容器的设置面板 MUST NOT 在列表卡内部再嵌套滚动视图。

#### Scenario: AI sub-list scrolls with the pane
- **WHEN** 用户在 Provider / MCP / Skills / 上下文列表中滚动
- **THEN** 滚动由面板外层 `SettingsPaneScroll` 承担，列表卡内部 MUST NOT 存在独立 `ScrollView`

#### Scenario: Snippet keeps an internal scroll region
- **WHEN** 用户浏览 Snippet 列表
- **THEN** 列表卡可以保留内部滚动，因为该面板根节点是固定的工具栏布局而非外层滚动容器

### Requirement: Settings Window Size
设置窗口 MUST 提供足够宽度以容纳 200pt 侧边栏与详情区「标签 + 控件」行。

#### Scenario: Default window size
- **WHEN** 设置窗口首次打开
- **THEN** 内容尺寸 MUST 为 780×560pt

### Requirement: Add Actions Live in the Card Body
当一张卡片在内容底部提供「添加…」操作行时，卡片标题行 MUST NOT 再重复提供 `+` 按钮。

#### Scenario: Search scope cards have no duplicate plus
- **WHEN** 渲染「搜索范围」或「应用搜索范围」卡片
- **THEN** 卡片底部 MUST 存在「添加文件夹」/「添加目录」操作行，卡片标题行 MUST NOT 出现 `+` 按钮

#### Scenario: Exclusion cards keep only the count
- **WHEN** 渲染「按路径排除」「按后缀排除」「按文件夹名称排除」卡片
- **THEN** 标题行右侧 MUST 只显示条目计数，MUST NOT 出现 `+` 按钮；添加操作 MUST 由卡片底部操作行承担

#### Scenario: Tools sections remain editable
- **WHEN** 渲染工具管理的分区卡片
- **THEN** 卡片标题行可以保留 `+` 按钮，因为该分区在非空时没有底部添加行
