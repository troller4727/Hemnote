import SwiftUI

/// Plain-text editor for the selected note. Typing autosaves; nothing here may
/// close the panel.
struct NoteEditorView: View {
    @Bindable var controller: SideNoteController
    @Bindable var note: Note
    @State private var isConfirmingDelete = false
    @FocusState private var bodyFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("제목", text: $note.title)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .accessibilityIdentifier("note-title-field")
                .onChange(of: note.title) { controller.touch(note) }

            Divider()

            TextEditor(text: $note.body)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .focused($bodyFocused)
                .accessibilityIdentifier("note-body-editor")
                .onChange(of: note.body) { controller.touch(note) }

            Divider()
            toolbar
        }
        // Runs after the view is installed, so focus lands once the panel has
        // been presented and made key - typing works straight after a tab click.
        .task(id: note.id) { bodyFocused = true }
        .confirmationDialog(
            "이 노트를 삭제할까요?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) { controller.delete(note) }
            Button("취소", role: .cancel) {}
        } message: {
            Text(note.displayTitle)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button {
                controller.togglePin()
            } label: {
                Image(systemName: controller.state.isPinned ? "pin.fill" : "pin")
            }
            .help(controller.state.isPinned ? "고정 해제" : "고정")
            .accessibilityIdentifier("note-pin-button")

            Menu {
                ForEach(NoteColor.allCases, id: \.self) { color in
                    Button {
                        controller.setColor(color, on: note)
                    } label: {
                        Label(color.localizedTitle, systemImage: "circle.fill")
                    }
                }
            } label: {
                Circle()
                    .fill(note.color.swiftUIColor)
                    .frame(width: 14, height: 14)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 32)
            .help("탭 색상")
            .accessibilityIdentifier("note-color-menu")

            Spacer()

            Text(note.updatedAt, format: .dateTime.month().day().hour().minute())
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Image(systemName: "trash")
            }
            .help("삭제")
            .accessibilityIdentifier("note-delete-button")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
