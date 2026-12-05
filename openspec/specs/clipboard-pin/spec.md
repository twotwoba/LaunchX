## ADDED Requirements

### Requirement: 从剪贴板面板贴图
剪贴板面板 SHALL 支持把图片项贴到屏幕上，且不改变现有粘贴/删除行为。

#### Scenario: 选中图片后按 ⌘P
- **WHEN** 用户在剪贴板面板选中一条图片记录并按下 ⌘P
- **THEN** 系统 MUST 在光标所在屏幕的光标附近创建一个置顶图片窗口
- **THEN** 系统 MUST 按目标屏幕可视区域的 70% 上限等比缩放，且不放大超过图片自身尺寸
- **THEN** 系统 MUST 在面板未固定时隐藏剪贴板面板

#### Scenario: 多选图片批量贴图
- **WHEN** 用户多选 N 条图片记录并按下 ⌘P
- **THEN** 系统 MUST 创建 N 个独立贴图窗口
- **THEN** 窗口之间 MUST 按 24pt 阶梯错位，避免完全重叠

#### Scenario: 选中项不含图片
- **WHEN** 用户对非图片项（文本/链接/颜色）按下 ⌘P
- **THEN** 系统 MUST 不创建贴图窗口
- **THEN** 系统 MUST 发出系统提示音

#### Scenario: 行右键菜单
- **WHEN** 用户右键点击剪贴板记录
- **THEN** 菜单 MUST 包含粘贴、粘贴为纯文本、删除
- **THEN** 图片项 MUST 额外包含「贴到屏幕上」；单项图片 MUST 额外包含「复制图片」
- **THEN** 非图片项 MUST NOT 显示贴图与复制图片

### Requirement: 全局快捷键贴当前剪贴板
系统 SHALL 支持用全局快捷键直接贴当前系统剪贴板中的图片。

#### Scenario: 剪贴板中是原始图片数据
- **WHEN** 剪贴板包含 PNG/TIFF/JPEG/HEIC 等图片数据
- **WHEN** 用户按下贴图快捷键
- **THEN** 系统 MUST 将该图片贴到光标所在位置

#### Scenario: 剪贴板中是图片文件
- **WHEN** 剪贴板包含单个图片文件的 URL（如 Finder 中 ⌘C）
- **WHEN** 用户按下贴图快捷键
- **THEN** 系统 MUST 读取该文件并贴出

#### Scenario: 剪贴板没有图片
- **WHEN** 剪贴板中既无图片数据也无图片文件
- **WHEN** 用户按下贴图快捷键
- **THEN** 系统 MUST 不创建窗口
- **THEN** 系统 MUST 发出系统提示音

### Requirement: 贴图窗口行为
贴图窗口 SHALL 是可拖动、可缩放、置顶且不打断当前工作的浮窗。

#### Scenario: 窗口层级与空间
- **WHEN** 贴图窗口创建后
- **THEN** 窗口 MUST 位于普通窗口之上且不覆盖菜单栏
- **THEN** 窗口 MUST 在所有 Space 与全屏应用上保持可见

#### Scenario: 不抢键盘焦点
- **WHEN** 贴图窗口创建或用户点击图片
- **THEN** 系统 MUST NOT 激活 LaunchX
- **THEN** 系统 MUST NOT 抢走当前应用的键盘输入焦点

#### Scenario: 拖动
- **WHEN** 用户按住图片拖动
- **THEN** 窗口 MUST 跟随鼠标移动
- **THEN** 图片缩放比例 MUST 保持不变

#### Scenario: 缩放
- **WHEN** 用户在图片上滚动滚轮或使用触控板捏合
- **THEN** 窗口 MUST 以图片中心为锚点缩放
- **THEN** 缩放倍率 MUST 限制在 0.05× 至 8× 之间
- **THEN** 窗口 MUST 保持在屏幕可视区域内

#### Scenario: 右键菜单
- **WHEN** 用户右键点击贴图
- **THEN** 菜单 MUST 包含复制图片、存储为…、实际大小、适应屏幕、不透明度（100/80/60/40）、关闭
- **WHEN** 用户选择复制图片
- **THEN** 系统 MUST 以 PNG 格式写入系统剪贴板并同步剪贴板变更计数

#### Scenario: 关闭贴图
- **WHEN** 用户双击贴图，或选择右键菜单中的关闭
- **THEN** 系统 MUST 关闭该窗口并从管理器中移除引用
- **WHEN** 用户通过状态栏「关闭所有贴图」
- **THEN** 系统 MUST 关闭全部贴图窗口

### Requirement: 贴图快捷键设置
剪贴板设置 SHALL 提供贴图全局快捷键的配置入口。

#### Scenario: 设置快捷键
- **WHEN** 用户在剪贴板设置中为「贴图快捷键」录入组合键
- **THEN** 系统 MUST 保存配置并立即注册全局快捷键
- **THEN** 重启应用后 MUST 自动恢复该快捷键

#### Scenario: 冲突检测
- **WHEN** 用户录入的贴图快捷键与启动、书签、2FA、剪贴板、纯文本粘贴、翻译等快捷键相同
- **THEN** 系统 MUST 拒绝保存并提示冲突来源

#### Scenario: 清除快捷键
- **WHEN** 用户删除贴图快捷键
- **THEN** 系统 MUST 注销该全局快捷键并保存空配置

#### Scenario: 兼容旧配置
- **WHEN** 应用读取不含贴图快捷键字段的旧版剪贴板设置
- **THEN** 解码 MUST 成功
- **THEN** 已有的剪贴板设置 MUST 保持不变
- **THEN** 贴图快捷键 MUST 视为未设置

### Requirement: 不改变剪贴板历史
贴图 SHALL 只读取图片数据，不改变剪贴板历史记录与格式。

#### Scenario: 贴图不写入历史
- **WHEN** 用户贴出剪贴板历史中的图片
- **THEN** 系统 MUST NOT 新增、删除或修改剪贴板历史项

#### Scenario: 连续记录不受影响
- **WHEN** 贴图窗口打开后用户继续复制新内容
- **THEN** 剪贴板监控 MUST 按原有规则继续记录

## 回滚方案

移除剪贴板面板的 ⌘P/右键贴图入口、全局快捷键注册与状态栏「关闭所有贴图」菜单项，并删除 `PinImageManager` 调用即可回滚。剪贴板数据模型仅新增可选字段，回滚后旧的 `ClipboardSettings` 仍可解码；贴图窗口不做持久化，无迁移成本。
