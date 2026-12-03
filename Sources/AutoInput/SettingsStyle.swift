import AppKit
import AutoInputCore

@MainActor
enum SettingsStyle {
    static func appearance(for mode: AppAppearanceMode) -> NSAppearance? {
        switch mode {
        case .system:
            return nil
        case .light:
            return NSAppearance(named: .aqua)
        case .dark:
            return NSAppearance(named: .darkAqua)
        }
    }

    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static var text: NSColor { .labelColor }
    static var secondaryText: NSColor { .secondaryLabelColor }

    static func accentColor(for preference: AppAccentColor) -> NSColor {
        switch preference {
        case .system:
            return .controlAccentColor
        case .blue:
            return .systemBlue
        case .green:
            return .systemGreen
        case .orange:
            return .systemOrange
        case .pink:
            return .systemPink
        }
    }
}
