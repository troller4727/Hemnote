import Foundation

/// The four states from the MVP spec.
public enum PanelState: Equatable, Sendable {
    case hidden
    case peeking
    case open(UUID)
    case pinned(UUID)

    /// The single selected note, if any. Only one may ever be selected.
    public var selectedNoteID: UUID? {
        switch self {
        case .hidden, .peeking: return nil
        case .open(let id), .pinned(let id): return id
        }
    }

    public var isVisible: Bool {
        self != .hidden
    }

    /// `true` when the note panel is shown next to the rail.
    public var isExpanded: Bool {
        selectedNoteID != nil
    }

    public var isPinned: Bool {
        if case .pinned = self { return true }
        return false
    }
}

/// Everything that can move the panel. Timers are inputs, not internal state,
/// so transitions stay deterministic in tests.
public enum PanelEvent: Equatable, Sendable {
    case pointerEnteredTriggerZone
    case pointerEnteredPanel
    case pointerLeftEverything
    case revealDelayElapsed
    /// Menu command: show the rail without waiting for a pointer gesture.
    case revealNow
    case hideDelayElapsed
    /// `pinned` is the note's persisted flag, so a pinned note selected after a
    /// relaunch comes back pinned and an unpinned one does not inherit the pin.
    case selectNote(id: UUID, pinned: Bool)
    /// A click on a note's tab. Opens the note, or - when that note's card is
    /// already the one on screen - closes just the card and leaves the tabs
    /// peeking.
    case toggleNote(id: UUID, pinned: Bool)
    case togglePin
    case escapePressed
    case clickedOutside
    case sideChanged
    case noteDeleted(UUID)
}

/// Work the coordinator performs on behalf of a transition.
public enum PanelEffect: Equatable, Sendable {
    case scheduleReveal
    case cancelReveal
    case scheduleHide
    case cancelHide
    /// Place and show the window; `expanded` picks rail-only vs rail+panel.
    case present(expanded: Bool)
    case dismiss
    case activateApp
}

/// Pure reducer for the reveal/open/pin interaction.
public struct PanelStateMachine: Sendable {
    public private(set) var state: PanelState
    /// A reveal is pending. Guards against a cancelled timer firing anyway.
    private var revealArmed = false

    public init(state: PanelState = .hidden) {
        self.state = state
    }

    @discardableResult
    public mutating func handle(_ event: PanelEvent) -> [PanelEffect] {
        switch event {
        case .pointerEnteredTriggerZone:
            guard state.isVisible else {
                revealArmed = true
                return [.scheduleReveal]
            }
            return [.cancelHide]

        case .pointerEnteredPanel:
            guard state.isVisible else { return [] }
            revealArmed = false
            return [.cancelReveal, .cancelHide]

        case .pointerLeftEverything:
            switch state {
            case .hidden:
                revealArmed = false
                return [.cancelReveal]
            case .pinned: return []
            case .peeking, .open: return [.scheduleHide]
            }

        case .revealDelayElapsed:
            guard revealArmed, state == .hidden else { return [] }
            revealArmed = false
            state = .peeking
            return [.present(expanded: false)]

        case .revealNow:
            revealArmed = false
            guard state == .hidden else { return [] }
            state = .peeking
            return [.cancelHide, .present(expanded: false)]

        case .hideDelayElapsed:
            switch state {
            case .hidden, .pinned: return []
            case .peeking, .open:
                state = .hidden
                return [.dismiss]
            }

        case .selectNote(let id, let pinned):
            // The panel's pin state follows the selected note, never the note
            // that happened to be open before it.
            revealArmed = false
            state = pinned ? .pinned(id) : .open(id)
            return [.cancelReveal, .cancelHide, .present(expanded: true), .activateApp]

        case .toggleNote(let id, let pinned):
            // A second click on the open tab collapses the card back to the
            // peeking tabs. Only the panel state changes: the note's persisted
            // pin flag is untouched, so clicking the tab again reopens it exactly
            // as it was, pinned or not.
            guard state.selectedNoteID == id else {
                return handle(.selectNote(id: id, pinned: pinned))
            }
            revealArmed = false
            state = .peeking
            return [.cancelReveal, .cancelHide, .present(expanded: false)]

        case .togglePin:
            switch state {
            case .open(let id): state = .pinned(id)
            case .pinned(let id): state = .open(id)
            case .hidden, .peeking: return []
            }
            return []

        case .escapePressed:
            switch state {
            case .hidden, .pinned: return []
            case .peeking, .open:
                revealArmed = false
                state = .hidden
                return [.cancelReveal, .cancelHide, .dismiss]
            }

        case .clickedOutside:
            switch state {
            case .hidden, .pinned: return []
            case .peeking, .open: return [.scheduleHide]
            }

        case .sideChanged:
            guard state.isVisible else { return [] }
            return [.present(expanded: state.isExpanded)]

        case .noteDeleted(let id):
            guard state.selectedNoteID == id else { return [] }
            state = .peeking
            return [.present(expanded: false)]
        }
    }
}
