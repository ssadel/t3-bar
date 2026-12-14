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
    private enum Pip {
        case ink
        case tinted(Tone)

        init?(_ state: AggregateState) {
            switch state {
            case .working: self = .ink
            case .needsInput: self = .tinted(.amber)
            case .doneUnread: self = .tinted(.emerald)
            case .idle, .offline: return nil
            }
        }

        var tone: Tone? {
            if case .tinted(let tone) = self { return tone }
            return nil
        }
    }

    private static let canvasHeight: CGFloat = 17
    private static let badgeRect = NSRect(x: 0.75, y: 1.75, width: 16.5, height: 14.0)
    private static let badgeRadius: CGFloat = 3.75
    private static let glyphWidth: CGFloat = 18
    private static let pippedGlyphWidth: CGFloat = 19.75
    private static let pipCenter = NSPoint(x: 17.4, y: 2.4)
    private static let pipRadius: CGFloat = 2.15
    private static let pipClearance: CGFloat = 1.1
    private static let monogramShiftForPip: CGFloat = 0.9
    private static let countGap: CGFloat = 3
    private static let countFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    private static let monogramFont = NSFont.systemFont(ofSize: 9.25, weight: .heavy)

    static func image(for state: AggregateState, style: MenuBarIconStyle) -> NSImage {
        let pip = Pip(state)
        let countText = style == .glyphAndCount && state.count > 0 ? "\(state.count)" : nil
        let isTemplate = pip?.tone == nil
        let inkAlpha: CGFloat = state == .offline ? 0.45 : 1

        let leadingWidth = pip == nil ? glyphWidth : pippedGlyphWidth
        let countWidth = countText.map { ceil(($0 as NSString).size(withAttributes: [.font: countFont]).width) } ?? 0
        let width = leadingWidth + (countText == nil ? 0 : countGap + countWidth)

        let image = NSImage(size: NSSize(width: width, height: canvasHeight), flipped: true) { _ in
            let ink: NSColor
            if isTemplate {
                ink = NSColor.black.withAlphaComponent(inkAlpha)
            } else {
                ink = NSAppearance.currentDrawing().isDark ? .white : .black
            }
            drawT3Badge(ink: ink, monogramShift: pip == nil ? 0 : monogramShiftForPip)
            switch pip {
            case .ink: drawPip(color: ink)
            case .tinted(let tone): drawPip(color: tone.nsColor)
            case nil: break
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

    private static func drawT3Badge(ink: NSColor, monogramShift: CGFloat) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        ink.setFill()
        NSBezierPath(roundedRect: badgeRect, xRadius: badgeRadius, yRadius: badgeRadius).fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: monogramFont,
            .foregroundColor: NSColor.black,
            .kern: -0.45
        ]
        let label = "T3" as NSString
        let size = label.size(withAttributes: attrs)
        let x = badgeRect.midX - size.width / 2 - 0.15 - monogramShift
        let baseline = badgeRect.midY + monogramFont.capHeight / 2 + 0.15
        let y = baseline - monogramFont.ascender

        context.saveGState()
        context.setBlendMode(.destinationOut)
        label.draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
        context.restoreGState()
    }

    private static func drawPip(color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.setBlendMode(.clear)
        context.fillEllipse(in: circle(center: pipCenter, radius: pipRadius + pipClearance))
        context.restoreGState()

        color.setFill()
        NSBezierPath(ovalIn: circle(center: pipCenter, radius: pipRadius)).fill()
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
