import AppKit
import Foundation
import Observation
import ServiceManagement
import SwiftUI

/// Wires settings, notes, edge monitoring, and the panel together. Owns the
/// reveal/hide timers; all interaction rules live in `PanelStateMachine`.
@MainActor
@Observable
public final class SideNoteController {
    public let settings: AppSettings
    public let store: NoteStore
    /// Where pasted images live. Injected so a test never writes into - or
    /// deletes out of - the real Application Support tree.
    public let attachments: NoteAttachmentStore

    public private(set) var notes: [Note] = []
    public private(set) var state: PanelState = .hidden

    @ObservationIgnored private var machine = PanelStateMachine()
    @ObservationIgnored private let monitor = EdgeMonitor()
    @ObservationIgnored private var coordinator: PanelCoordinator?
    @ObservationIgnored private var revealWork: DispatchWorkItem?
    @ObservationIgnored private var hideWork: DispatchWorkItem?
    /// The one tab being dragged and where it is right now, before the drop is
    /// persisted. The live value wins over the stored one so the window follows
    /// the pointer without a settings write per frame.
    @ObservationIgnored private var draggedTab: (id: UUID, position: Double)?
    /// The card being resized and the size it is at right now, before the drop
    /// is persisted. Keyed by note so switching notes mid-drag cannot carry a
    /// size across, exactly like `draggedTab`.
    @ObservationIgnored private var resizingCard: (id: UUID, size: CGSize)?

    public init(
        settings: AppSettings,
        store: NoteStore,
        attachments: NoteAttachmentStore = .standard()
    ) {
        self.settings = settings
        self.store = store
        self.attachments = attachments
        reload()
    }

    // MARK: - Lifecycle

    public func start() {
        // Upgrade the legacy whole-rail layout into stable per-note positions
        // before any later note-count change can recompute the fallback stack.
        // Existing individually dragged tabs are left untouched.
        materializeUnstoredTabPositions()

        // The panel content is rendered lazily; the retained cycle here lives
        // for the whole app session by design.
        // ponytail: app-lifetime singleton, break the cycle only if SideNote
        // ever needs to tear the controller down at runtime.
        let coordinator = PanelCoordinator(
            tab: { [unowned self] id in AnyView(NoteTabView(controller: self, noteID: id)) },
            card: NoteCardHostView(controller: self)
        )
        self.coordinator = coordinator

        monitor.onEvent = { [weak self] event in self?.dispatch(event) }
        monitor.panelFramesProvider = { [weak self] in self?.coordinator?.visibleFrames ?? [] }
        monitor.panelWindowNumbersProvider = { [weak self] in self?.coordinator?.panelWindowNumbers ?? [] }
        monitor.shouldHandleEscape = { [weak self] in
            guard let self else { return false }
            return self.state.isVisible && !self.state.isPinned
        }
        monitor.configurationProvider = { [weak self] in
            guard let self else { return EdgeMonitor.Configuration(side: .right, triggerWidth: 6) }
            return EdgeMonitor.Configuration(
                side: self.settings.side,
                triggerWidth: CGFloat(self.settings.triggerWidth)
            )
        }
        settings.onChange = { [weak self] in self?.settingsChanged() }
        monitor.start()
    }

    public func stop() {
        monitor.stop()
        revealWork?.cancel()
        hideWork?.cancel()
        coordinator?.teardown()
        coordinator = nil
    }

    // MARK: - Notes

    public func reload() {
        notes = (try? store.notes()) ?? []
    }

    public func newNote() {
        // Freeze the existing rows before `noteCount` changes. Otherwise a
        // legacy rail parked midway down the screen would shift every unset
        // tab when the fallback stack becomes one row taller.
        materializeUnstoredTabPositions()
        guard let note = try? store.createNote() else { return }
        reload()
        // A new note lands on its default row - one tab below the last default
        // one - nudged clear if a dragged tab already sits there. Recording it
        // now keeps the placement put when the note count changes later, and
        // moves no existing tab.
        let geometry = geometry
        let index = notes.firstIndex { $0.id == note.id } ?? max(notes.count - 1, 0)
        settings.setTabPosition(
            geometry.resolvedTabPosition(
                geometry.defaultTabPosition(index: index),
                avoiding: placements.filter { $0.id != note.id }.map(\.position)
            ),
            for: note.id
        )
        select(note)
    }

    /// Opens `note`, whatever is on screen now. Used by the menu bar and by a
    /// freshly created note.
    public func select(_ note: Note) {
        dispatch(.selectNote(id: note.id, pinned: note.isPinned))
    }

    /// A click on `note`'s tab: opens it, or closes just the card when that
    /// note's card is already the one showing. The note's stored pin flag is
    /// never touched, so reopening restores it exactly.
    public func tabClicked(_ note: Note) {
        dispatch(.toggleNote(id: note.id, pinned: note.isPinned))
    }

    public func revealRail() {
        dispatch(.revealNow)
    }

    public func togglePin() {
        guard let id = state.selectedNoteID, let note = notes.first(where: { $0.id == id }) else { return }
        dispatch(.togglePin)
        try? store.setPinned(state.isPinned, on: note)
        reload()
    }

    public func delete(_ note: Note) {
        materializeUnstoredTabPositions()
        let id = note.id
        // Attachment deletion is irreversible. Only remove the note's files
        // after SwiftData has actually accepted the note deletion; otherwise a
        // transient store failure could leave the note present but its images
        // gone.
        do {
            try store.delete(note)
        } catch {
            return
        }
        reload()
        // Forget the placement and the card size too, so neither dictionary
        // outlives its notes.
        settings.setTabPosition(nil, for: id)
        settings.setCardSize(nil, for: id)
        // The note's images are its own; nothing else can reference them,
        // because the only URL that resolves to one names this note's folder.
        attachments.removeAttachments(for: id)
        dispatch(.noteDeleted(id))
        // The remaining tabs keep their materialized positions; refresh only
        // removes the deleted window and keeps the selected card aligned.
        refreshPlacement()
    }

    /// Autosave hook for the editor: SwiftData already tracks the edit, this
    /// stamps `updatedAt` and flushes without refetching on every keystroke.
    public func touch(_ note: Note) {
        try? store.update(note)
    }

    public func setColor(_ color: NoteColor, on note: Note) {
        try? store.setColor(color, on: note)
        reload()
    }

    public func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        materializeUnstoredTabPositions()
        try? store.move(fromOffsets: source, toOffset: destination)
        reload()
        // Logical order can change without moving any independently placed tab.
        refreshPlacement()
    }

    // MARK: - Tab placement

    /// Where every tab sits, in note order: the in-flight drag for the tab being
    /// moved, the stored placement for a tab that has been dropped before, and
    /// the deterministic default layout for one that never has.
    ///
    /// ponytail: rebuilt per call, O(notes). Cache it against a note-list
    /// revision if a drag frame ever shows up in a profile.
    public var placements: [TabPlacement] {
        let geometry = geometry
        return notes.enumerated().map { index, note in
            TabPlacement(id: note.id, position: position(of: note, at: index, in: geometry))
        }
    }

    /// Persists the positions currently supplied by the legacy/default layout.
    /// Once materialized, adding, deleting, or reordering notes cannot alter
    /// any existing tab merely by changing its fallback index or stack height.
    private func materializeUnstoredTabPositions() {
        for placement in placements where settings.tabPosition(for: placement.id) == nil {
            settings.setTabPosition(placement.position, for: placement.id)
        }
    }

    /// Where one note's tab sits right now.
    public func tabPosition(for note: Note) -> Double {
        position(of: note, at: notes.firstIndex { $0.id == note.id } ?? 0, in: geometry)
    }

    private func position(of note: Note, at index: Int, in geometry: PanelGeometry) -> Double {
        if let draggedTab, draggedTab.id == note.id { return draggedTab.position }
        return settings.tabPosition(for: note.id) ?? geometry.defaultTabPosition(index: index)
    }

    /// Placement of the open note's tab, or `nil` when no card is showing.
    public var selectedTabPosition: Double? {
        guard let note = selectedNote else { return nil }
        return tabPosition(for: note)
    }

    /// Move `note`'s tab - and nothing else - to `position` right now. The open
    /// card comes along only when it is this note's card. Nothing is persisted
    /// until `commitTabPosition(for:)`.
    public func moveTab(_ note: Note, to position: Double) {
        draggedTab = (note.id, PanelGeometry.clampPosition(position))
        guard state.isVisible else { return }
        coordinator?.reposition(
            geometry: geometry,
            tabs: placements,
            selected: state.selectedNoteID == note.id ? selectedTabPosition : nil
        )
    }

    /// End of a drag: store where the tab was dropped so it survives relaunch,
    /// nudged clear of another tab it would otherwise hide under while there is
    /// still room on the edge. Only the dropped tab moves.
    public func commitTabPosition(for note: Note) {
        guard let dragged = draggedTab, dragged.id == note.id else { return }
        draggedTab = nil
        let others = placements.filter { $0.id != note.id }.map(\.position)
        settings.setTabPosition(geometry.resolvedTabPosition(dragged.position, avoiding: others), for: note.id)
    }

    // MARK: - Card size

    /// The size the open card is showing at: the in-flight resize, the selected
    /// note's own stored size, or - for a note that has never been resized, and
    /// for every note written before per-note sizes existed - the global
    /// setting. Reading it per present is what switches the size when another
    /// note is selected.
    public var cardSize: CGSize {
        if let resizingCard, resizingCard.id == state.selectedNoteID { return resizingCard.size }
        if let id = state.selectedNoteID { return settings.cardSize(for: id) }
        return CGSize(width: settings.panelWidth, height: settings.cardHeight)
    }

    /// The size a resize drag of `delta` screen points from `start` lands on,
    /// clamped to the settings ranges and to the display the card is on.
    public func resizedCard(from start: CGSize, byScreenDelta delta: CGSize) -> CGSize {
        geometry.resizedCard(
            from: start,
            byScreenDelta: delta,
            widthRange: CGFloat(AppSettings.panelWidthRange.lowerBound)...CGFloat(AppSettings.panelWidthRange.upperBound),
            heightRange: CGFloat(AppSettings.cardHeightRange.lowerBound)...CGFloat(AppSettings.cardHeightRange.upperBound)
        )
    }

    /// Resize the open card right now, without writing anything. Like a tab
    /// drag, this re-places the window directly rather than through `present`,
    /// whose queued 210 ms slide would lag a frame behind the pointer.
    public func resizeCard(to size: CGSize) {
        guard let id = state.selectedNoteID else { return }
        resizingCard = (id, size)
        guard state.isVisible else { return }
        coordinator?.reposition(geometry: geometry, tabs: placements, selected: selectedTabPosition)
    }

    /// End of a resize: store the size once, so it survives a relaunch and the
    /// drag itself never wrote to `UserDefaults` per frame.
    public func commitCardSize() {
        guard let resizing = resizingCard else { return }
        resizingCard = nil
        settings.setCardSize(resizing.size, for: resizing.id)
    }

    /// Reorder driven by the tab's own `Option`-drag, which replaced the `List`
    /// row drag when the tabs became draggable.
    public func reorderTab(_ note: Note, draggedBy dy: CGFloat) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        let row = PanelGeometry.reorderRow(from: index, draggedBy: dy, count: notes.count)
        guard row != index else { return }
        move(fromOffsets: IndexSet(integer: index), toOffset: PanelGeometry.moveOffset(from: index, to: row))
    }

    public var selectedNote: Note? {
        guard let id = state.selectedNoteID else { return nil }
        return notes.first { $0.id == id }
    }

    /// Re-place whatever is on screen after the note list changed underneath it.
    private func refreshPlacement() {
        guard state.isVisible else { return }
        apply([.present(expanded: state.isExpanded)])
    }

    // MARK: - State machine plumbing

    private func dispatch(_ event: PanelEvent) {
        let effects = machine.handle(event)
        state = machine.state
        apply(effects)
    }

    private func apply(_ effects: [PanelEffect]) {
        for effect in effects {
            switch effect {
            case .scheduleReveal:
                schedule(&revealWork, after: settings.revealDelay) { [weak self] in
                    self?.dispatch(.revealDelayElapsed)
                }
            case .cancelReveal:
                revealWork?.cancel()
                revealWork = nil
            case .scheduleHide:
                schedule(&hideWork, after: settings.hideDelay) { [weak self] in
                    self?.dispatch(.hideDelayElapsed)
                }
            case .cancelHide:
                hideWork?.cancel()
                hideWork = nil
            case .present(let expanded):
                let geometry = geometry
                // With no notes there is no tab stack to show, and an empty
                // window would still swallow clicks at the screen edge.
                if geometry.hasPeekContent {
                    coordinator?.present(
                        geometry: geometry,
                        tabs: placements,
                        selected: expanded ? selectedTabPosition : nil
                    )
                } else {
                    coordinator?.dismiss(geometry: geometry)
                }
            case .dismiss:
                coordinator?.dismiss(geometry: geometry)
            case .activateApp:
                coordinator?.activateForEditing()
            }
        }
    }

    private func schedule(
        _ slot: inout DispatchWorkItem?,
        after delay: TimeInterval,
        _ body: @escaping @MainActor () -> Void
    ) {
        slot?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated(body) }
        slot = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func settingsChanged() {
        syncLaunchAtLogin()
        dispatch(.sideChanged)
    }

    /// The windows are placed on the display the trigger fired on.
    var geometry: PanelGeometry {
        let size = cardSize
        let screen = monitor.triggeredScreen
            ?? NSScreen.main.map { ScreenSnapshot(frame: $0.frame, visibleFrame: $0.visibleFrame) }
            ?? ScreenSnapshot(frame: .zero)
        return PanelGeometry(
            side: settings.side,
            screen: screen,
            cardWidth: size.width,
            cardHeight: size.height,
            noteCount: notes.count,
            railPosition: settings.railPosition
        )
    }

    // MARK: - Launch at login

    private func syncLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if settings.launchAtLogin {
                guard service.status != .enabled else { return }
                try service.register()
            } else {
                guard service.status == .enabled else { return }
                try service.unregister()
            }
        } catch {
            NSLog("SideNote: launch-at-login update failed: \(error.localizedDescription)")
        }
    }
}
