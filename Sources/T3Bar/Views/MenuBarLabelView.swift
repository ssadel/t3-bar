import AppKit
import SwiftUI

struct MenuBarLabelView: View {
    let state: AggregateState
    let iconStyle: MenuBarIconStyle

    var body: some View {
        Image(nsImage: MenuBarIconRenderer.image(for: state, style: iconStyle))
            .accessibilityLabel("T3 Code, \(state.badgeLabel)")
    }
}

enum MenuBarIconRenderer {
    private static let canvasHeight: CGFloat = 16
    private static let glyphWidth: CGFloat = 17
    private static let badgedGlyphWidth: CGFloat = 19
    private static let countGap: CGFloat = 2.5
    private static let countFont = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)

    static func image(for state: AggregateState, style: MenuBarIconStyle) -> NSImage {
        let badge = state.tone?.nsColor
        let countText = style == .glyphAndCount && badge != nil && state.count > 0 ? "\(state.count)" : nil
        let isTemplate = badge == nil
        let inkAlpha: CGFloat = state == .offline ? 0.45 : 1

        let leadingWidth = badge == nil ? glyphWidth : badgedGlyphWidth
        let countWidth = countText.map { ceil(($0 as NSString).size(withAttributes: [.font: countFont]).width) } ?? 0
        let width = leadingWidth + (countText == nil ? 0 : countGap + countWidth)

        let image = NSImage(size: NSSize(width: width, height: canvasHeight), flipped: true) { _ in
            let ink: NSColor
            if isTemplate {
                ink = NSColor.black.withAlphaComponent(inkAlpha)
            } else {
                ink = NSAppearance.currentDrawing().isDark ? .white : .black
            }
            drawGlyph(ink: ink)
            if let badge {
                drawBadge(color: badge)
            }
            if let countText {
                drawCount(countText, ink: ink, originX: leadingWidth + countGap)
            }
            return true
        }
        image.isTemplate = isTemplate
        image.cacheMode = .never
        image.accessibilityDescription = "T3 Code, \(state.badgeLabel)"
        return image
    }

    private static func drawGlyph(ink: NSColor) {
        ink.setStroke()

        let frame = NSBezierPath(
            roundedRect: NSRect(x: 1.75, y: 2.25, width: 13.5, height: 11.5),
            xRadius: 3.25,
            yRadius: 3.25
        )
        frame.lineWidth = 1.5
        frame.stroke()

        let prompt = NSBezierPath()
        prompt.move(to: NSPoint(x: 4.75, y: 5.75))
        prompt.line(to: NSPoint(x: 7.25, y: 8))
        prompt.line(to: NSPoint(x: 4.75, y: 10.25))
        prompt.move(to: NSPoint(x: 9, y: 10.25))
        prompt.line(to: NSPoint(x: 12, y: 10.25))
        prompt.lineWidth = 1.5
        prompt.lineCapStyle = .round
        prompt.lineJoinStyle = .round
        prompt.stroke()
    }

    private static func drawBadge(color: NSColor) {
        let center = NSPoint(x: 15.5, y: 3.5)
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        context.saveGState()
        context.setBlendMode(.clear)
        context.fillEllipse(in: circle(center: center, radius: 4.75))
        context.restoreGState()

        color.setFill()
        NSBezierPath(ovalIn: circle(center: center, radius: 3.25)).fill()
    }

    private static func drawCount(_ text: String, ink: NSColor, originX: CGFloat) {
        let baseline = canvasHeight / 2 + countFont.capHeight / 2 - 0.5
        let origin = NSPoint(x: originX, y: baseline - countFont.ascender)
        (text as NSString).draw(at: origin, withAttributes: [.font: countFont, .foregroundColor: ink])
    }

    private static func circle(center: NSPoint, radius: CGFloat) -> NSRect {
        NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }
}
