## Context

LaunchX 的搜索是「一个中心索引 + 硬编码来源扇出」：`SearchEngine.searchSync` 汇总 `MemoryIndex`（应用/文件/目录/工具）与书签，`SearchPanelViewController.finalizeSearch` 再拼装别名入口与默认网页直达，回车由 `openSelected()` 按 `SearchResult` 上的标记分发。没有 `SearchProvider` 协议，新增来源需要同时改「数据来源、合并点、分发点」三处。

系统设置侧的数据形态（macOS 26 实测）：51 个设置面板位于 `/System/Library/ExtensionKit/Extensions/*.appex`，`EXAppExtensionAttributes.EXExtensionPointIdentifier` 为 `com.apple.Settings.extension.ui`（旧系统不带 `.ui`，因此按前缀判定）。`SettingsExtensionAttributes` 提供 `legacyBundleIdentifier` 与 `searchTermsFileName`；资源目录下每个语言都有 `<name>.searchTerms`（`{ anchor: { localizableStrings: [{ title, index }] } }`），`anchor` 即深链锚点，`index` 为中英文关键词。面板显示名在 `InfoPlist.loctable`（`{ locale: { key: value } }`）。

## Goals / Non-Goals

**Goals:**
- 面板级 + 子项级两级索引，中文关键词、英文关键词、拼音均可命中
- 深链跳转，子项定位到锚点；任何一层失败都降级到打开设置 App，绝无「回车无反应」
- 索引构建成本低（< 100ms）、检索成本低（< 1ms），可持久化复用
- 默认开启，可在设置中关闭并重建

**Non-Goals:**
- 不索引用户安装的第三方 PreferencePane（`/Library/PreferencePanes`）
- 不模拟点击 / 不控制设置界面，只做深链打开
- 不新增独立的面板模式（`PanelMode`），结果直接内联在主搜索结果里
- 不做多语言 UI，文案沿用应用现有的中文硬编码

## Decisions

### D1: 索引来源 — 解析系统自带 appex 与 searchTerms，而非人工词表

**选择**: 扫描 `/System/Library/ExtensionKit/Extensions/*.appex`，读取 Info.plist 与 `.searchTerms`
**替代方案**: 维护一份面板 id → 名称/关键词的静态表
**理由**: 系统自带词库已经是 Apple 为「系统设置内搜索」准备的高质量中英文关键词（例如 Sharing 面板的「文件共享」包含 `nat afp转换, 共享, share`），覆盖度和本地化质量远超自建表；且随系统升级自动更新，不需要维护。

### D2: 面板名本地化 — 优先 loctable，其次 Bundle，最后 Info.plist / 目录名

**选择**: 先解析 `Contents/Resources/InfoPlist.loctable`，按 `[首选语言, zh_CN, en]` 顺序取 `CFBundleDisplayName`
**理由**: 本机语言为 `zh-Hans-001` 时，`Bundle.localizedInfoDictionary` 会退回英文（loctable 只有 `zh_CN` 而非 `zh-Hans` 键），导致中文界面里出现 "Sharing"/"Sound" 等英文面板名。实测先查 loctable 才能稳定得到「共享」「声音」。仅取首选语言，避免 `en-US` 作为次选语言时抢先命中英文。
**兜底**: Bundle 本地化 → `CFBundleDisplayName` → 目录名（去掉 `SettingsExtension` / `_macOS` 等后缀）。

### D3: 深链格式 — 面板用新 bundle id，子项用 legacy id + 锚点

**选择**:
- 面板级：`x-apple.systempreferences:<CFBundleIdentifier>`
- 子项级：`x-apple.systempreferences:<legacyBundleIdentifier>?<anchor>`，无 legacy 时用新 id + 锚点
- 兜底：反方向的另一种 id → 打开 `System Settings.app`

**理由**: `legacyBundleIdentifier?锚点` 是 macOS 长期支持的形态（应用内权限跳转已在用 `com.apple.preference.security?Privacy_Accessibility`），锚点键与 searchTerms 顶层 key 同名。实测三种 URL 均被 System Settings 正常接管（`urlForApplication(toOpen:)` 指向设置 App，打开无错误）。
**降级**: `AppOpener.open` 的 completion 返回错误时依次尝试备用 URL，最后打开设置 App，保证「回车必有反馈」。

### D4: 合并位置 — 第一个文件类结果之前，与书签同级

**选择**: 在 `SearchEngine.searchSync` 中把系统设置结果插入到第一个「非 app / 非网页直达 / 非工具 / 非系统命令」结果之前，系统设置在书签之前
**理由**: 复用书签已有的排序语义（应用与工具最优先，其次高价值非文件结果，最后文件），无需改动 `sortSearchResults`（非 LRU 结果保持原相对顺序）。限额 5 条，避免污染文件搜索。

### D5: 相关性打分 — 标题/别名精确优先，面板级关键词降权，弱匹配限流

**选择**:
- 标题/别名精确 100/98/96，前缀 88/86/80，包含 72
- 关键词：子项精确 58 / 前缀 46，面板级（由子项聚合）50 / 42，包含 34
- 拼音：缩写精确 64 / 全拼前缀 44 / 缩写前缀 28
- 只靠关键词包含命中的弱结果最多 2 条
- 匹配前统一去空格与标点、转小写（`wifi` 命中 `Wi‑Fi`）
**理由**: 面板级关键词是子项聚合来的，天然弱于子项自身命中（搜 `ssh` 应优先「远程登录」而不是「共享」面板）；英文面板名必须作为别名精确命中（否则搜 `bluetooth` 会被某个提及蓝牙的面板抢走）。实测覆盖「共享/文件共享/蓝牙/bluetooth/wifi/隐私/ssh/gongxiang」等查询。

### D6: 索引持久化与失效

**选择**: JSON 落盘到 `~/Library/Application Support/LaunchX/system_settings_index.json`，带 `schemaVersion` / `osBuild` / `localeKey`
**理由**: 二次启动只做一次反序列化；macOS 升级或切换语言后自动重建。索引就绪/重建后清空 `SearchCache`，避免启动早期缓存的查询里缺少系统设置结果。

### D7: 结果呈现

**选择**: 新增 `isSystemSettings` / `subtitle` / `fallbackPath` 字段；单元格在 `subtitle != nil` 时显示副标题并采用加粗标题字号，不显示右侧箭头
**理由**: 不改动 `pathLabel` 的既有语义（文件路径、URL），系统设置项需要一个人类可读的「系统设置 › 共享」层级说明；不标记为 `isWebLink` 可避免出现地球徽标和写入网页直达 LRU。

## 时序

搜索：

```
keystroke → performSearch(20ms debounce) → SearchEngine.searchSync(text:)
    ├─ searchCache 命中 → 直接返回
    ├─ memoryIndex.search(...)                应用 / 文件 / 工具
    ├─ SystemSettingsSearchService.search(...) 内存数组打分（< 1ms，索引后台构建）
    ├─ searchBookmarks(...)
    └─ 合并：settings + bookmarks 插入到首个文件类结果之前 → 写缓存
→ finalizeSearch → 别名入口 + sortSearchResults（非 LRU 保持原序）→ 表格刷新
```

回车：

```
openSelected()
  └─ item.isSystemSettings
       ├─ hidePanel()
       └─ SystemSettingsLauncher.open(primary, fallback)
            ├─ primary OK → 结束
            ├─ fallback OK → 结束
            └─ 都失败 → 打开 /System/Applications/System Settings.app
```

## Risks / Trade-offs

- **[深链格式随 macOS 版本变化]** → 三级降级保证必有反馈；`allowsXAppleSystemPreferencesURLScheme` 作为是否可深链的隐式依据；已在 macOS 26 实测面板与锚点 URL
- **[内部面板进入索引]**（FollowUps / Coverage / Headphone 等）→ 不设硬编码黑名单，靠相关性排序与 5 条上限压制；这些面板几乎不会被用户关键词命中
- **[索引构建在主线程之外完成，早期查询可能没有结果]** → 索引就绪后清空 `SearchCache`，下一次按键即可见
- **[索引文件损坏]** → 解码失败即重建，不影响启动
- **[结果噪声]** → 弱匹配限流 2 条 + 面板级关键词降权 + 标题/别名优先
