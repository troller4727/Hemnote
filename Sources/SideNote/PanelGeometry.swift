import CoreGraphics
import Foundation

/// Pure frame math for SideNote's edge windows. No AppKit state, no side
/// effects.
///
/// SideNote paints one shrink-wrapped window per painted thing rather than one
/// wide slab:
///
/// - one **tab** window per note: a `railWidth` by `tabHeight` box placed
///   vertically by that note's own normalized position inside the usable frame;
/// - the **card**: a compact note card beside the tabs, top-aligned with the
///   selected tab and clamped inside the usable frame.
///
/// A single window spanning the tabs and the card - or even one spanning just
/// the tabs once each can sit anywhere on the edge - would leave a tall
/// transparent region, and a transparent region still swallows every click that
/// lands in it. One window per tab keeps every frame tight to what is actually
/// painted, which is the whole reason the peek exists.
///
/// Horizontal placement and vertical placement read different frames, per the
/// MVP spec: every window anchors to the display's physical `minX`/`maxX`, the
/// same edge the pointer trigger watches, while their heights are confined to
/// the usable frame so they clear the menu bar and a bottom Dock. Taking a whole
/// `ScreenSnapshot` keeps the two from being mixed up: with a left or right
/// Dock, anchoring to the inset `visibleFrame` edge would leave the tabs
/// floating away from the edge the trigger zone sits on.
public struct PanelGeometry: Equatable, Sendable {
    /// Width of a note tab. Tabs fill it, flush against the screen edge.
    public static let railWidth: CGFloat = 32
    /// Height of one note tab.
    public static let tabHeight: CGFloat = 94
    /// Transparent gap between two tabs of the default stacked layout.
    public static let tabSpacing: CGFloat = 6
    /// Radius of the free, inward corners of a tab, and of every corner of the
    /// card.
    public static let cornerRadius: CGFloat = 12
    /// Vertical breathing room so the rounded corners and shadow are visible.
    public static let verticalInset: CGFloat = 12
    /// How much of a tab has to stay clear of its neighbours for it to remain
    /// clickable. A dropped tab is nudged by this much rather than being left
    /// exactly on top of another one.
    public static let minimumTabExposure: CGFloat = 24
    /// Where a tab sits between the top and the bottom of the usable box: `0` is
    /// flush with the top, `1` flush with the bottom. Normalized on purpose - a
    /// fraction of the free room means the same placement on a laptop panel and
    /// a 5K display, and survives a display change unchanged.
    public static let defaultRailPosition: Double = 0

    /// Distance between the tops of two consecutive tabs in the default layout.
    public static var tabPitch: CGFloat { tabHeight + tabSpacing }

    /// Height the default tab stack wants for `noteCount` tabs. Zero notes means
    /// there is nothing to peek at.
    public static func tabStackHeight(noteCount: Int) -> CGFloat {
        noteCount <= 0 ? 0 : CGFloat(noteCount) * tabPitch
    }

    public let side: PanelSide
    /// Full display and usable frames of the target display.
    public let screen: ScreenSnapshot
    public let cardWidth: CGFloat
    public let cardHeight: CGFloat
    /// How many tabs exist. Only drives the default placement of notes that have
    /// never been dragged.
    public let noteCount: Int
    public let railWidth: CGFloat
    public let verticalInset: CGFloat
    /// The legacy whole-rail placement, `0` (top) to `1` (bottom). Tabs now
    /// carry their own positions; this value only anchors the default placement
    /// of notes that predate them, so a rail the user had already dragged comes
    /// back where they left it. Out-of-range values are clamped, never trusted.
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
        self.railPosition = Self.clampPosition(railPosition)
        self.railWidth = railWidth
        self.verticalInset = verticalInset
    }

    /// The physical edge every window enters from (`NSScreen.frame`).
    public var displayFrame: CGRect { screen.frame }
    /// The usable frame every height is confined to (`NSScreen.visibleFrame`).
    public var usableFrame: CGRect { screen.visibleFrame }

    /// `false` when peeking would produce no window at all. Edge hover must then
    /// show nothing; the menu bar still creates notes.
    public var hasPeekContent: Bool { noteCount > 0 }

    /// The vertical box every window must stay inside, taken from the usable
    /// frame only.
    private var available: (y: CGFloat, height: CGFloat) {
        let inset = min(verticalInset, max(0, (usableFrame.height - 1) / 2))
        return (usableFrame.minY + inset, usableFrame.height - inset * 2)
    }

    /// Usable height after the vertical inset.
    public var availableHeight: CGFloat { available.height }

    /// Free vertical room a single tab can be dragged through: everything in the
    /// usable box the tab itself does not occupy. On a box shorter than one tab
    /// this is `0`, so dragging simply has nowhere to go.
    public var tabSlack: CGFloat { max(0, available.height - PanelGeometry.tabHeight) }

    /// Free room the old whole-rail placement was measured against. Only used to
    /// reproduce that layout for notes that were never dragged individually.
    private var legacyStackSlack: CGFloat {
        max(0, available.height - min(available.height, Self.tabStackHeight(noteCount: noteCount)))
    }

    /// Top edge of a tab at normalized `position`. `0` hangs it from the top of
    /// the usable box, `1` rests it on the bottom.
    public func tabTopY(position: Double) -> CGFloat {
        available.y + available.height - tabSlack * CGFloat(Self.clampPosition(position))
    }

    /// The normalized position a drag of `dy` screen points lands on, starting
    /// from `start`. SwiftUI reports a downward drag as positive `dy`, and the
    /// tab moves down with it. With no slack the position cannot change.
    public func tabPosition(draggedBy dy: CGFloat, from start: Double) -> Double {
        guard tabSlack > 0 else { return Self.clampPosition(start) }
        return Self.clampPosition(start + Double(dy / tabSlack))
    }

    /// Where a note that has never been dragged sits.
    ///
    /// While the whole stack still fits this reproduces the old single rail
    /// exactly - tab `index` lands on the pixel the one-window rail put it on,
    /// including a rail the user had already dragged down. Once the stack no
    /// longer fits, the old rail scrolled; independent tabs cannot, so they
    /// spread evenly over the whole travel instead of piling up unreachably at
    /// the bottom.
    public func defaultTabPosition(index: Int) -> Double {
        let count = max(noteCount, 1)
        let row = min(max(index, 0), count - 1)
        guard tabSlack > 0 else { return 0 }
        let stackTravel = CGFloat(count - 1) * Self.tabPitch
        // A single tab has no stack to anchor to, so it keeps the rail's own
        // placement.
        guard stackTravel > 0 else { return railPosition }
        guard stackTravel <= tabSlack else { return Double(row) / Double(count - 1) }
        let anchor = legacyStackSlack * CGFloat(railPosition)
        return Self.clampPosition(Double((anchor + CGFloat(row) * Self.tabPitch) / tabSlack))
    }

    /// Where a tab dropped at `desired` actually lands: the same place, unless
    /// that would bury it under another tab and there is room nearby to stay
    /// reachable. Only the dropped tab moves - `others` are never touched.
    ///
    /// ponytail: O(tabs²) scan. Fine for a screen's worth of tabs; bucket the
    /// occupied positions if a note count ever makes it measurable.
    public func resolvedTabPosition(_ desired: Double, avoiding others: [Double]) -> Double {
        let wanted = Self.clampPosition(desired)
        guard tabSlack > 0 else { return wanted }
        let gap = Double(Self.minimumTabExposure / tabSlack)
        let taken = others.map(Self.clampPosition)
        guard Self.collides(wanted, taken, gap) else { return wanted }
        // Every position exactly one exposure clear of an occupied tab, on
        // either side, that is itself clear of all of them.
        let free = taken
            .flatMap { [$0 - gap, $0 + gap] }
            .map(Self.clampPosition)
            .filter { !Self.collides($0, taken, gap) }
        // Nearest free slot; a tie resolves upward so the result is
        // deterministic. No free slot means the edge is full - the drop stands.
        return free.min { a, b in
            let da = abs(a - wanted)
            let db = abs(b - wanted)
            return da == db ? a < b : da < db
        } ?? wanted
    }

    /// `true` when `position` leaves less than `gap` between itself and any
    /// occupied position. The tolerance keeps a candidate computed as
    /// `occupied + gap` from reading as a collision with its own source.
    private static func collides(_ position: Double, _ taken: [Double], _ gap: Double) -> Bool {
        taken.contains { abs($0 - position) < gap - 1e-9 }
    }

    /// Clamp into `0...1`, mapping a non-finite value to the default rather
    /// than letting it reach a frame.
    public static func clampPosition(_ value: Double) -> Double {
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

    // MARK: - Tab windows

    /// One tab while on screen: shrink-wrapped to the tab, hanging from its own
    /// normalized position inside the usable frame.
    public func tabVisibleFrame(position: Double) -> CGRect {
        CGRect(
            x: side == .left ? displayFrame.minX : displayFrame.maxX - railWidth,
            y: tabTopY(position: position) - Self.tabHeight,
            width: railWidth,
            height: Self.tabHeight
        )
    }

    /// The same tab parked fully outside the display edge, so the slide is a
    /// pure translation.
    public func tabHiddenFrame(position: Double) -> CGRect {
        offEdge(tabVisibleFrame(position: position))
    }

    /// `frame` pushed sideways until it sits entirely outside the configured
    /// screen edge, keeping its size and its vertical placement. Every hidden
    /// frame is this, so a slide is always a pure horizontal translation of
    /// wherever the window actually is.
    public func offEdge(_ frame: CGRect) -> CGRect {
        var hidden = frame
        hidden.origin.x = side == .left ? displayFrame.minX - frame.width : displayFrame.maxX
        return hidden
    }

    // MARK: - Card window

    /// Requested card height, never taller than the usable box.
    public var clampedCardHeight: CGFloat {
        min(max(cardHeight, 1), max(available.height, 1))
    }

    /// The size a resize drag lands on.
    ///
    /// `delta` is measured in **screen** points from where the grip was pressed:
    /// `width` grows rightward and `height` grows upward, as `NSEvent.mouseLocation`
    /// reports them. The card window moves and resizes under the pointer, so a
    /// view-space `DragGesture.translation` would collapse back toward zero -
    /// the same reason a tab drag measures against the screen.
    ///
    /// The grip sits at the card's lower **inward** corner, which mirrors: on
    /// the right edge that is the bottom-left corner and dragging left widens
    /// the card; on the left edge it is the bottom-right and dragging right
    /// does. Dragging down heightens it on both. The result is clamped to the
    /// settings ranges and then to what this display can actually hold, so a
    /// drag can never push the card past the screen.
    public func resizedCard(
        from start: CGSize,
        byScreenDelta delta: CGSize,
        widthRange: ClosedRange<CGFloat>,
        heightRange: ClosedRange<CGFloat>
    ) -> CGSize {
        let limits = cardLimits(widthRange: widthRange, heightRange: heightRange)
        let wider = side == .left ? delta.width : -delta.width
        return CGSize(
            width: Self.clampSize(start.width + wider, limits.width),
            height: Self.clampSize(start.height - delta.height, limits.height)
        )
    }

    /// The card sizes this display can hold: the settings ranges, further capped
    /// by the room left beside the tab column and inside the usable box. On a
    /// display too small even for the smallest allowed card the range collapses
    /// to what fits rather than inverting.
    public func cardLimits(
        widthRange: ClosedRange<CGFloat>,
        heightRange: ClosedRange<CGFloat>
    ) -> (width: ClosedRange<CGFloat>, height: ClosedRange<CGFloat>) {
        let widest = max(1, min(widthRange.upperBound, displayFrame.width - railWidth))
        let tallest = max(1, min(heightRange.upperBound, available.height))
        return (
            width: min(widthRange.lowerBound, widest)...widest,
            height: min(heightRange.lowerBound, tallest)...tallest
        )
    }

    /// A non-finite drag distance must not reach a window frame; it keeps the
    /// size the drag started from instead of producing an invalid one.
    private static func clampSize(_ value: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// The compact card for the tab at `tabPosition`: top-aligned with that tab,
    /// pushed back up when the tab sits too low for a whole card to fit below
    /// it, and never leaving the usable box on either end.
    public func cardVisibleFrame(tabPosition: Double) -> CGRect {
        let height = clampedCardHeight
        let wanted = tabTopY(position: tabPosition)
        let top = min(max(wanted, available.y + height), available.y + available.height)
        let x = side == .left
            ? displayFrame.minX + railWidth
            : displayFrame.maxX - railWidth - cardWidth
        return CGRect(x: x, y: top - height, width: cardWidth, height: height)
    }

    /// The card parked fully outside the display edge, same size and height as
    /// the visible one so the slide is a pure translation.
    public func cardHiddenFrame(tabPosition: Double) -> CGRect {
        offEdge(cardVisibleFrame(tabPosition: tabPosition))
    }
}
