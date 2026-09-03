import AppKit
import SwiftUI

/// The whole content of the rail window: a vertical stack of colored note tabs.
/// There is no rail background - the tabs are the only thing this window paints,
/// and the window is sized to them, so the screen edge shows nothing else. New
/// notes come from the card footer and the menu bar.
///
/// The tabs are also the rail's drag handle. Pressing anywhere on the stack and
/// moving vertically slides the whole rail - and the open card with it - to a
/// new place on the edge; releasing without moving is still an ordinary click
/// that opens the note. There is deliberately no separate handle: a permanent
/// slab beside the tabs would swallow clicks meant for the app underneath, which
/// is the one thing the shrink-wrapped rail exists to avoid.
struct RailView: View {
    @Bindable var controller: SideNoteController
    @State private var drag = RailDrag()

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: PanelGeometry.tabSpacing) {
                ForEach(Array(controller.notes.enumerated()), id: \.element.id) { index, note in
                    tab(for: note, at: index)
                }
            }
            // Half a gap at each end, so n tabs occupy exactly n * tabPitch -
            // the height `PanelGeometry` sizes the window to.
            .padding(.vertical, PanelGeometry.tabSpacing / 2)
        }
        .scrollContentBackground(.hidden)
        .scrollIndicators(.never)
        // No margins of its own: the tabs must reach the screen edge.
        .contentMargins(.all, 0, for: .scrollContent)
        .background(.clear)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("note-rail")
        .accessibilityLabel("노트 탭")
        // Exposed so a runtime check can read the placement back without
        // measuring window frames.
        .accessibilityValue("\(Int((controller.railPosition * 100).rounded()))%")
    }

    private func tab(for note: Note, at index: Int) -> some View {
        let isSelected = controller.state.selectedNoteID == note.id
        return ZStack {
            // The selected tab wears the card's exact pastel so the two read as
            // one shape; the others sit one shade back.
            tabShape.fill(isSelected ? note.color.pastel : note.color.mutedPastel)
            verticalTitle(for: note)
        }
        .frame(height: PanelGeometry.tabHeight)
        .frame(maxWidth: .infinity)
        .contentShape(tabShape)
        .gesture(gesture(for: note, at: index))
        .help(note.displayTitle)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("note-tab-\(note.id.uuidString)")
        .accessibilityLabel(note.displayTitle)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction { controller.select(note) }
    }

    /// One gesture decides between three outcomes, so a completed drag can
    /// never also open a note the way a `Button` plus a simultaneous drag would.
    private func gesture(for note: Note, at index: Int) -> some Gesture {
        // `minimumDistance: 0` so the press is captured from the first event and
        // the slop threshold below - not SwiftUI - decides what the drag is.
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                let dy = drag.travel()
                if drag.mode == .undecided {
                    drag.decide(travelledBy: dy, from: controller.railPosition)
                }
                if case .rail(let start) = drag.mode {
                    controller.moveRail(to: controller.geometry.railPosition(draggedBy: dy, from: start))
                }
            }
            .onEnded { _ in
                let dy = drag.travel()
                switch drag.mode {
                case .undecided: controller.select(note)
                case .rail: controller.commitRailPosition()
                case .reorder: controller.moveTab(at: index, draggedBy: dy)
                }
                drag.reset()
            }
    }

    /// The title runs down the tab as upright stacked characters rather than a
    /// rotated line: a rotated `Text` still lays out at its full horizontal
    /// width, which a 32 pt tab clips away entirely.
    private func verticalTitle(for note: Note) -> some View {
        VStack(spacing: 0) {
            if note.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 8))
                    .frame(height: 11)
                    .padding(.bottom, 1)
            }
            ForEach(Array(note.tabTitle.enumerated()), id: \.offset) { _, character in
                Text(String(character))
                    .font(.system(size: 11, weight: .semibold))
                    .frame(height: 12)
            }
        }
        .foregroundStyle(note.color.ink)
        .frame(maxHeight: PanelGeometry.tabHeight - 8)
    }

    /// Tabs stay flush to the physical screen edge; only the free inward end is
    /// rounded. A right-side rail rounds its left corners, a left-side rail its
    /// right corners.
    private var tabShape: UnevenRoundedRectangle {
        EdgeShape.inwardRounded(side: controller.settings.side)
    }
}

/// What a press on a tab has turned out to be. The decision is made once, on the
/// first move past the slop threshold, and holds for the rest of the gesture.
///
/// Deliberately not `@Observable`: nothing in the rail's body reads it, and an
/// invalidation on every drag frame would rebuild the gesture mid-drag.
@MainActor
final class RailDrag {
    /// A press that never travels this far is a click, not a drag.
    static let slop: CGFloat = 3

    enum Mode: Equatable {
        case undecided
        /// Moving the whole rail, carrying the placement it started from.
        case rail(Double)
        case reorder
    }

    private(set) var mode: Mode = .undecided
    private var anchor: CGFloat?

    /// Points travelled downward since the press began, measured in *screen*
    /// coordinates.
    ///
    /// `DragGesture.translation` cannot be used here: the rail window moves
    /// under the pointer as it is dragged, taking the view's coordinate space
    /// with it, so the reported translation collapses back toward zero and the
    /// rail stalls. `NSEvent.mouseLocation` is unaffected by the window moving.
    func travel() -> CGFloat {
        let y = NSEvent.mouseLocation.y
        guard let anchor else {
            self.anchor = y
            return 0
        }
        // Screen y grows upward; a downward drag must read positive.
        return anchor - y
    }

    /// Option is read at the moment the drag is recognised, not per frame, so
    /// letting the key go mid-drag does not switch modes underneath the user.
    func decide(travelledBy dy: CGFloat, from railPosition: Double) {
        guard abs(dy) > Self.slop else { return }
        mode = NSEvent.modifierFlags.contains(.option) ? .reorder : .rail(railPosition)
    }

    func reset() {
        mode = .undecided
        anchor = nil
    }
}

/// The one corner rule both the tabs and the card follow: square where the
/// window meets the physical screen edge, rounded on the free inward side.
enum EdgeShape {
    static func inwardRounded(
        side: PanelSide,
        radius: CGFloat = PanelGeometry.cornerRadius
    ) -> UnevenRoundedRectangle {
        let isLeft = side == .left
        return UnevenRoundedRectangle(
            topLeadingRadius: isLeft ? 0 : radius,
            bottomLeadingRadius: isLeft ? 0 : radius,
            bottomTrailingRadius: isLeft ? radius : 0,
            topTrailingRadius: isLeft ? radius : 0
        )
    }
}
