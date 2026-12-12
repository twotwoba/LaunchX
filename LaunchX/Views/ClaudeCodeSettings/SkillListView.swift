import SwiftUI

/// Skills 列表视图
struct SkillListView: View {
    var target: AppTarget = .claude

    @StateObject private var service = ClaudeSkillService.shared
    @State private var selectedTab: SkillTab = .installed
    @State private var showingRepoSettings = false

    private var targetSkills: [ClaudeSkill] {
        service.skills.filter { $0.apps.contains(target) }
    }

    private var applicableRepos: [SkillRepo] {
        service.repos.filter { $0.isEnabled && $0.apps.contains(target) }
    }

    var body: some View {
        VStack(spacing: SettingsMetrics.cardGap) {
            Picker("", selection: $selectedTab) {
                ForEach(SkillTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            SettingsCard(
                "Skills",
                contentPadding: .settingsCardList,
                accessory: {
                    HStack(spacing: 8) {
                        if selectedTab == .discover {
                            Button {
                                Task { await service.discoverSkills(for: target) }
                            } label: {
                                HStack(spacing: 4) {
                                    if service.isLoading {
                                        ProgressView()
                                            .controlSize(.mini)
                                    } else {
                                        Image(systemName: "arrow.clockwise")
                                    }
                                    Text("刷新")
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(service.isLoading)
                        }

                        if selectedTab == .installed {
                            Button("从 \(target.displayName) 导入") {
                                let unmanaged = service.scanUnmanagedSkills(for: target)
                                for skill in unmanaged {
                                    try? service.importSkill(skill, for: target)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        Button {
                            showingRepoSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Skill 仓库")
                    }
                }
            ) {
                content
            }
        }
        .sheet(isPresented: $showingRepoSettings) {
            SkillRepoSettingsView(isPresented: $showingRepoSettings, target: target)
        }
        .onAppear {
            service.initDefaultRepos()
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch selectedTab {
        case .installed:
            if targetSkills.isEmpty {
                SettingsEmptyState(
                    systemImage: "wand.and.stars",
                    title: "暂无已安装的 Skill",
                    message: "切换到「发现」标签浏览和安装 Skills"
                )
            } else {
                ForEach(Array(targetSkills.enumerated()), id: \.element.id) { index, skill in
                    if index > 0 {
                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    SkillRowView(
                        skill: skill,
                        onToggle: { try? service.toggleEnabled(skill) },
                        onUninstall: { try? service.uninstallSkill(skill) }
                    )
                }
            }

        case .discover:
            if service.discoveredSkills.isEmpty && !service.isLoading {
                SettingsEmptyState(
                    systemImage: "magnifyingglass",
                    title: applicableRepos.isEmpty
                        ? "请先在齿轮中添加适用于 \(target.displayName) 的 Skill 仓库"
                        : "点击「刷新」发现可用 Skills"
                )
            } else {
                ForEach(Array(service.discoveredSkills.enumerated()), id: \.element.id) {
                    index, discovered in
                    if index > 0 {
                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    DiscoveredSkillRow(
                        skill: discovered,
                        onInstall: {
                            Task {
                                try? await service.installSkill(discovered, for: target)
                                await service.discoverSkills(for: target)
                            }
                        }
                    )
                }
            }
        }
    }
}

enum SkillTab: String, CaseIterable, Identifiable {
    case installed
    case discover

    var id: String { rawValue }
    var title: String {
        switch self {
        case .installed: return "已安装"
        case .discover: return "发现"
        }
    }
}

// MARK: - Skill Row

struct SkillRowView: View {
    let skill: ClaudeSkill
    let onToggle: () -> Void
    let onUninstall: () -> Void

    private var subtitle: String {
        var parts: [String] = []
        if skill.repoFullName.contains("/") {
            parts.append(skill.repoFullName)
        }
        if !skill.directory.isEmpty {
            parts.append(skill.directory)
        }
        return parts.isEmpty ? "本地 Skill" : parts.joined(separator: " · ")
    }

    var body: some View {
        SettingsListRow(
            title: skill.name,
            subtitle: subtitle,
            isDimmed: !skill.isEnabled,
            leading: {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            },
            trailing: { isHovered in
                HStack(spacing: 8) {
                    if isHovered {
                        Button(role: .destructive, action: onUninstall) {
                            Image(systemName: "trash")
                                .font(.system(size: 12))
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                        .help("卸载")
                    }

                    Toggle(
                        "",
                        isOn: Binding(
                            get: { skill.isEnabled },
                            set: { _ in onToggle() }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                }
            }
        )
    }
}

// MARK: - Discovered Skill Row

struct DiscoveredSkillRow: View {
    let skill: ClaudeSkillService.DiscoveredSkill
    let onInstall: () -> Void

    var body: some View {
        SettingsListRow(
            title: skill.name,
            subtitle: skill.description,
            leading: {
                Image(systemName: "doc.text")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            },
            trailing: { _ in
                HStack(spacing: 8) {
                    Text("\(skill.repoOwner)/\(skill.repoName)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)

                    if skill.isInstalled {
                        Text("已安装")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                    } else {
                        Button("安装", action: onInstall)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)
                    }
                }
            }
        )
    }
}
