## 1. 备份数据模型

- [x] 1.1 BackupSettingsDTOs.swift: 新增 `GeneralSettingsBackup`（窗口模式/液态玻璃/菜单栏图标/键盘映射/主快捷键）+ `MainHotKeyBackup`，读写走原始 UserDefaults key
- [x] 1.2 BackupSettingsDTOs.swift: 新增 `SearchSettingsBackup`（`SearchConfig` + `systemSettingsSearchEnabled`）
- [x] 1.3 BackupSettingsDTOs.swift: 新增 `ToolsConfigBackup`（配置 + 5 个默认内容标记位），写入时先写标记位再写配置
- [x] 1.4 ToolsConfig.swift: 5 个标记位改为内部可见；`load(from:)` / `save(to:)` 支持注入 `UserDefaults`
- [x] 1.5 SearchConfig.swift: `configKey` 改为内部可见
- [x] 1.6 BackupModel.swift: `metadata.version` 升到 `"4.0"`，新增 7 个可选字段（generalSettings / searchSettings / toolsBackup / diskWriteSettings / currencySettings / calculatorSettings / managedMcpNames）

## 2. 编解码与版本兼容

- [x] 2.1 BackupModel.swift: 新增 `makeEncoder()`（prettyPrinted + sortedKeys + ISO8601）
- [x] 2.2 BackupModel.swift: 新增 `makeDecoder()`，日期兼容 ISO8601 字符串与参考时间秒数
- [x] 2.3 BackupModel.swift: 版本白名单接受 `2.0` / `3.0` / `4.0`，错误文案同步更新
- [x] 2.4 BackupModel.swift: 4.0 字段一律 `decodeIfPresent`，旧文件导入时对应模块保持原样

## 3. 导入应用与刷新

- [x] 3.1 BackupModel.swift: `createCurrent()` 补齐新域读取（含 `managed_mcp.json` 托管名单）
- [x] 3.2 BackupModel.swift: `apply()` 应用新域并触发运行时刷新（键映射、菜单栏图标、液态玻璃、搜索索引、工具列表）
- [x] 3.3 SnippetService.swift: 新增 `replaceAll(_:)`，`apply()` 不再直接写 snippets.json
- [x] 3.4 HotKeyService+MainHotKey.swift: `loadHotKeySettings()` 区分「显式未设置主快捷键」与「从未配置」，不再把空值回填成默认快捷键

## 4. 备份服务与入口

- [x] 4.1 BackupService.swift: 导入前写自动快照到 `~/Library/Application Support/LaunchX/backups/`，保留 10 份
- [x] 4.2 BackupService.swift: 导出/导入面板与确认、成功提示文案改为全量配置语义
- [x] 4.3 SettingsView.swift: 通用页「键盘映射」下方新增「备份」卡片（导出/导入 + 不含项说明 + API Key 提示）
- [x] 4.4 AdvancedExtensionsView.swift: 移除侧边栏底部的导出/导入

## 5. 验证

- [x] 5.1 BackupModelTests.swift: 编解码往返、v3 文件兼容、版本拒绝、数字日期兼容
- [x] 5.2 BackupModelTests.swift: `ToolsConfigBackup` 写入后 `ToolsConfig.load()` 不重复注入默认内容
- [x] 5.3 BackupModelTests.swift: 通用设置与主快捷键 DTO 往返
- [x] 5.4 `xcodebuild build` + `test -only-testing:LaunchXTests/BackupModelTests` 通过
- [ ] 5.5 手动回归：导出→改乱设置→导入恢复；v3 旧文件导入后通用/搜索/工具/性能设置不被清空
