import SwiftUI

extension NoteColor {
    var swiftUIColor: Color {
        switch self {
        case .graphite: return Color(nsColor: .systemGray)
        case .red: return Color(nsColor: .systemRed)
        case .orange: return Color(nsColor: .systemOrange)
        case .green: return Color(nsColor: .systemGreen)
        case .blue: return Color(nsColor: .systemBlue)
        case .purple: return Color(nsColor: .systemPurple)
        }
    }
}
