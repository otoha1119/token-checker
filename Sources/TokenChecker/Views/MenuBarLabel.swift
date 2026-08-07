import SwiftUI
import AppKit

/// メニューバーに表示する「2 つのドーナツ + %」。
///
/// SwiftUI ビューを `ImageRenderer` で NSImage に焼いて、
/// `Image(nsImage:)` でメニューバーに渡す。
/// `MenuBarExtra` の label に SwiftUI ビューを直接渡すとフォント等が制限されるため。
struct MenuBarLabel: View {
    let viewModel: UsageViewModel

    var body: some View {
        if let image = renderedImage {
            Image(nsImage: image)
        } else {
            Text("TC ⏳")
        }
    }

    private var renderedImage: NSImage? {
        let claude = display(from: viewModel.snapshot.claude)
        let codex = display(from: viewModel.snapshot.codex)
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // ダークモード: 黒の半透明背景で白アイコンを浮き上がらせる
        // ライトモード: 白の半透明背景で黒アイコンのコントラストを補助
        // (ImageRenderer はシステム外観を引き継がないため、明示的に注入する必要がある)
        let bgColor = isDark
            ? Color(white: 0.0, opacity: 0.25)
            : Color(white: 1.0, opacity: 0.55)
        let content = HStack(spacing: 6) {
            HStack(spacing: 3) {
                DonutChartView(
                    value: claude.value ?? 0,
                    size: 20,
                    lineWidth: 3,
                    center: .sfSymbol("sparkles", scale: 0.48),
                    badge: claude.isWeeklyFallback ? "7d" : nil
                )
                Text(percentLabel(claude.value))
                    .font(.system(size: 11, weight: .semibold))
            }
            HStack(spacing: 3) {
                DonutChartView(
                    value: codex.value ?? 0,
                    size: 20,
                    lineWidth: 3,
                    center: .sfSymbol("terminal.fill", scale: 0.48),
                    badge: codex.isWeeklyFallback ? "7d" : nil
                )
                Text(percentLabel(codex.value))
                    .font(.system(size: 11, weight: .semibold))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Capsule().fill(bgColor))
        .foregroundStyle(Color.primary)

        let renderer = ImageRenderer(
            content: content.environment(\.colorScheme, isDark ? .dark : .light)
        )
        // ビットマップは高 DPI で焼いておく．image.size には触らない
        // （触ると point 単位として誤認されて表示サイズまで縮んでしまう）．
        let maxScale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        renderer.scale = max(maxScale, 3)
        guard let image = renderer.nsImage else { return nil }
        image.isTemplate = false
        return image
    }

    private func display(from result: Result<ServiceUsage, DomainError>?) -> (value: Double?, isWeeklyFallback: Bool) {
        guard case .success(let usage) = result else { return (nil, false) }
        return (usage.effectiveUtilization, usage.isWeeklyFallback)
    }

    private func percentLabel(_ value: Double?) -> String {
        guard let v = value else { return "--%" }
        // メニューバーは横幅が限られるため 100% で頭打ちにし、超過は "+" で示す。
        // RateLimit.utilization は仕様上 1.0 を超えうる（Anthropic API 既知挙動）。
        if v > 1.0 { return "100%+" }
        let clamped = max(0, v)
        return "\(Int((clamped * 100).rounded()))%"
    }
}
