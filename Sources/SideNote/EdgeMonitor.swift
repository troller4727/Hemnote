import AppKit
import Foundation

/// Global + local `NSEvent` monitors that turn raw pointer motion into
/// `PanelEvent`s. Mouse-move and in-app key monitors need no protected
/// permission: no Accessibility, Input Monitoring, or Screen Recording.
@MainActor
public final class EdgeMonitor {
    /// Which region of the screen the pointer currently occupies. Events are
    /// emitted only when this changes, so a pending hide is not restarted by
    /// every stray mouse move.
    private enum Zone: Equatable {
        case trigger(Int)
        case panel
        case outside
    }

    public struct Configuration: Equatable, Sendable {
        public var side: PanelSide
        public var triggerWidth: CGFloat

        public init(side: PanelSide, triggerWidth: CGFloat) {
            self.side = side
            self.triggerWidth = triggerWidth
        }
    }

    public var onEvent: ((PanelEvent) -> Void)?
    /// Current settings, read fresh on every move so a side change applies at once.
    public var configurationProvider: () -> Configuration = {
        Configuration(side: .right, triggerWidth: 6)
    }
    /// Frame of the visible panel, or `nil` while hidden.
    public var panelFrameProvider: () -> CGRect? = { nil }
    /// Escape is only swallowed when there is an unpinned panel to close.
    public var shouldHandleEscape: () -> Bool = { false }
    public var screensProvider: () -> [ScreenSnapshot] = {
        NSScreen.screens.map { ScreenSnapshot(frame: $0.frame, visibleFrame: $0.visibleFrame) }
    }

    /// The display the last trigger fired on; the panel is placed here.
    public private(set) var triggeredScreen: ScreenSnapshot?

    private var monitors: [Any] = []
    private var zone: Zone = .outside

    public init() {}

    public var isRunning: Bool { !monitors.isEmpty }

    public func start() {
        guard monitors.isEmpty else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // Global monitors fire while another app is frontmost; the local pair
        // keeps edge detection working while SideNote itself is active.
        add(NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        })
        add(NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        })
        add(NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleClick(at: NSEvent.mouseLocation) }
        })
        // Without a local pair, a click in another SideNote window - Settings,
        // or the menu bar extra - never counts as clicking outside the panel.
        add(NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            MainActor.assumeIsolated { self?.handleClick(at: NSEvent.mouseLocation) }
            return event
        })
        add(NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard event.keyCode == 53 else { return event } // Escape
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.shouldHandleEscape() else { return false }
                self.onEvent?(.escapePressed)
                return true
            }
            return handled ? nil : event
        })
    }

    public func stop() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        zone = .outside
    }

    private func add(_ monitor: Any?) {
        if let monitor { monitors.append(monitor) }
    }

    private func pointerMoved() {
        update(for: NSEvent.mouseLocation)
    }

    /// A click only counts as "outside" when it misses the visible panel, so
    /// typing in the editor or picking a tab never schedules a hide.
    public func handleClick(at point: CGPoint) {
        if let frame = panelFrameProvider(), frame.contains(point) { return }
        onEvent?(.clickedOutside)
    }

    /// Exposed for tests: classify a pointer location and emit on change.
    public func update(for point: CGPoint) {
        let screens = screensProvider()
        let next = classify(point, screens: screens)
        guard next != zone else { return }
        zone = next
        switch next {
        case .trigger(let index):
            triggeredScreen = screens.indices.contains(index) ? screens[index] : nil
            onEvent?(.pointerEnteredTriggerZone)
        case .panel:
            onEvent?(.pointerEnteredPanel)
        case .outside:
            onEvent?(.pointerLeftEverything)
        }
    }

    private func classify(_ point: CGPoint, screens: [ScreenSnapshot]) -> Zone {
        if let frame = panelFrameProvider(), frame.insetBy(dx: -2, dy: -2).contains(point) {
            return .panel
        }
        let configuration = configurationProvider()
        if let index = ScreenEdgeResolver.triggeredScreenIndex(
            at: point,
            screens: screens,
            side: configuration.side,
            triggerWidth: configuration.triggerWidth
        ) {
            return .trigger(index)
        }
        return .outside
    }
}
