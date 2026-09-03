import AppKit
import SwiftUI

extension NoteColor {
    /// The saturated palette token. Used for the settings swatch only.
    var swiftUIColor: Color { Color(nsColor: baseColor) }

    /// The solid pastel a selected tab and its open card share.
    var pastel: Color { Color(nsColor: pastelColor) }

    /// A slightly deeper pastel for tabs that are not selected, so the active
    /// tab reads as continuous with its card.
    var mutedPastel: Color {
        Color(nsColor: pastelColor.blended(withFraction: 0.10, of: .black) ?? pastelColor)
    }

    /// Ink that stays readable on either pastel. The pastels are fixed light
    /// tints, so the ink is a fixed dark one rather than a dynamic system color.
    var ink: Color {
        Color(nsColor: baseColor.blended(withFraction: 0.62, of: .black) ?? .black)
    }

    /// Fill for the footer's pin pill: the pastel, one shade down.
    var pillFill: Color {
        Color(nsColor: pastelColor.blended(withFraction: 0.18, of: .black) ?? pastelColor)
    }

    private var baseColor: NSColor {
        let color: NSColor
        switch self {
        case .graphite: color = .systemGray
        case .red: color = .systemRed
        case .orange: color = .systemOrange
        case .green: color = .systemGreen
        case .blue: color = .systemBlue
        case .purple: color = .systemPurple
        }
        // Blending needs a component-based space, and the dynamic system colors
        // are not one until they are resolved.
        return color.usingColorSpace(.sRGB) ?? color
    }

    private var pastelColor: NSColor {
        baseColor.blended(withFraction: 0.74, of: .white) ?? baseColor
    }
}
