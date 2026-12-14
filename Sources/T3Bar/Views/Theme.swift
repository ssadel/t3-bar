import AppKit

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
}
