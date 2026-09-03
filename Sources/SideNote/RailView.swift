import SwiftUI

/// The slim vertical strip of colored note tabs.
struct RailView: View {
    @Bindable var controller: SideNoteController

    var body: some View {
        VStack(spacing: 6) {
            List {
                ForEach(controller.notes, id: \.id) { note in
                    tab(for: note)
                        .listRowInsets(EdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 3))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .onMove { controller.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)

            Button(action: controller.newNote) {
                Image(systemName: "plus")
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.borderless)
            .help("새 노트")
            .accessibilityIdentifier("rail-new-note")
            .padding(.bottom, 8)
        }
    }

    private func tab(for note: Note) -> some View {
        let isSelected = controller.state.selectedNoteID == note.id
        return Button {
            controller.select(note)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(note.color.swiftUIColor.opacity(isSelected ? 0.95 : 0.55))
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
                            .padding(.top, 4)
                        Spacer()
                    }
                }
            }
            .frame(width: 34, height: 94)
        }
        .buttonStyle(.plain)
        .help(note.displayTitle)
        .accessibilityIdentifier("note-tab-\(note.id.uuidString)")
        .accessibilityLabel(note.displayTitle)
    }
}
