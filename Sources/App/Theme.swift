//  AUML/Sources/App/Theme.swift
//  Starlight 风格主题：深空底 + 紫青渐变 + 玻璃卡片。
//  全局配色与可复用组件，三个 Tab 页共用，保证视觉统一。

import SwiftUI

// MARK: - 配色
enum AUTheme {
    static let bgTop      = Color(hex: "0B0E1A")
    static let bgBottom   = Color(hex: "131A2E")
    static let card       = Color(hex: "1A2138")
    static let cardHilite = Color(hex: "232C48")
    static let stroke     = Color.white.opacity(0.08)

    static let accent     = Color(hex: "7B5CFF")   // 紫
    static let accent2    = Color(hex: "38BDF8")   // 青
    static let accentGrad = LinearGradient(
        colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)

    static let ok    = Color(hex: "34D399")
    static let warn  = Color(hex: "F59E0B")
    static let danger = Color(hex: "F87171")

    static let text      = Color(hex: "F8FAFC")
    static let textSub   = Color(hex: "94A3B8")
    static let textFaint = Color(hex: "64748B")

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

// MARK: - 玻璃卡片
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
            .background(AUTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AUTheme.stroke, lineWidth: 1))
    }
}

// MARK: - 渐变主按钮（带光晕）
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
                    .font(.body)
                    .foregroundStyle(ready ? AUTheme.accent2 : AUTheme.textSub)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline).foregroundStyle(AUTheme.text)
                    Text(value).font(.caption).foregroundStyle(AUTheme.textSub).lineLimit(1)
                }
                Spacer()
                Image(systemName: ready ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(ready ? AUTheme.ok : AUTheme.textFaint)
            }
            .padding(.vertical, 8)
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
            Text(title).font(.caption).foregroundStyle(AUTheme.textSub)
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
    }
}
