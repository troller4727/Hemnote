import SwiftUI

/// The vertical stack of colored note tabs. There is no rail background: the
/// tabs are the only thing the peeking window paints, and the window is sized
/// to them, so the screen edge shows nothing else. New notes come from the
/// editor toolbar and the menu bar.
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
                tabShape
                    .fill(note.color.swiftUIColor.opacity(isSelected ? 0.95 : 0.6))
                Text(note.displayTitle)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 84)
                    .fixedSize()
                if note.isPinned {
                    VStack {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.white)
                            .padding(.top, 5)
                        Spacer()
                    }
                }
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

    /// Tabs stay flush to the physical screen edge; only the free inward end is
    /// rounded. A right-side rail rounds its left corners, a left-side rail its
    /// right corners.
    private var tabShape: UnevenRoundedRectangle {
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
