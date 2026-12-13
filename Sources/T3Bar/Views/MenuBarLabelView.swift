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
    private static let canvasHeight: CGFloat = 17
    private static let badgeRect = NSRect(x: 0.75, y: 1.75, width: 16.5, height: 14.0)
    private static let glyphWidth: CGFloat = 18
    private static let badgedGlyphWidth: CGFloat = 20.5
    private static let countGap: CGFloat = 2.5
    private static let countFont = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
    private static let monogramFont = NSFont.systemFont(ofSize: 9.25, weight: .heavy)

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
            drawT3Badge(ink: ink)
            if let badge {
                drawStatusDot(color: badge)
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

    /// Draws a miniature version of the T3 Code squircle icon with a crisp "T3" knockout.
    private static func drawT3Badge(ink: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        ink.setFill()
        let squircle = NSBezierPath(roundedRect: badgeRect, xRadius: 3.75, yRadius: 3.75)
        squircle.fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: monogramFont,
            .foregroundColor: NSColor.black,
            .kern: -0.45
        ]
        let label = "T3" as NSString
        let size = label.size(withAttributes: attrs)
        let x = badgeRect.midX - size.width / 2 - 0.15
        let baseline = badgeRect.midY + monogramFont.capHeight / 2 + 0.15
        let y = baseline - monogramFont.ascender

        context.saveGState()
        context.setBlendMode(.destinationOut)
        label.draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
        context.restoreGState()
    }

    private static func drawStatusDot(color: NSColor) {
        let center = NSPoint(x: 17.0, y: 3.0)
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        context.saveGState()
        context.setBlendMode(.clear)
        context.fillEllipse(in: circle(center: center, radius: 3.9))
        context.restoreGState()

        color.setFill()
        NSBezierPath(ovalIn: circle(center: center, radius: 2.75)).fill()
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
