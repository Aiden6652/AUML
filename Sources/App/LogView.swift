//  NebulaLauncher/Sources/App/LogView.swift
//  日志页：运行日志，等宽字体，可清空、可长按复制。

import SwiftUI

struct LogView: View {
    @ObservedObject var flow: LaunchFlow

    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("main.log"))
                        .font(.title2.weight(.bold)).foregroundStyle(AUTheme.text)
                    Spacer()
                    Button { flow.clearLog() } label: {
                        Label(L("main.clearLog"), systemImage: "trash")
                            .font(.caption).foregroundStyle(AUTheme.textSub)
                    }
                }
                .padding(.horizontal, 18)

                AUCard(padding: 12) {
                    if flow.log.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "doc.text")
                                .font(.largeTitle).foregroundStyle(AUTheme.textFaint)
                            Text(L("log.empty"))
                                .font(.caption).foregroundStyle(AUTheme.textFaint)
                        }
                        .frame(maxWidth: .infinity, minHeight: 200)
                    } else {
                        ScrollView(.vertical) {
                            LazyVStack(alignment: .leading, spacing: 3) {
                                ForEach(Array(flow.log.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(logColor(line))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        .frame(minHeight: 420)
                    }
                }
                .padding(.horizontal, 18)
            }
            .padding(.top, 8)
        }
        .navigationTitle(L("main.log"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func logColor(_ line: String) -> Color {
        if line.hasPrefix("✗") || line.contains("失败") || line.contains("error") { return AUTheme.danger }
        if line.hasPrefix("✓") || line.contains("成功") || line.contains("done") { return AUTheme.ok }
        if line.hasPrefix("!") { return AUTheme.warn }
        return AUTheme.textSub
    }
}
