# app-backup

## 能力说明
LaunchX 配置备份：把应用全部可移植的设置、快捷键与自定义数据导出为单个 JSON 文件，并支持从该文件整体恢复。历史记录、索引缓存、系统权限与登录项等与本机强绑定的状态不在备份范围内。

### Requirement: 备份范围覆盖全部应用配置
备份 SHALL 包含通用、搜索、工具管理、高级扩展、AI 管理与性能六个域的设置与数据，`metadata.version` 为 `"4.0"`。

| 域 | 字段 |
|---|---|
| 通用 | `generalSettings`（窗口模式、液态玻璃、菜单栏图标、键盘映射、主快捷键） |
| 搜索 | `searchSettings`（`SearchConfig` + 系统设置搜索开关） |
| 工具管理 | `toolsBackup`（`ToolsConfig.tools` 全量 + 5 个默认内容标记位） |
| 性能 | `diskWriteSettings` |
| 高级扩展 | `clipboardSettings` / `snippetSettings` + `snippets` / `aiTranslateSettings` / `bookmarkSettings` / `twoFactorAuthSettings` / `terminalSettings` / `remindersSettings` / `currencySettings` / `calculatorSettings` |
| AI 管理 | `claudeProviders` / `mcpServers` / `skills` / `skillRepos` / `contextPrompts` / `aiTargetSwitcherSettings` / `claudeCodeSwitcherSettings` / `managedMcpNames` |

#### Scenario: 导出包含全部域
- **GIVEN** 用户已在六个域中修改过设置
- **WHEN** 用户执行导出
- **THEN** 生成的 JSON 同时包含上表所有字段，且各字段反映当前实际设置

#### Scenario: 工具管理的默认内容标记位随配置一起备份
- **GIVEN** 用户的工具列表已包含默认网页直达与实用工具
- **WHEN** 导入同一份备份后再调用 `ToolsConfig.load()`
- **THEN** 不会重新追加默认网页直达、实用工具或系统命令，列表条目数不增加

### Requirement: 备份明确排除本机相关状态
备份 SHALL NOT 包含与当前主机强绑定的状态与体积型历史数据。

- 登录时打开（`SMAppService` 注册）、系统权限（TCC）
- 生命周期标记 `hasLaunchedBefore` / `didJustUpdateAndRelaunch`
- 剪贴板历史、翻译历史、计算器历史、汇率缓存、`recentItems_v2`、搜索索引、`system_settings_index.json`
- CLI 真实配置文件（`~/.claude.json`、`~/.codex/config.toml`、`CLAUDE.md`、`AGENTS.md`、`~/.agents/skills`）

#### Scenario: 导出不含历史与权限数据
- **GIVEN** 用户剪贴板历史与搜索索引均非空
- **WHEN** 用户执行导出
- **THEN** 备份文件不包含任何历史条目、索引数据或权限/登录项状态

#### Scenario: 导入后 CLI 配置由同步服务重建
- **GIVEN** 备份包含 providers / MCP / skills / 上下文
- **WHEN** 导入完成
- **THEN** 各 CLI 的配置文件由既有同步服务重新写入，不依赖备份中的文件副本

### Requirement: 备份入口位于通用设置页
导出与导入 SHALL 位于「设置 › 通用」中「键盘映射」下方的「备份」卡片；「高级扩展」页面不再提供备份入口。

#### Scenario: 通用页显示备份区域
- **WHEN** 用户打开「设置 › 通用」
- **THEN** 「键盘映射」下方出现「备份」卡片，包含「导出」「导入」两个按钮与一行不含项说明

#### Scenario: 高级扩展页不再显示备份按钮
- **WHEN** 用户切换到「高级扩展」标签页
- **THEN** 左侧扩展列表底部不出现导出/导入按钮

### Requirement: 版本兼容
导入 SHALL 接受 `2.0` / `3.0` / `4.0` 三种版本，拒绝其他版本。

#### Scenario: 导入旧版备份
- **GIVEN** 备份文件版本为 `3.0`，不含 4.0 字段
- **WHEN** 用户导入该文件
- **THEN** 导入成功，通用 / 搜索 / 工具管理 / 性能 / 汇率 / 计算器设置保持当前值不被清空

#### Scenario: 导入未来版本备份
- **GIVEN** 备份文件版本为 `5.0`
- **WHEN** 用户导入该文件
- **THEN** 导入失败并提示「不支持的备份版本（5.0），请使用 v2.0 / v3.0 / v4.0 格式导出的文件」

### Requirement: 导入覆盖前自动快照
导入 SHALL 在应用新配置前把当前配置写入本机快照。

#### Scenario: 自动快照落盘
- **GIVEN** 用户确认导入
- **WHEN** 配置开始被覆盖
- **THEN** `~/Library/Application Support/LaunchX/backups/LaunchX_AutoBackup_<时间戳>.json` 已写入覆盖前的配置，保留最近 10 份

#### Scenario: 快照可直接用于回滚
- **GIVEN** 用户误导入了一份不想要的配置
- **WHEN** 用户把最新自动快照文件作为备份导入
- **THEN** 配置恢复到导入前的状态

### Requirement: 导入后刷新运行时状态
导入 SHALL 在写入完成后刷新受影响的运行时服务，避免重启才能生效。

#### Scenario: 快捷键立即生效
- **GIVEN** 备份包含主快捷键、工具快捷键、扩展快捷键与 AI 切换快捷键
- **WHEN** 导入完成
- **THEN** 无需重启即可用新快捷键唤起对应功能

#### Scenario: 搜索范围立即生效
- **GIVEN** 备份包含不同的搜索范围与排除项
- **WHEN** 导入完成
- **THEN** 搜索引擎按新配置重载索引

#### Scenario: Snippet 立即生效
- **GIVEN** 备份包含 Snippet 列表
- **WHEN** 导入完成
- **THEN** 内存与磁盘中的 Snippet 均为备份内容，关键词替换监听按新数据重启

### Requirement: 导出文件格式
导出 SHALL 使用 `NSSavePanel`，文件名为 `LaunchX_Backup_<yyyyMMdd_HHmmss>.json`，内容为按键排序、日期为 ISO8601 的可读 JSON。

#### Scenario: 导出文件可读
- **WHEN** 用户导出配置
- **THEN** 文件为格式化 JSON，键名排序、日期为 ISO8601 字符串

#### Scenario: 兼容旧版数字日期
- **GIVEN** 备份中的日期为参考时间秒数（v2/v3 编码方式）
- **WHEN** 用户导入该文件
- **THEN** 日期正确解析，导入成功

#### Scenario: 导出成功提示
- **WHEN** 文件写入成功
- **THEN** 系统提示「导出成功」并显示文件名
