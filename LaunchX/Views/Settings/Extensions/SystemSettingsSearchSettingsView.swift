import SwiftUI

/// 「设置 › 搜索 › 系统设置搜索」：开关 + 索引统计 + 重建
struct SystemSettingsSearchSettingsView: View {
    @AppStorage(SystemSettingsSearchService.enabledDefaultsKey) private var isEnabled = true
    @State private var paneCount = 0
    @State private var itemCount = 0
    @State private var isRebuilding = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: SettingsHeaderStyle.iconTitleSpacing) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: SettingsHeaderStyle.iconSize))
                        .foregroundColor(.gray)
                        .frame(
                            width: SettingsHeaderStyle.iconFrameSize,
                            height: SettingsHeaderStyle.iconFrameSize)
                    Text("系统设置搜索")
                        .font(SettingsHeaderStyle.titleFont)
                        .fontWeight(SettingsHeaderStyle.titleFontWeight)
                    Spacer()

                    Toggle("", isOn: $isEnabled)
                        .toggleStyle(.switch)
                }
                .padding(.horizontal, SettingsHeaderStyle.horizontalPadding)
                .padding(.top, SettingsHeaderStyle.topPadding)
                .padding(.bottom, SettingsHeaderStyle.bottomPadding)

                Divider()

                VStack(alignment: .leading, spacing: 16) {
                    SettingsCard("索引") {
                        SettingsCardRow(
                            "在搜索结果中显示系统设置项",
                            subtitle:
                                "输入「共享」「蓝牙」「隐私」等关键词，直接打开对应的系统设置面板；面板内的具体设置项会深链定位到对应位置"
                        ) {
                            Text(isEnabled ? "已开启" : "已关闭")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        SettingsCardDivider()

                        SettingsCardRow(
                            "已索引内容",
                            subtitle: "\(paneCount) 个面板 · \(itemCount) 条设置项"
                        ) {
                            Button(isRebuilding ? "重建中…" : "重建索引") {
                                rebuild()
                            }
                            .disabled(isRebuilding)
                        }
                    }
                }
                .padding(20)

                Spacer()
            }
        }
        .onAppear {
            refreshStatistics()
        }
        .task {
            // 索引在后台构建，首次进入设置页时可能尚未就绪
            var attempts = 0
            while itemCount == 0 && attempts < 10 {
                try? await Task.sleep(nanoseconds: 300_000_000)
                refreshStatistics()
                attempts += 1
            }
        }
    }

    private func refreshStatistics() {
        let statistics = SystemSettingsSearchService.shared.statistics
        paneCount = statistics.panes
        itemCount = statistics.entries
    }

    private func rebuild() {
        isRebuilding = true
        SystemSettingsSearchService.shared.rebuild { panes, entries in
            paneCount = panes
            itemCount = entries
            isRebuilding = false
        }
    }
}
