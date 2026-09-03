import SwiftUI

/// The panel's whole content: the tab rail plus, when a note is open, the editor.
/// Layout mirrors with `PanelSide` so the rail always hugs the screen edge.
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.separator, lineWidth: 1))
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
                // A fresh identity per note so focus is re-established when the
                // user switches tabs, not just on the first open.
                .id(note.id)
                .transition(.opacity)
        }
    }

    /// Only the inward corners are rounded; the edge side stays flush.
    private var shape: UnevenRoundedRectangle {
        let radius: CGFloat = 12
        return UnevenRoundedRectangle(
            topLeadingRadius: controller.settings.side == .left ? 0 : radius,
            bottomLeadingRadius: controller.settings.side == .left ? 0 : radius,
            bottomTrailingRadius: controller.settings.side == .left ? radius : 0,
            topTrailingRadius: controller.settings.side == .left ? radius : 0
        )
    }
}
