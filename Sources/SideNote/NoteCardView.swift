import AppKit
import SwiftUI

/// The note card is deliberately independent of the edge-specific tab shape:
/// `RoundedRectangle` applies one radius to all four corners.
enum NoteCardShape {
    static var rounded: RoundedRectangle {
        RoundedRectangle(cornerRadius: PanelGeometry.cornerRadius)
    }
}

/// The whole content of the card window. One editor instance outlives the
/// selection on purpose: a per-note view identity tore the focused text view
/// down on every tab switch, and the outgoing text view - still the window's
/// first responder until the transition ended - cleared the focus the incoming
/// one had just taken.
struct NoteCardHostView: View {
    @Bindable var controller: SideNoteController

    var body: some View {
        if let note = controller.selectedNote {
            NoteCardView(controller: controller, note: note)
        } else {
            // The window is ordered out while nothing is selected; this only
            // covers the frames between a deselect and the slide finishing.
            Color.clear
        }
    }
}

/// A compact note card: solid pastel, sized by settings, with a one-row footer
/// of Markdown controls. Nothing here may close the panel.
struct NoteCardView: View {
    @Bindable var controller: SideNoteController
    @Bindable var note: Note
    @State private var isConfirmingDelete = false
    @State private var editorMode = NoteEditorModeState()
    @State private var editor = BodyTextViewBox()
    @State private var resize = CardResizeDrag()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("제목", text: $note.title)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(note.color.ink)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .accessibilityIdentifier("note-title-field")
                .onChange(of: note.title) { controller.touch(note) }

            body(for: note)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(note.color.pastel)
        .foregroundStyle(note.color.ink)
        .tint(note.color.ink)
        .environment(\.markdownInk, note.color.ink)
        .clipShape(cardShape)
        .overlay(alignment: gripAlignment) { resizeGrip }
        .accessibilityIdentifier("note-card")
        // Selecting another tab returns to 편집; the editor then takes focus on
        // the next main-actor turn, once it is actually in the window.
        .task(id: note.id) { editorMode.select(noteID: note.id) }
        .task(id: focusToken) {
            await Task.yield()
            if editorMode.mode == .edit { editor.focus() }
        }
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

    /// Changing either the note or the pane means the editor has to ask for
    /// focus again.
    private var focusToken: String { "\(note.id)-\(editorMode.mode.rawValue)" }

    @ViewBuilder
    private func body(for note: Note) -> some View {
        if editorMode.mode == .edit {
            MarkdownTextView(text: $note.body, box: editor)
                .padding(.horizontal, 8)
                .onChange(of: note.body) { controller.touch(note) }
        } else {
            NotePreviewView(source: note.body) { markerOffset in
                toggleCheckbox(at: markerOffset)
            }
        }
    }

    /// Flips one checklist marker in the stored Markdown source and autosaves.
    /// The offset comes from the parse the preview was rendered from; a body
    /// that has changed underneath it no longer matches and nothing is written.
    private func toggleCheckbox(at markerOffset: Int) {
        guard let updated = MarkdownChecklist.toggled(note.body, at: markerOffset) else { return }
        note.body = updated
        controller.touch(note)
    }

    /// The card is evenly rounded: the same radius on all four corners, on both
    /// edges. The tabs keep their square outer edge, so only the card reads as a
    /// free-floating box rather than something growing out of the screen.
    private var cardShape: RoundedRectangle {
        NoteCardShape.rounded
    }

    // MARK: - Resize grip

    /// The grip lives at the card's lower **inward** corner - bottom-left on the
    /// right edge, bottom-right on the left - so it is always the corner that is
    /// free to move. The edge-side corner is nailed to the screen edge and the
    /// top is nailed to the tab.
    private var gripAlignment: Alignment {
        controller.settings.side == .left ? .bottomTrailing : .bottomLeading
    }

    /// Points of grip, and of footer inset kept clear for it.
    private static let gripSize: CGFloat = 13
    private static let gripInset: CGFloat = 18
    /// How much one accessibility adjustment resizes the card.
    private static let gripStep: CGFloat = 20

    private var resizeGrip: some View {
        ResizeGripShape(side: controller.settings.side)
            .stroke(note.color.ink.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            .frame(width: Self.gripSize, height: Self.gripSize)
            // Enough inset to clear the card's own 12 pt corner arc, and a hit
            // area larger than the hatch itself.
            .padding(6)
            .contentShape(Rectangle())
            .gesture(resizeGesture)
            .help("카드 크기 조절")
            .accessibilityElement()
            .accessibilityIdentifier("note-card-resize-grip")
            .accessibilityLabel("카드 크기 조절")
            .accessibilityValue("\(Int(controller.cardSize.width)) × \(Int(controller.cardSize.height))")
            // Pointer-free resizing: VoiceOver increment/decrement grows and
            // shrinks the card through the same clamped arithmetic as the drag.
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? Self.gripStep : -Self.gripStep
                let start = controller.cardSize
                controller.resizeCard(
                    to: controller.resizedCard(
                        from: start,
                        byScreenDelta: CGSize(
                            width: controller.settings.side == .left ? step : -step,
                            height: -step
                        )
                    )
                )
                controller.commitCardSize()
            }
    }

    /// Measured against the screen, not the view: the card resizes under the
    /// pointer, which drags its own coordinate space with it and would collapse
    /// `DragGesture.translation` back toward zero. The size is written once, at
    /// the end, so a drag never writes to `UserDefaults` per frame.
    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = resize.begin(controller.cardSize, initialTranslation: value.translation)
                controller.resizeCard(
                    to: controller.resizedCard(from: start, byScreenDelta: resize.screenDelta())
                )
            }
            .onEnded { _ in
                controller.commitCardSize()
                resize.reset()
            }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 1) {
            pinPill

            ForEach(MarkdownInsertion.allCases) { insertion in
                iconButton(
                    insertion.symbolName,
                    help: insertion.localizedTitle,
                    identifier: "note-md-\(insertion.rawValue)"
                ) {
                    apply(insertion)
                }
                .disabled(editorMode.mode != .edit)
            }

            Spacer(minLength: 0)

            iconButton(
                editorMode.mode == .edit ? "eye" : "pencil",
                help: editorMode.mode == .edit ? NoteEditorMode.preview.localizedTitle : NoteEditorMode.edit.localizedTitle,
                identifier: "note-mode-toggle"
            ) {
                editorMode.show(editorMode.mode == .edit ? .preview : .edit)
            }

            moreMenu
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .padding(.top, 2)
        // Leave the grip's corner empty rather than letting an overlay sit on
        // top of a footer control and eat its clicks.
        .padding(controller.settings.side == .left ? .trailing : .leading, Self.gripInset)
    }

    private var pinPill: some View {
        Button {
            controller.togglePin()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: controller.state.isPinned ? "pin.fill" : "pin")
                Text("고정")
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(note.color.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(controller.state.isPinned ? note.color.pillFill : Color.clear)
            )
            .overlay(Capsule().strokeBorder(note.color.ink.opacity(0.25), lineWidth: 1))
        }
        .help(controller.state.isPinned ? "고정 해제" : "고정")
        .accessibilityIdentifier("note-pin-button")
        .padding(.trailing, 4)
    }

    /// `+`, colour, and delete live behind one control so the footer stays as
    /// narrow as the card.
    private var moreMenu: some View {
        Menu {
            Button("새 노트", systemImage: "plus") { controller.newNote() }
                .accessibilityIdentifier("note-new-button")

            Menu("탭 색상") {
                ForEach(NoteColor.allCases, id: \.self) { color in
                    Button {
                        controller.setColor(color, on: note)
                    } label: {
                        Label(color.localizedTitle, systemImage: "circle.fill")
                    }
                }
            }
            .accessibilityIdentifier("note-color-menu")

            Divider()

            Text(note.updatedAt, format: .dateTime.month().day().hour().minute())

            Divider()

            Button("삭제", systemImage: "trash", role: .destructive) {
                isConfirmingDelete = true
            }
            .accessibilityIdentifier("note-delete-button")
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 12))
                .foregroundStyle(note.color.ink)
                .frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 22)
        .help("더 보기")
        .accessibilityIdentifier("note-more-menu")
    }

    private func iconButton(
        _ symbol: String,
        help: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(note.color.ink)
                .frame(width: 21, height: 21)
                .contentShape(Rectangle())
        }
        .help(help)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(help)
    }

    /// Runs the pure transformation against the live caret and writes the
    /// result straight back to the note's Markdown source.
    private func apply(_ insertion: MarkdownInsertion) {
        guard let updated = editor.insert(insertion) else { return }
        note.body = updated
        controller.touch(note)
    }
}

/// A live card resize. Deliberately not `@Observable`: nothing in the card's
/// body reads it, and an invalidation per drag frame would rebuild the gesture
/// mid-drag - the same rule `TabDrag` follows.
@MainActor
final class CardResizeDrag {
    private var anchor: CGPoint?
    private var start: CGSize?

    /// Records the press location and the size the card started at, once, and
    /// returns that starting size on every frame of the drag. SwiftUI may
    /// coalesce the press and the first movement into one callback, so the
    /// callback's initial translation reconstructs the true screen-space press
    /// point rather than discarding that first movement.
    func begin(_ size: CGSize, initialTranslation: CGSize) -> CGSize {
        if let start { return start }
        let now = NSEvent.mouseLocation
        anchor = CGPoint(
            x: now.x - initialTranslation.width,
            y: now.y + initialTranslation.height
        )
        start = size
        return size
    }

    /// Screen points travelled since the press: `width` rightward, `height`
    /// upward, the way `NSEvent.mouseLocation` reports them. The card window
    /// resizes under the pointer and takes the view's coordinate space with it,
    /// so `DragGesture.translation` would collapse back toward zero.
    func screenDelta() -> CGSize {
        guard let anchor else { return .zero }
        let now = NSEvent.mouseLocation
        return CGSize(width: now.x - anchor.x, height: now.y - anchor.y)
    }

    func reset() {
        anchor = nil
        start = nil
    }
}

/// The hatched corner grip, drawn perpendicular to the corner it sits in. It
/// mirrors with the panel side, because the corner does: on the right edge the
/// card's free corner is its bottom-left, on the left edge its bottom-right.
struct ResizeGripShape: Shape {
    let side: PanelSide

    /// Fractions of the box each hatch line is set in by.
    private static let insets: [CGFloat] = [0.15, 0.45, 0.75]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for inset in Self.insets {
            if side == .left {
                // Bottom-right corner: lines run "/".
                path.move(to: CGPoint(x: rect.minX + rect.width * inset, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * inset))
            } else {
                // Bottom-left corner: lines run "\\".
                path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * inset))
                path.addLine(to: CGPoint(x: rect.maxX - rect.width * inset, y: rect.maxY))
            }
        }
        return path
    }
}
