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

    public private(set) var notes: [Note] = []
    public private(set) var state: PanelState = .hidden

    @ObservationIgnored private var machine = PanelStateMachine()
    @ObservationIgnored private let monitor = EdgeMonitor()
    @ObservationIgnored private var coordinator: PanelCoordinator?
    @ObservationIgnored private var revealWork: DispatchWorkItem?
    @ObservationIgnored private var hideWork: DispatchWorkItem?
    /// Rail placement while a drag is in flight, before it is persisted. The
    /// live value wins over the stored one so the windows follow the pointer
    /// without a settings write per frame.
    @ObservationIgnored private var draggedRailPosition: Double?

    public init(settings: AppSettings, store: NoteStore) {
        self.settings = settings
        self.store = store
        reload()
    }

    // MARK: - Lifecycle

    public func start() {
        // The panel content is rendered lazily; the retained cycle here lives
        // for the whole app session by design.
        // ponytail: app-lifetime singleton, break the cycle only if SideNote
        // ever needs to tear the controller down at runtime.
        let coordinator = PanelCoordinator(
            rail: RailView(controller: self),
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
        guard let note = try? store.createNote() else { return }
        reload()
        select(note)
    }

    public func select(_ note: Note) {
        dispatch(.selectNote(id: note.id, pinned: note.isPinned))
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
        let id = note.id
        try? store.delete(note)
        reload()
        dispatch(.noteDeleted(id))
        // Deleting a note that was not selected still shortens the tab stack
        // and moves every tab below it, so the windows have to be re-placed.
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
        try? store.move(fromOffsets: source, toOffset: destination)
        reload()
        // Reordering moves the selected tab, and the card is aligned to it.
        refreshPlacement()
    }

    // MARK: - Rail placement

    /// Where the rail sits vertically: the in-flight drag if there is one,
    /// otherwise the persisted setting.
    public var railPosition: Double {
        draggedRailPosition ?? settings.railPosition
    }

    /// Move the rail - and the open card with it - to `position` right now.
    /// Nothing is persisted until `commitRailPosition()`.
    public func moveRail(to position: Double) {
        draggedRailPosition = PanelGeometry.clampRailPosition(position)
        guard state.isVisible else { return }
        coordinator?.reposition(
            geometry: geometry,
            selectedIndex: state.isExpanded ? selectedIndex : nil
        )
    }

    /// End of a drag: store the placement so it survives relaunch.
    public func commitRailPosition() {
        guard let position = draggedRailPosition else { return }
        draggedRailPosition = nil
        settings.railPosition = position
    }

    /// Reorder driven by the rail's own drag gesture, which replaced the
    /// `List` row drag when the whole rail became draggable.
    public func moveTab(at index: Int, draggedBy dy: CGFloat) {
        let row = PanelGeometry.reorderRow(from: index, draggedBy: dy, count: notes.count)
        guard row != index else { return }
        move(fromOffsets: IndexSet(integer: index), toOffset: PanelGeometry.moveOffset(from: index, to: row))
    }

    public var selectedNote: Note? {
        guard let id = state.selectedNoteID else { return nil }
        return notes.first { $0.id == id }
    }

    /// Row the selected note occupies in the tab stack, or `nil` when the card
    /// is not showing. The card is aligned to this tab.
    public var selectedIndex: Int? {
        guard let id = state.selectedNoteID else { return nil }
        return notes.firstIndex { $0.id == id }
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
                        selectedIndex: expanded ? selectedIndex : nil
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
        let screen = monitor.triggeredScreen
            ?? NSScreen.main.map { ScreenSnapshot(frame: $0.frame, visibleFrame: $0.visibleFrame) }
            ?? ScreenSnapshot(frame: .zero)
        return PanelGeometry(
            side: settings.side,
            screen: screen,
            cardWidth: CGFloat(settings.panelWidth),
            cardHeight: CGFloat(settings.cardHeight),
            noteCount: notes.count,
            railPosition: railPosition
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
