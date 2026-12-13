import AppKit
import SwiftUI

/// Renders the real compiled SwiftUI views to 2x Retina PNGs for visual QA.
@MainActor
enum SnapshotHarness {
    static func renderAll(to outputDir: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let fixedNow = Date(timeIntervalSince1970: 1_797_198_600)

        let scenarios: [(String, T3StateMonitor, NSAppearance.Name)] = [
            ("popover-working-dark", .preview(isRunning: true, threads: ThreadItem.previewWorking(now: fixedNow), now: fixedNow), .darkAqua),
            ("popover-active-filter-dark", .preview(isRunning: true, threads: ThreadItem.previewWorking(now: fixedNow), filter: .active, now: fixedNow), .darkAqua),
            ("popover-empty-active-dark", .preview(isRunning: true, threads: ThreadItem.previewIdle(now: fixedNow), filter: .active, now: fixedNow), .darkAqua),
            ("popover-needs-input-dark", .preview(isRunning: true, threads: ThreadItem.previewNeedsInput(now: fixedNow), now: fixedNow), .darkAqua),
            ("popover-done-dark", .preview(isRunning: true, threads: ThreadItem.previewDone(now: fixedNow), now: fixedNow), .darkAqua),
            ("popover-idle-dark", .preview(isRunning: true, threads: ThreadItem.previewIdle(now: fixedNow), now: fixedNow), .darkAqua),
            ("popover-offline-dark", .preview(isRunning: false, threads: [], now: fixedNow), .darkAqua),
            ("popover-settings-dark", .preview(isRunning: true, threads: ThreadItem.previewWorking(now: fixedNow), showingSettings: true, now: fixedNow), .darkAqua),
            ("popover-working-light", .preview(isRunning: true, threads: ThreadItem.previewWorking(now: fixedNow), now: fixedNow), .aqua),
            ("popover-needs-input-light", .preview(isRunning: true, threads: ThreadItem.previewNeedsInput(now: fixedNow), now: fixedNow), .aqua),
            ("popover-settings-light", .preview(isRunning: true, threads: ThreadItem.previewWorking(now: fixedNow), showingSettings: true, now: fixedNow), .aqua)
        ]

        for (name, monitor, appearance) in scenarios {
            let framed = PopoverSnapshotStage(appearanceName: appearance) {
                PopoverRootView(monitor: monitor)
            }
            renderView(framed, width: 396, appearanceName: appearance, to: outputDir.appendingPathComponent("\(name).png"))
        }

        // Also render a contact sheet of all menu bar icon states (both dark & light macOS menu bars)
        let stripDark = MenuBarStripPreview(isDark: true)
        renderView(stripDark, width: 640, appearanceName: .darkAqua, to: outputDir.appendingPathComponent("menubar-icons-dark.png"))

        let stripLight = MenuBarStripPreview(isDark: false)
        renderView(stripLight, width: 640, appearanceName: .aqua, to: outputDir.appendingPathComponent("menubar-icons-light.png"))
    }

    private static func renderView<V: View>(
        _ view: V,
        width: CGFloat,
        appearanceName: NSAppearance.Name,
        to fileURL: URL
    ) {
        let appearance = NSAppearance(named: appearanceName)
        let hosting = NSHostingView(
            rootView: view
                .environment(\.colorScheme, appearanceName == .darkAqua ? .dark : .light)
                .environment(\.isSnapshot, true)
        )
        hosting.appearance = appearance

        let fitting = hosting.fittingSize
        let size = NSSize(width: max(width, fitting.width), height: max(80, fitting.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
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
        ) else {
            return
        }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            appearance?.performAsCurrentDrawingAppearance {
                hosting.displayIgnoringOpacity(hosting.bounds, in: ctx)
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: fileURL)
        }
    }
}

private struct PopoverSnapshotStage<Content: View>: View {
    let appearanceName: NSAppearance.Name
    @ViewBuilder let content: () -> Content

    private var isDark: Bool { appearanceName == .darkAqua }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(red: 0.08, green: 0.09, blue: 0.13), Color(red: 0.11, green: 0.10, blue: 0.16)]
                    : [Color(red: 0.87, green: 0.89, blue: 0.94), Color(red: 0.92, green: 0.93, blue: 0.96)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            content()
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isDark ? Color(nsColor: .windowBackgroundColor) : Color(nsColor: .windowBackgroundColor))
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: .black.opacity(isDark ? 0.5 : 0.18), radius: 22, x: 0, y: 10)
                .padding(24)
        }
    }
}

private struct MenuBarStripPreview: View {
    let isDark: Bool

    private let states: [(String, AggregateState)] = [
        ("Working (2)", .working(count: 2)),
        ("Needs Input (1)", .needsInput(count: 1)),
        ("Done Unread (2)", .doneUnread(count: 2)),
        ("Idle", .idle),
        ("Offline", .offline)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(MenuBarIconStyle.allCases) { style in
                VStack(alignment: .leading, spacing: 6) {
                    Text(style.label.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    HStack(spacing: 14) {
                        ForEach(states, id: \.0) { label, state in
                            VStack(spacing: 6) {
                                MenuBarLabelView(state: state, iconStyle: style)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                    )
                                Text(label)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isDark ? Color(red: 0.11, green: 0.11, blue: 0.13) : Color(red: 0.94, green: 0.94, blue: 0.96))
                    )
                }
            }
        }
        .padding(18)
        .background(isDark ? Color(red: 0.07, green: 0.07, blue: 0.09) : Color.white)
    }
}
