import CoreGraphics
import Foundation

/// Pure frame math for the rail/panel window. No AppKit state, no side effects.
///
/// The rail and the note panel share a single window: peeking shows only the
/// tab stack, opening a note widens the same window inward by `panelWidth`.
///
/// Horizontal placement and vertical placement read different frames, per the
/// MVP spec: the panel enters from the display's physical `minX`/`maxX`, the
/// same edge the pointer trigger watches, while its height is confined to the
/// usable frame so it clears the menu bar and a bottom Dock. Taking a whole
/// `ScreenSnapshot` keeps the two from being mixed up: with a left or right
/// Dock, anchoring to the inset `visibleFrame` edge would leave the rail
/// floating away from the edge the trigger zone sits on.
///
/// While peeking there is no rail background, only the colored tabs, so the
/// window must be exactly as tall as the tab stack and anchored to the top of
/// the usable frame. A full-height transparent window would still swallow every
/// click beside the tabs.
public struct PanelGeometry: Equatable, Sendable {
    /// Width of the tab column. Tabs fill it, flush against the screen edge.
    public static let railWidth: CGFloat = 46
    /// Height of one note tab.
    public static let tabHeight: CGFloat = 94
    /// Transparent gap between two tabs; half of it pads the stack's ends.
    public static let tabSpacing: CGFloat = 6
    /// Radius of the free, inward end of a tab and of the editor.
    public static let cornerRadius: CGFloat = 14
    /// Vertical breathing room so the rounded corners and shadow are visible.
    public static let verticalInset: CGFloat = 12

    /// Height the tab stack wants for `noteCount` tabs. Zero notes means there
    /// is nothing to peek at.
    public static func tabStackHeight(noteCount: Int) -> CGFloat {
        noteCount <= 0 ? 0 : CGFloat(noteCount) * (tabHeight + tabSpacing)
    }

    public let side: PanelSide
    /// Full display and usable frames of the target display.
    public let screen: ScreenSnapshot
    public let panelWidth: CGFloat
    /// How many tabs the rail will render. Drives the peeking height.
    public let noteCount: Int
    public let railWidth: CGFloat
    public let verticalInset: CGFloat

    public init(
        side: PanelSide,
        screen: ScreenSnapshot,
        panelWidth: CGFloat,
        noteCount: Int,
        railWidth: CGFloat = PanelGeometry.railWidth,
        verticalInset: CGFloat = PanelGeometry.verticalInset
    ) {
        self.side = side
        self.screen = screen
        self.panelWidth = panelWidth
        self.noteCount = noteCount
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

    /// `false` when peeking would produce an empty window. Edge hover must then
    /// show nothing at all; the menu bar still creates notes.
    public var hasPeekContent: Bool { noteCount > 0 }

    /// The box the window may occupy, taken from the usable frame only.
    private var availableFrame: (y: CGFloat, height: CGFloat) {
        let inset = min(verticalInset, max(0, (usableFrame.height - 1) / 2))
        return (usableFrame.minY + inset, usableFrame.height - inset * 2)
    }

    /// Height of the tab stack, capped to the usable height. Past the cap the
    /// rail scrolls instead of growing off screen.
    public var peekHeight: CGFloat {
        min(availableFrame.height, Self.tabStackHeight(noteCount: noteCount))
    }

    /// `true` when there are more tabs than fit, so the rail must scroll.
    public var peekScrolls: Bool {
        Self.tabStackHeight(noteCount: noteCount) > availableFrame.height
    }

    /// Peeking shrink-wraps the tab stack and hangs from the top of the usable
    /// frame; the expanded editor may use the whole usable height.
    private func verticalFrame(expanded: Bool) -> (y: CGFloat, height: CGFloat) {
        let available = availableFrame
        guard !expanded else { return available }
        let height = peekHeight
        return (available.y + available.height - height, height)
    }

    /// Frame while the window is on screen.
    public func visibleFrame(expanded: Bool) -> CGRect {
        let w = width(expanded: expanded)
        let v = verticalFrame(expanded: expanded)
        let x = side == .left ? displayFrame.minX : displayFrame.maxX - w
        return CGRect(x: x, y: v.y, width: w, height: v.height)
    }

    /// Frame while the window is parked fully outside the display edge.
    public func hiddenFrame(expanded: Bool) -> CGRect {
        let w = width(expanded: expanded)
        let v = verticalFrame(expanded: expanded)
        let x = side == .left ? displayFrame.minX - w : displayFrame.maxX
        return CGRect(x: x, y: v.y, width: w, height: v.height)
    }
}
