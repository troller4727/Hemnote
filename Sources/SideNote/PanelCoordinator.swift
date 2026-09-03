import AppKit
import SwiftUI

/// Owns the `NSPanel` and its slide animation. No interaction rules live here.
@MainActor
public final class PanelCoordinator {
    /// Spec target: 180...240 ms, ease-out.
    public static let animationDuration: TimeInterval = 0.21

    private let hostingController: NSHostingController<AnyView>
    private var panel: NSPanel?
    private var expanded = false

    public init(content: some View) {
        hostingController = NSHostingController(rootView: AnyView(content))
    }

    /// Frame of the panel while on screen, or `nil` when hidden.
    public var visibleFrame: CGRect? {
        guard let panel, panel.isVisible else { return nil }
        return panel.frame
    }

    public var isVisible: Bool { visibleFrame != nil }

    public func present(geometry: PanelGeometry, expanded shouldExpand: Bool) {
        let panel = makePanelIfNeeded()
        let target = geometry.visibleFrame(expanded: shouldExpand)
        if !panel.isVisible {
            panel.setFrame(geometry.hiddenFrame(expanded: shouldExpand), display: false)
            panel.orderFrontRegardless()
        }
        expanded = shouldExpand
        setFrame(target, on: panel)
    }

    public func dismiss(geometry: PanelGeometry) {
        guard let panel, panel.isVisible else { return }
        let target = geometry.hiddenFrame(expanded: expanded)
        setFrame(target, on: panel, orderOutWhenDone: true)
    }

    /// Bring the app forward so the editor can take keystrokes immediately.
    public func activateForEditing() {
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
    }

    public func teardown() {
        panel?.orderOut(nil)
        panel = nil
    }

    private func setFrame(_ frame: CGRect, on panel: NSPanel, orderOutWhenDone: Bool = false) {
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
            MainActor.assumeIsolated { self?.panel?.orderOut(nil) }
        }
    }

    private func makePanelIfNeeded() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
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
