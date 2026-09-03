import CoreGraphics
import Foundation

/// Which screen edge SideNote lives on. Persisted as a raw string.
public enum PanelSide: String, CaseIterable, Codable, Sendable {
    case left
    case right

    public var localizedTitle: String {
        switch self {
        case .left: return "왼쪽"
        case .right: return "오른쪽"
        }
    }

    public var opposite: PanelSide {
        self == .left ? .right : .left
    }
}
