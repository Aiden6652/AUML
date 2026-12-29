//  NebulaLauncher/Sources/App/LauncherShell.swift
//  Air(Amethyst) 风格启动器骨架：左侧图标导航栏 + 内容区 + 右侧信息面板 + 底部启动栏。
//  纯 UI 结构，数据源全部复用 LaunchFlow / LanguageManager，不引入任何 MC 核心。

import SwiftUI

// 导航项（用 String 标识，避免泛型，CI 编译更稳）
struct LauncherNavItem: Identifiable {
    let key: String
    let icon: String
    let title: String
    var id: String { key }
}

// MARK: - 主壳（横屏三栏 / 竖屏单列 + 底栏）
struct LauncherShell<Content: View, Sidebar: View, Info: View, Dock: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let sidebar: Sidebar
    let info: Info
    let dock: Dock
    let content: Content

    init(@ViewBuilder sidebar: () -> Sidebar,
         @ViewBuilder info: () -> Info,
         @ViewBuilder dock: () -> Dock,
         @ViewBuilder content: () -> Content) {
        self.sidebar = sidebar(); self.info = info(); self.dock = dock(); self.content = content()
    }

    var body: some View {
        ZStack {
            AUAmbientBackground()
            Group {
                if sizeClass == .regular {
                    HStack(spacing: 0) {
                        sidebar.frame(width: 88)
                        content.frame(maxWidth: .infinity)
                        info.frame(width: 268)
                    }
                } else {
                    content.frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        }
    }
}

// MARK: - 左侧图标导航栏
struct LauncherSidebar: View {
    @Binding var selection: String
    let items: [LauncherNavItem]
    var onSettings: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AUTheme.accentGrad.opacity(0.18))
                    .blur(radius: 12)
                Image(uiImage: UIImage(named: "AppIcon") ?? UIImage())
                    .resizable()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AUTheme.accentGrad, lineWidth: 1.5))
            }
            .padding(.top, 14)
            .padding(.bottom, 22)

            VStack(spacing: 8) {
                ForEach(items) { item in navButton(item) }
            }

            Spacer(minLength: 8)
            Button { onSettings?() } label: {
                VStack(spacing: 4) {
                    Image(systemName: "gearshape").font(.system(size: 20))
                        .foregroundStyle(AUTheme.textSub).frame(width: 54, height: 44)
                        .background(Circle().fill(AUTheme.cardHilite.opacity(0.35)))
                    Text(L("settings.title")).font(.caption2).foregroundStyle(AUTheme.textFaint)
                }
            }
            .buttonStyle(.plain)
            .padding(.bottom, 12)
        }
        .frame(maxHeight: .infinity)
        .background(AUTheme.bgBottom.opacity(0.78))
        .background(.ultraThinMaterial)
        .overlay(AUTheme.lineGrad.frame(width: 1), alignment: .trailing)
    }

    @ViewBuilder
    private func navButton(_ item: LauncherNavItem) -> some View {
        let active = selection == item.key
        Button { selection = item.key } label: {
            VStack(spacing: 4) {
                ZStack {
                    if active {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(AUTheme.accentGrad.opacity(0.20))
                            .frame(width: 56, height: 46)
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(AUTheme.accent2.opacity(0.35), lineWidth: 1))
                        Rectangle()
                            .fill(AUTheme.accentGrad)
                            .frame(width: 3, height: 24)
                            .clipShape(Capsule())
                            .offset(x: -30)
                    }
                    Image(systemName: item.icon)
                        .font(.system(size: 20, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? AUTheme.accent2 : AUTheme.textSub)
                        .frame(width: 56, height: 46)
                        .shadow(color: active ? AUTheme.accent2.opacity(0.55) : .clear, radius: 8)
                }
                Text(item.title)
                    .font(.caption2.weight(active ? .semibold : .regular))
                    .foregroundStyle(active ? AUTheme.text : AUTheme.textFaint)
                    .lineLimit(1)
            }
            .frame(width: 80)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
    }
}

// MARK: - 右侧信息面板
struct LauncherInfoPanel: View {
    @ObservedObject var flow: LaunchFlow

    private var readyCount: Int {
        var n = 0
        if flow.selectedVersion != nil || flow.importedIPAURL != nil { n += 1 }
        if flow.loaderDylibURL != nil || ResourceServer.isConfigured { n += 1 }
        if flow.pairingFileURL != nil { n += 1 }
        return n
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L("home.readiness"))
                            .font(.caption.weight(.semibold)).foregroundStyle(AUTheme.textSub)
                        Spacer()
                        Text("\(readyCount)/3")
                            .font(.caption2.weight(.bold)).foregroundStyle(AUTheme.accent2)
                    }
                    AUProgressBar(fraction: Double(readyCount) / 3.0, height: 4)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AUTheme.card.opacity(0.72))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AUTheme.edgeGrad, lineWidth: 1))

                panelCard(title: L("info.current")) {
                    InfoRow(icon: "gamecontroller.fill",
                            title: L("version.title"),
                            value: flow.selectedVersion?.displayTitle ?? L("version.pick"),
                            ready: flow.selectedVersion != nil)
                    InfoRow(icon: "puzzlepiece.extension",
                            title: L("install.importDylib"),
                            value: flow.loaderDylibURL?.lastPathComponent ?? L("home.notImported"),
                            ready: flow.loaderDylibURL != nil)
                    InfoRow(icon: "bolt.shield",
                            title: L("jit.pairing.title"),
                            value: flow.pairingFileURL?.lastPathComponent ?? L("home.notImported"),
                            ready: flow.pairingFileURL != nil)
                }

                panelCard(title: L("store.title")) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "bag.fill").foregroundStyle(AUTheme.accent2)
                            Text(L("store.coming")).font(.subheadline.weight(.semibold))
                            Spacer()
                            AUPill(L("store.soon"), color: AUTheme.warn)
                        }
                        Text(L("store.desc"))
                            .font(.caption).foregroundStyle(AUTheme.textSub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer()
            }
            .padding(14)
        }
        .background(AUTheme.bgBottom.opacity(0.42))
        .background(.ultraThinMaterial)
        .overlay(AUTheme.lineGrad.frame(width: 1), alignment: .leading)
    }

    @ViewBuilder
    private func panelCard<CardContent: View>(title: String, @ViewBuilder content: () -> CardContent) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(AUTheme.textSub)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AUTheme.card.opacity(0.72))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(AUTheme.edgeGrad, lineWidth: 1))
    }
}

private struct InfoRow: View {
    let icon: String
    let title: String
    let value: String
    let ready: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.caption).foregroundStyle(ready ? AUTheme.ok : AUTheme.textFaint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption2).foregroundStyle(AUTheme.textFaint)
                Text(value).font(.caption).foregroundStyle(ready ? AUTheme.text : AUTheme.textSub).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 竖屏顶部导航条
struct LauncherTopTabs: View {
    @Binding var selection: String
    let items: [LauncherNavItem]
    var onSettings: (() -> Void)? = nil

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    Button { selection = item.key } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.icon).font(.subheadline)
                            Text(item.title).font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 13).padding(.vertical, 8)
                        .background(selection == item.key ? AUTheme.accent.opacity(0.24) : Color.clear)
                        .foregroundStyle(selection == item.key ? AUTheme.text : AUTheme.textSub)
                        .clipShape(Capsule())
                        .overlay(Capsule()
                            .stroke(selection == item.key ? AUTheme.accent2.opacity(0.45) : Color.clear, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Button { onSettings?() } label: {
                    Image(systemName: "gearshape").font(.subheadline)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .foregroundStyle(AUTheme.textSub)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 50)
        .background(AUTheme.bgBottom.opacity(0.78))
        .background(.ultraThinMaterial)
        .overlay(AUTheme.lineGrad.frame(height: 1), alignment: .bottom)
    }
}
