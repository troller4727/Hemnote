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

/// Where one note's tab sits on the edge. The coordinator needs nothing else
/// about a note to place its window.
public struct TabPlacement: Equatable, Sendable {
    public let id: UUID
    /// Normalized `0...1` vertical placement inside the usable frame.
    public let position: Double

    public init(id: UUID, position: Double) {
        self.id = id
        self.position = position
    }
}

/// Owns one `NSPanel` per note tab plus the note card panel, and their slide
/// animations. No interaction rules live here.
///
/// One window per painted box, never a covering slab: each tab can sit anywhere
/// on the edge, so a single window holding them all would have to span from the
/// topmost to the bottommost tab - and the transparent room between them would
/// still swallow every click meant for the app underneath. The card is a
/// separate window for the same reason.
@MainActor
public final class PanelCoordinator {
    /// Spec target: 180...240 ms, ease-out.
    public static let animationDuration: TimeInterval = 0.21

    /// Builds the SwiftUI content of one note's tab window.
    private let makeTabContent: (UUID) -> AnyView
    private let cardHosting: NSHostingController<AnyView>
    /// One window per note, created when that note first appears on the edge and
    /// torn down when the note is gone.
    private var tabPanels: [UUID: KeyablePanel] = [:]
    private var cardPanel: KeyablePanel?
    /// Placement the card was last shown at, so a dismiss slides it out from
    /// where it actually is.
    private var lastSelectedPosition = 0.0
    private var fence = PresentationFence()

    public init(tab: @escaping (UUID) -> AnyView, card: some View) {
        makeTabContent = tab
        cardHosting = NSHostingController(rootView: AnyView(card))
    }

    /// Every SideNote edge window currently on screen.
    private var onScreenPanels: [KeyablePanel] {
        (Array(tabPanels.values) + [cardPanel].compactMap { $0 }).filter(\.isVisible)
    }

    /// Frames of every SideNote edge window currently on screen.
    public var visibleFrames: [CGRect] { onScreenPanels.map(\.frame) }

    public var isVisible: Bool { !onScreenPanels.isEmpty }

    /// Identities of the on-screen edge windows. Clicks are matched against
    /// these rather than against frames, because another SideNote window can
    /// overlap them.
    public var panelWindowNumbers: [Int] { onScreenPanels.map(\.windowNumber) }

    /// - Parameters:
    ///   - tabs: every note's tab and where it sits, in note order.
    ///   - selected: placement of the open note's tab, or `nil` while peeking.
    public func present(geometry: PanelGeometry, tabs: [TabPlacement], selected: Double?) {
        // One token for the whole call: a later present or dismiss invalidates
        // every order-out still in flight from this one.
        let token = fence.next()
        discardPanels(outside: Set(tabs.map(\.id)))
        for tab in tabs {
            slide(
                tabPanel(for: tab.id),
                from: geometry.tabHiddenFrame(position: tab.position),
                to: geometry.tabVisibleFrame(position: tab.position),
                token: token
            )
        }

        if let selected {
            lastSelectedPosition = selected
            let card = makeCardPanel()
            slide(
                card,
                from: geometry.cardHiddenFrame(tabPosition: selected),
                to: geometry.cardVisibleFrame(tabPosition: selected),
                token: token
            )
        } else if let card = cardPanel, card.isVisible {
            // Selection has already changed to peeking, so `geometry` may now
            // carry the global fallback size rather than the note-specific size
            // this window is actually showing. Slide the current frame out as a
            // pure translation so closing never resizes or jumps first.
            setFrame(
                geometry.offEdge(card.frame),
                on: card,
                token: token,
                orderOutWhenDone: true
            )
        }
    }

    /// Re-place the windows that are already on screen, immediately.
    ///
    /// Used while the user drags a tab: `present` would queue a 210 ms ease-out
    /// per frame, and sixty queued slides a second lag behind the pointer
    /// instead of following it.
    ///
    /// `selected` is `nil` when the dragged tab is not the open one, which
    /// leaves the card exactly where it is - only the tab under the pointer
    /// moves.
    public func reposition(geometry: PanelGeometry, tabs: [TabPlacement], selected: Double?) {
        for tab in tabs {
            guard let panel = tabPanels[tab.id], panel.isVisible else { continue }
            panel.setFrame(geometry.tabVisibleFrame(position: tab.position), display: true)
        }
        if let selected { lastSelectedPosition = selected }
        if let card = cardPanel, card.isVisible {
            card.setFrame(geometry.cardVisibleFrame(tabPosition: lastSelectedPosition), display: true)
        }
    }

    public func dismiss(geometry: PanelGeometry) {
        guard isVisible else { return }
        let token = fence.next()
        for panel in tabPanels.values where panel.isVisible {
            // Each tab slides straight out of the edge from wherever it is
            // sitting, so a mid-drag dismiss does not jump it first.
            setFrame(geometry.offEdge(panel.frame), on: panel, token: token, orderOutWhenDone: true)
        }
        if let card = cardPanel, card.isVisible {
            // Preserve the current note-specific size during dismissal. The
            // state machine clears the selection before this effect is applied,
            // which makes a newly constructed geometry use global defaults.
            setFrame(
                geometry.offEdge(card.frame),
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
        for panel in tabPanels.values { panel.orderOut(nil) }
        cardPanel?.orderOut(nil)
        tabPanels.removeAll()
        cardPanel = nil
    }

    /// Drops the windows of notes that no longer exist, so a deleted note leaves
    /// nothing behind on the edge.
    private func discardPanels(outside live: Set<UUID>) {
        for (id, panel) in tabPanels where !live.contains(id) {
            panel.orderOut(nil)
            tabPanels.removeValue(forKey: id)
        }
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

    private func tabPanel(for id: UUID) -> KeyablePanel {
        if let existing = tabPanels[id] { return existing }
        let panel = makePanel(hosting: NSHostingController(rootView: makeTabContent(id)))
        tabPanels[id] = panel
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
