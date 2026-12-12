## Why

当前的导入/导出是 v0.3.3 定的范围：只备份「高级扩展 + AI 管理」。此后应用迭代出了通用（窗口模式、液态玻璃、菜单栏图标、键盘映射、主快捷键）、搜索（范围与排除项）、工具管理（别名、快捷键、自定义图标、网页直达）、性能优化、汇率与计算器等大量设置，这些都不在备份里。结果是换机或重装后，用户以为导入就恢复了一切，实际上主快捷键、工具快捷键、搜索范围全部丢失。

同时入口位置不合理：备份是对整个应用的配置备份，却挂在「高级扩展」的侧边栏底部，容易被理解为只备份该页内容。

## What Changes

- **入口迁移**：导出/导入从「高级扩展」侧边栏底部移动到「设置 › 通用 › 键盘映射」下方的「备份」卡片
- **备份范围扩至全量**：新增通用、搜索、工具管理、性能、汇率、计算器、`managed_mcp.json` 托管名单；保留原有高级扩展与 AI 管理字段
- **版本升级到 4.0**：`v2.0` / `v3.0` 旧文件仍可导入，缺失字段保持当前值
- **导入前自动快照**：覆盖前把当前配置写到 `~/Library/Application Support/LaunchX/backups/`，保留最近 10 份，可直接作为备份文件回滚
- **导出格式可读化**：按键排序 + ISO8601 日期；导入解码同时兼容旧的参考时间秒数
- **运行时刷新补齐**：键映射、菜单栏图标、液态玻璃、搜索索引、工具列表在导入后立即生效，无需重启

## Capabilities

### New Capabilities
- `app-backup`: 全量配置备份的范围定义、版本兼容矩阵、导入覆盖与自动快照、导入后的运行时刷新

### Modified Capabilities
- `advanced-extensions-backup`: 能力被 `app-backup` 取代并删除（原规范中「备份范围仅限高级扩展」「通用设置页不显示备份 UI」两条要求与新设计相反）

## Impact

- **BackupSettingsDTOs.swift**（新增）: `GeneralSettingsBackup` / `MainHotKeyBackup` / `SearchSettingsBackup` / `ToolsConfigBackup`
- **BackupModel.swift**: 升级到 4.0，新增 7 个可选字段、`makeEncoder()` / `makeDecoder()`、`apply()` 补齐新域
- **BackupService.swift**: 自动快照、新编解码器、文案更新
- **SnippetService.swift**: 新增 `replaceAll(_:)`，导入不再手写 snippets.json
- **HotKeyService+MainHotKey.swift**: `loadHotKeySettings()` 支持「显式未设置主快捷键」
- **ToolsConfig.swift**: 暴露 5 个默认内容标记位；`load(from:)` / `save(to:)` 支持注入 UserDefaults（便于测试）
- **SearchConfig.swift**: 暴露 `configKey`
- **SettingsView.swift**: 通用页新增「备份」卡片
- **AdvancedExtensionsView.swift**: 移除侧边栏底部导出/导入
- **BackupModelTests.swift**（新增）: 往返、版本兼容、日期兼容、默认项不重复注入、DTO 读写

### Rollback Plan

Code 层面的回滚：还原 `BackupModel.swift` / `BackupService.swift` / `SettingsView.swift` / `AdvancedExtensionsView.swift` 四处改动，删除 `BackupSettingsDTOs.swift`，并恢复 `ToolsConfig` 的标记位可见性与 `SnippetService.replaceAll`。旧版应用无法读取 v4.0 文件，会以「不支持的备份版本」干净报错，不会静默丢数据。

数据层面的回滚：导入前自动快照保存在 `~/Library/Application Support/LaunchX/backups/`，格式与正式备份一致，可直接作为备份文件重新导入；卸载时可连同该目录一起删除。
