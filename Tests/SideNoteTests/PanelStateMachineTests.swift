import XCTest
@testable import SideNote

final class PanelStateMachineTests: XCTestCase {
    private let noteA = UUID()
    private let noteB = UUID()

    /// Drives the machine to `peeking` the way the pointer does.
    private func peeking() -> PanelStateMachine {
        var machine = PanelStateMachine()
        XCTAssertEqual(machine.handle(.pointerEnteredTriggerZone), [.scheduleReveal])
        XCTAssertEqual(machine.handle(.revealDelayElapsed), [.present(expanded: false)])
        XCTAssertEqual(machine.state, .peeking)
        return machine
    }

    private func open(_ id: UUID) -> PanelStateMachine {
        var machine = peeking()
        machine.handle(.selectNote(id: id, pinned: false))
        XCTAssertEqual(machine.state, .open(id))
        return machine
    }

    // MARK: - Reveal

    func testEnteringTheTriggerZoneOnlyArmsTheDelay() {
        var machine = PanelStateMachine()
        XCTAssertEqual(machine.handle(.pointerEnteredTriggerZone), [.scheduleReveal])
        XCTAssertEqual(machine.state, .hidden, "the panel must not appear before the delay elapses")
    }

    func testLeavingBeforeTheDelayCancelsTheReveal() {
        var machine = PanelStateMachine()
        machine.handle(.pointerEnteredTriggerZone)
        XCTAssertEqual(machine.handle(.pointerLeftEverything), [.cancelReveal])
        XCTAssertEqual(machine.handle(.revealDelayElapsed), [], "a cancelled reveal must not resurrect")
        XCTAssertEqual(machine.state, .hidden)
    }

    func testRevealDelayShowsTheRailOnly() {
        XCTAssertEqual(peeking().state, .peeking)
    }

    // MARK: - Hide

    func testLeavingAVisiblePanelSchedulesTheHide() {
        var machine = peeking()
        XCTAssertEqual(machine.handle(.pointerLeftEverything), [.scheduleHide])
        XCTAssertEqual(machine.state, .peeking, "the panel stays up until the delay fires")
        XCTAssertEqual(machine.handle(.hideDelayElapsed), [.dismiss])
        XCTAssertEqual(machine.state, .hidden)
    }

    func testReentryCancelsThePendingHide() {
        var machine = peeking()
        machine.handle(.pointerLeftEverything)
        XCTAssertEqual(machine.handle(.pointerEnteredPanel), [.cancelReveal, .cancelHide])
        XCTAssertEqual(machine.state, .peeking)
    }

    func testReenteringTheTriggerZoneAlsoCancelsThePendingHide() {
        var machine = peeking()
        machine.handle(.pointerLeftEverything)
        XCTAssertEqual(machine.handle(.pointerEnteredTriggerZone), [.cancelHide])
        XCTAssertEqual(machine.state, .peeking)
    }

    // MARK: - Selection

    func testSelectingATabOpensThatNoteAndActivatesTheApp() {
        var machine = peeking()
        XCTAssertEqual(
            machine.handle(.selectNote(id: noteA, pinned: false)),
            [.cancelReveal, .cancelHide, .present(expanded: true), .activateApp]
        )
        XCTAssertEqual(machine.state, .open(noteA))
    }

    func testOnlyOneNoteIsEverSelected() {
        var machine = open(noteA)
        machine.handle(.selectNote(id: noteB, pinned: false))
        XCTAssertEqual(machine.state, .open(noteB))
        XCTAssertEqual(machine.state.selectedNoteID, noteB)
        XCTAssertNotEqual(machine.state.selectedNoteID, noteA)
    }

    func testHiddenAndPeekingHaveNoSelection() {
        XCTAssertNil(PanelState.hidden.selectedNoteID)
        XCTAssertNil(PanelState.peeking.selectedNoteID)
    }

    // MARK: - Pinning

    func testPinnedPanelSurvivesThePointerLeaving() {
        var machine = open(noteA)
        machine.handle(.togglePin)
        XCTAssertEqual(machine.state, .pinned(noteA))
        XCTAssertEqual(machine.handle(.pointerLeftEverything), [], "a pinned panel never schedules a hide")
        XCTAssertEqual(machine.handle(.hideDelayElapsed), [])
        XCTAssertEqual(machine.state, .pinned(noteA))
    }

    func testUnpinningRestoresTheAutomaticHide() {
        var machine = open(noteA)
        machine.handle(.togglePin)
        machine.handle(.togglePin)
        XCTAssertEqual(machine.state, .open(noteA))
        XCTAssertEqual(machine.handle(.pointerLeftEverything), [.scheduleHide])
    }

    func testSelectingAnUnpinnedNoteWhilePinnedDropsThePin() {
        var machine = open(noteA)
        machine.handle(.togglePin)
        XCTAssertEqual(machine.state, .pinned(noteA))
        machine.handle(.selectNote(id: noteB, pinned: false))
        XCTAssertEqual(machine.state, .open(noteB), "an unpinned note must not inherit the previous note's pin")
        XCTAssertEqual(machine.handle(.pointerLeftEverything), [.scheduleHide])
    }

    func testSelectingANotePersistedAsPinnedComesBackPinned() {
        var machine = peeking()
        machine.handle(.selectNote(id: noteA, pinned: true))
        XCTAssertEqual(machine.state, .pinned(noteA), "a note pinned before relaunch stays pinned when reselected")
        XCTAssertEqual(machine.handle(.pointerLeftEverything), [], "a pinned note never schedules a hide")
    }

    func testSwitchingFromUnpinnedToPinnedNoteRestoresThePin() {
        var machine = open(noteA)
        machine.handle(.selectNote(id: noteB, pinned: true))
        XCTAssertEqual(machine.state, .pinned(noteB))
        machine.handle(.selectNote(id: noteA, pinned: false))
        XCTAssertEqual(machine.state, .open(noteA))
    }

    func testPinningIsIgnoredWithoutASelectedNote() {
        var machine = peeking()
        XCTAssertEqual(machine.handle(.togglePin), [])
        XCTAssertEqual(machine.state, .peeking)
    }

    // MARK: - Escape and outside clicks

    func testEscapeHidesAnUnpinnedPanel() {
        var machine = open(noteA)
        XCTAssertEqual(machine.handle(.escapePressed), [.cancelReveal, .cancelHide, .dismiss])
        XCTAssertEqual(machine.state, .hidden)
    }

    func testEscapeLeavesAPinnedPanelAlone() {
        var machine = open(noteA)
        machine.handle(.togglePin)
        XCTAssertEqual(machine.handle(.escapePressed), [])
        XCTAssertEqual(machine.state, .pinned(noteA))
    }

    func testClickingOutsideHidesAfterTheSameDelay() {
        var machine = open(noteA)
        XCTAssertEqual(machine.handle(.clickedOutside), [.scheduleHide])
        XCTAssertEqual(machine.state, .open(noteA), "the click alone must not close the editor")
        XCTAssertEqual(machine.handle(.hideDelayElapsed), [.dismiss])
    }

    func testClickingOutsideLeavesAPinnedPanelAlone() {
        var machine = open(noteA)
        machine.handle(.togglePin)
        XCTAssertEqual(machine.handle(.clickedOutside), [])
    }

    // MARK: - Side changes

    func testSwitchingSideWhilePeekingRepositionsTheRailOnly() {
        var machine = peeking()
        XCTAssertEqual(machine.handle(.sideChanged), [.present(expanded: false)])
        XCTAssertEqual(machine.state, .peeking)
    }

    func testSwitchingSideWhileANoteIsOpenKeepsTheNoteOpen() {
        var machine = open(noteA)
        XCTAssertEqual(machine.handle(.sideChanged), [.present(expanded: true)])
        XCTAssertEqual(machine.state, .open(noteA))
    }

    func testSwitchingSideWhilePinnedKeepsThePin() {
        var machine = open(noteA)
        machine.handle(.togglePin)
        XCTAssertEqual(machine.handle(.sideChanged), [.present(expanded: true)])
        XCTAssertEqual(machine.state, .pinned(noteA))
    }

    func testSwitchingSideWhileHiddenDoesNothing() {
        var machine = PanelStateMachine()
        XCTAssertEqual(machine.handle(.sideChanged), [])
        XCTAssertEqual(machine.state, .hidden)
    }

    // MARK: - Deletion

    func testDeletingTheOpenNoteFallsBackToTheRail() {
        var machine = open(noteA)
        XCTAssertEqual(machine.handle(.noteDeleted(noteA)), [.present(expanded: false)])
        XCTAssertEqual(machine.state, .peeking)
    }

    func testDeletingAnotherNoteLeavesThePanelAlone() {
        var machine = open(noteA)
        XCTAssertEqual(machine.handle(.noteDeleted(noteB)), [])
        XCTAssertEqual(machine.state, .open(noteA))
    }
}

extension PanelStateMachineTests {
    func testMenuCommandRevealsTheRailWithoutAPointerGesture() {
        var machine = PanelStateMachine()
        XCTAssertEqual(machine.handle(.revealNow), [.cancelHide, .present(expanded: false)])
        XCTAssertEqual(machine.state, .peeking)
    }

    func testMenuCommandOnAnAlreadyVisiblePanelIsANoOp() {
        var machine = PanelStateMachine()
        machine.handle(.revealNow)
        machine.handle(.selectNote(id: UUID(), pinned: false))
        let before = machine.state
        XCTAssertEqual(machine.handle(.revealNow), [])
        XCTAssertEqual(machine.state, before)
    }

    func testSelectingANoteDisarmsAPendingReveal() {
        var machine = PanelStateMachine()
        machine.handle(.pointerEnteredTriggerZone)
        machine.handle(.revealNow)
        let id = UUID()
        machine.handle(.selectNote(id: id, pinned: false))
        machine.handle(.escapePressed)
        XCTAssertEqual(machine.handle(.revealDelayElapsed), [], "a stale reveal timer must not reopen the panel")
        XCTAssertEqual(machine.state, .hidden)
    }
}
