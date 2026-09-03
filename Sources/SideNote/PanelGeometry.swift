import CoreGraphics
import Foundation

/// Pure frame math for the rail/panel window. No AppKit state, no side effects.
///
/// The rail and the note panel share a single window: peeking shows only the
/// rail, opening a note widens the same window inward by `panelWidth`.
public struct PanelGeometry: Equatable, Sendable {
    /// Width of the always-attached vertical tab rail.
    public static let railWidth: CGFloat = 46
    /// Vertical breathing room so the rounded corners and shadow are visible.
    public static let verticalInset: CGFloat = 12

    public let side: PanelSide
    /// The usable frame of the target display (i.e. `NSScreen.visibleFrame`).
    public let screenFrame: CGRect
    public let panelWidth: CGFloat
    public let railWidth: CGFloat
    public let verticalInset: CGFloat

    public init(
        side: PanelSide,
        screenFrame: CGRect,
        panelWidth: CGFloat,
        railWidth: CGFloat = PanelGeometry.railWidth,
        verticalInset: CGFloat = PanelGeometry.verticalInset
    ) {
        self.side = side
        self.screenFrame = screenFrame
        self.panelWidth = panelWidth
        self.railWidth = railWidth
        self.verticalInset = verticalInset
    }

    /// Window width for the peeking (`false`) and open (`true`) states.
    public func width(expanded: Bool) -> CGFloat {
        expanded ? railWidth + panelWidth : railWidth
    }

    private var verticalFrame: (y: CGFloat, height: CGFloat) {
        let inset = min(verticalInset, max(0, (screenFrame.height - 1) / 2))
        return (screenFrame.minY + inset, screenFrame.height - inset * 2)
    }

    /// Frame while the window is on screen.
    public func visibleFrame(expanded: Bool) -> CGRect {
        let w = width(expanded: expanded)
        let v = verticalFrame
        let x = side == .left ? screenFrame.minX : screenFrame.maxX - w
        return CGRect(x: x, y: v.y, width: w, height: v.height)
    }

    /// Frame while the window is parked fully outside the display edge.
    public func hiddenFrame(expanded: Bool) -> CGRect {
        let w = width(expanded: expanded)
        let v = verticalFrame
        let x = side == .left ? screenFrame.minX - w : screenFrame.maxX
        return CGRect(x: x, y: v.y, width: w, height: v.height)
    }
}
