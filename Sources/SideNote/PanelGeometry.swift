import CoreGraphics
import Foundation

/// Pure frame math for SideNote's two edge windows. No AppKit state, no side
/// effects.
///
/// SideNote paints two shrink-wrapped windows rather than one wide slab:
///
/// - the **rail**: a `railWidth` column, exactly as tall as the tab stack and
///   placed vertically by `railPosition` inside the usable frame;
/// - the **card**: a compact note card beside the rail, top-aligned with the
///   selected tab and clamped inside the usable frame.
///
/// One window spanning the union of the two would leave a tall transparent
/// region beside the short card, and a transparent region still swallows every
/// click that lands in it. Two windows keep both frames tight to what is
/// actually painted.
///
/// Horizontal placement and vertical placement read different frames, per the
/// MVP spec: both windows anchor to the display's physical `minX`/`maxX`, the
/// same edge the pointer trigger watches, while their heights are confined to
/// the usable frame so they clear the menu bar and a bottom Dock. Taking a whole
/// `ScreenSnapshot` keeps the two from being mixed up: with a left or right
/// Dock, anchoring to the inset `visibleFrame` edge would leave the rail
/// floating away from the edge the trigger zone sits on.
public struct PanelGeometry: Equatable, Sendable {
    /// Width of the tab column. Tabs fill it, flush against the screen edge.
    public static let railWidth: CGFloat = 32
    /// Height of one note tab.
    public static let tabHeight: CGFloat = 94
    /// Transparent gap between two tabs.
    public static let tabSpacing: CGFloat = 6
    /// Radius of the free, inward corners of a tab and of the card.
    public static let cornerRadius: CGFloat = 12
    /// Vertical breathing room so the rounded corners and shadow are visible.
    public static let verticalInset: CGFloat = 12
    /// Where the tab stack sits between the top and the bottom of the usable
    /// box: `0` is flush with the top, `1` flush with the bottom. Normalized on
    /// purpose - a fraction of the free room means the same placement on a
    /// laptop panel and a 5K display, and survives a display change unchanged.
    public static let defaultRailPosition: Double = 0

    /// Distance between the tops of two consecutive tabs.
    public static var tabPitch: CGFloat { tabHeight + tabSpacing }

    /// Height the tab stack wants for `noteCount` tabs. Zero notes means there
    /// is nothing to peek at.
    public static func tabStackHeight(noteCount: Int) -> CGFloat {
        noteCount <= 0 ? 0 : CGFloat(noteCount) * tabPitch
    }

    public let side: PanelSide
    /// Full display and usable frames of the target display.
    public let screen: ScreenSnapshot
    public let cardWidth: CGFloat
    public let cardHeight: CGFloat
    /// How many tabs the rail will render. Drives the peeking height.
    public let noteCount: Int
    public let railWidth: CGFloat
    public let verticalInset: CGFloat
    /// User-chosen vertical placement of the whole rail, `0` (top) to `1`
    /// (bottom). Out-of-range values are clamped, never trusted.
    public let railPosition: Double

    public init(
        side: PanelSide,
        screen: ScreenSnapshot,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        noteCount: Int,
        railPosition: Double = PanelGeometry.defaultRailPosition,
        railWidth: CGFloat = PanelGeometry.railWidth,
        verticalInset: CGFloat = PanelGeometry.verticalInset
    ) {
        self.side = side
        self.screen = screen
        self.cardWidth = cardWidth
        self.cardHeight = cardHeight
        self.noteCount = noteCount
        self.railPosition = Self.clampRailPosition(railPosition)
        self.railWidth = railWidth
        self.verticalInset = verticalInset
    }

    /// The physical edge both windows enter from (`NSScreen.frame`).
    public var displayFrame: CGRect { screen.frame }
    /// The usable frame both heights are confined to (`NSScreen.visibleFrame`).
    public var usableFrame: CGRect { screen.visibleFrame }

    /// `false` when peeking would produce an empty window. Edge hover must then
    /// show nothing at all; the menu bar still creates notes.
    public var hasPeekContent: Bool { noteCount > 0 }

    /// The vertical box both windows must stay inside, taken from the usable
    /// frame only.
    private var available: (y: CGFloat, height: CGFloat) {
        let inset = min(verticalInset, max(0, (usableFrame.height - 1) / 2))
        return (usableFrame.minY + inset, usableFrame.height - inset * 2)
    }

    /// Usable height after the vertical inset.
    public var availableHeight: CGFloat { available.height }

    /// Free vertical room the rail can be dragged through: everything in the
    /// usable box the tab stack does not already occupy. Once the tabs fill the
    /// height this is `0`, so dragging simply has nowhere to go.
    public var railSlack: CGFloat { max(0, available.height - peekHeight) }

    /// Top edge of the tab stack, and of the first tab. `railPosition` slides it
    /// down through `railSlack`; at `0` it stays flush with the top, as it
    /// always was.
    public var railTopY: CGFloat {
        available.y + available.height - railSlack * railPosition
    }

    /// The normalized position a drag of `dy` screen points lands on, starting
    /// from `start`. SwiftUI reports a downward drag as positive `dy`, and the
    /// rail moves down with it. With no slack the position cannot change.
    public func railPosition(draggedBy dy: CGFloat, from start: Double) -> Double {
        guard railSlack > 0 else { return Self.clampRailPosition(start) }
        return Self.clampRailPosition(start + Double(dy / railSlack))
    }

    /// Clamp into `0...1`, mapping a non-finite value to the default rather
    /// than letting it reach a frame.
    public static func clampRailPosition(_ value: Double) -> Double {
        guard value.isFinite else { return defaultRailPosition }
        return min(max(value, 0), 1)
    }

    /// Row a tab dragged by `dy` points should end up at, clamped to the tabs
    /// that exist. `dy` is positive downward, and a tab dragged down lands on a
    /// later row. Pure, so the reorder gesture needs no view to be tested.
    public static func reorderRow(from index: Int, draggedBy dy: CGFloat, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let rows = Double(dy / tabPitch).rounded()
        guard rows.isFinite else { return min(max(index, 0), count - 1) }
        // Clamped as a Double first: converting an arbitrarily large one to Int
        // would trap before the clamp could catch it.
        return Int(min(max(Double(index) + rows, 0), Double(count - 1)))
    }

    /// `toOffset` for `Array.move(fromOffsets:toOffset:)`, which indexes the
    /// list *before* the moved row is removed.
    public static func moveOffset(from index: Int, to row: Int) -> Int {
        row > index ? row + 1 : row
    }

    /// Height of the tab stack, capped to the usable height. Past the cap the
    /// rail scrolls instead of growing off screen.
    public var peekHeight: CGFloat {
        min(available.height, Self.tabStackHeight(noteCount: noteCount))
    }

    /// `true` when there are more tabs than fit, so the rail must scroll.
    public var peekScrolls: Bool {
        Self.tabStackHeight(noteCount: noteCount) > available.height
    }

    // MARK: - Rail window

    /// The tab column while on screen: shrink-wrapped to the stack and hanging
    /// from `railTopY`, which the user's `railPosition` places inside the usable
    /// frame.
    public var railVisibleFrame: CGRect {
        CGRect(
            x: side == .left ? displayFrame.minX : displayFrame.maxX - railWidth,
            y: railTopY - peekHeight,
            width: railWidth,
            height: peekHeight
        )
    }

    /// The tab column parked fully outside the display edge.
    public var railHiddenFrame: CGRect {
        var frame = railVisibleFrame
        frame.origin.x = side == .left ? displayFrame.minX - railWidth : displayFrame.maxX
        return frame
    }

    // MARK: - Card window

    /// Requested card height, never taller than the usable box.
    public var clampedCardHeight: CGFloat {
        min(max(cardHeight, 1), max(available.height, 1))
    }

    /// Top edge of tab `index`. The index is clamped to the tabs that exist, so
    /// a stale selection cannot place the card off the stack.
    public func tabTopY(index: Int) -> CGFloat {
        let clamped = min(max(index, 0), max(noteCount - 1, 0))
        return railTopY - CGFloat(clamped) * Self.tabPitch
    }

    /// The compact card for tab `index`: top-aligned with that tab, pushed back
    /// up when the tab sits too low for a whole card to fit below it, and never
    /// leaving the usable box on either end.
    public func cardVisibleFrame(selectedIndex index: Int) -> CGRect {
        let height = clampedCardHeight
        let wanted = tabTopY(index: index)
        let top = min(max(wanted, available.y + height), available.y + available.height)
        let x = side == .left
            ? displayFrame.minX + railWidth
            : displayFrame.maxX - railWidth - cardWidth
        return CGRect(x: x, y: top - height, width: cardWidth, height: height)
    }

    /// The card parked fully outside the display edge, same size and height as
    /// the visible one so the slide is a pure translation.
    public func cardHiddenFrame(selectedIndex index: Int) -> CGRect {
        var frame = cardVisibleFrame(selectedIndex: index)
        frame.origin.x = side == .left ? displayFrame.minX - cardWidth : displayFrame.maxX
        return frame
    }
}
