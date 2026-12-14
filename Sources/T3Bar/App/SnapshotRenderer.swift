import AppKit

@MainActor
enum SnapshotRenderer {
    private static let width: CGFloat = 640
    private static let padding: CGFloat = 18
    private static let cellWidth: CGFloat = 116
    private static let sectionTitleHeight: CGFloat = 18
    private static let rowHeight: CGFloat = 56
    private static let sectionGap: CGFloat = 14

    private static let iconStates: [(String, AggregateState)] = [
        ("Working (2)", .working(count: 2)),
        ("Needs Input (1)", .needsInput(count: 1)),
        ("Done Unread (2)", .doneUnread(count: 2)),
        ("Idle", .idle),
        ("Offline", .offline)
    ]

    private static let glyphs: [(String, NSImage)] = [
        ("Working", StatusGlyph.working.image()),
        ("Needs Input", StatusGlyph.attention.image()),
        ("Finished", StatusGlyph.unread.image()),
        ("Failed", StatusGlyph.failed.image()),
        ("Subagent", StatusGlyph.working.image(compact: true))
    ]

    static func renderAll(to outputDir: URL) {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        render(.darkAqua, to: outputDir.appendingPathComponent("menubar-icons-dark.png"))
        render(.aqua, to: outputDir.appendingPathComponent("menubar-icons-light.png"))
    }

    private static func render(_ appearanceName: NSAppearance.Name, to fileURL: URL) {
        guard let appearance = NSAppearance(named: appearanceName) else { return }

        let sections: [(String, [(String, NSImage)])] = MenuBarIconStyle.allCases.map { style in
            (style.label, iconStates.map { ($0.0, MenuBarIconRenderer.image(for: $0.1, style: style)) })
        } + [("Menu Items", glyphs)]

        let height = padding * 2
            + CGFloat(sections.count) * (sectionTitleHeight + rowHeight)
            + CGFloat(sections.count - 1) * sectionGap
        let size = NSSize(width: width, height: height)

        let sheet = NSImage(size: size, flipped: true) { bounds in
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()

            var y = padding
            for (title, cells) in sections {
                draw(title.uppercased(), at: NSPoint(x: padding + 4, y: y), size: 10, weight: .semibold)
                y += sectionTitleHeight

                for (index, cell) in cells.enumerated() {
                    let cellRect = NSRect(x: padding + CGFloat(index) * cellWidth, y: y, width: cellWidth - 10, height: rowHeight - 8)
                    drawCell(label: cell.0, image: cell.1, in: cellRect)
                }
                y += rowHeight + sectionGap
            }
            return true
        }

        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        appearance.performAsCurrentDrawingAppearance {
            sheet.draw(in: NSRect(origin: .zero, size: size))
        }
        NSGraphicsContext.restoreGraphicsState()

        try? rep.representation(using: .png, properties: [:])?.write(to: fileURL)
    }

    private static func drawCell(label: String, image: NSImage, in rect: NSRect) {
        let chip = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 26)
        NSColor.labelColor.withAlphaComponent(0.07).setFill()
        NSBezierPath(roundedRect: chip, xRadius: 6, yRadius: 6).fill()

        let imageRect = NSRect(
            x: chip.midX - image.size.width / 2,
            y: chip.midY - image.size.height / 2,
            width: image.size.width,
            height: image.size.height
        )
        (image.isTemplate ? tinted(image, with: .labelColor) : image)
            .draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

        draw(label, at: NSPoint(x: rect.minX + 2, y: chip.maxY + 5), size: 10, weight: .regular)
    }

    private static func tinted(_ image: NSImage, with color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { bounds in
            image.draw(in: bounds)
            color.setFill()
            bounds.fill(using: .sourceAtop)
            return true
        }
    }

    private static func draw(_ text: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight) {
        (text as NSString).draw(at: point, withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor.secondaryLabelColor
        ])
    }
}
