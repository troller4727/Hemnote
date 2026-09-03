import SwiftUI

/// Editor for the selected note. The body is Markdown source: `편집` autosaves
/// the raw text, `미리보기` renders it locally and never writes back. Nothing
/// here may close the panel.
struct NoteEditorView: View {
    @Bindable var controller: SideNoteController
    @Bindable var note: Note
    @State private var isConfirmingDelete = false
    @State private var editorMode = NoteEditorModeState()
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

            modePicker
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            Divider()

            if editorMode.mode == .edit {
                TextEditor(text: $note.body)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .focused($bodyFocused)
                    .accessibilityIdentifier("note-body-editor")
                    .accessibilityLabel("노트 본문 (Markdown)")
                    .onChange(of: note.body) { controller.touch(note) }
                    // The focus request belongs to the text editor, not to the
                    // enclosing stack, so it can only run where this view
                    // exists - which is what makes arriving from 미리보기 work.
                    // The yield hands the request to the next main-actor turn:
                    // asked for during the update that inserts this view, the
                    // text view is not in the window yet and focus is dropped.
                    .task(id: note.id) {
                        await Task.yield()
                        bodyFocused = true
                    }
            } else {
                NotePreviewView(source: note.body)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            Divider()
            toolbar
        }
        // Selecting another tab returns to 편집; the text editor that appears
        // asks for focus itself.
        .task(id: note.id) { editorMode.select(noteID: note.id) }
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

    private var modePicker: some View {
        Picker("보기 모드", selection: Binding(
            get: { editorMode.mode },
            set: { editorMode.show($0) }
        )) {
            ForEach(NoteEditorMode.allCases, id: \.self) { mode in
                Text(mode.localizedTitle).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("note-mode-picker")
        .accessibilityLabel("보기 모드")
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button(action: controller.newNote) {
                Image(systemName: "plus")
            }
            .help("새 노트")
            .accessibilityIdentifier("note-new-button")
            .accessibilityLabel("새 노트")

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
