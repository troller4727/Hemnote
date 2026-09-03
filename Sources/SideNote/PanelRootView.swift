import SwiftUI

/// The panel's whole content: the tab stack plus, when a note is open, the
/// editor. Layout mirrors with `PanelSide` so the tabs always hug the screen
/// edge.
///
/// The material, border, and rounded inward corners belong to the editor alone.
/// Painting them behind the rail would put a full-height slab at the screen
/// edge, which is exactly what the peek is not supposed to show.
struct PanelRootView: View {
    @Bindable var controller: SideNoteController

    var body: some View {
        HStack(spacing: 0) {
            if controller.settings.side == .left {
                rail
                editor
            } else {
                editor
                rail
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityIdentifier("panel-root")
    }

    private var rail: some View {
        RailView(controller: controller)
            .frame(width: PanelGeometry.railWidth)
    }

    @ViewBuilder
    private var editor: some View {
        if let note = controller.selectedNote {
            NoteEditorView(controller: controller, note: note)
                .frame(width: CGFloat(controller.settings.panelWidth))
                .frame(maxHeight: .infinity)
                .background(.regularMaterial)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.separator, lineWidth: 1))
                // Deliberately no `.id(note.id)`: a per-note identity tore the
                // editor down on every tab switch, and the outgoing text view -
                // still the window's first responder until the transition ended -
                // cleared the focus the incoming one had just taken. One editor
                // that outlives the selection keeps the caret where it is.
                .transition(.opacity)
        }
    }

    /// Only the editor's inward corners are rounded; the rail side stays square
    /// where it meets the tabs.
    private var shape: UnevenRoundedRectangle {
        let radius = PanelGeometry.cornerRadius
        let isLeft = controller.settings.side == .left
        return UnevenRoundedRectangle(
            topLeadingRadius: isLeft ? 0 : radius,
            bottomLeadingRadius: isLeft ? 0 : radius,
            bottomTrailingRadius: isLeft ? radius : 0,
            topTrailingRadius: isLeft ? radius : 0
        )
    }
}
