import AppKit
import Foundation

/// Where a mouse-down came from. Window identity is only available for clicks
/// delivered inside this app; another app's click arrives through a global
/// monitor with no window to name.
public enum ClickOrigin: Equatable, Sendable {
    /// A local click, carrying `NSEvent.windowNumber` of the window it hit.
    case localWindow(Int)
    /// A global click delivered to another application.
    case otherApplication
}

public enum ClickClassification: Equatable, Sendable {
    case insidePanel
    case outside
}

/// Decides whether a mouse-down should hide an unpinned panel.
///
/// A screen point cannot separate two overlapping windows of this app: the
/// Settings window can sit on top of the panel, so a click landing in Settings
/// still reads as "inside the panel" geometrically. Local clicks are therefore
/// classified by window identity, which AppKit has already hit-tested.
public enum ClickClassifier {
    public static func classify(
        origin: ClickOrigin,
        at point: CGPoint,
        panelWindowNumber: Int?,
        panelFrame: CGRect?
    ) -> ClickClassification {
        switch origin {
        case .localWindow(let number):
            // AppKit delivered this click to exactly one window. If that window
            // is not the panel - Settings, the menu bar extra, anything else -
            // it is outside, however much the frames overlap. Geometry is not
            // consulted for a match either: a click the panel received is in
            // the panel even while its frame is mid-animation.
            guard let panelWindowNumber, panelWindowNumber > 0, number == panelWindowNumber else {
                return .outside
            }
            return .insidePanel

        case .otherApplication:
            // No window identity to go on, so fall back to geometry and stay
            // conservative: a click over the panel does not hide it.
            guard let panelFrame, panelFrame.contains(point) else { return .outside }
            return .insidePanel
        }
    }
}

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
    /// `NSWindow.windowNumber` of the visible panel, or `nil` while hidden.
    public var panelWindowNumberProvider: () -> Int? = { nil }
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
            MainActor.assumeIsolated {
                self?.handleClick(origin: .otherApplication, at: NSEvent.mouseLocation)
            }
        })
        // Without a local pair, a click in another SideNote window - Settings,
        // or the menu bar extra - never counts as clicking outside the panel.
        add(NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            let windowNumber = event.windowNumber
            MainActor.assumeIsolated {
                self?.handleClick(origin: .localWindow(windowNumber), at: NSEvent.mouseLocation)
            }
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

    /// A click only counts as "outside" when it did not land in the panel, so
    /// typing in the editor or picking a tab never schedules a hide.
    public func handleClick(origin: ClickOrigin, at point: CGPoint) {
        let classification = ClickClassifier.classify(
            origin: origin,
            at: point,
            panelWindowNumber: panelWindowNumberProvider(),
            panelFrame: panelFrameProvider()
        )
        guard classification == .outside else { return }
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
