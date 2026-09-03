import CoreGraphics
import Foundation

/// Pure frame math for the rail/panel window. No AppKit state, no side effects.
///
/// The rail and the note panel share a single window: peeking shows only the
/// rail, opening a note widens the same window inward by `panelWidth`.
///
/// Horizontal placement and vertical placement read different frames, per the
/// MVP spec: the panel enters from the display's physical `minX`/`maxX`, the
/// same edge the pointer trigger watches, while its height is confined to the
/// usable frame so it clears the menu bar and a bottom Dock. Taking a whole
/// `ScreenSnapshot` keeps the two from being mixed up: with a left or right
/// Dock, anchoring to the inset `visibleFrame` edge would leave the rail
/// floating away from the edge the trigger zone sits on.
public struct PanelGeometry: Equatable, Sendable {
    /// Width of the always-attached vertical tab rail.
    public static let railWidth: CGFloat = 46
    /// Vertical breathing room so the rounded corners and shadow are visible.
    public static let verticalInset: CGFloat = 12

    public let side: PanelSide
    /// Full display and usable frames of the target display.
    public let screen: ScreenSnapshot
    public let panelWidth: CGFloat
    public let railWidth: CGFloat
    public let verticalInset: CGFloat

    public init(
        side: PanelSide,
        screen: ScreenSnapshot,
        panelWidth: CGFloat,
        railWidth: CGFloat = PanelGeometry.railWidth,
        verticalInset: CGFloat = PanelGeometry.verticalInset
    ) {
        self.side = side
        self.screen = screen
        self.panelWidth = panelWidth
        self.railWidth = railWidth
        self.verticalInset = verticalInset
    }

    /// The physical edge the panel enters from (`NSScreen.frame`).
    public var displayFrame: CGRect { screen.frame }
    /// The usable frame the panel's height is confined to (`NSScreen.visibleFrame`).
    public var usableFrame: CGRect { screen.visibleFrame }

    /// Window width for the peeking (`false`) and open (`true`) states.
    public func width(expanded: Bool) -> CGFloat {
        expanded ? railWidth + panelWidth : railWidth
    }

    /// Vertical placement comes from the usable frame only.
    private var verticalFrame: (y: CGFloat, height: CGFloat) {
        let inset = min(verticalInset, max(0, (usableFrame.height - 1) / 2))
        return (usableFrame.minY + inset, usableFrame.height - inset * 2)
    }

    /// Frame while the window is on screen.
    public func visibleFrame(expanded: Bool) -> CGRect {
        let w = width(expanded: expanded)
        let v = verticalFrame
        let x = side == .left ? displayFrame.minX : displayFrame.maxX - w
        return CGRect(x: x, y: v.y, width: w, height: v.height)
    }

    /// Frame while the window is parked fully outside the display edge.
    public func hiddenFrame(expanded: Bool) -> CGRect {
        let w = width(expanded: expanded)
        let v = verticalFrame
        let x = side == .left ? displayFrame.minX - w : displayFrame.maxX
        return CGRect(x: x, y: v.y, width: w, height: v.height)
    }
}
