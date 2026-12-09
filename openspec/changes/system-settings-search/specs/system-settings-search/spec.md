## ADDED Requirements

### Requirement: 索引系统设置面板与子项

系统 SHALL 从 macOS 自带的系统设置扩展中构建两级索引，覆盖全部可见面板与面板内的具体设置项。

#### Scenario: 扫描设置面板
- **WHEN** 应用启动或用户点击「重建索引」
- **THEN** 系统 MUST 扫描 `/System/Library/ExtensionKit/Extensions/*.appex`
- **THEN** 系统 MUST 只保留 `EXExtensionPointIdentifier`/`NSExtensionPointIdentifier` 以 `com.apple.Settings.extension` 开头的扩展
- **THEN** 系统 MUST 为每个面板生成一条面板级入口，并解析其 `searchTermsFileName` 生成子项入口

#### Scenario: 本地化面板名
- **WHEN** 面板资源的 `InfoPlist.loctable` 中存在中文本地化
- **THEN** 面板标题 MUST 取中文名（如「共享」「声音」）
- **WHEN** loctable 缺失或缺少对应键
- **THEN** 系统 MUST 依次回退到 Bundle 本地化名、`CFBundleDisplayName`、目录名

#### Scenario: 中英文关键词与英文别名
- **WHEN** 面板同时提供 `zh_CN` 与 `en` 词库
- **THEN** 系统 MUST 用中文词库的 `title` 作为展示标题
- **THEN** 系统 MUST 用英文词库的 `title` 作为别名参与精确匹配
- **THEN** 系统 MUST 合并两个词库的 `index` 关键词

#### Scenario: 索引持久化与失效
- **WHEN** 索引构建完成
- **THEN** 系统 MUST 将其写入 `~/Library/Application Support/LaunchX/system_settings_index.json`
- **WHEN** 索引文件的 schema 版本、macOS 版本或首选语言与当前不一致
- **THEN** 系统 MUST 自动重建索引，无需用户操作

### Requirement: 搜索结果集成

系统 SHALL 在主搜索结果中内联展示匹配的系统设置项，且不破坏既有结果排序。

#### Scenario: 关键词命中面板
- **WHEN** 用户输入「共享」
- **THEN** 搜索结果 MUST 包含「系统设置 › 共享」，且排在文件类结果之前
- **THEN** 应用、网页直达、工具类结果 MUST 仍排在其前面

#### Scenario: 命中子项
- **WHEN** 用户输入「文件共享」
- **THEN** 搜索结果 MUST 包含「文件共享」子项，副标题显示「系统设置 › 共享」
- **THEN** 该子项 MUST 排在「共享」面板条目之前

#### Scenario: 英文与拼音
- **WHEN** 用户输入 `bluetooth` 或 `wifi`
- **THEN** 系统 MUST 精确命中「蓝牙」「Wi‑Fi」面板（英文别名/归一化去标点匹配）
- **WHEN** 用户输入 `gongxiang`
- **THEN** 系统 MUST 命中「共享」

#### Scenario: 结果数量与降噪
- **WHEN** 一次查询命中大量系统设置项
- **THEN** 结果 MUST 限制为最多 5 条
- **THEN** 仅靠关键词包含命中的弱结果 MUST 最多保留 2 条

#### Scenario: 关闭开关
- **WHEN** 用户关闭「设置 › 搜索 › 系统设置搜索」
- **THEN** 后续搜索 MUST NOT 返回任何系统设置结果
- **THEN** 已缓存的查询结果 MUST 被清空，重新输入同样关键词也不返回

### Requirement: 跳转打开

系统 SHALL 支持回车直接跳转到对应系统设置面板，子项需定位到锚点。

#### Scenario: 打开面板
- **WHEN** 用户回车选中面板级结果
- **THEN** 系统 MUST 通过 `AppOpener` 打开 `x-apple.systempreferences:<CFBundleIdentifier>`
- **THEN** 搜索面板 MUST 先隐藏

#### Scenario: 打开子项
- **WHEN** 用户回车选中子项级结果
- **THEN** 系统 MUST 优先打开 `x-apple.systempreferences:<legacyBundleIdentifier>?<anchor>`
- **WHEN** 首选 URL 打开失败
- **THEN** 系统 MUST 依次尝试新 bundle id 版本，最后打开 `System Settings.app`

#### Scenario: 不污染其他结果类型
- **WHEN** 打开系统设置结果
- **THEN** 系统 MUST NOT 将其计入网页直达 LRU 或应用 LRU
- **THEN** 结果行 MUST NOT 显示网页徽标或右侧箭头

### Requirement: 设置与索引维护

系统 SHALL 在搜索设置中提供系统设置搜索的开关、索引统计与重建入口。

#### Scenario: 默认开启
- **WHEN** 用户首次使用该版本
- **THEN** 系统设置搜索 MUST 默认开启

#### Scenario: 查看与重建
- **WHEN** 用户进入「设置 › 搜索 › 系统设置搜索」
- **THEN** 界面 MUST 显示已索引的面板数与设置项数
- **WHEN** 用户点击「重建索引」
- **THEN** 系统 MUST 重新扫描并刷新统计，重建期间按钮 MUST 处于禁用状态

## 回滚方案

设置项 `systemSettingsSearchEnabled` 置为 false 即可停止结果注入；彻底回滚删除新增的 4 个源文件与 1 个测试文件、还原 5 处既有文件改动，并删除 `system_settings_index.json`。索引为纯派生数据，无迁移成本。
