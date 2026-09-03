import AppKit
import SwiftUI

/// The whole content of one tab window: a single coloured note tab. There is no
/// rail background and no stack - each note owns its own shrink-wrapped window,
/// so the screen edge shows nothing but the tabs themselves and every gap
/// between them passes clicks straight through to the app underneath.
///
/// The tab is also its own drag handle. Pressing it and moving vertically slides
/// *that tab* to a new place on the edge; the other tabs stay exactly where they
/// are. Releasing without moving is still an ordinary click. There is
/// deliberately no separate handle: a permanent slab beside the tabs would
/// swallow clicks meant for the app underneath, which is the one thing the
/// shrink-wrapped windows exist to avoid.
struct NoteTabView: View {
    @Bindable var controller: SideNoteController
    /// The note is looked up by id rather than held: a deleted model object must
    /// not outlive its note inside a window that is still sliding out.
    let noteID: UUID
    @State private var drag = TabDrag()

    var body: some View {
        if let note = controller.notes.first(where: { $0.id == noteID }) {
            tab(for: note)
        } else {
            Color.clear
        }
    }

    private func tab(for note: Note) -> some View {
        let isSelected = controller.state.selectedNoteID == note.id
        return ZStack {
            // The selected tab wears the card's exact pastel so the two read as
            // one shape; the others sit one shade back.
            tabShape.fill(isSelected ? note.color.pastel : note.color.mutedPastel)
            verticalTitle(for: note)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(tabShape)
        .gesture(gesture(for: note))
        .help(note.displayTitle)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("note-tab-\(note.id.uuidString)")
        .accessibilityLabel(note.displayTitle)
        // Exposed so a runtime check can read one tab's placement back without
        // measuring window frames.
        .accessibilityValue("\(Int((controller.tabPosition(for: note) * 100).rounded()))%")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction { controller.tabClicked(note) }
    }

    /// One gesture decides between three outcomes, so a completed drag can
    /// never also open or close a note the way a `Button` plus a simultaneous
    /// drag would.
    private func gesture(for note: Note) -> some Gesture {
        // `minimumDistance: 0` so the press is captured from the first event and
        // the slop threshold below - not SwiftUI - decides what the drag is.
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                let dy = drag.travel()
                if drag.mode == .undecided {
                    drag.decide(travelledBy: dy, from: controller.tabPosition(for: note))
                }
                if case .move(let start) = drag.mode {
                    controller.moveTab(note, to: controller.geometry.tabPosition(draggedBy: dy, from: start))
                }
            }
            .onEnded { _ in
                let dy = drag.travel()
                switch drag.mode {
                case .undecided: controller.tabClicked(note)
                case .move: controller.commitTabPosition(for: note)
                case .reorder: controller.reorderTab(note, draggedBy: dy)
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
    /// rounded. A right-side tab rounds its left corners, a left-side tab its
    /// right corners.
    private var tabShape: UnevenRoundedRectangle {
        EdgeShape.inwardRounded(side: controller.settings.side)
    }
}

/// What a press on a tab has turned out to be. The decision is made once, on the
/// first move past the slop threshold, and holds for the rest of the gesture.
///
/// Deliberately not `@Observable`: nothing in the tab's body reads it, and an
/// invalidation on every drag frame would rebuild the gesture mid-drag.
@MainActor
final class TabDrag {
    /// A press that never travels this far is a click, not a drag.
    static let slop: CGFloat = 3

    enum Mode: Equatable {
        case undecided
        /// Moving this one tab, carrying the placement it started from.
        case move(Double)
        case reorder
    }

    private(set) var mode: Mode = .undecided
    private var anchor: CGFloat?

    /// Points travelled downward since the press began, measured in *screen*
    /// coordinates.
    ///
    /// `DragGesture.translation` cannot be used here: the tab window moves under
    /// the pointer as it is dragged, taking the view's coordinate space with it,
    /// so the reported translation collapses back toward zero and the tab
    /// stalls. `NSEvent.mouseLocation` is unaffected by the window moving.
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
    func decide(travelledBy dy: CGFloat, from position: Double) {
        guard abs(dy) > Self.slop else { return }
        mode = NSEvent.modifierFlags.contains(.option) ? .reorder : .move(position)
    }

    func reset() {
        mode = .undecided
        anchor = nil
    }
}

/// The corner rule the tabs follow: square where the window meets the physical
/// screen edge, rounded on the free inward side. The card no longer shares it -
/// it is evenly rounded on all four corners.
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
