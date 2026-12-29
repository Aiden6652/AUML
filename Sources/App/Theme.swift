//  AUML/Sources/App/Theme.swift
//  Starlight 风格主题：深空底 + 紫青氛围光 + 玻璃卡片 + 霓虹强调。
//  全局配色与可复用组件，各页共用，保证视觉统一；纯视觉层，不含业务逻辑。

import SwiftUI

// MARK: - 配色
enum AUTheme {
    static let bgTop      = Color(hex: "090C18")
    static let bgBottom   = Color(hex: "121A30")
    static let card       = Color(hex: "182138")
    static let cardHilite = Color(hex: "24304E")
    static let stroke     = Color.white.opacity(0.09)
    static let glassFill  = Color.white.opacity(0.045)
    static let glassEdge  = Color.white.opacity(0.14)

    static let accent     = Color(hex: "7B5CFF")   // 紫
    static let accent2    = Color(hex: "38BDF8")   // 青
    static let accentGrad = LinearGradient(
        colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let edgeGrad   = LinearGradient(
        colors: [Color.white.opacity(0.22), Color.white.opacity(0.03), accent2.opacity(0.12)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let lineGrad   = LinearGradient(
        colors: [accent.opacity(0.25), accent2.opacity(0.85), accent.opacity(0.25)],
        startPoint: .leading, endPoint: .trailing)

    static let ok    = Color(hex: "34D399")
    static let warn  = Color(hex: "F59E0B")
    static let danger = Color(hex: "F87171")

    static let text      = Color(hex: "F8FAFC")
    static let textSub   = Color(hex: "9AA8C2")
    static let textFaint = Color(hex: "61708E")

    static func bgGradient() -> LinearGradient {
        LinearGradient(colors: [bgTop, bgBottom], startPoint: .top, endPoint: .bottom)
    }
}

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - 深空氛围背景（渐变 + 紫青光晕）
struct AUAmbientBackground: View {
    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            RadialGradient(
                gradient: Gradient(colors: [AUTheme.accent.opacity(0.26), AUTheme.accent.opacity(0.0)]),
                center: UnitPoint(x: 0.14, y: 0.10), startRadius: 10, endRadius: 420
            )
            .frame(width: 560, height: 560)
            .blur(radius: 24)
            .offset(x: -140, y: -180)
            .ignoresSafeArea()

            RadialGradient(
                gradient: Gradient(colors: [AUTheme.accent2.opacity(0.18), AUTheme.accent2.opacity(0.0)]),
                center: UnitPoint(x: 0.85, y: 0.78), startRadius: 10, endRadius: 460
            )
            .frame(width: 620, height: 620)
            .blur(radius: 28)
            .offset(x: 160, y: 140)
            .ignoresSafeArea()
        }
    }
}

// MARK: - 玻璃卡片（半透明 + 细高光边 + 顶部内反光）
struct AUCard<Content: View>: View {
    let content: Content
    var padding: CGFloat = 16
    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AUTheme.card.opacity(0.72))
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(AUTheme.glassFill))
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AUTheme.edgeGrad, lineWidth: 1)
            )
            .overlay(
                LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.0)],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .allowsHitTesting(false)
            )
            .shadow(color: Color.black.opacity(0.28), radius: 12, y: 6)
    }
}

// MARK: - 卡片标题（图标 + 标题 + 可选右侧徽章）
struct AUCardTitle<Trailing: View>: View {
    let icon: String
    let title: String
    let trailing: Trailing

    init(icon: String, title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.icon = icon
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AUTheme.accent2)
                .frame(width: 28, height: 28)
                .background(Circle().fill(AUTheme.accent2.opacity(0.12)))
            Text(title).font(.headline).foregroundStyle(AUTheme.text)
            Spacer(minLength: 4)
            trailing
        }
    }
}

// MARK: - 渐变主按钮（带光晕 + 顶部高光）
struct AUPrimaryButton: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    let busy: Bool
    let enabled: Bool
    let action: () -> Void

    init(title: String, subtitle: String? = nil, systemImage: String = "play.fill",
         busy: Bool = false, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.subtitle = subtitle; self.systemImage = systemImage
        self.busy = busy; self.enabled = enabled; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    if busy { ProgressView().tint(.white) }
                    else { Image(systemName: systemImage).font(.title3.weight(.bold)) }
                }
                .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline.weight(.bold))
                    if let subtitle { Text(subtitle).font(.caption).opacity(0.85) }
                }
                Spacer()
                if !busy { Image(systemName: "arrow.right").font(.body.weight(.bold)) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AUTheme.accentGrad)
                    .shadow(color: AUTheme.accent.opacity(0.5), radius: 18, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(busy || !enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

// MARK: - 状态行（图标 + 标题 + 值 + 就绪勾）
struct AUStatusRow: View {
    let icon: String
    let title: String
    let value: String
    let ready: Bool
    let action: (() -> Void)?

    init(icon: String, title: String, value: String, ready: Bool, action: (() -> Void)? = nil) {
        self.icon = icon; self.title = title; self.value = value; self.ready = ready; self.action = action
    }

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ready ? AUTheme.accent2 : AUTheme.textSub)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(ready ? AUTheme.accent2.opacity(0.14) : AUTheme.cardHilite.opacity(0.55)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(AUTheme.text)
                    Text(value).font(.caption).foregroundStyle(AUTheme.textSub).lineLimit(1)
                }
                Spacer()
                Image(systemName: ready ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(ready ? AUTheme.ok : AUTheme.textFaint)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(ready ? 0.04 : 0.015)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }
}

// MARK: - 分段选择器（深色胶囊）
struct AUSegmented<T: Hashable & CaseIterable & Identifiable>: View {
    let title: String
    @Binding var selection: T
    let label: (T) -> String

    init(title: String, selection: Binding<T>, label: @escaping (T) -> String) {
        self.title = title; self._selection = selection; self.label = label
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title).font(.caption).foregroundStyle(AUTheme.textSub)
            }
            Picker("", selection: $selection) {
                ForEach(Array(T.allCases)) { item in Text(label(item)).tag(item) }
            }
            .pickerStyle(.segmented)
            .colorMultiply(AUTheme.accent2)
        }
    }
}

// MARK: - 小标签
struct AUPill: View {
    let text: String
    let color: Color
    init(_ text: String, color: Color = AUTheme.accent) {
        self.text = text; self.color = color
    }
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(color.opacity(0.16))
            .foregroundStyle(color)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(color.opacity(0.32), lineWidth: 0.8))
    }
}

// MARK: - 细进度条
struct AUProgressBar: View {
    let fraction: Double   // 0...1
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(AUTheme.cardHilite.opacity(0.8))
                Capsule()
                    .fill(AUTheme.accentGrad)
                    .frame(width: max(0, min(1, fraction)) * geo.size.width)
                    .shadow(color: AUTheme.accent.opacity(0.5), radius: 6)
            }
        }
        .frame(height: height)
    }
}
