## 1. 数据模型与索引

- [x] 1.1 SystemSettingsModels.swift: 新增 `SystemSettingsPane` / `SystemSettingsEntry` / `SystemSettingsIndexPayload`（Codable），payload 带 schemaVersion(2) / osBuild / localeKey
- [x] 1.2 SystemSettingsIndexer.swift: 扫描 `/System/Library/ExtensionKit/Extensions/*.appex`，按 `com.apple.Settings.extension` 前缀判定设置面板（兼容 `.ui` 后缀）
- [x] 1.3 SystemSettingsIndexer.swift: 解析 `SettingsExtensionAttributes`（legacyBundleIdentifier / searchTermsFileName）与 `CFBundleIcons.ISGraphicIconConfiguration.ISSymbolName`
- [x] 1.4 SystemSettingsIndexer.swift: 面板名四级回退 loctable → Bundle → CFBundleDisplayName → 目录名；loctable 取 `[首选语言, zh_CN, en]`
- [x] 1.5 SystemSettingsIndexer.swift: 解析 `<locale>.lproj/<name>.searchTerms`，中文标题做主标题、英文标题作为 alias、两语言 index 合并为关键词
- [x] 1.6 SystemSettingsIndexer.swift: 生成面板级入口（聚合子项关键词）与子项级入口（anchor），按 `(paneID, title)` 稳定排序

## 2. 检索服务

- [x] 2.1 SystemSettingsSearchService.swift: 单例 + 私有串行队列 + NSLock；`start()` 后台装载缓存或重建，`rebuild(completion:)` 供设置页调用
- [x] 2.2 SystemSettingsSearchService.swift: `MatchInput` 预计算小写标题/别名、去标点形式、拼音全拼与缩写
- [x] 2.3 SystemSettingsSearchService.swift: `matchScore` 纯函数——标题/别名精确 > 前缀 > 包含 > 关键词 > 拼音；面板级关键词降权；弱匹配上限 2 条
- [x] 2.4 SystemSettingsSearchService.swift: 索引 JSON 落盘 `~/Library/Application Support/LaunchX/system_settings_index.json`，schema/osBuild/locale 不匹配即重建
- [x] 2.5 SystemSettingsSearchService.swift / SearchEngine.swift: 索引就绪或重建后通过 `onIndexUpdated` 回调通知 SearchEngine 清空 `SearchCache`，避免早期缓存缺少系统设置结果
- [x] 2.6 SystemSettingsSearchService.swift: 图标 SF Symbol → appex bundle 图标 → `gearshape.fill`，按 paneID 缓存
- [x] 2.7 SystemSettingsSearchService.swift: `SystemSettingsLauncher` 三级降级打开，全程走 `AppOpener`

## 3. 搜索集成

- [x] 3.1 SearchResult.swift: 新增 `isSystemSettings` / `subtitle` / `fallbackPath`（默认值，不破坏现有调用点）
- [x] 3.2 SearchEngine.swift: `init` 启动索引服务；缓存 `cachedSystemSettingsSearchEnabled`；开关变化时清空 `SearchCache`
- [x] 3.3 SearchEngine.swift: `searchSync` 将系统设置结果（≤5 条）与书签一起插入到首个文件类结果之前，系统设置在前
- [x] 3.4 ResultCellView.swift: `subtitle != nil` 时渲染副标题，`isPremiumItem` 纳入 `isSystemSettings`
- [x] 3.5 SearchPanelViewController+Utilities.swift: `openSelected` 在 `isWebLink` 之前处理 `isSystemSettings`，隐藏面板并调用 launcher

## 4. 设置界面

- [x] 4.1 SearchSettingsView.swift: 侧边栏新增「系统集成 › 系统设置搜索」，ViewModel Section 增加 `.systemSettings`
- [x] 4.2 SystemSettingsSearchSettingsView.swift: 标准头部 + 开关（`@AppStorage("systemSettingsSearchEnabled")`，默认开启）
- [x] 4.3 SystemSettingsSearchSettingsView.swift: 展示「N 个面板 · M 条设置项」统计并支持「重建索引」

## 5. 测试与验证

- [x] 5.1 SystemSettingsIndexerTests.swift: 扩展点判定、searchTerms 解析、深链构造、入口生成
- [x] 5.2 SystemSettingsIndexerTests.swift: 打分规则（标题优先、英文别名精确、标点归一化、面板关键词降权、拼音、单字符 contain 限制）
- [x] 5.3 SystemSettingsIndexerTests.swift: 本机冒烟测试（51 面板 / 749 条入口，含共享面板与中文关键词）
- [x] 5.4 实机验证 `x-apple.systempreferences:` 三种 URL 均被 System Settings 接管并成功打开
- [x] 5.5 `xcodebuild build` 与 `xcodebuild test -only-testing:LaunchXTests` 全绿（193 项）
