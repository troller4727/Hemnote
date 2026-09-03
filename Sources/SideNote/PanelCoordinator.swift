import AppKit
import SwiftUI

/// A borderless `NSPanel` refuses key status by default, which leaves the
/// editor unable to take keystrokes and reports no focused window to
/// accessibility clients. The panel still carries `.nonactivatingPanel`, so
/// merely appearing does not activate the app.
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Monotonic token guarding async animation completions. A completion may only
/// act if no newer presentation has started since it was scheduled.
struct PresentationFence: Equatable {
    private(set) var current = 0

    mutating func next() -> Int {
        current += 1
        return current
    }

    func isCurrent(_ token: Int) -> Bool { token == current }
}

/// Owns the `NSPanel` and its slide animation. No interaction rules live here.
@MainActor
public final class PanelCoordinator {
    /// Spec target: 180...240 ms, ease-out.
    public static let animationDuration: TimeInterval = 0.21

    private let hostingController: NSHostingController<AnyView>
    private var panel: KeyablePanel?
    private var expanded = false
    private var fence = PresentationFence()

    public init(content: some View) {
        hostingController = NSHostingController(rootView: AnyView(content))
    }

    /// Frame of the panel while on screen, or `nil` when hidden.
    public var visibleFrame: CGRect? {
        guard let panel, panel.isVisible else { return nil }
        return panel.frame
    }

    public var isVisible: Bool { visibleFrame != nil }

    /// Identity of the panel window while it is on screen. Clicks are matched
    /// against this rather than against the frame, because another SideNote
    /// window can overlap the panel.
    public var panelWindowNumber: Int? {
        guard let panel, panel.isVisible else { return nil }
        return panel.windowNumber
    }

    public func present(geometry: PanelGeometry, expanded shouldExpand: Bool) {
        let panel = makePanelIfNeeded()
        let target = geometry.visibleFrame(expanded: shouldExpand)
        if !panel.isVisible {
            panel.setFrame(geometry.hiddenFrame(expanded: shouldExpand), display: false)
            panel.orderFrontRegardless()
        }
        expanded = shouldExpand
        // Bumping the fence invalidates any dismiss animation still in flight,
        // so a rapid re-reveal is not ordered out by the stale completion.
        setFrame(target, on: panel, token: fence.next())
    }

    public func dismiss(geometry: PanelGeometry) {
        guard let panel, panel.isVisible else { return }
        let target = geometry.hiddenFrame(expanded: expanded)
        setFrame(target, on: panel, token: fence.next(), orderOutWhenDone: true)
    }

    /// Bring the app forward and give the panel key status so the editor can
    /// take keystrokes immediately after a tab click.
    public func activateForEditing() {
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
    }

    /// Exposed for tests: `true` while a dismiss completion may still fire.
    var currentPresentationToken: Int { fence.current }

    public func teardown() {
        panel?.orderOut(nil)
        panel = nil
    }

    private func setFrame(
        _ frame: CGRect,
        on panel: NSPanel,
        token: Int,
        orderOutWhenDone: Bool = false
    ) {
        // Reduce Motion gets the end state immediately instead of a slide.
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(frame, display: true)
            if orderOutWhenDone { panel.orderOut(nil) }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.animationDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in
            guard orderOutWhenDone else { return }
            MainActor.assumeIsolated {
                guard let self, self.fence.isCurrent(token) else { return }
                self.panel?.orderOut(nil)
            }
        }
    }

    private func makePanelIfNeeded() -> KeyablePanel {
        if let panel { return panel }
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none
        // The rail may appear without stealing focus; a text field inside can
        // still ask for key status when the user clicks a tab.
        panel.becomesKeyOnlyIfNeeded = true
        panel.worksWhenModal = false
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        panel.contentViewController = hostingController
        hostingController.view.wantsLayer = true
        self.panel = panel
        return panel
    }
}
