import AppKit

struct StatusItemImageRenderer {
    private static let height: CGFloat = 22
    private static let ringSize: CGFloat = 20
    private static let lineWidth: CGFloat = 3
    private static let itemSpacing: CGFloat = 6
    private static let ringTextSpacing: CGFloat = 3
    private static let horizontalPadding: CGFloat = 2
    private static let textFont = NSFont.systemFont(ofSize: 11, weight: .semibold)

    static func render(snapshot: UsageSnapshot, foregroundColor: NSColor) -> NSImage {
        let items = [
            (symbolName: "sparkles", utilization: utilization(from: snapshot.claude)),
            (symbolName: "terminal.fill", utilization: utilization(from: snapshot.codex)),
        ]

        let textAttributes = textAttributes(foregroundColor: foregroundColor)
        let itemWidths = items.map { item in
            ringSize + ringTextSpacing + percentLabel(item.utilization).size(withAttributes: textAttributes).width
        }
        let width = horizontalPadding * 2 + itemWidths.reduce(0, +) + itemSpacing
        let image = NSImage(size: NSSize(width: ceil(width), height: height))

        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high

        var x = horizontalPadding
        for index in items.indices {
            drawItem(
                items[index],
                atX: x,
                attributes: textAttributes,
                foregroundColor: foregroundColor
            )
            x += itemWidths[index] + itemSpacing
        }

        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    private static func drawItem(
        _ item: (symbolName: String, utilization: Double?),
        atX x: CGFloat,
        attributes: [NSAttributedString.Key: Any],
        foregroundColor: NSColor
    ) {
        let ringRect = CGRect(
            x: x,
            y: (height - ringSize) / 2,
            width: ringSize,
            height: ringSize
        )

        drawRing(value: item.utilization ?? 0, in: ringRect)
        drawSymbol(item.symbolName, in: ringRect, foregroundColor: foregroundColor)

        let label = percentLabel(item.utilization)
        let labelSize = label.size(withAttributes: attributes)
        let labelRect = CGRect(
            x: ringRect.maxX + ringTextSpacing,
            y: (height - labelSize.height) / 2,
            width: labelSize.width,
            height: labelSize.height
        )
        label.draw(in: labelRect, withAttributes: attributes)
    }

    private static func drawRing(value: Double, in rect: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let radius = (rect.width - lineWidth) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let clamped = min(max(value, 0), 1)

        context.saveGState()
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)

        context.setStrokeColor(NSColor.gray.withAlphaComponent(0.3).cgColor)
        context.addArc(
            center: center,
            radius: radius,
            startAngle: 0,
            endAngle: .pi * 2,
            clockwise: false
        )
        context.strokePath()

        context.setStrokeColor(color(for: value).cgColor)
        context.addArc(
            center: center,
            radius: radius,
            startAngle: -.pi / 2,
            endAngle: -.pi / 2 + .pi * 2 * clamped,
            clockwise: false
        )
        context.strokePath()
        context.restoreGState()
    }

    private static func drawSymbol(
        _ name: String,
        in rect: CGRect,
        foregroundColor: NSColor
    ) {
        let configuration = NSImage.SymbolConfiguration(pointSize: ringSize * 0.48, weight: .semibold)
            .applying(.init(hierarchicalColor: foregroundColor))
        guard
            let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration)
        else {
            return
        }

        let symbolSize = symbol.size
        let symbolRect = CGRect(
            x: rect.midX - symbolSize.width / 2,
            y: rect.midY - symbolSize.height / 2,
            width: symbolSize.width,
            height: symbolSize.height
        )

        symbol.draw(in: symbolRect, from: .zero, operation: .sourceOver, fraction: 1)
    }

    private static func textAttributes(foregroundColor: NSColor) -> [NSAttributedString.Key: Any] {
        [
            .font: textFont,
            .foregroundColor: foregroundColor,
        ]
    }

    private static func utilization(from result: Result<ServiceUsage, DomainError>?) -> Double? {
        guard case .success(let usage) = result else { return nil }
        return usage.fiveHour?.utilization
    }

    private static func color(for value: Double) -> NSColor {
        if value < 0.7 { return .systemGreen }
        if value < 0.85 { return .systemOrange }
        return .systemRed
    }

    private static func percentLabel(_ utilization: Double?) -> String {
        guard let utilization else { return "--%" }
        if utilization > 1.0 { return "100%+" }
        let clamped = max(0, utilization)
        return "\(Int((clamped * 100).rounded()))%"
    }
}
