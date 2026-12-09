## Why

用户希望像 Raycast / Alfred 一样，在启动器里直接搜索 macOS 系统设置项：输入「共享」「蓝牙」「隐私」等关键词，对应的设置面板或面板内的具体设置出现在搜索结果中，回车一键跳转。当前 LaunchX 只能搜索到 `System Settings.app` 应用本身，无法定位到具体面板，用户仍需在系统设置里逐级查找。

macOS 13+ 的系统设置面板本身就是 ExtensionKit 扩展（`/System/Library/ExtensionKit/Extensions/*.appex`，本机 242 个 appex 中 51 个是设置面板），每个面板自带：

- `Info.plist` 中的 `legacyBundleIdentifier`（深链锚点沿用）与 `searchTermsFileName`
- `<locale>.lproj/<name>.searchTerms` 搜索词库：标题 + 逗号分隔的中英文关键词，键名即深链锚点

因此无需人工维护词表，也无需扫描用户目录，解析系统自带数据即可获得高质量中英文索引。

## What Changes

- **新增系统设置索引**：扫描 51 个设置面板扩展，解析面板名（loctable 本地化）、SF Symbol 图标、搜索词库（中文标题 + 中英关键词），生成面板级与子项级入口
- **新增搜索结果来源**：`SearchEngine.searchSync` 在「第一个文件类结果」之前插入最多 5 条系统设置结果（应用/工具仍在前，书签在后），走既有 `SearchCache`
- **新增回车行为**：`openSelected()` 识别 `isSystemSettings`，经 `AppOpener` 打开 `x-apple.systempreferences:` 深链；子项使用 `legacyBundleIdentifier?<anchor>`，失败时依次降级到新 bundle id、打开设置 App
- **单元格支持副标题**：系统设置结果显示「系统设置 › 共享」副标题，并使用与工具/系统命令一致的加粗标题样式
- **新增设置入口**：`设置 › 搜索 › 系统设置搜索`：开关（默认开启）、索引统计、重建索引
- **索引持久化**：`~/Library/Application Support/LaunchX/system_settings_index.json`，带 schema / 系统版本 / 语言校验，不匹配自动重建；系统语言差异或 macOS 升级无需手动干预

## Capabilities

### New Capabilities
- `system-settings-search`: 系统设置面板与子项的索引、检索、排序、深链跳转与索引维护

### Modified Capabilities
- `search-result-model`: `SearchResult` 新增 `isSystemSettings` / `subtitle` / `fallbackPath` 字段，结果单元格渲染副标题
- `search-engine-ranking`: 搜索结果合并新增系统设置来源，插入点与书签一致（文件类结果之前）

## Impact

- **SystemSettingsModels.swift**（新增）: `SystemSettingsPane` / `SystemSettingsEntry` / `SystemSettingsIndexPayload`
- **SystemSettingsIndexer.swift**（新增）: appex 扫描、Info.plist / searchTerms / loctable 解析、深链构造
- **SystemSettingsSearchService.swift**（新增）: 索引装载与持久化、打分排序、图标缓存、`SystemSettingsLauncher`
- **SystemSettingsSearchSettingsView.swift**（新增）: 设置页
- **SearchResult.swift**: 新增 3 个带默认值的字段
- **ResultCellView.swift**: 副标题渲染与标题字号
- **SearchEngine.swift**: 启动索引服务、缓存开关、`searchSync` 合并、开关变化清缓存
- **SearchPanelViewController+Utilities.swift**: `openSelected` 新增系统设置分支
- **SearchSettingsView.swift**: 侧边栏新增「系统设置搜索」分组与 Section
- **SystemSettingsIndexerTests.swift**（新增）: 解析 / 深链 / 打分 / 本机冒烟测试

### Rollback Plan

能力默认开启但完全由设置项 `systemSettingsSearchEnabled` 控制：线上问题可先让用户关闭开关，或在 `SystemSettingsSearchService.isEnabled` 的默认值上回退为 false，无需发版即停用结果注入。

彻底回滚：删除新增的 4 个源文件与 1 个测试文件，还原 `SearchResult.swift` / `ResultCellView.swift` / `SearchEngine.swift` / `SearchPanelViewController+Utilities.swift` / `SearchSettingsView.swift` 五处改动，并删除 `~/Library/Application Support/LaunchX/system_settings_index.json`。改动无数据模型迁移（索引文件可随时重建），不影响应用/文件/书签/工具等既有搜索来源。
