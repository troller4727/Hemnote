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

/// Owns the two `NSPanel`s - the tab rail and the note card - and their slide
/// animations. No interaction rules live here.
///
/// Two windows, not one: the card is a compact box aligned to its tab, so a
/// single window spanning both would have to cover the union of the tab stack
/// and the card and leave a tall transparent region beside the card. That
/// region would still swallow clicks meant for the app underneath.
@MainActor
public final class PanelCoordinator {
    /// Spec target: 180...240 ms, ease-out.
    public static let animationDuration: TimeInterval = 0.21

    private let railHosting: NSHostingController<AnyView>
    private let cardHosting: NSHostingController<AnyView>
    private var railPanel: KeyablePanel?
    private var cardPanel: KeyablePanel?
    /// Row the card was last placed at, so a dismiss slides it out from where
    /// it actually is.
    private var lastSelectedIndex = 0
    private var fence = PresentationFence()

    public init(rail: some View, card: some View) {
        railHosting = NSHostingController(rootView: AnyView(rail))
        cardHosting = NSHostingController(rootView: AnyView(card))
    }

    /// Frames of every SideNote edge window currently on screen.
    public var visibleFrames: [CGRect] {
        [railPanel, cardPanel].compactMap { panel in
            guard let panel, panel.isVisible else { return nil }
            return panel.frame
        }
    }

    public var isVisible: Bool { !visibleFrames.isEmpty }

    /// Identities of the on-screen edge windows. Clicks are matched against
    /// these rather than against frames, because another SideNote window can
    /// overlap them.
    public var panelWindowNumbers: [Int] {
        [railPanel, cardPanel].compactMap { panel in
            guard let panel, panel.isVisible else { return nil }
            return panel.windowNumber
        }
    }

    /// - Parameter selectedIndex: row of the open note, or `nil` while peeking.
    public func present(geometry: PanelGeometry, selectedIndex: Int?) {
        // One token for the whole call: a later present or dismiss invalidates
        // every order-out still in flight from this one.
        let token = fence.next()
        let rail = makeRailPanel()
        slide(rail, from: geometry.railHiddenFrame, to: geometry.railVisibleFrame, token: token)

        if let selectedIndex {
            lastSelectedIndex = selectedIndex
            let card = makeCardPanel()
            slide(
                card,
                from: geometry.cardHiddenFrame(selectedIndex: selectedIndex),
                to: geometry.cardVisibleFrame(selectedIndex: selectedIndex),
                token: token
            )
        } else if let card = cardPanel, card.isVisible {
            setFrame(
                geometry.cardHiddenFrame(selectedIndex: lastSelectedIndex),
                on: card,
                token: token,
                orderOutWhenDone: true
            )
        }
    }

    /// Re-place the windows that are already on screen, immediately.
    ///
    /// Used while the user drags the rail: `present` would queue a 210 ms
    /// ease-out per frame, and sixty queued slides a second lag behind the
    /// pointer instead of following it.
    public func reposition(geometry: PanelGeometry, selectedIndex: Int?) {
        if let rail = railPanel, rail.isVisible {
            rail.setFrame(geometry.railVisibleFrame, display: true)
        }
        if let selectedIndex { lastSelectedIndex = selectedIndex }
        if let card = cardPanel, card.isVisible {
            card.setFrame(
                geometry.cardVisibleFrame(selectedIndex: selectedIndex ?? lastSelectedIndex),
                display: true
            )
        }
    }

    public func dismiss(geometry: PanelGeometry) {
        guard isVisible else { return }
        let token = fence.next()
        if let rail = railPanel, rail.isVisible {
            setFrame(geometry.railHiddenFrame, on: rail, token: token, orderOutWhenDone: true)
        }
        if let card = cardPanel, card.isVisible {
            setFrame(
                geometry.cardHiddenFrame(selectedIndex: lastSelectedIndex),
                on: card,
                token: token,
                orderOutWhenDone: true
            )
        }
    }

    /// Bring the app forward and give the card key status so the editor can
    /// take keystrokes immediately after a tab click.
    public func activateForEditing() {
        NSApp.activate()
        cardPanel?.makeKeyAndOrderFront(nil)
    }

    /// Exposed for tests: `true` while a dismiss completion may still fire.
    var currentPresentationToken: Int { fence.current }

    public func teardown() {
        railPanel?.orderOut(nil)
        cardPanel?.orderOut(nil)
        railPanel = nil
        cardPanel = nil
    }

    // MARK: - Animation

    private func slide(_ panel: KeyablePanel, from hidden: CGRect, to target: CGRect, token: Int) {
        if !panel.isVisible {
            panel.setFrame(hidden, display: false)
            panel.orderFrontRegardless()
        }
        setFrame(target, on: panel, token: token)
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
                panel.orderOut(nil)
            }
        }
    }

    // MARK: - Windows

    private func makeRailPanel() -> KeyablePanel {
        if let railPanel { return railPanel }
        let panel = makePanel(hosting: railHosting)
        railPanel = panel
        return panel
    }

    private func makeCardPanel() -> KeyablePanel {
        if let cardPanel { return cardPanel }
        let panel = makePanel(hosting: cardHosting)
        cardPanel = panel
        return panel
    }

    private func makePanel(hosting controller: NSHostingController<AnyView>) -> KeyablePanel {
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
        // The rail may appear without stealing focus; a text field inside the
        // card can still ask for key status when the user clicks a tab.
        panel.becomesKeyOnlyIfNeeded = true
        panel.worksWhenModal = false
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        panel.contentViewController = controller
        controller.view.wantsLayer = true
        return panel
    }
}
