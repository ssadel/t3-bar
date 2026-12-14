import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

enum Tone {
    case amber
    case sky
    case emerald
    case red

    var nsColor: NSColor {
        switch self {
        case .amber: .systemOrange
        case .sky: .systemBlue
        case .emerald: .systemGreen
        case .red: .systemRed
        }
    }

    private var lightInkHex: UInt32 {
        switch self {
        case .amber: 0xB25000
        case .sky: 0x0062CC
        case .emerald: 0x1E7B34
        case .red: 0xC4001B
        }
    }

    var fill: Color { Color(nsColor: nsColor) }

    var ink: Color {
        let dark = nsColor
        let light = NSColor(hex: lightInkHex)
        return Color(nsColor: NSColor(name: nil) { $0.isDark ? dark : light })
    }
}

enum Palette {
    static let hairline = Color.primary.opacity(0.08)
    static let raised = Color(nsColor: NSColor(name: nil) {
        $0.isDark ? NSColor.white.withAlphaComponent(0.16) : NSColor.white
    })
}

private struct IsSnapshotKey: EnvironmentKey {
    static let defaultValue = false
}

private struct IsPopoverOpenKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var isSnapshot: Bool {
        get { self[IsSnapshotKey.self] }
        set { self[IsSnapshotKey.self] = newValue }
    }

    var isPopoverOpen: Bool {
        get { self[IsPopoverOpenKey.self] }
        set { self[IsPopoverOpenKey.self] = newValue }
    }
}

enum PopoverMetrics {
    static let width: CGFloat = 348
    static let height: CGFloat = 384
    static let rowHeight: CGFloat = 46
    static let subagentRowHeight: CGFloat = 28
    static let listPadding: CGFloat = 6
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
    }
}

struct HoverButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        HoverBody(configuration: configuration, cornerRadius: cornerRadius)
    }

    private struct HoverBody: View {
        let configuration: ButtonStyleConfiguration
        let cornerRadius: CGFloat
        @State private var isHovered = false

        private var highlight: Double {
            if configuration.isPressed { return 0.12 }
            return isHovered ? 0.07 : 0
        }

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(highlight))
                )
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .onHover { isHovered = $0 }
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.accentColor)
                    .brightness(configuration.isPressed ? -0.08 : 0)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct IconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(HoverButtonStyle())
        .help(help)
        .accessibilityLabel(help)
    }
}

struct FooterButton: View {
    let title: String
    var systemImage: String?
    var isMuted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 12))
            }
            .foregroundStyle(isMuted ? .tertiary : .secondary)
            .padding(.horizontal, 6)
            .frame(height: 24)
        }
        .buttonStyle(HoverButtonStyle())
    }
}
