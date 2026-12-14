import AppKit

enum StatusGlyph {
    case working
    case attention
    case unread
    case failed
    case blank

    static let side: CGFloat = 12

    init(status: ThreadStatus, isUnread: Bool) {
        switch status {
        case .working: self = .working
        case .needsInput: self = .attention
        case .done: self = isUnread ? .unread : .blank
        case .failed: self = .failed
        }
    }

    var accessibilityLabel: String? {
        switch self {
        case .working: "Working"
        case .attention: "Needs input"
        case .unread: "Finished"
        case .failed: "Failed"
        case .blank: nil
        }
    }

    func image(compact: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: Self.side, height: Self.side), flipped: false) { bounds in
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            switch self {
            case .working:
                Self.drawRing(center: center, diameter: compact ? 9.5 : 11, lineWidth: compact ? 1.35 : 1.5)
            case .attention:
                Self.drawDot(center: center, diameter: compact ? 6 : 7, color: Tone.amber.nsColor)
            case .unread:
                Self.drawDot(center: center, diameter: compact ? 6 : 7, color: Tone.emerald.nsColor)
            case .failed:
                Self.drawDot(center: center, diameter: compact ? 6 : 7, color: Tone.red.nsColor)
            case .blank:
                break
            }
            return true
        }
        image.accessibilityDescription = accessibilityLabel
        return image
    }

    private static let arcSweep: CGFloat = 108

    private static func drawRing(center: NSPoint, diameter: CGFloat, lineWidth: CGFloat) {
        let radius = (diameter - lineWidth) / 2

        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = lineWidth
        NSColor.labelColor.withAlphaComponent(0.15).setStroke()
        track.stroke()

        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - arcSweep, clockwise: true)
        arc.lineWidth = lineWidth
        arc.lineCapStyle = .round
        Tone.sky.nsColor.setStroke()
        arc.stroke()
    }

    private static func drawDot(center: NSPoint, diameter: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: center.x - diameter / 2,
            y: center.y - diameter / 2,
            width: diameter,
            height: diameter
        )).fill()
    }
}
