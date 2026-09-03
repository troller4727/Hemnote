import SwiftUI

/// The whole content of the rail window: a vertical stack of colored note tabs.
/// There is no rail background - the tabs are the only thing this window paints,
/// and the window is sized to them, so the screen edge shows nothing else. New
/// notes come from the card footer and the menu bar.
struct RailView: View {
    @Bindable var controller: SideNoteController

    var body: some View {
        List {
            ForEach(controller.notes, id: \.id) { note in
                tab(for: note)
                    .listRowInsets(EdgeInsets(
                        top: PanelGeometry.tabSpacing / 2,
                        leading: 0,
                        bottom: PanelGeometry.tabSpacing / 2,
                        trailing: 0
                    ))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .onMove { controller.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, PanelGeometry.tabHeight)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.never)
        // No margins of its own: the tabs must reach the screen edge, and the
        // window is sized to exactly `tabHeight + tabSpacing` per tab.
        .contentMargins(.all, 0, for: .scrollContent)
        .background(.clear)
        .accessibilityIdentifier("note-rail")
    }

    private func tab(for note: Note) -> some View {
        let isSelected = controller.state.selectedNoteID == note.id
        return Button {
            controller.select(note)
        } label: {
            ZStack {
                // The selected tab wears the card's exact pastel so the two read
                // as one shape; the others sit one shade back.
                tabShape.fill(isSelected ? note.color.pastel : note.color.mutedPastel)
                verticalTitle(for: note)
            }
            .frame(height: PanelGeometry.tabHeight)
            .frame(maxWidth: .infinity)
            .contentShape(tabShape)
        }
        .buttonStyle(.plain)
        .help(note.displayTitle)
        .accessibilityIdentifier("note-tab-\(note.id.uuidString)")
        .accessibilityLabel(note.displayTitle)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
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
