import SwiftUI

/// 汇率换算扩展设置页:开关 + 默认目标货币 + 使用说明
struct CurrencySettingsView: View {
    @State private var settings = CurrencySettings.load()

    /// 目标货币可选列表(常见币种,来自内置货币目录)
    private var targetOptions: [CurrencyDefinition] {
        let preferredCodes = ["CNY", "USD", "JPY", "EUR", "HKD", "GBP", "KRW", "TWD", "SGD", "AUD"]
        return preferredCodes.compactMap { code in
            CurrencyCatalog.currencies.first { $0.code == code }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "汇率换算",
                subtitle: "在主搜索框直接输入金额即可换算"
            ) {
                ExtensionHeaderIcon(type: .currency)
            } trailing: {
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .onChange(of: settings.isEnabled) { _, _ in
                        settings.save()
                    }
            }

            SettingsPaneScroll {
                SettingsCard("换算") {
                    SettingsCardRow("默认目标货币", subtitle: "输入金额后默认换算到该货币") {
                        Picker("", selection: $settings.defaultTargetCode) {
                            ForEach(targetOptions, id: \.code) { currency in
                                Text("\(currency.chineseName) (\(currency.code))")
                                    .tag(currency.code)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 180)
                        .onChange(of: settings.defaultTargetCode) { _, _ in
                            settings.save()
                        }
                    }
                }

                SettingsCard("使用说明") {
                    usageBlock(
                        "在主搜索框直接输入金额与货币，例如:",
                        examples: ["$100", "100usd", "美元100", "100块", "100rmb"])

                    SettingsCardDivider()

                    usageBlock("输入「100usd>jpy」或「100usd to jpy」可指定目标货币。")

                    SettingsCardDivider()

                    usageBlock("输入金额后下方会展示常用币种胶囊，点击即可切换目标货币（常用币种在前）。")

                    SettingsCardDivider()

                    usageBlock("默认互转为目标货币；源币种即目标货币时，人民币与美元互相回转。")

                    SettingsCardDivider()

                    usageBlock("回车复制换算结果，「=」键将数值带回输入框继续计算。")
                }

                SettingsFootnote(
                    "主要币对为腾讯财经盘中实时报价，其余为 ExchangeRate-API 每日参考汇率，仅供日常参考，不构成任何投资依据。"
                )
            }
        }
    }

    /// 一段使用说明 + 可选的示例胶囊
    private func usageBlock(_ text: String, examples: [String]? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)

            if let examples {
                HStack(spacing: 8) {
                    ForEach(examples, id: \.self) { example in
                        Text(example)
                            .font(.system(size: 12, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(nsColor: LaunchXTheme.Color.controlSurface))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}
