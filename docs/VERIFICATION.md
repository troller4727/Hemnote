# SideNote MVP verification

Environment: macOS 26.6.2 (25G83), Xcode 26.6 (17F113), Swift 6.3.3,
XcodeGen 2.46.0. Branch `macos-hover-notes`, then
`sidenote-rail-position-claude` for the draggable rail placement, then
`sidenote-independent-tabs-claude` for independent per-tab placement, the
tab-click toggle, and the evenly rounded card, then
`sidenote-checklists-resize-claude` for tickable preview checklists and the
per-note resizable card, then `sidenote-live-markdown-claude` for the
always-editable live Markdown body that replaced the preview pane, then
`sidenote-obisidian-enter-claude` for the Obsidian-style conceal/reveal preview
and Enter-continues-the-list, then `sidenote-image-paste-claude-v2` for pasting
a screen capture or a copied image into the body.

## Automated — completed

All commands run from a clean checkout of this worktree.

| Command | Result |
| --- | --- |
| `xcodegen generate` | Created `SideNote.xcodeproj` |
| `xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **`, no warnings from `Sources/` |
| `xcodebuild ... test` | Passed — 531 tests discovered, 530 passed, 1 foreground-only AppKit test skipped, 0 failures (459 before pasted images, 387 before conceal/reveal and Enter, 343 before the live Markdown body, 294 before preview checklists and the resizable card, 257 before independent tab placement, 226 before the draggable rail placement, 173 before the compact-card change) |
| `xcodebuild ... analyze` | `** ANALYZE SUCCEEDED **`, no analyzer findings |
| `git diff --check` | Clean, no output |

### Test coverage against the spec's required list

| Required coverage | Suite | Tests |
| --- | --- | --- |
| Left and right visible/hidden tab-window geometry | `PanelGeometryTests` | 24 |
| Card alignment to the selected tab, clamping, and mirroring | `PanelCardGeometryTests` | 23 |
| Pure Markdown insertion transformations and caret rules | `MarkdownEditingTests` | 20 |
| The insertion bridge onto the live `NSTextView` | `BodyTextViewBoxTests` | 7 |
| The editor delegate follows the newly selected note's binding | `MarkdownTextViewCoordinatorTests` | 1 |
| The tab label is derived, not a stored truncation | `NoteTabTitleTests` | 6 |
| One window per tab for zero/one/many notes, the default layout's top anchor, and the spread that replaced the scrolling cap | `PanelGeometryTests` | `testNoNotesMeansNothingToPeekAt`, `testOneNotePeeksAtExactlyOneTab`, `testATabWindowIsExactlyOneTab`, `testTheDefaultLayoutIsTheOldStackedRail`, `testMoreNotesThanFitSpreadInsteadOfPilingUp`, `testEveryDefaultTabStaysInsideTheUsableBox`, `testPeekingMirrorsAcrossSides` |
| The pure UTF-16 source-to-style-span model, its ordering, precedence, malformed input, and Unicode/CRLF offsets | `MarkdownStyleTests` | 57 |
| The live text view: attributes land, style is removed again, selection/caret/undo/typing attributes survive, composition is skipped, and a box toggles once | `LiveMarkdownTextViewTests` | 40 |
| Which ranges preview conceals, as a pure function of source plus selection | `MarkdownConcealmentTests` | 22 |
| Enter continues or leaves a list, as a pure function of source plus caret | `MarkdownListContinuationTests` | 31 |
| Concealment in the live view: `.null` glyphs, zero width, the source unchanged, the caret line raw, focus loss, the drawn checkbox geometry, and an unmoved click target | `LiveMarkdownTextViewTests` | `testAMarkerOffTheEditedLineIsConcealedButStillInTheSource`, `testTheCaretLineShowsItsRawMarkdownAgain`, `testMovingTheCaretHandsTheSourceToTheNewLine`, `testLosingFocusPutsTheWholeNoteBackIntoPreview`, `testConcealmentSurvivesEditingWithoutTouchingTheSource`, `testAConcealedMarkerGeneratesANullGlyph`, `testAConcealedMarkerTakesNoWidth`, `testTheDrawnCheckboxIsASquareCentredOnItsMarker`, `testANarrowMarkerRectStillProducesASaneBox`, `testTheCompletedBoxUsesACheckmarkInAFlippedTextView`, `testTheClickTargetIsTheSameConcealedOrRevealed`, `testATaskBoxInPreviewStepsAsideForItsDrawnCheckbox`, `testATaskMarkerOnTheEditedLineIsGivenItsOwnPlate` |
| Enter in the live view: one undo step, one autosave, read-only refusal, and native behavior otherwise | `LiveMarkdownTextViewTests` | `testEnterAfterATaskItemStartsAFreshUncheckedOne`, `testEnterOnAnEmptyItemLeavesTheList`, `testEnterInPlainProseIsAnOrdinaryNewline`, `testEnterOverASelectionKeepsNativeBehavior`, `testEnterIsRefusedOnAReadOnlyView`, `testAContinuedItemIsOneStepOfUndo`, `testAContinuedItemAutosavesExactlyOnce` |
| The body editor survives a tab switch instead of being rebuilt, and occupies a nonzero visible area | `NoteEditorFocusTests` | 1 |
| Switching side while peeking and while a note is open | `PanelStateMachineTests` | `testSwitchingSideWhilePeeking…`, `…WhileANoteIsOpen…`, `…WhilePinned…`, `…WhileHidden…` |
| Reveal/hide delay cancellation and pinned behavior | `PanelStateMachineTests` | `testLeavingBeforeTheDelayCancelsTheReveal`, `testReentryCancelsThePendingHide`, `testReenteringTheTriggerZoneAlsoCancels…`, `testPinnedPanelSurvivesThePointerLeaving`, `testSelectingANoteDisarmsAPendingReveal` |
| Exactly one selected note | `PanelStateMachineTests` | `testOnlyOneNoteIsEverSelected`, `testHiddenAndPeekingHaveNoSelection` |
| External-vs-internal multi-display edge classification | `ScreenEdgeResolverTests`, `EdgeMonitorTests` | 17 + 19 |
| Settings persistence, invalid-value fallback, card-height defaults, and per-tab placements | `AppSettingsTests` | 26 |
| Per-note card size persistence, the global fallback, and validation | `AppSettingsCardSizeTests` | 9 |
| The one-character checkbox toggle and the click-to-marker hit mapping | `MarkdownChecklistTests` | 15 |
| The card resize arithmetic, its clamps, and the frame it lands on | `CardResizeTests` | 12 |
| Per-note sizes through the controller, and a deleted note's cleanup | `SideNoteControllerCardSizeTests` | 9 |
| Existing tab positions remain fixed across create, delete, and reorder | `SideNoteControllerTabPlacementTests` | 3 |
| Card uses one uniform radius on all four corners | `NoteCardShapeTests` | 1 |
| Note CRUD and ordering in an in-memory SwiftData container | `NoteStoreTests` | 17 |
| Tab placement at top/middle/bottom, clamping, zero-slack, drag and reorder arithmetic, display changes, the legacy fallback layout, and drop resolution | `TabPositionTests` | 36 |
| The card follows its own moved tab and stays clamped | `PanelCardGeometryTests` | `testTheCardLandsOnItsTabAtEveryPlacement`, `testTheCardIgnoresEveryTabButTheSelectedOne`, `testTheCardFollowsTheDefaultLayoutToEveryRailPlacement`, `testMovingATabMovesItsOpenCardByTheSameAmount`, `testTheCardStaysInsideTheUsableFrameHoweverTheTabIsPlaced`, `testATallCardOnABottomPlacedTabIsPushedUpNotShrunk`, `testAMovedTabDoesNotMoveTheCardSideways` |
| The tab-click toggle, from `open` and from `pinned` | `PanelStateMachineTests` | `testClickingATabOpensItsNote`, `testClickingTheOpenTabAgainClosesOnlyTheCard`, `testClickingTheClosedTabAThirdTimeOpensItAgain`, `testClickingAPinnedTabClosesTheCardAndReopensItStillPinned`, `testClickingADifferentTabSwitchesTheOneCardInsteadOfClosingIt`, `testClickingADifferentTabWhilePinnedFollowsThatNotesOwnPin`, `testClickingATabWhilePeekingOpensRatherThanCloses`, `testTheMenuCommandOpensAnAlreadyOpenNoteInsteadOfClosingIt`, `testAClosedCardStillHidesAfterThePointerLeaves` |
| Rail-position persistence, default, and invalid-value fallback | `AppSettingsTests` | `testRailPositionIsClampedToTheNormalizedRange`, `testAnOutOfRangeStoredRailPositionIsClampedOnRead`, `testAnOlderDefaultsDomainKeepsTheRailAtTheTop`, `testChangingTheRailPositionNotifiesObserversWithTheStoredValue`, `testValuesPersistAcrossInstances` |

Suite totals: `AppSettingsTests` 29, `AppSettingsCardSizeTests` 9,
`BodyTextViewBoxTests` 7, `CardResizeTests` 12,
`ClickClassifierTests` 10, `EdgeMonitorTests` 19,
`LiveMarkdownTextViewTests` 40, `MarkdownChecklistTests` 15,
`MarkdownConcealmentTests` 22, `MarkdownEditingTests` 20,
`MarkdownListContinuationTests` 31, `MarkdownStyleTests` 57,
`MarkdownTextViewCoordinatorTests` 1, `NoteEditorFocusTests` 1,
`NoteCardShapeTests` 1, `NoteStoreTests` 17, `NoteTabTitleTests` 6, `PanelCardGeometryTests` 23,
`PanelGeometryTests` 26, `PanelStateMachineTests` 37, `PanelWindowTests` 6,
`PresentationFenceTests` 5, `SideNoteControllerCardSizeTests` 9,
`SideNoteControllerTabPlacementTests` 3,
`TabPositionTests` 36, `ScreenEdgeResolverTests` 17,
`ImagePasteTests` 36, `NoteAttachmentStoreTests` 15, and
`MarkdownImageTests` 21. Total 531, up from 459 before pasted images, 387 before
conceal/reveal and Enter, 343 before the live Markdown body, 294 before preview
checklists and the resizable card, 257 before independent tab placement, 226
before the draggable rail placement, and 173 before the compact-card change.

`MarkdownParserTests` (24) and `NoteEditorModeTests` (6) are gone with the code
they covered: the block parser and the `편집` / `미리보기` mode state no longer
exist. Nothing they asserted was dropped silently - every Markdown construct they
parsed is now asserted as a style span in `MarkdownStyleTests`, and the
"a tab click accepts typing at once" rule they encoded is now structural rather
than stateful, because there is no second pane to return from. Sections of this
document written before that change and phrased in terms of `편집` / `미리보기`
are kept as the dated record they are; the live-Markdown section at the end
states what replaced them.

Independent tab placement is the first change here that could not be additive:
the single rail window it replaces no longer exists, so `railVisibleFrame`,
`railHiddenFrame`, `railTopY`, `peekHeight`, `peekScrolls` and
`cardVisibleFrame(selectedIndex:)` are gone and every assertion phrased in terms
of them had to be rephrased in terms of `tabVisibleFrame(position:)` and
`cardVisibleFrame(tabPosition:)`. No assertion was weakened in the move: the
default layout is the old rail tab for tab, so each rewritten test pins the same
pixel it pinned before, and `testTheDefaultLayoutIsTheOldStackedRail` and
`testTheDefaultLayoutReproducesTheOldRailExactly` were added to state that
equivalence directly rather than leave it implied. Two suites were renamed:
`RailPositionTests` → `TabPositionTests`, and `RailView.swift` → `NoteTabView.swift`.

Two test premises changed with the geometry rather than the behavior, and are
worth naming: a tab window is now `tabHeight` (94 pt) rather than `tabPitch`
(100 pt) tall, so the card-follows-its-tab tests use a 94 pt card to stay clear
of the bottom clamp; and `tabPosition(draggedBy: .infinity)` falls back to the
default position rather than clamping to `1`, which is the pre-existing
non-finite rule, so `testABrokenDragDistanceCannotStrandATab` asserts both that
and the `1e300` case that does clamp.

Only the assertions that pinned the *replaced* behavior changed:
`PanelGeometryTests` lost `testTheExpandedEditorKeepsTheFullUsableHeight` and
`testWidthsCoverRailOnlyAndRailPlusPanel` and now calls
`railVisibleFrame`/`railHiddenFrame` instead of `visibleFrame(expanded:)`;
`ClickClassifierTests` and `EdgeMonitorTests` pass window numbers and frames as
arrays. Every other pre-existing test is unchanged and still passing.

Tests use no timers and no sleeps: `PanelStateMachine` takes timer expiry as an
input event, and `EdgeMonitor` classifies injected pointer locations against
injected `ScreenSnapshot`s, so results are deterministic. The one exception is
`NoteEditorFocusTests`, which hosts the real `NoteCardHostView` in a real
`KeyablePanel` and has to let SwiftUI render. It polls for the rendered body
text rather than sleeping a fixed amount, returns as soon as the condition
holds — 0.11 s in practice — and gives up instead of hanging.

`PanelWindowTests.testMakeKeyActuallyGrantsKeyStatusToOurPanel` runs only when
the AppKit test host is already foreground. A `.nonactivatingPanel` cannot make
a background, headless `xcodebuild` host active by itself, so that environment
now reports one explicit `XCTSkip` instead of a result that depends on whichever
unrelated app happened to be frontmost. The key-window behavior remains covered
in an Xcode foreground run and by the recorded live editor-focus pass.

### What `NoteEditorFocusTests` can and cannot assert

`@FocusState` does not drive the window's first responder inside the hosted test
bundle: the panel reports `isKeyWindow == true` and the `NSTextView` is present,
yet the first responder stays the panel itself, whether or not the app is
activated. A focus assertion there would fail on correct code, so the test does
not make one.

It asserts the *cause* instead. Selecting a second note must yield the **same**
`NSTextView` object as the first, which is only true when the editor is not
rebuilt per note. Restoring `.id(note.id)` on the editor fails it with
"a per-note view identity tears the focused text view down on every tab switch".
The focus itself is a runtime check, recorded below.

### Independent Codex verification

After the Claude implementation and focus fix were complete, Codex regenerated
the project and repeated the test run from the separate DerivedData directory
`/tmp/SideNoteCodexFinal-20260903`. The result bundle reports 173 tests passed,
0 failed, and 0 skipped. A second separate analyzer build finished with
`** ANALYZE SUCCEEDED **`, and `git diff --check` was clean.

Codex also exercised the built app through macOS accessibility and window APIs:

- Changing `표시 위치` moved the same 426-point expanded panel from the selected
  display's left edge (`x = -166`) to its right edge (`x = 1328`) without a
  relaunch.
- Clicking a different rail tab focused its text entry area immediately;
  keyboard input succeeded without a restore/focus workaround and SwiftData
  persisted the entered title and body in `SideNote/SideNote.store`.
- `lsof` showed only the app-specific SideNote store. The generic
  `Application Support/default.store` was not opened by the fixed build.
- Login at start was disabled after the check and no SideNote login item was
  present. The three notes created only for runtime verification were moved to
  `~/.Trash/SideNote-codex-runtime-test-20260903-1422`, so a normal launch starts
  with an empty app store and the test data remains recoverable.

## Focus regression in `4b500b6` — diagnosed, fixed, re-tested at runtime

> Historical record. `PanelRootView` and `NoteEditorView` were later replaced by
> `RailView` and `NoteCardView` for the compact-card layout; the rule this
> section established — one editor instance outliving the selection, asking for
> focus itself on the next main-actor turn — carried over unchanged.

Codex reviewed the built app at pid 16901 through accessibility and found that
pressing a rail tab changed the selection and showed `편집`, but reported
`focusedElementId 0` — the root, nothing focused — both immediately and after
0.5 s. The pure `NoteEditorModeState` tests cannot see this.

### Cause

Two independent ways of asking for focus at a moment the text editor could not
take it.

1. `4b500b6` moved the focus request behind a `@State` mutation:
   `.task(id: note.id) { editorMode.select(noteID:); bodyFocused = true }`. That
   mutation invalidates the view, so the request raced a re-evaluation of the
   `if editorMode.mode == .edit` branch the `TextEditor` now lives in.
2. `PanelRootView` gave the editor `.id(note.id)`. Combined with
   `.transition(.opacity)`, a tab switch kept the **outgoing** editor alive for
   the length of the fade. Its `NSTextView` was still the window's first
   responder, and its removal cleared the focus the incoming one had taken.

The `미리보기` → `편집` return had the same shape from the other direction: the
picker's setter said `bodyFocused = true` in the very update that created the
`TextEditor`, so the request landed on a view that did not exist yet.

### Fix

| Change | Why |
| --- | --- |
| `PanelRootView`: dropped `.id(note.id)` | One editor now outlives the selection, so there is no teardown to clobber the focus and no caret to re-establish. It also makes `NoteEditorModeState.select(noteID:)` load-bearing: with a fresh `@State` per note it never did anything |
| `NoteEditorView`: the focus request moved onto the `TextEditor` itself | It can only run where the text editor exists, which is what makes the `미리보기` → `편집` return work |
| That request is `.task(id: note.id) { await Task.yield(); bodyFocused = true }` | The yield hands the request to the next main-actor turn. Asked for during the update that inserts the view, the `NSTextView` is not in the window yet and the request is dropped — this is the difference between the two runtime rows below |
| The picker setter is now just `editorMode.show($0)` | It no longer asks for focus from outside the editor |

The enclosing `.task(id: note.id)` keeps only `editorMode.select(noteID:)`, which
must still run in `미리보기`, where there is no `TextEditor`.

### Runtime re-test

Debug build of the fix, driven through the accessibility API against the app's
own `AXIdentifier`s: two notes created from the menu bar, then the reported
sequence replayed and `AXFocusedUIElement` read at each step.

| Step | `AXFocusedUIElement` |
| --- | --- |
| Press tab 2 | `AXTextArea` — `노트 본문 (Markdown)` |
| Press tab 1, immediate | `AXTextArea` — `노트 본문 (Markdown)` |
| Press tab 1, +0.5 s | `AXTextArea` — `노트 본문 (Markdown)` |
| Press `미리보기` | `AXWindow` — correct: the read-only preview has no editor |
| Press `편집`, immediate | `AXTextArea` — `노트 본문 (Markdown)` |
| Press `편집`, +0.5 s | `AXTextArea` — `노트 본문 (Markdown)` |

Codex independently repeated the tab switch and preview-to-edit sequence on the
final merged build; the body remained the focused `AXTextArea` immediately and
after 0.5 s in both cases.

Rows 2 and 3 are the reported failure, which returned `focusedElementId 0`
before the fix. An intermediate build without `await Task.yield()` fixed the tab
rows but left `편집` focused on `AXOutline`, the rail list — that build is what
established the yield's necessity rather than a guess about it.

**Scope and honesty.** This exercised a single display, with the panel already
expanded and the app already active. It did not cover the first reveal from a
cold peek with another app frontmost, nor real mouse clicks — `AXPress` is not a
click. Checklist rows 3 and 18 below stay the human check for those.

**Store impact and empty-state re-test.** The runtime checks used the app's real
store, which was confirmed to contain zero notes before this review. After all
test processes were stopped, the directory containing the generated notes was
moved recoverably to
`~/.Trash/SideNote-codex-markdown-runtime-test-20260903-1538`. Codex then launched
the final build against a fresh store, confirmed `ZNOTE` contained zero rows,
invoked `노트 열기`, waited for the menu to close, and observed no SideNote
window. The final test process was stopped. A later compact-card pass restored
the original SideNote directory as recorded under “Runtime data safety” below.

## Static / structural checks — completed

| Check | How | Result |
| --- | --- | --- |
| No Dock icon; menu-bar utility | `plutil -p SideNote.app/Contents/Info.plist \| grep -i lsuielement` | `"LSUIElement" => true` |
| Notes stored in the app's own directory | `lsof` on the running app | Holds only `Application Support/SideNote/SideNote.store{,-shm,-wal}` |
| Pre-existing `default.store` left alone | `md5` and `ls -la` before and after a run | Unchanged: same md5 `cc9bde77…`, same size, same mtime |
| No network dependency at runtime | `otool -L SideNote.app/Contents/MacOS/SideNote \| grep -iE 'network\|cfnetwork\|socket'` | No network frameworks linked |
| No protected-permission APIs | `grep -rniE 'AXIsProcessTrusted\|CGRequestListenEventAccess\|CGPreflightListenEventAccess\|CGWindowListCreateImage\|IOHIDRequestAccess\|URLSession\|NSURLConnection\|Network\.' Sources/` | No matches |
| App launches and stays resident | Ran `SideNote.app/Contents/MacOS/SideNote` for 6 s | Process alive, empty stderr, no permission prompt |

`EdgeMonitor` uses only `NSEvent.addGlobalMonitorForEvents` / `addLocalMonitorForEvents`
for mouse movement and mouse-down, plus a **local**-only `keyDown` monitor for
Escape. None of these require Accessibility, Input Monitoring, or Screen
Recording. No global keyboard monitor and no `CGEventTap` is installed.

## Peek rail and Markdown change — what is proven and what is not

This round removed the full-height rail background and the rail's `+` button,
shrink-wrapped the peeking window to the tab stack, and made the note body
Markdown with a local preview. The pure parts are asserted below, along with the
runtime results and the checks that still need a physical pass.

| Behavior | Proven automatically | Runtime result / remaining check |
| --- | --- | --- |
| Peek window height | `PanelGeometryTests` asserts the peeking frame is exactly `noteCount × (tabHeight + tabSpacing)`, top-anchored at `usableFrame.maxY - inset`, and capped to the usable height. Reverting to the old full-height frame fails 3 of them | One- and two-note runtime windows were exactly 46×100 and 46×200. Overflow scrolling remains a manual check |
| Empty state | `hasPeekContent` is `false` at zero notes and `SideNoteController` dismisses instead of presenting | Passed with a fresh zero-row store: `노트 열기` left no SideNote window on screen |
| Click-through beside the tabs | Not assertable here: it is an AppKit hit-testing property of a transparent window region | Runtime bounds prove there is no SideNote window below the tab stack; a real click into the underlying app remains manual |
| Tab shape and flushness | Frames are asserted flush to `displayFrame.minX`/`maxX` for both sides | Runtime captures passed on left and right: inward corners rounded, edge corners square, transparent gaps, editor-only material |
| Reorder, selection, pin, color | Unchanged code paths, covered by `NoteStoreTests` and `PanelStateMachineTests` | Drag-to-reorder still works inside the shrink-wrapped window |
| Markdown preview | `MarkdownParserTests` covers every supported block, and `NoteEditorModeTests` covers the "always opens in `편집`" rule | Codex rendered headings, emphasis, a list, quote, inline/fenced code, rule, and link; returning to `편집` preserved the 132-byte source. Long-content scrolling and selection remain manual checks |
| New note from the editor | Button wired to the same `controller.newNote()` as the menu command | The toolbar `+` and `새 노트` both create and open a note |

No data migration was needed: `Note.body` keeps its type and contents, and the
preview only reads it. No package, no network call, and no protected-permission
API was added — the `grep` in the static checks above still returns no matches.

## Codex review findings — status

Ten defects were confirmed by independent Codex reviews. All ten are
fixed on this branch. Finding 9 is a flaw Codex reproduced at runtime in the
patch for finding 7. The rightmost column separates what this run proved from
what still needs a human or an automation client on real hardware.

| # | Defect | Fix | Evidence |
| --- | --- | --- | --- |
| 1 | `NoteStore` used `ModelConfiguration(isStoredInMemoryOnly:)` with no URL, so production notes landed in the shared `Application Support/default.store` | Explicit `ModelConfiguration(url:)` under `Application Support/SideNote/SideNote.store`; directory created on demand; `directory:` parameter keeps tests isolated and the path testable; in-memory stores report `storeURL == nil` | **Verified at runtime.** `lsof` on the running app shows only the SideNote store; the pre-existing `default.store` is byte-identical after the run. No migration and no deletion of unrelated data. 6 tests in `NoteStoreTests` |
| 2 | A borderless non-activating `NSPanel` refuses key status, so after a tab click AX reported no frontmost/main/focused window and keyboard injection failed `window_not_focused` | `KeyablePanel` overrides `canBecomeKey`/`canBecomeMain`; the editor takes focus via `.task(id: note.id)` after presentation, and the panel view carries `.id(note.id)` so switching tabs re-establishes focus. `.nonactivatingPanel` is retained, so peeking still does not activate the app | **Verified in tests and at runtime.** `PanelWindowTests` proves the AppKit mechanism. Codex then clicked a different tab in the running app: AX focused the text entry area and keyboard input was accepted and persisted without another click |
| 3 | Numeric `AppSettings` setters notified `onChange` from inside `write` before assigning the backing storage, so observers read the previous value | `persist` now clamps, assigns, writes to `UserDefaults`, then notifies — in that order | **Verified.** 4 tests in `AppSettingsTests` assert the callback sees each new clamped value and the already-persisted default |
| 4 | Selecting a note ignored `Note.isPinned`, so a note pinned before a relaunch came back unpinned, and an unpinned note inherited the previous note's pin | `PanelEvent.selectNote(id:pinned:)` carries the persisted flag; the controller passes `note.isPinned`; panel state now follows the selected note | **Verified.** 3 regression tests in `PanelStateMachineTests` plus the existing pin/unpin cases |
| 5 | The dismiss animation's completion unconditionally ordered the panel out, so a rapid present after a dismiss was hidden by the stale completion | `PresentationFence` issues a monotonic token per present/dismiss; the completion orders out only while its token is current | **Verified.** 5 tests in `PresentationFenceTests` cover the stale-token, burst, and never-reused cases |
| 6 | `ScreenEdgeResolver` rejected an entire display edge when a neighbour overlapped any part of its height, killing the exposed portion of a partially shared edge | `isEdgeExposed(at:of:in:side:)` replaces the display-wide check and is evaluated at the pointer's `y`; `triggeredScreenIndex` uses it. The display-wide API is gone — nothing needed it | **Verified.** 6 new tests in `ScreenEdgeResolverTests` cover short, tall, and vertically offset neighbours and the half-open segment boundaries |
| 7 | Only a global mouse-down monitor existed, so a click in another SideNote window such as Settings was never treated as `clickedOutside` | A local mouse-down monitor was added; both monitors route through `handleClick(at:)`, which emits `clickedOutside` only when the click misses the visible panel | **Superseded by finding 9.** The local monitor was right; classifying its clicks by screen point was not |
| 8 | `PanelGeometry` took one rectangle for both axes and the controller passed `visibleFrame`, so with a left or right Dock the trigger zone stayed on the physical edge while the rail anchored to the Dock-inset edge | `PanelGeometry` now takes the whole `ScreenSnapshot`: X comes from `displayFrame` (`NSScreen.frame`), Y and height from `usableFrame` (`NSScreen.visibleFrame`), per the spec. The ambiguous single-rectangle initialiser is gone, so the two frames cannot be mixed up | **Verified.** 8 new tests in `PanelGeometryTests` cover left-Dock and right-Dock for both panel sides, a bottom Dock, and that the rail always intersects the trigger strip. Reverting X to `visibleFrame` fails 10 of them |
| 9 | The finding-7 patch classified every local click by screen point. Codex observed overlapping panel and Settings frames and confirmed that point-only classification cannot distinguish which window AppKit delivered a click to | Local clicks are classified by window identity instead. `ClickClassifier` matches `NSEvent.windowNumber` against the panel's `NSWindow.windowNumber`, exposed by `PanelCoordinator.panelWindowNumber` and wired through the controller; only a click AppKit delivered to the panel window counts as inside. Clicks from other apps carry no window identity and keep the conservative point-based path | **Verified automatically; live interaction remains in checklist row 11.** 8 tests in `ClickClassifierTests` and 11 in `EdgeMonitorTests` cover the observed overlapping geometry. Reverting local clicks to point-only fails 10 of them |
| 10 | `MarkdownTextView.Coordinator` retained the first note's `Binding<String>` while its `NSTextView` deliberately survived tab switches. Typing after selecting another tab could therefore overwrite the previous note | `updateNSView` now refreshes the coordinator's binding before delegate callbacks, while preserving the same native text view and caret behavior | **Verified automatically and at runtime.** `MarkdownTextViewCoordinatorTests` reproduces the stale-binding path. The live test entered different markers into two tabs and SQLite retained each marker under the correct title |

## Manual acceptance checklist — still manual

These need a human at a real Mac with two displays; they cannot be asserted from
this headless run. Each row lists what to do and what to look for.

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 1 | Safari or Finder remains active while edge hover reveals the rail | **Not run** | Activate Safari, move the pointer to the configured edge, hold past the reveal delay. The rail appears; Safari stays frontmost (its menu bar and title bar stay active). |
| 2 | Both left and right settings work without relaunching | **Passed by Codex** | The live setting changed the expanded panel from the selected display's left edge to its right edge without restarting. Physical edge-hover activation is still covered by rows 1 and 4. |
| 3 | A tab click opens only its note and permits typing immediately | **Passed by Codex** | Clicking another rail tab replaced the selected note, AX focused the body editor, and immediate keyboard input was saved to the local store. |
| 4 | The panel stays on the display where it was triggered | **Not run — re-test for finding 6** | With two displays, trigger on the secondary display's outer edge. The rail and panel appear there and stay there. The shared internal edge reveals nothing, but with displays of different heights or a vertical offset the *exposed* part of that edge must still reveal the rail. |
| 5 | Space change, full-screen app, and Stage Manager leave no stranded panel | **Not run** | Reveal the rail, switch Spaces, enter a full-screen app, toggle Stage Manager. The panel must not be stranded on the old Space or stuck permanently visible. |
| 6 | No protected macOS permission prompt appears | **Not run** | On a Mac that has never run SideNote, launch it and exercise edge hover, tab clicks, and Escape. No Accessibility / Input Monitoring / Screen Recording prompt should appear, and `System Settings → Privacy & Security` should not list SideNote. |
| 7 | Relaunch preserves notes, order, colors, pin state, and settings | **Not run — re-test for findings 1 and 4** | Create three notes, reorder them, recolor one, pin one, change the side and panel width. Quit from the menu bar, relaunch, and confirm every value survived. Selecting the pinned note must come back pinned: it stays visible when the pointer leaves. |
| 8 | `로그인 시 실행` registers only after the user enables it | **Not run** | Confirm SideNote is absent from `System Settings → General → Login Items` before enabling. Enable `로그인 시 실행`; it appears. Disable it; it disappears. |
| 9 | Reduce Motion uses an immediate transition | **Not run** | `System Settings → Accessibility → Display → Reduce Motion` on, then hover the edge. The rail appears without the slide. |
| 10 | Light and dark appearance | **Not run** | Toggle `System Settings → Appearance`. The panel material, tab colors, and editor text stay legible in both. |
| 11 | Clicking in Settings hides an unpinned panel | **Not run — re-test for findings 7 and 9** | Open a note, then open `설정` **positioned so it overlaps the panel** and click inside it. The unpinned panel hides after the hide delay. Clicking inside the note editor, and clicking a rail tab, must never hide it. |
| 12 | Rapid hide-then-reveal leaves no stranded panel | **Not run — re-test for finding 5** | Move the pointer off the panel and back onto the edge within the hide delay, repeatedly. The panel must end up visible, never ordered out by the interrupted dismiss. |
| 13 | A left or right Dock does not detach the tabs from the edge | **Not run — re-test for finding 8** | Move the Dock to the left, then to the right (`System Settings → Desktop & Dock → Position on screen`). For both `표시 위치` settings the tabs must appear flush against the physical screen edge the pointer triggered, not offset by the Dock's width, and must still clear the menu bar vertically. |
| 14 | The peek shows only tabs, sized to them | **Partly passed by Codex** | One note produced a 46×100 window containing only its tab; two notes produced 46×200. There was no material slab, full-height strip, or `+` button. Overflow scrolling remains a manual check. |
| 15 | Clicks beside the tabs reach the app underneath | **Partly passed by Codex** | Window bounds ended at the tab stack, so SideNote owns no window below it. A real click into the app underneath remains a manual check. |
| 16 | Tab shape mirrors and stays flush | **Passed by Codex** | Runtime captures showed the tabs flush to the configured edge, rounded only on the inward/free end, with transparent gaps and editor-only material. Left and right placement both worked. |
| 17 | Reorder still works in the shrink-wrapped window | **Not run — new** | With three notes peeking, drag the middle tab to the top. The order must persist across a relaunch. |
| 18 | `편집` / `미리보기` behaves | **Partly passed by Codex** | The Markdown cases rendered, switching back preserved the 132-byte source, and both tab changes and preview-to-edit returned focus to the body immediately and after 0.5 s. Text selection and long-content scrolling remain manual checks. |
| 19 | New note from the card footer | **Not run — new** | With a note open, use footer `⋯` → `새 노트`. A new note is created, selected, and ready for typing, exactly as `새 노트` does. |
| 20 | The open card is compact and aligned to its tab | **Passed by Codex** | The first and second tabs opened one 285 × 300 pt card. Selecting tab 2 moved the card down exactly one 100 pt tab pitch; no full-height editor window existed. Left and right placements both passed. |
| 21 | Clicks above and below the card reach the app underneath | **Not run — new** | With a card open near the top of the screen, click well below it in Safari or Finder. That app must receive the click; SideNote owns no window there. |
| 22 | The card stays inside the screen for a low tab | **Not run — new** | With enough notes to fill the rail, open the last tab. The card must be pushed back up so its bottom stays above the Dock, keeping its full height. |
| 23 | Markdown controls insert at the caret | **Partly passed by Codex** | The live **B** control inserted `**BOLD**` at the caret and preview rendered it as bold. Selection-preserving toggle, checklist insertion, and `⌘Z` remain manual; their pure/native bridge paths are covered automatically. |
| 24 | The card height preference applies live | **Not run — new** | With a note open, change `카드 높이` in `설정`. The open card resizes without a relaunch and stays inside the usable frame. |
| 25 | Dragging the tab stack moves the whole rail | **Partly passed by Codex** | A synthetic system mouse drag moved the 32 × 300 pt rail from Quartz y `-1038` to `-788` and stored position `0.3443526170798898`; another drag moved it to `-658`. Physical drag feel and an upward pass remain manual. |
| 26 | A completed drag does not open a note | **Passed by Codex with synthetic input** | The first drag ended with only the rail window visible. A zero-travel mouse down/up on the same tab then opened exactly one 285 × 300 pt card. |
| 27 | The open card follows the rail during a drag | **Partly passed by Codex** | With the first note open, a synthetic drag moved both the rail and card by exactly 130 pt. The near-bottom clamp and physical drag feel remain manual. |
| 28 | The placement survives a relaunch | **Passed by Codex** | The isolated runtime stored `0.5234159779614325`; after terminating and relaunching, the rail returned to the same Quartz y `-658`. |
| 29 | A full tab stack cannot be dragged | **Not run — new** | Create enough notes to fill the usable height, then drag the rail. Nothing moves, and the tabs stay inside the menu bar and Dock. |
| 30 | `Option`-drag still reorders | **Not run — new** | With three notes peeking, hold `Option` and drag the middle tab to the top. The order changes, the rail does *not* move, and the new order survives a relaunch. |

## Definition of done

| Criterion | Status |
| --- | --- |
| Builds from a clean checkout | Met |
| Automated tests pass | Met — 343 discovered, 342 passed, 1 documented foreground-only skip, 0 failed |
| Manual checklist recorded with results | Recorded above; rows 2, 3, 16, 20, 26 and 28 passed, rows 14, 15, 18, 23, 25 and 27 partly passed, and rows 17, 19, 21, 22, 24, 29 and 30 remain unrun. Synthetic-input results are labelled explicitly; the remaining physical and hardware scenarios are not marked passed |
| No runtime network call | Met |
| No protected-permission request | Met by static inspection; row 6 confirms on hardware |

## Compact edge-note layout — what is proven and what is not

The full-height expanded editor was replaced with a compact card aligned to the
selected tab. The peek rail is unchanged in behavior: it still shows only the
rounded tabs, shrink-wrapped to the tab stack.

### Why two windows

A single window would have to cover the union of the tab stack and the card. The
tab stack grows to the usable height while the card stays at ~300 pt, so that
union carries a tall transparent region beside the card — and a transparent
region of an `NSPanel` still swallows every click that lands in it, which is the
exact defect the shrink-wrapped peek exists to avoid. `PanelCoordinator`
therefore owns two panels, and
`PanelCardGeometryTests.testTheTwoWindowsCoverLessThanTheirBoundingUnion`
asserts the two shrink-wrapped frames cover strictly less than that union.

Click classification follows: `ClickClassifier` now matches a local click's
`NSEvent.windowNumber` against **every** on-screen edge window, and another
app's click against every frame.

| Behavior | Proven automatically | Runtime result / remaining check |
| --- | --- | --- |
| Card size | `PanelCardGeometryTests` asserts the card is exactly the configured width and height and strictly shorter than the usable height | Passed at runtime: 285 × 300 pt on both sides |
| Card alignment to the selected tab | The card's `maxY` equals `railTopY - index × tabPitch` for every in-range tab, on both edges, and moves down exactly one tab pitch per row | Passed at runtime for tabs 1 and 2; the card moved exactly one 100 pt pitch |
| Clamping inside the visible screen | Every tab of a 60-note rail, on three screen shapes (plain, bottom Dock, left Dock) and both edges, produces a card fully inside `visibleFrame` inset by 12 pt, at full height | Checklist row 22 |
| Zero / one / many notes | `hasPeekContent` is false at zero; one note peeks at one tab and its card sits at the top tab; 200 notes still place every card beside the rail | Checklist rows 14 and 20 |
| Mirroring | Rail and card frames mirror across `PanelSide` in size, `y`, and edge distance; hidden frames are pure translations fully outside the display | Checklist rows 2, 13, 16 |
| Markdown insertions | `MarkdownEditingTests` covers all seven controls for empty and non-empty selections, multi-line selections, toggling off, and out-of-range selections; `BodyTextViewBoxTests` replays each one through a real `NSTextView` and checks the resulting caret | Bold insertion and preview passed live; remaining physical selection cases are in checklist row 23 |
| Undo | `BodyTextViewBoxTests.testInsertingIsUndoable` — this caught a real defect: setting the selection *after* `insertText` made AppKit restore an out-of-bounds selection on undo, raising `NSRangeException`. The insertion now moves the selection inside the `shouldChangeText`/`didChangeText` transaction | Checklist row 23 |
| Tab label elision | `NoteTabTitleTests` proves `tabTitle` is derived and reversible; `title` and `displayTitle` keep the whole string | Visual only |
| Click-through above and below the card | Not assertable here: it is an AppKit hit-testing property. The geometry tests prove SideNote owns no window in those regions | Checklist row 21 |
| The body editor survives a tab switch | `NoteEditorFocusTests`, now hosting `NoteCardHostView` | Checklist row 3 |

### Rendering check

`NoteCardHostView` and `RailView` were rendered offscreen at their real sizes
(285 × 300 and 32 × 300) against an **in-memory** `NoteStore`; no on-disk store
was opened and the app was never launched. The card showed the pastel ground,
the title field, Markdown source, and a one-row footer holding the `고정` pill,
all seven insertion controls, the preview toggle, and the overflow menu inside
285 pt.

That check caught one real defect: a rotated `Text` still occupies its full
horizontal width in layout, so at a 32 pt tab width the tab titles were clipped
away entirely. Titles are now upright stacked characters, which is also what the
reference does.

### Runtime data safety

The user's existing SideNote directory was confirmed to contain zero notes,
moved aside intact, and replaced with a fresh test-only store containing three
seed notes. Runtime checks covered left/right mirrored rails, the compact card,
tab alignment, independent edits after a tab switch, Markdown bold/preview, and
pin persistence. After every test process stopped, the test store was moved
recoverably to
`~/.Trash/SideNote-codex-peekom-runtime-test-20260903-1634`, the original
directory was restored byte-for-byte by moving it back, and its `ZNOTE` count
was rechecked as zero. The original `panelSide=left` setting was also restored.

Checklist rows 21, 22 and 24 remain manual runtime checks, along with the
hardware/system scenarios called out above.

## Draggable rail placement — what is proven and what is not

Added on `sidenote-rail-position-claude` from `388bf88`.

### Proven automatically

| Claim | Evidence |
| --- | --- |
| The default is still the top | `RailPositionTests.testTheDefaultIsStillTheTop`; `AppSettings.defaultRailPosition == PanelGeometry.defaultRailPosition == 0`. Every pre-existing top-anchor assertion in `PanelGeometryTests` and `PanelCardGeometryTests` still passes untouched |
| Top, middle and bottom land where they should | `testTopMiddleAndBottomLandWhereTheyShould`, `testTheRailMovesDownAsThePositionGrows` |
| The rail never leaves the usable box | `testTheRailNeverLeavesTheUsableBox` — three screen shapes × both edges × three note counts × five positions |
| A full tab stack cannot move | `testTabsThatFillTheHeightLeaveNoRoomToMove` (`railSlack == 0`, identical frames at `0` and `1`), and `testAFullScreenTallStackIsExactlyTheZeroSlackBoundary` for the boundary just short of it |
| The drag arithmetic is a fraction of the slack, clamped at both ends | `testDraggingDownIncreasesThePositionByTheFractionOfTheSlack`, `testADragPastEitherEndStopsAtTheEnd`, `testADragWithNoSlackKeepsThePositionItStartedFrom` |
| A stored placement means the same thing on another display | `testAStoredPositionStaysProportionalOnADifferentDisplay`, `testTheSameDragCoversTheSameFractionOnAnyDisplay`, `testABottomDockShrinksTheTravelWithoutChangingTheFraction` |
| A broken or out-of-range value never reaches a frame | `testAnOutOfRangeOrBrokenPositionIsClampedBeforeItReachesAFrame` (`NaN`, `∞`, `-3`, `42`), plus the `AppSettings` read/write clamps |
| Persistence and the older-defaults case | `AppSettingsTests.testValuesPersistAcrossInstances`, `testAnOlderDefaultsDomainKeepsTheRailAtTheTop` |
| The card follows the rail and stays clamped | The five `PanelCardGeometryTests` rows listed above |
| Left/right mirroring survives every placement | `testLeftAndRightStillMirrorAtEveryPosition`, `testTheHorizontalEdgeAndSizeAreUntouchedByThePosition`, `testAMovedRailDoesNotMoveTheCardSideways` |
| The reorder arithmetic lands a tab on the row the drag chose | `testTheMoveOffsetLandsTheTabOnTheRowTheDragChose` replays all 25 from/to pairs through `Array.move(fromOffsets:toOffset:)` |
| The `VStack` layout still sums to the window height | `testTheTabStackLaysOutToExactlyTheWindowHeight`, and an offscreen render of `RailView` in a real `KeyablePanel` (3 notes, 32 × 300 pt) produced a document view of exactly 300 pt — `3 × tabPitch`, so the tabs and the card cannot drift apart |

### Runtime result and remaining physical checks

An isolated, separately identified build was sent Core Graphics mouse-down,
mouse-dragged and mouse-up events on a real `KeyablePanel`. This proved the
AppKit/SwiftUI delivery path: the rail moved, a completed drag did not open a
note, a click did, an open card followed by the same delta, the normalized value
was persisted, and a relaunched process returned to the same frame. Checklist
rows 25-28 record the exact frames and values.

Physical pointer feel, an upward pass, the near-bottom card clamp, a full-height
overflow rail, and `Option`-drag reordering remain manual checks (rows 25, 27,
29 and 30). Synthetic input cannot establish how smooth a human drag feels.

### Deliberate design decisions

- **Normalized, not absolute.** The stored value is a fraction of the *free*
  room, so the rail keeps its relative placement when the display changes, when
  the Dock moves, and when the note count changes. An absolute point offset would
  put the rail off a smaller screen.
- **No queued animation during the drag.** `PanelCoordinator.reposition` sets the
  frames directly. Reusing `present` would queue a 210 ms ease-out per frame and
  lag behind the pointer. The 210 ms slide is unchanged for reveal and dismiss.
- **Screen coordinates, not `DragGesture.translation`.** The rail window moves
  under the pointer as it is dragged, taking the view's coordinate space with it,
  so the reported translation collapses back toward zero and the rail stalls.
  `RailDrag` measures against `NSEvent.mouseLocation` instead.
- **One gesture, three outcomes.** A `Button` plus a simultaneous drag would fire
  the button on mouse-up at the end of a drag, opening a note the user only meant
  to move. `RailView` uses a single `DragGesture(minimumDistance: 0)` and decides
  once, at 3 points of travel, between click / rail move / reorder.
- **Gesture trade-off.** The `List` row drag-and-drop that used to reorder tabs is
  gone, because the tabs are now the rail's own drag handle. Reordering is the
  same drag with `Option` held and snaps to the nearest row. It has no live
  drop-indicator; it applies on release. Stored note order and rail placement stay
  separate concepts — moving the rail never renumbers a note.

### Accessibility identifiers added

- `note-rail` keeps its identifier and now carries the label `노트 탭` and an
  `AXValue` of the placement as a percentage, so a runtime check can read the
  rail's position back without measuring window frames.
- `note-tab-<uuid>` is unchanged, and each tab keeps its `.isButton` /
  `.isSelected` traits and an accessibility action that selects the note, even
  though it is no longer a SwiftUI `Button`.

### Runtime data safety

The live check used a temporary build identifier
`com.sidenote.SideNote.CodexRuntime`, a separate defaults suite, and a fresh
`/tmp/sidenote-codex-data-*` SwiftData directory seeded with three test notes.
The user's already-running SideNote process stayed alive throughout, and the
user's `~/Library/Application Support/SideNote` directory was neither read nor
written. The test process, defaults domain, and temporary store were removed
afterward.

## Independent tab placement, the tab toggle, and the even card corners

Added on `sidenote-independent-tabs-claude` from `48d5beb`. Three user-visible
changes: a vertical drag moves only the pressed tab, clicking an open tab again
closes just its card, and the card is rounded evenly on all four corners.

### Proven automatically

| Claim | Evidence |
| --- | --- |
| A tab's frame depends on its own position and nothing else — dragging one tab cannot shift another | `TabPositionTests.testOneTabsFrameDependsOnNothingButItsOwnPosition` (four note counts × three positions), and `AppSettingsTests.testStoringOneTabsPositionLeavesEveryOtherAlone` |
| A tab's travel no longer shrinks as notes are added | `testTheTravelIsTheSameNoMatterHowManyNotesExist` |
| Top, middle and bottom land where they should, and a tab never leaves the usable box | `testTopMiddleAndBottomLandWhereTheyShould`, `testATabMovesDownAsItsPositionGrows`, `testATabNeverLeavesTheUsableBox` (three screen shapes × both edges × five positions) |
| The drag arithmetic is a fraction of the slack, clamped at both ends, and degrades to zero with no room | `testDraggingDownIncreasesThePositionByTheFractionOfTheSlack`, `testADragPastEitherEndStopsAtTheEnd`, `testADragWithNoSlackKeepsThePositionItStartedFrom`, `testAScreenTooShortForOneTabLeavesNoRoomToMove` |
| A broken or out-of-range value never reaches a frame | `testAnOutOfRangeOrBrokenPositionIsClampedBeforeItReachesAFrame`, `testABrokenDragDistanceCannotStrandATab`, `testResolutionCannotBeBrokenByAJunkPosition`, plus the `AppSettings` read/write clamps |
| A stored placement means the same thing on another display | `testAStoredPositionStaysProportionalOnADifferentDisplay`, `testTheSameDragCoversTheSameFractionOnAnyDisplay`, `testABottomDockShrinksTheTravelWithoutChangingTheFraction` |
| Existing notes get deterministic, legacy-compatible starting positions | `testTheDefaultLayoutReproducesTheOldRailExactly` recomputes the old `railTopY - index * tabPitch` from first principles for three screen shapes × three rail anchors × four rows and asserts the new frames land on it. `PanelGeometryTests.testTheDefaultLayoutIsTheOldStackedRail` pins the same thing as one-pitch spacing from a top anchor |
| The fallback is deterministic and index-clamped | `testTheDefaultLayoutIsDeterministic`, `testAnOutOfRangeIndexIsClampedToTheNotesThatExist`, `testASingleNoteInheritsTheRailPlacementItself` |
| Past the point the old rail scrolled, tabs spread instead of piling up unreachably | `testMoreNotesThanFitSpreadOverTheWholeTravel`, `PanelGeometryTests.testMoreNotesThanFitSpreadInsteadOfPilingUp`, `testEveryDefaultTabStaysInsideTheUsableBox` |
| A dropped tab stays reachable where room permits, and only the dropped tab moves | `testADropDirectlyOnAnotherTabIsNudgedClearOfIt` (asserts the resulting frames are at least `minimumTabExposure` apart), `testANearMissIsNudgedToTheNearestFreeSideNotAcrossTheStack`, `testADropBetweenTwoTightNeighboursFindsRoomBeyondThem`, `testAResolvedDropStaysInsideTheUsableBox`, `testResolutionIsDeterministicAndSymmetricalOnATie` |
| A drop on free room is honoured exactly, and so is one on a packed edge | `testADropOnEmptyRoomStaysExactlyWhereItLanded`, `testADropOnACompletelyFullEdgeIsLeftWhereItLanded` |
| The card follows only its own tab | `PanelCardGeometryTests.testTheCardLandsOnItsTabAtEveryPlacement`, `testTheCardIgnoresEveryTabButTheSelectedOne`, plus the four pre-existing clamp/mirror rows |
| Placements persist, survive a relaunch, and are pruned with the note | `AppSettingsTests.testATabPositionSurvivesARelaunch`, `testDeletingANotesPositionForgetsOnlyThatNote`, `testForgettingAPositionThatWasNeverStoredWritesNothing` |
| Legacy positions remain stable when notes change | `SideNoteControllerTabPlacementTests` creates, deletes, and reorders notes from a nonzero legacy rail anchor and proves every unaffected tab keeps its exact pre-operation position |
| The card uses one radius on all four corners | `NoteCardShapeTests.testCardUsesOneRadiusOnAllFourCorners` pins the card to a uniform `RoundedRectangle` with `PanelGeometry.cornerRadius` on both axes |
| Storage is migration-safe | `testAnOlderDefaultsDomainHasNoTabPositions` proves the settings reader accepts an absent key and keeps the old `railPosition`; controller startup then materializes each fallback position in `UserDefaults` without changing the SwiftData schema or note records. `testABrokenStoredEntryIsDroppedWithoutLosingTheRest` drops a non-numeric, a `NaN`, a non-UUID key and an out-of-range value without losing the good entry |
| Clicking the open tab closes only its card and reopens it | `PanelStateMachineTests.testClickingTheOpenTabAgainClosesOnlyTheCard` (asserts `.present(expanded: false)`, not `.dismiss`), `testClickingTheClosedTabAThirdTimeOpensItAgain` |
| The toggle works from `pinned` without corrupting the persisted pin | `testClickingAPinnedTabClosesTheCardAndReopensItStillPinned`. The machine has no path that writes `Note.isPinned`; only `SideNoteController.togglePin()` calls `NoteStore.setPinned` |
| Clicking a different tab still switches the one card | `testClickingADifferentTabSwitchesTheOneCardInsteadOfClosingIt`, `testClickingADifferentTabWhilePinnedFollowsThatNotesOwnPin`, `testOnlyOneNoteIsEverSelected` |
| The menu-bar command opens rather than toggles | `testTheMenuCommandOpensAnAlreadyOpenNoteInsteadOfClosingIt` — the menu dispatches `.selectNote`, the tab dispatches `.toggleNote` |
| A closed card still hides on the ordinary delay | `testAClosedCardStillHidesAfterThePointerLeaves` |
| Every window is still shrink-wrapped | `PanelGeometryTests.testATabWindowIsExactlyOneTab` (`railWidth` × `tabHeight`, four note counts × both edges), and `PanelCardGeometryTests.testTheShrinkWrappedWindowsCoverLessThanTheirBoundingUnion` now sums all twelve tab windows plus the card against their bounding union |
| Hiding a tab from wherever it sits is a pure horizontal translation | `testOffEdgeMovesOnlyTheHorizontalOrigin`, `testHiddenAndVisibleTabsShareSizeSoTheSlideIsPureTranslation` |

### Deliberate design decisions

- **One `NSPanel` per tab, not a full-height rail.** Independent placement means
  the tabs no longer form a contiguous block, so any single window holding them
  would have to span from the topmost to the bottommost tab. The transparent room
  between them would swallow every click meant for the app underneath — exactly
  the regression the shrink-wrapped peek exists to prevent. Each tab is therefore
  a `railWidth` × `tabHeight` panel of its own, and the card is a further one.
  With no notes there are no windows at all.
- **Placements live in `UserDefaults`, not in the note.** A new SwiftData field
  would mean migrating the user's on-disk `SideNote.store`; a `tabPositions`
  dictionary keyed by note id avoids that schema change. An older defaults
  domain starts with no key, renders the legacy layout, then records those
  positions individually so later note-count changes cannot shift them. Entries
  are validated one at a time so a hand-edited domain cannot strand a tab off
  screen and one bad entry cannot discard the rest.
- **`railPosition` is kept and still read.** It is no longer written by anything,
  but it anchors the fallback layout, so a user who had already dragged the whole
  rail down finds their tabs exactly where they left them rather than back at the
  top. Preserving the setting was cheaper than discarding it.
- **The fallback spreads past the point the old rail scrolled.** Separate windows
  cannot scroll. Clamping instead would pile every overflowing tab at position
  `1`, stacked exactly on top of each other where none of them can be clicked.
  The even spread keeps them all reachable and is still deterministic.
- **Drop resolution runs at drop, not per frame.** Nudging during the drag would
  fight the pointer. `resolvedTabPosition` is a pure function of the drop and the
  other tabs' positions, so it is unit-testable without a window, and it moves
  only the tab that was dropped. It is an O(tabs²) scan, marked as such.
- **The toggle is a distinct event.** `PanelStateMachine` has both `.selectNote`
  (always opens) and `.toggleNote` (opens, or closes just the card). Making
  `.selectNote` itself a toggle would have made the menu-bar `노트 열기` command
  close a note the user asked to open.
- **Closing the card does not write the pin.** The transition sets the panel to
  `.peeking` and touches nothing on the note, so the stored `isPinned` flag is
  the same before and after and the next click restores `.pinned`.
- **One gesture, three outcomes — unchanged.** `TabDrag` still decides once, at
  3 points of travel, between click / move / `Option`-reorder, and still measures
  against `NSEvent.mouseLocation` because the tab window moves under the pointer
  and `DragGesture.translation` would collapse toward zero.
- **Known consequence: the gaps between separated tabs are real screen.** Moving
  the pointer from one tab to another that is not adjacent now crosses screen
  that belongs to the app underneath, so `EdgeMonitor` reports the pointer as
  having left and arms the hide. That is the same 400 ms delayed hide that
  re-entry cancels, so an ordinary move between tabs is unaffected; a slow one
  across a wide gap can hide the tabs. Closing that gap would mean a window
  covering it, which is the exact structure this change exists to avoid, so the
  delay is the trade rather than a defect. Manual check 4 below covers it.

### Accessibility identifiers

- `note-tab-<uuid>` is unchanged and keeps its label, `.isButton` /
  `.isSelected` traits, and an accessibility action — which now toggles rather
  than only opens.
- Each tab now carries its **own** `AXValue`: its placement as a percentage. The
  old single `note-rail` element and its value are gone with the rail window, so
  a runtime check reads each tab's placement individually.
- `note-card`, `note-title-field`, `note-pin-button`, `note-mode-toggle`,
  `note-md-*`, `note-more-menu`, `note-new-button`, `note-color-menu` and
  `note-delete-button` are unchanged.

### Independent runtime integration — completed where the locked desktop allowed

Codex launched a separately identified Debug build with three seeded notes and
observed its real status-level `NSPanel` windows through Window Server. The test
controller ran a timed sequence because the Mac was at `loginwindow`: physical
mouse events were correctly intercepted by the lock screen, which was not
bypassed.

| Phase | Observed Window Server frames |
| --- | --- |
| Initial peek | Three independent tab windows: `y = 45, 145, 245`, each `32 × 94` |
| Move the first tab | That tab moved to `y = 336`; the other two remained exactly `145, 245` |
| Open | One `285 × 300` card appeared at `y = 336`, aligned with the selected tab |
| Toggle closed | The card window disappeared; the same three tab windows remained |
| Toggle reopened | The one card window returned at `y = 336` |
| Move the selected tab | Its tab and card both moved `336 → 502`; the other tabs remained `145, 245` |
| Relaunch | The three tabs returned at `y = 145, 245, 502`, proving the drop persisted |

The remaining hands-on checks are the physical pointer feel, a real click/drag
through the SwiftUI gesture, gap click-through, overlap exposure, `Option`-drag,
and visual pixel inspection of the corners on both sides. The behavior behind
the first two is covered by `TabDrag`/state-machine tests and the live window
sequence; the corner rule is additionally pinned to one uniform
`RoundedRectangle` by `NoteCardShapeTests`.

### Runtime data safety

The runtime build used bundle id `com.sidenote.SideNote.CodexRuntime`, a unique
temporary `UserDefaults` suite, and a fresh `/tmp/sidenote-runtime-script-store-*`
SwiftData directory. It never used the production defaults domain or
`~/Library/Application Support/SideNote`. After the persistence relaunch, Codex
stopped only the exact test pid, deleted the isolated defaults domain, and moved
the temporary store and log to Trash.

## Preview checklists and the per-note resizable card

Added on `sidenote-checklists-resize-claude` from `e0e0ed3`. Two user-visible
changes: a task item's checkbox in `미리보기` is now a real control, and the open
card has a corner grip that resizes it, per note.

Claude did not launch the app on its implementation branch. Codex then reviewed
the complete diff and ran an isolated runtime pass with bundle id
`com.sidenote.SideNote.CodexRuntime.Sept04`, a dedicated defaults suite, and a
temporary SwiftData directory. The user's real defaults domain and
`~/Library/Application Support/SideNote` were never opened. After the pass,
Codex stopped the exact test process, deleted both temporary defaults domains,
and moved the build and stores recoverably to
`~/.Trash/sidenote-codex-runtime-20260904-1455`.

### Proven automatically

| Claim | Evidence |
| --- | --- |
| A `- [ ]` / `- [x]` unordered item parses as a task item, in both states and under all three list markers | `MarkdownChecklistTests.testAnUnorderedItemWithABoxIsATaskItem`, `testAnUppercaseBoxAlsoReadsAsChecked`, `testEveryUnorderedMarkerCanCarryABox` |
| An ordinary bullet, an ordered item, and text that only looks like a box stay noninteractive | `testAnOrdinaryBulletCarriesNoCheckbox`, `testAnOrderedItemIsNeverATaskItem`, `testTextThatOnlyLooksLikeABoxIsNotOne` (`- [z]`, `- []`, `- [ x]`, `- [ ]no`, `- x[ ]`), `testAListMayMixTaskItemsAndPlainBullets` |
| The empty item the footer's `체크리스트` control writes is still a task item | `testAnEmptyTaskItemIsStillATaskItem` |
| Every recorded offset really is the character between the brackets, under indentation, multibyte text, and CRLF | `testEveryOffsetPointsAtTheCharacterBetweenTheBrackets`, `testOffsetsSurviveMultibyteTextEarlierInTheNote`, `testCRLFDoesNotSkewTheOffsets`, `testSplitLinesAgreesWithTheOffsetsItReports` |
| A toggle rewrites exactly one character and leaves the rest of the source identical | `testTogglingFlipsOnlyTheOneMarker`, `testTogglingLeavesEveryOtherCharacterAlone` — asserts the whole string, including the item's indentation, its extra spacing, and its inline markers, and that the length is unchanged |
| Two identically worded items toggle independently | `testTwoIdenticalItemsToggleIndependently` |
| A toggle is its own inverse, and the parse follows it | `testTogglingIsItsOwnInverse`, `testTheParsedStateFollowsTheToggle` |
| A stale or junk offset writes nothing rather than corrupting the note | `testAStaleOrJunkOffsetWritesNothing` (out of range, off either end, plain text, an ordinary prose `[ ]`, and an ordinary-list `[ ]` at a valid index), `testAnEmptyBoxSlotIsRefusedRatherThanGuessed` |
| The resize grip's direction, on both edges | `CardResizeTests.testOnTheRightEdgeDraggingInwardWidensTheCard`, `testOnTheLeftEdgeDraggingInwardWidensTheCard`, `testDraggingDownHeightensTheCardOnBothEdges`, `testTheTwoEdgesAreExactMirrorsOfEachOther` (81 delta pairs), `testAStationaryDragChangesNothing` |
| The size is clamped to the settings ranges and then to the display | `testTheSettingsRangesAreTheOuterLimits`, `testTheScreenCapsTheCardBelowTheSettingsMaximum`, `testADisplayTooSmallForTheMinimumCardCollapsesRatherThanInverts` — the last one exists because an inverted `lower...upper` traps at runtime |
| A broken drag distance cannot produce an invalid size | `testABrokenDragDistanceCannotProduceAnInvalidSize` (`NaN`, `±∞`) |
| A resized card keeps its screen edge and its tab alignment, and stays in the usable frame | `testResizingKeepsTheCardOnItsEdgeAndOnItsTab`, `testAResizedCardStillStaysInsideTheUsableFrame` (two screen shapes × both edges × three tab placements) |
| A note that was never resized opens at the global setting - which is every note written before this change | `AppSettingsCardSizeTests.testANoteThatWasNeverResizedUsesTheGlobalSetting`, `testAnOlderDefaultsDomainHasNoCardSizes`, `SideNoteControllerCardSizeTests.testAnUnresizedNoteOpensAtTheGlobalSize` |
| A resized note keeps its own size, and only that note | `testAResizedNoteKeepsItsOwnSize`, `testSelectingAnotherNoteSwitchesToItsOwnSize`, `testTheGeometryUsedToPlaceTheCardCarriesTheSelectedNotesSize` |
| Sizes survive a relaunch and are validated on the way in and out | `testACardSizeSurvivesARelaunch`, `testASizeIsClampedIntoRangeOnTheWayIn`, `testAnOutOfRangeOrBrokenStoredEntryIsRepairedOnRead` (a 5000 pt width, a `NaN` height, and a non-UUID key, without losing the good entry) |
| A drag writes once, at the end, and shows the new size live in between | `SideNoteControllerCardSizeTests.testADragShowsTheNewSizeLiveAndWritesNothingUntilItEnds`, `AppSettingsCardSizeTests.testStoringASizeNotifiesObserversOnceWithTheStoredValue` |
| An in-flight resize does not follow the selection to another note | `testALiveSizeDoesNotFollowTheSelectionToAnotherNote` |
| Deleting a note forgets its size, and only its own | `testDeletingANoteForgetsItsCardSize`, `AppSettingsCardSizeTests.testForgettingASizeForgetsOnlyThatNote`, `testForgettingASizeThatWasNeverStoredWritesNothing` |
| No SwiftData schema change | `Note` is untouched on this branch; `git diff e0e0ed3 -- Sources/SideNote/Note.swift` is empty, and `NoteStoreTests` (17) still passes unchanged |

### Deliberate design decisions

- **A checkbox is identified by its source offset, not by its text or its
  ordinal.** Two items reading `- [ ] call back` are indistinguishable by either
  of those, and the whole point of the feature is that ticking one ticks one. The
  parser therefore records the character offset of the single character between
  the brackets, and the toggle rewrites exactly that character.
- **The toggle refuses a stale offset.** The preview renders from a parse of the
  body, and the body can change underneath it. `MarkdownChecklist.toggled`
  re-parses the current source and returns `nil` unless the offset still belongs
  to an actual task item. Merely landing between an unrelated `[ ]`, even in an
  ordinary list, is not enough to permit a write.
- **Only the box is a control.** The item's text stays inside the preview's
  `textSelection(.enabled)` region, so selecting the words never toggles
  anything. It also keeps the preview honestly read-only everywhere else.
- **Lines are split on `Character.isNewline`, not `CharacterSet.newlines`.** The
  old split counted the two halves of a CRLF as two breaks, which would have put
  every offset after a pasted Windows line one character out. Swift already
  treats `\r\n` as a single `Character`, and the offsets are character offsets,
  so the pair now costs exactly one on both sides of the toggle. This also fixes
  a pre-existing cosmetic bug where a CRLF note rendered every line as its own
  paragraph.
- **Sizes live in `UserDefaults`, not in `Note`.** Adding a field to the model
  would mean migrating the user's on-disk `SideNote.store`. Two dictionaries
  keyed by note id - `cardWidths` and `cardHeights` - avoid that entirely, reuse
  the validated reader `tabPositions` already needed, and let a note with no
  entry fall back per dimension to the global setting. That fallback is what
  makes the change invisible to every existing note.
- **The grip is at the lower inward corner because that is the only free
  corner.** The card's outer edge is nailed to the physical screen edge and its
  top is nailed to the selected tab. Putting the grip anywhere else would imply
  moving an edge the layout does not own.
- **Screen coordinates, not `DragGesture.translation`.** The card resizes under
  the pointer and takes the view's coordinate space with it, so the reported
  translation collapses back toward zero - the same failure `TabDrag` already
  documents. `CardResizeDrag` measures against `NSEvent.mouseLocation`; the
  first SwiftUI translation is used once to reconstruct the true press point so
  a coalesced first movement is not lost.
- **No queued animation during the resize.** `PanelCoordinator.reposition` sets
  the frame directly, as it already does for a tab drag; `present` would queue a
  210 ms ease-out per frame.
- **One write per drop.** `commitCardSize` is the only thing that touches
  `UserDefaults`, so a drag does not write sixty times a second, and
  `setCardSize` writes both dimensions and notifies observers once.
- **The footer is inset on the grip's side.** The grip is an overlay at the
  card's corner and would otherwise sit on top of the `고정` pill on one edge and
  the `⋯` menu on the other, eating their clicks. Leaving the corner empty was
  cheaper and more honest than reordering the footer per side.
- **No new window.** The grip lives inside the existing card window, so the
  shrink-wrapped click-through the peek exists to protect is untouched.
- **Dismiss from the frame that is really on screen.** The state machine clears
  the selection before the slide-out effect. A newly constructed geometry may
  therefore contain the global fallback size instead of the closing note's
  custom size. `PanelCoordinator` now applies `offEdge` to the card's current
  frame, preventing a size jump while it closes.

### Accessibility identifiers added

- `note-card-resize-grip` — the corner grip, an adjustable element labelled
  `카드 크기 조절` whose `AXValue` is the current size (`420 × 480`) and whose
  increment/decrement actions resize the card in 20 pt steps through the same
  clamped arithmetic as the drag. A runtime check can read a card's size back
  without measuring window frames.
- `note-preview-checkbox-<offset>` — one per task item in `미리보기`, labelled
  with the item's text, valued `완료` / `미완료`, and carrying `.isSelected` when
  checked. The offset in the identifier is the source offset the click toggles.
- Every pre-existing identifier is unchanged.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 31 | A preview checkbox is clickable and ticks at once | **Passed by Codex** | In the isolated live card, switching to `미리보기` exposed two real checkbox buttons. Clicking the first changed its AX value from `미완료` to `완료` and selected state immediately. |
| 32 | Ticking preserves the source exactly | **Not run — new** | Write an indented, oddly spaced item such as `  *   [ ]   spaced   **out**`. Tick it, return to `편집`, and confirm only the box character changed. |
| 33 | Two identical items tick independently | **Passed by Codex** | Two rows both read `같은 할 일`. Clicking the first selected only its button; the second remained `미완료`, and SQLite contained `- [x]` only on the first row. |
| 34 | Ordinary lists stay noninteractive | **Partly passed by Codex** | The live `일반 문장 [ ]` stayed plain text with no button. Ordinary unordered and ordered list variants remain covered automatically, not clicked at runtime. |
| 35 | Selecting preview text does not tick anything | **Not run — new** | Drag across a checklist item's words in `미리보기`. The text selects; the box does not change. |
| 36 | Ticking autosaves across a relaunch | **Passed by Codex** | The temporary store held only the first changed marker; after terminating and relaunching, the editor reopened with `- [x]` on that row. |
| 37 | The corner grip resizes the card smoothly | **Partly passed by Codex** | The real adjustable grip resized the actual right-edge panel from 360 × 360 to 380 × 380 and moved its x origin inward by 20 pt while preserving its outer edge. Physical pointer feel remains a human check; the synthetic drag provider coalesced its input and cannot prove smoothness. |
| 38 | The grip mirrors with `표시 위치` | **Not run — new** | Switch to `왼쪽`. The grip must move to the card's bottom-right, and dragging *right* must widen the card. |
| 39 | A resize keeps the card on its edge and on its tab | **Passed on the right edge by Codex** | The live 20 pt growth changed the panel from x 2496 / width 360 to x 2476 / width 380 while its top stayed within one captured pixel, preserving the same outer maxX. Left-edge behavior remains covered automatically. |
| 40 | A resize clamps to the screen | **Not run — new** | Drag the grip far past the opposite edge and far below the Dock. The card must stop at the usable area rather than growing off screen. |
| 41 | Each note remembers its own size | **Not run — new** | Resize note 1, then click note 2's tab. Note 2 opens at its own size; clicking back returns note 1 to the size you gave it. |
| 42 | Sizes survive a relaunch | **Partly passed by Codex** | The adjusted first-note size was written as 380 × 380 in the isolated defaults suite and the relaunched panel retained that frame. Two-note switching remains a physical runtime check. |
| 43 | A never-resized note is unchanged by the upgrade | **Not run — new** | With settings from an older build, open a note that has never been resized. It must open at the `카드 너비` × `카드 높이` from `설정`, exactly as before. |
| 44 | Deleting a note forgets its size | **Not run — new** | Resize a note, delete it, create a new one. The new note opens at the global size, not the deleted note's. |
| 45 | The grip does not eat footer clicks | **Not run — new** | On both edges, click the `고정` pill and the `⋯` menu. Both must respond; the grip's corner is inset clear of them. |
| 46 | Clicks still pass through beside the card | **Not run — new** | After resizing, click above and below the card into Safari or Finder. SideNote must own no window there - no window was added by this change. |
| 47 | VoiceOver can resize the card | **AX action passed; speech not run** | The real grip exposed increment/decrement and an AX increment grew both dimensions by 20 pt through the same controller path, with the new value persisted. VoiceOver navigation and spoken announcement remain manual. |

## Always-editable live Markdown body

Added on `sidenote-live-markdown-claude` from `e2343f8`. One user-visible change,
and it removes a feature rather than adding one: the `편집` / `미리보기` split is
gone. There is now a single body that is **always editable and always styled** -
Markdown is rendered as display attributes on the very characters the user types.

The screenshot that prompted this showed the separate rendered preview, where
only a checkbox could be changed; the complaint was that Markdown made the note
uneditable. The fix is not a better preview, it is no preview.

Claude did not launch the app on its implementation branch. Codex then ran an
independent UI pass from a temporary copy with bundle id
`com.sidenote.SideNote.CodexLiveRuntime.Sept04`, a dedicated defaults suite, and
an in-memory SwiftData store. The installed app, the standard defaults domain,
and `~/Library/Application Support/SideNote` were not used by that pass. The
temporary process was stopped, its dedicated defaults domain was deleted, and
the source/build folders were moved recoverably to
`~/.Trash/SideNote-live-runtime-20260904-1558-{source,derived}`.

### What actually changed

| Removed | Replaced by |
| --- | --- |
| `NotePreviewView.swift` — the read-only preview, its SwiftUI blocks, its checkbox buttons, and `NoteEditorMode` / `NoteEditorModeState` | Nothing. There is one body. |
| `MarkdownParser` — block parsing into `MarkdownBlock` / `MarkdownListItem` / `MarkdownCheckbox` | `MarkdownStyler` — the same source, scanned into `[MarkdownStyleSpan]` over that source |
| The footer's `eye`/`pencil` toggle (`note-mode-toggle`), and the `.disabled` on every insertion button | The insertion buttons, always enabled |
| `note-preview-checkbox-<offset>` buttons | The `[ ]` run in the body itself, hit-tested by glyph |
| Character offsets in `MarkdownCheckbox` | UTF-16 offsets in `MarkdownTaskMarker`, the unit `NSTextView` speaks |

### Proven automatically

| Claim | Evidence |
| --- | --- |
| Every supported construct produces the spans it should, at the ranges it should | `MarkdownStyleTests` — headings 1–6 including the bare `#` and the `#hashtag` / seven-hash non-cases, rules in all five spellings, quotes with and without a space, all three unordered markers, ordered markers with `.` and `)`, task boxes, bold, italic, inline code, links, and fenced blocks |
| Styling never rewrites the source | `testStylingNeverRewritesTheSource`, `testTheScanIsDeterministic`, `LiveMarkdownTextViewTests.testStylingNeverChangesTheCharacters` (restyled twice, compared verbatim) |
| Overlap and precedence resolve one way, deterministically | `testARuleWinsOverAListMarker`, `testARuleWinsOverEmptyEmphasis`, `testCodeSuppressesEmphasisInsideIt`, `testEmphasisNestsInsideEmphasis`, `testALinkLabelStillStylesItsOwnMarkup`, `testEmphasisAtLineStartIsNotAListMarker`, `testInlineMarkupInsideAHeadingStillStyles`, `testMarkupInsideAFenceIsNotStyled` |
| Spans arrive outermost-first, which is the contract the applier layers on | `testSpansArriveOutermostFirstInDocumentOrder` |
| Malformed syntax styles nothing rather than swallowing the line | `testUnclosedMarkupIsLeftAlone` (`**bold`, `*it`, `` `code ``, `[label`, `[label](`, `[label]x(y)`, `__x`), `testEmptyEmphasisIsNotEmphasis`, `testAStrayBracketDoesNotSwallowTheRestOfTheLine`, `testAnUnterminatedFenceRunsToTheEnd`, `testATildeFenceIsNotClosedByBackticks` |
| `_` does not emphasize inside a word | `testUnderscoresInsideAWordDoNotEmphasize` (`snake_case_name`, `a_b_c`), `testUnderscoreEmphasisWorksAtWordBoundaries` |
| Every emitted range addresses whole composed characters, under emoji and CRLF | `testAStyledSpanAlwaysAddressesRealCharacters` — asserts `rangeOfComposedCharacterSequences` returns each span's own range |
| UTF-16 offsets survive multibyte text and CRLF | `testOffsetsSurviveMultibyteTextEarlierInTheNote` (a `🗒️` puts the marker at 17, three units past a `Character` count), `testCRLFDoesNotSkewTheOffsets` (3 and 14, not 13) |
| Attributes actually land, and compose | `LiveMarkdownTextViewTests.testAHeadingIsBiggerAndBold`, `testTheHashItselfKeepsTheHeadingSizeButIsDimmed`, `testBoldAndItalicLandOnTheirOwnRuns`, `testCodeIsMonospacedAndKeepsAnEnclosingBoldWeight`, `testATaskMarkerIsGivenItsOwnPlate`, `testAFencedBlockIsMonospacedThroughout` |
| Style is *removed* again once the syntax is deleted | `testStyleIsRemovedWhenTheSyntaxIsDeleted` — deletes `# `, restyles, and asserts base size, no traits, and no background |
| Restyling preserves the selection and the caret | `testRestylingKeepsTheSelection`, `testRestylingKeepsTheCaret` |
| Restyling occupies no step of ⌘Z | `testRestylingRegistersNoUndoAction` |
| Typing after a heading is not itself a heading | `testTypingAttributesGoBackToPlainAfterAHeading` |
| A Hangul composition is never rewritten mid-flight | `testRestylingIsSkippedWhileAnInputMethodIsComposing` — sets marked text, restyles, and asserts the attributed string is untouched |
| The card's ink carries through the whole document | `testTheInkColourFollowsTheCardsPalette` |
| Only the three marker characters are a click target | `MarkdownChecklistTests.testOnlyTheThreeMarkerCharactersAreAClickTarget` — every index of `- [ ] buy milk` checked, and only 2–4 hit |
| Every index inside a box finds that box, and duplicates find their own | `testAClickAnywhereOnTheBoxFindsTheSameMarker`, `testAClickOnADuplicateItemFindsItsOwnMarker`, `testAClickedMarkerIsAlwaysToggleable` (Korean text, CRLF, and all three list markers) |
| A toggle still rewrites exactly one character and nothing else | `testTogglingFlipsOnlyTheOneMarker`, `testTheEditIsOneCharacterWide`, `testTogglingLeavesEveryOtherCharacterAlone`, `testTogglingIsItsOwnInverse`, `testTwoIdenticalItemsToggleIndependently`, `testTogglingSurvivesMultibyteTextEarlierInTheNote`, `testTogglingSurvivesCRLFSource` |
| A stale or junk offset writes nothing | `testAStaleOrJunkOffsetWritesNothing` — now including an offset that has since moved inside a fenced code block |
| In the live view a toggle is undoable and autosaves exactly once | `LiveMarkdownTextViewTests.testAToggleIsUndoable`, `testAToggleAutosavesOnceThroughTheOrdinaryTextChangePath` (asserts one delegate notification, not two and not zero), `testAToggleIsRefusedOnAReadOnlyView`, `testAStaleMarkerOffsetWritesNothingInTheLiveView` |
| The editor still follows the newly selected note's binding after a tab switch | `MarkdownTextViewCoordinatorTests` (unchanged), `NoteEditorFocusTests` (unchanged — one text view survives the switch) |
| The footer's insertions are unchanged | `MarkdownEditingTests` 20 and `BodyTextViewBoxTests` 7, both unchanged apart from one comment |
| No SwiftData schema change | `git diff e2343f8 -- Sources/SideNote/Note.swift` is empty; `NoteStoreTests` (17) passes unchanged |

### Deliberate design decisions

- **Display attributes over the real source, not WYSIWYG.** The alternative -
  hiding the `#` and the `**` when the caret is elsewhere - is what makes live
  Markdown editors fragile: it breaks the one-to-one map between the glyphs on
  screen and the characters in the file, and every caret, selection, and offset
  bug follows from that. Here the markers stay, dimmed to 32% ink. Headings do
  change font *size*, which changes layout but not the character-to-index map.
- **UTF-16 everywhere, including in the pure model.** The previous checkbox
  offsets were `Character` offsets, which differ from the text view's own unit
  for exactly the inputs this app has to survive: emoji and CRLF. Converting at
  the AppKit boundary would have been one more place to be off by one. The span
  model is UTF-16, so the bridge converts nothing. This is a real API change:
  `MarkdownChecklist.toggled` now takes a UTF-16 offset.
- **One Markdown engine, not two.** `MarkdownParser` existed to feed the preview.
  With the preview gone it would have survived only as the staleness check inside
  `MarkdownChecklist`, i.e. a second, differently-shaped Markdown scanner kept
  alive for one guard. It was deleted and the guard now re-derives markers from
  `MarkdownStyler`, so there is one definition of what a task item is.
- **The restyle is attribute-only, and that is what makes it safe.**
  `NSTextStorage` attribute edits post no `NSText.didChangeNotification` and
  register no undo action, so styling cannot loop back into a model write and
  cannot push a user edit out of ⌘Z. Both are asserted rather than assumed.
- **Restyling is skipped while an input method is composing.** A Hangul
  composition lives in the text as marked text with its own underline attributes;
  `setAttributes` over it cancels the composition. `hasMarkedText()` guards the
  whole restyle, and the commit posts another change, which is where the styling
  lands.
- **Typing attributes are reset to plain on every restyle.** Otherwise the caret
  left at the end of a heading inherits the heading font and the next keystroke
  is typed 20 pt.
- **The whole document is restyled on every change.** A note body is a few
  kilobytes; an incremental paragraph-range restyle is real complexity for no
  measured gain. Marked `ponytail:` in the source with the upgrade path.
- **Only a single click toggles, and only on the box.** Multi-clicks fall through
  to `super`, so double-click-to-select still works on the marker, and the rest
  of the line has no click behavior at all - it is ordinary editable text.
- **A click must land on the glyph, not near it.** `glyphIndex(for:in:)` returns
  the *nearest* glyph, so a click in the empty space to the right of `- [ ] x`
  would otherwise toggle the box. The glyph's own bounding rect has to contain
  the point.
- **The toggle goes through `shouldChangeText` / `didChangeText`, not a storage
  swap.** That is what makes it undoable and what routes it through exactly the
  same autosave as typing - one write, not a separate model path as the preview
  had.
- **The link colour is an underline, not `NSAttributedString.Key.link`.** The
  `link` attribute makes AppKit treat the run as a button and take the click,
  which is precisely what an always-editable body must not do.
- **Not done:** paragraph-level layout (heading spacing, list hanging indents).
  It changes no character mapping and would look better, but it is a second
  category of attribute with its own AppKit quirks; add it if the body reads
  cramped in use.

### Accessibility identifiers

- `note-body-editor` — unchanged, now the *only* body element. Its AX label is
  still `노트 본문 (Markdown)`.
- `note-mode-toggle` and `note-preview-checkbox-<offset>` are **gone**, with the
  controls they named. Rows 31, 33, 34, 35, and 36 of the checklist above, and
  row 18, were written against those identifiers and are superseded by rows 48–56
  below. Every other pre-existing identifier is unchanged.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 48 | The body is editable and styled at the same time | **Passed by Codex** | The already-styled body was the focused AX text area. Typing `## 즉시 편집됨` appended the source, and the captured frame immediately showed a larger heading with dimmed hashes while the caret remained in the same editor. |
| 49 | Every construct reads clearly | **Passed by Codex** | The isolated live card visibly distinguished a heading, `**bold**`, `*italic*`, `` `code` ``, `[label](url)`, `- item`, `1. item`, `- [ ] task`, `> quote`, a fenced block, and `---`. Syntax remained visible and dimmed. |
| 50 | The caret lands where it looks like it lands | **Not run — new** | Click in the middle of a heading and in the middle of a `**bold**` word. The caret must sit between the characters you clicked between, and ⌫ must delete that character. |
| 51 | Clicking a `[ ]` toggles only that item, at once | **Passed by Codex** | A real coordinate click on the first marker changed only its source from `[ ]` to `[x]`; the second item stayed `[ ]`, and the AX text area remained focused. |
| 52 | Clicking the item's *words* does not toggle | **Not run — new** | Click and drag across a task item's text. The caret/selection moves; the box does not change. Same for a click past the end of the line. |
| 53 | The marker can be edited with the keyboard | **Not run — new** | Arrow into a `[ ]`, select the space, type `x`. The item reads checked and is styled as such. |
| 54 | ⌘Z undoes a tick and a typed edit alike | **Passed by Codex** | After ticking the first box and typing ` 계속 수정`, two real ⌘Z actions removed the typed suffix and then restored `[x]` to `[ ]`; the earlier live heading remained, so styling consumed no undo step. |
| 55 | Korean input composes normally | **Partly passed by Codex** | Committed Korean text was entered and restyled successfully through the focused AX text area. A physical 2-set Hangul composition was not driven; its marked-text preservation remains covered by `testRestylingIsSkippedWhileAnInputMethodIsComposing`. |
| 56 | The footer controls work at every moment | **Not run — new** | With a selection, press each footer button. Each inserts source, keeps the caret/selection where `MarkdownEditingTests` says it should be, and the result restyles immediately. No button is ever disabled. |
| 57 | A tab click still accepts typing immediately | **Partly passed by Codex** | The card opened with `note-body-editor` already focused and accepted typing without an extra body click. Switching between two tabs remains a physical runtime check; reuse across the switch is covered by `NoteEditorFocusTests`. |
| 58 | A pasted Windows note is not skewed | **Not run — new** | Paste text with CRLF line endings containing task items. Boxes must sit on their own items and toggle the right one. |

## Obsidian-style live preview and Enter continuation

Branch `sidenote-obisidian-enter-claude`, based on `da9f903`. Two user-visible
changes on top of the always-editable live Markdown body: markers now hide on
the lines you are not editing, and `Return` continues a list.

The previous spec, README, and this document all said the opposite — that
markers stay visible because hiding them "is what makes a live editor fragile".
That wording was written before the user asked for the Obsidian behavior and is
now superseded; the sections above it are kept as the dated record they are.
The property it was protecting is kept in full, by a different mechanism: the
text storage still holds every character, so a caret offset is still a source
offset. Only the *glyph* is suppressed.

### Design decisions

- **Concealment is glyph generation, not editing.** `LiveMarkdownTextView` is
  its own `NSLayoutManagerDelegate` and returns `NSGlyphProperty.null` for the
  concealed character indexes. A `.null` glyph draws nothing and takes no width,
  and the character behind it is untouched — so `Note.body` stays verbatim, ⌘Z
  is unaffected, the selection maps onto the bytes it always did, and there is
  still no second model and no migration. Both halves are asserted:
  `testAConcealedMarkerGeneratesANullGlyph` reads the glyph property back out of
  a laid-out document, and `testAConcealedMarkerTakesNoWidth` measures the line.
- **What is concealed is a pure function.** `MarkdownStyler.concealedRanges(in:
  revealing:)` takes the source and the selection and returns UTF-16 ranges —
  the `.syntax` and `.linkTarget` spans the existing scan already produces,
  plus a task item's `.listMarker`, minus every line the selection touches.
  Ordinary bullets and numbers remain. No second parser, no new role, no schema
  change, no dependency, no network, no new permission.
- **A fence line is never concealed.** It is nothing but syntax, so concealing
  it would leave a blank line where the block's edge is, and an unclosed fence
  would vanish mid-typing. Implemented as "a syntax span that is a whole line's
  content stays visible", which also leaves a bare `#` on its own line alone.
- **The reveal unit is the line, and focus gates it.** `revealsCaretLine` is set
  by `becomeFirstResponder` / `resignFirstResponder`, and
  `setSelectedRanges(_:affinity:stillSelecting:)` restyles only when the
  *revealed line* changes — so ordinary typing within one line does not take the
  whole-document path any more often than it already did.
- **The checkbox is drawn, not substituted.** An `NSTextAttachment` would mean
  putting a `U+FFFC` in the text, which is exactly the source rewrite this
  design refuses. Instead the three characters keep their monospaced width and
  are painted `NSColor.clear`, and `draw(_:)` strokes a rounded square over the
  glyph rect they occupy — filled with a tick when checked. Because the
  characters are still laid out, the click target is unchanged: the same three
  characters, through the same `MarkdownStyler.taskMarker(in:containing:)` guard
  and the same one-character `MarkdownChecklist.toggle`. Asserted by
  `testTheClickTargetIsTheSameConcealedOrRevealed`.
- **A preview task has one marker, not two.** Its leading list bullet and space
  generate zero-width glyphs, leaving only the drawn square. The raw `- [ ]`
  returns together when that line is being edited.
- **On the edited line the box is source again.** It gets its tinted plate back
  and shows `[x]`, so the line reads and edits as the Markdown it is.
- **Enter's rule is pure too.** `MarkdownEditing.listContinuation(in:selection:)`
  returns a `MarkdownTextEdit` or `nil`, and `nil` means "do exactly what AppKit
  does". It reuses `MarkdownStyler.listItem(in:lineContaining:)`, which reads the
  same spans the styling does — so what counts as a list item, and what counts as
  list-looking text inside a fence, has one definition.
- **A checked item continues unchecked.** Finishing one thing usually means
  starting an unfinished one; repeating `[x]` would be actively wrong.
- **The Enter edit goes through `shouldChangeText` / `didChangeText`.** One step
  of ⌘Z, one autosave, through the same notification typing uses. Asserted
  rather than assumed.
- **Enter declines more than it accepts.** A selection, a caret inside the
  marker, prose, headings, quotes, rules, and anything inside a fence all fall
  through to `super.insertNewline`, as does Enter while an input method is
  composing.
- **`concealed` is `nonisolated(unsafe)`.** `NSLayoutManagerDelegate` carries no
  main-actor annotation, so the conformance cannot be `@MainActor`. The set is
  written from `conceal(_:)` on the main actor and read during a text view's
  layout pass, which is also the main thread; the marking is a note about the
  protocol, not about the threading.
- **`draw(_:)` re-derives the task markers on every draw.** Same trade as the
  whole-document restyle: a note body is a few kilobytes.

### Codex isolated runtime integration

Codex launched a dedicated build with bundle id
`com.sidenote.SideNote.CodexLivePreviewRuntime`, a unique `UserDefaults` suite,
and an in-memory `NoteStore`. The verification-only note was pinned so pointer
movement by desktop automation could not hide the panel. The installed app and
the production note store were never opened or changed.

The live card visually showed heading and emphasis without their markers,
ordinary `9.` and `-` list markers, and task rows as an empty or checked square
with no separate bullet. Clicking a task's words revealed its exact `- [ ]`
source without toggling it; clicking the square changed only `[ ]` to `[x]`.
Clicking the title returned the entire body to preview. The first checked-state
render exposed an inverted tick caused by `NSTextView`'s flipped coordinates;
Codex fixed it, added `testTheCompletedBoxUsesACheckmarkInAFlippedTextView`,
rebuilt, and visually confirmed the conventional checkmark.

Physical Return was delivered to `- [x] 완료` and produced a new `- [ ] ` line;
Return on that empty item left the list. Physical Return after `9. 아홉`
produced `10. `, and one physical ⌘Z removed the whole continuation. After the
run, the unique defaults domain was deleted and the temporary source and build
were moved to `~/.Trash/SideNote-livepreview-runtime-20260904-1701-{source,derived}`.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 59 | Markers hide on the lines you are not editing | **Partly passed by Codex** | Heading and emphasis markers, and the separate task bullet, disappeared in the live card. Link and quote variants remain covered automatically but were not typed in this runtime pass. |
| 60 | The caret's line shows raw Markdown again | **Passed by Codex** | Clicking the task's words restored the exact `- [ ]` on that line while the other task stayed a drawn checkbox. |
| 61 | A selection reveals every line it crosses | **Not run — new** | Drag a selection across three styled lines. All three show their raw source; lines outside the selection do not. |
| 62 | Losing focus puts the whole note into preview | **Passed by Codex** | Clicking the title hid the body's current-line markers and left the body in document presentation. |
| 63 | A task item shows a real checkbox | **Passed by Codex** | Empty and checked squares were inspected at 2× capture scale. A physical square click changed the accessibility source from `[ ]` to `[x]`; the corrected checkmark was re-inspected after rebuild. |
| 64 | Clicking the item's words still just places the caret | **Passed by Codex** | Clicking the task text moved the caret and revealed its raw line without changing `[ ]`. Drag selection remains a manual variant. |
| 65 | Enter after a checked task starts a fresh unchecked one | **Passed by Codex** | Physical Return after `- [x] 완료` produced the next raw `- [ ] ` with the caret after it; one-step undo is also covered by the live-view test. |
| 66 | Enter counts an ordered list on | **Passed by Codex** | Physical Return after `9. 아홉` produced `10. ` and one physical ⌘Z removed the continuation. The `)` delimiter variant is covered by the pure tests. |
| 67 | Enter on an empty item leaves the list | **Passed by Codex** | A second physical Return on the newly created empty task removed its whole prefix and left the empty line. |
| 68 | Enter inside a fenced block is a plain newline | **Not run — new** | Inside ``` fences, type `- milk` and press Return. No marker is inserted. |
| 69 | Hangul composition is unaffected by Enter and by concealment | **Partly passed by Codex** | Committed Korean text continued correctly under physical Return. Live IME composition remains manual; the marked-text suppression path is covered automatically. |

### Not runtime-verified

Every claim above about the *pure* model and about the text view's own state is
covered by the 459-test run, including the glyph-level checks that a concealed
marker really produces a `.null` glyph and really loses its width. What the
automated run cannot see:

- **Checkbox colours beyond the blue runtime card remain manual.** The empty
  and completed states, placement, no-bullet presentation, and corrected tick
  were inspected on blue. Every other palette still relies on the shared ink
  path and automatic colour assertions.
- **A tab switch was not part of this pass.** Body/title focus did drive the
  actual `becomeFirstResponder` / `resignFirstResponder` presentation change,
  but the deliberately reused text view across two tabs remains row 57.
- **Reflow while typing is unmeasured.** Concealing changes line widths, so a
  line can rewrap as the caret leaves it. Nothing asserts that this is not
  visually jarring.
- **IME behavior with concealment is reasoned, not observed.** The restyle is
  still skipped mid-composition, so the concealed set does not change under a
  live composition; row 69 is the check.
- **Fenced-block Return was not physically pressed.** Checklist continuation,
  empty-item exit, ordered continuation, and undo used physical keys; the fenced
  path remains covered by the pure and live-view tests.

## Pasting a screen capture or a copied image

Branch `sidenote-image-paste-claude-v2`, based on `ae86a22`. One user-visible
change: ⌘V of a macOS screen capture, or of a PNG/TIFF copied from another app,
inserts that picture into the note body and the body shows it.

This deliberately narrows the "images are out of scope" line that `AGENTS.md`,
`docs/MVP_SPEC.md`, and `README.md` all carried, at the user's request. It is
narrowed, not lifted: what is now in scope is a **local paste, stored as a file,
referenced from the body as ordinary `![](…)` Markdown source**. Remote images,
general rich text, and file drag-and-drop stay out of scope, and all four
documents now say so. Nothing binary went into the SwiftData store and the
schema is unchanged, so the property those lines were protecting - no rich text
in the model, no migration - is intact.

### What actually changed

- `Sources/SideNote/NoteAttachmentStore.swift` — new. Where an image is written,
  and the only thing that decides which URLs a body may load.
- `Sources/SideNote/Markdown.swift` — `![alt](src)` is now one span in the same
  scan that already found links, and `MarkdownStyler.images(in:)` reads it back
  out. `concealedRanges` gained a `hidingImages:` argument.
- `Sources/SideNote/MarkdownEditing.swift` — `imageInsertion(in:selection:source:)`,
  the pure caret arithmetic of a paste.
- `Sources/SideNote/MarkdownTextView.swift` — ⌘V of an image, loading an
  attachment, the line height an image reserves, and drawing it.
- `Sources/SideNote/SideNoteController.swift`, `NoteCardView.swift` — the note id
  and the store reach the editor; deleting a note deletes its images.
- `Sources/SideNote/NoteStore.swift` — `defaultDirectory()` is `nonisolated`, so
  the attachment root can be derived without hopping to the main actor.

### Proven automatically

| Requirement | Suite | Tests |
| --- | --- | --- |
| PNG and TIFF pasteboard data both store as PNG, under generated UUID names that never collide, with a refused save writing nothing | `NoteAttachmentStoreTests` | 15 |
| Internal URLs resolve and stay contained; `http`, `https`, `file:`, `data:`, bare paths, traversal, extra components, non-UUID names, and non-`.png` extensions all resolve to nothing | `NoteAttachmentStoreTests` | `testExternalAndArbitraryFileURLsResolveToNothing`, `testPathTraversalDoesNotEscapeTheRoot`, `testOnlyGeneratedUUIDNamesResolve`, `testContainmentRejectsTheRootItselfAndItsSiblings` |
| A note can resolve only the files in its own attachment folder | `NoteAttachmentStoreTests`, `ImagePasteTests` | `testANoteSpecificResolutionRejectsAnotherNotesAttachment`, `testAnotherNotesAttachmentIsNotDisplayed` |
| Deleting a note removes only that note's attachment directory | `NoteAttachmentStoreTests`, `ImagePasteTests` | `testDeletingANoteRemovesOnlyItsOwnAttachments`, `testDeletingANoteRemovesTheImagesItOwned` |
| The image Markdown parser, its UTF-16 ranges across astral characters, and what it refuses (links, bare `!`, unclosed runs, fenced code) | `MarkdownImageTests` | 21 |
| Preview conceals a loaded image whole; the caret's line stays raw; an image that did not load stays entirely raw | `MarkdownImageTests` | `testALoadedImageOffTheCaretsLineIsConcealedWhole`, `testTheCaretsOwnImageLineStaysRawEvenWhenItLoaded`, `testAnImageThatDidNotLoadStaysEntirelyRaw`, `testAnUnfocusedNoteConcealsItsLoadedImages` |
| The insertion replaces the selection, takes its own line, and leaves the caret on a blank line below | `MarkdownImageTests` | `testPastingIntoAnEmptyNoteLeavesTheCaretOnTheLineBelow`, `testPastingMidLineOpensAnOwnLineForTheImage`, `testPastingAtTheStartOfALineAddsNoLeadingBreak`, `testTheCaretLineIsBlankSoTheImageIsVisibleImmediately`, `testPastingReplacesTheSelection` |
| The live paste: the file is written under this note, two pastes are two files, the picture is drawn at once, ⌘Z is one step, autosave fires once | `ImagePasteTests` | 36 |
| An image-only clipboard enables the standard Paste menu and its action uses the injected image pasteboard; Command-V is recognized while modified shortcuts are not consumed | `ImagePasteTests` | `testAnImageEnablesTheStandardPasteCommand`, `testTheStandardPasteActionUsesTheImagePasteboard`, `testCommandVIsRecognizedByTheLiveEditor`, `testModifiedVIsNotMistakenForPaste` |
| Plain text paste is untouched, including a pasteboard carrying both text and an image | `ImagePasteTests` | `testPlainTextPasteIsLeftToAppKit`, `testAPasteboardCarryingBothTextAndAnImagePastesTheText` |
| Every failure path leaves the body byte for byte unchanged | `ImagePasteTests` | `testAnUnreadableImagePasteLeavesTheBodyUntouched`, `testASaveThatCannotWriteLeavesTheBodyUntouched`, `testAReadOnlyViewRefusesAnImagePaste`, `testAViewWithNoNoteRefusesAnImagePaste` |
| A missing or corrupt file falls back to raw source without crashing; external and traversing URLs are never loaded | `ImagePasteTests` | `testAMissingFileFallsBackToTheRawSourceWithoutCrashing`, `testACorruptFileFallsBackToTheRawSource`, `testExternalAndTraversingURLsAreNeverLoaded` |
| Scaling: fitted to the body width, capped in height, aspect ratio kept, never blown up, safe on degenerate sizes | `ImagePasteTests` | `testAWideImageIsScaledDownToTheBodyKeepingItsRatio`, `testATallImageIsCappedByHeightAndStillKeepsItsRatio`, `testASmallImageIsNeverBlownUp`, `testDisplaySizeIsSafeOnDegenerateInput` |
| The line an image stands on is laid out tall enough to hold it, and a text-only note's lines are unaffected | `ImagePasteTests` | `testTheImagesLineIsLaidOutTallEnoughToHoldIt`, `testATextOnlyNoteLeavesLineHeightsAlone` |
| Replacing an image target with an equal-sized image at the same source range refreshes the drawn pixels | `ImagePasteTests` | `testRestylingReplacesAnEqualSizedImageAtTheSameSourceRange` |
| Checklists, Enter continuation, and the rest of the live Markdown behavior still work with an image in the note | `ImagePasteTests` | `testTheOtherLiveMarkdownBehaviorSurvivesAnImageInTheNote` |
| Nothing above touches a real note or the default store | all three suites | Every suite builds its own temporary root and its own named `NSPasteboard`; the two controller suites that call `delete` now inject a temporary attachment root as well |

### Deliberate design decisions

- **The body still holds only source.** A paste writes `![](sidenote-attachment://…)`
  and nothing else. There is no rich text, no attachment run, and no second
  model — `Note.body` is the same verbatim Markdown string it always was, and
  the SwiftData schema is untouched.
- **Every path component is a UUID the app minted.** The note folder is the note
  id and the file name is a fresh UUID, so nothing from the clipboard — a name,
  a hint, a suggested extension — ever reaches the file system as a path
  component. The uniqueness test pastes identical bytes eight times and requires
  eight files.
- **The scheme is the security boundary, and containment is the second lock.**
  `sidenote-attachment://<uuid>/<uuid>.png` is the only shape that resolves;
  `..` is not a UUID, so traversal fails at the parse. The resolved path is then
  required to sit strictly under the root, with both sides standardized and
  symlink-resolved so `/var` and `/private/var` cannot disagree. There is no
  network code anywhere in the app, so an `http` URL is not merely refused —
  there is nothing that could fetch it.
- **Everything is normalized to PNG.** A screen capture arrives as PNG and a
  copied image often as TIFF; storing one format means the reader has exactly
  one thing to trust. `NSBitmapImageRep` does the conversion, which is AppKit —
  no new dependency.
- **Nothing is written to the note until the file is on disk.** `save` throws
  rather than returning `nil`, and the insertion happens only after it returns a
  URL. An unreadable clipboard, an image that will not encode, and a disk that
  will not take it are three separate tests, all asserting the body is unchanged.
- **Text always wins over an image.** A pasteboard offering `.string` is never
  treated as an image, so ordinary paste keeps AppKit's behavior exactly. A
  macOS screen capture and an image copied from Preview or a browser carry PNG
  or TIFF and no string, which is the case this takes.
- **Rendering is line height plus drawing, not an attachment.** An
  `NSTextAttachment` needs a `U+FFFC` in the text, which is the source rewrite
  this whole design refuses. Instead the run's glyphs are suppressed by the
  concealment mechanism that already exists, the line fragment is grown in
  `shouldSetLineFragmentRect`, and `draw(_:)` paints the picture into the space
  that reserved — the same trick the drawn checkbox already uses, one layer
  further out. The text storage is byte for byte the source at every moment.
- **Whether an image loads is not a pure question, so it is passed in.**
  `concealedRanges` gained `hidingImages:` rather than trying to touch the file
  system. A run the view could not load stays entirely raw, delimiters and all,
  so a broken image is something you can read and fix rather than a blank line.
- **The caret is placed below the image on purpose.** The caret's line shows raw
  Markdown; a caret left on the image line would show
  `![](sidenote-attachment://…)` instead of the picture just pasted. A blank line
  is opened for it when there is text after the insertion point.
- **The attachment root is injected.** `SideNoteController` takes it, defaulting
  to the real location. Every test in the three new suites, and the two existing
  controller suites that call `delete`, pass a temporary root, so no test can
  read or remove a real note's images.
- **Loaded images are cached, misses included.** A body pointing at a missing
  file would otherwise stat the disk on every keystroke. Every stored name is a
  fresh UUID, so a cached hit can never go stale.
- **A card resize re-derives the fitted size.** Container width is not a text
  change, so `setFrameSize` restyles when the available width actually changed
  and there is an image to refit.
- **Preview identity includes the source URL.** Two images can have the same
  Markdown range and display size. Comparing the source as well prevents a tab
  switch or source edit from leaving the previous pixels on screen.
- **Attachment removal follows a successful note deletion.** A store error can
  no longer leave a surviving note whose image folder has already been removed.

### Runtime data safety

- The three new suites write only under
  `FileManager.default.temporaryDirectory/SideNote…-<uuid>/` and delete it in
  teardown.
- Each `ImagePasteTests` case creates its own `NSPasteboard(name:)` and releases
  it; the general pasteboard is never read or cleared.
- `NoteAttachmentStore.defaultRoot()` is never called from a test. The two
  controller suites that call `delete` were changed to inject a temporary root
  precisely so `removeAttachments(for:)` cannot reach the real tree.
- No new permission, no network, no protected API. The
  `grep -rniE 'AXIsProcessTrusted|…|URLSession|NSURLConnection|Network\.'`
  structural check above still returns no matches.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 70 | ⌘⇧4 then ⌘V shows the screenshot | **Passed at the AppKit key-equivalent boundary** | With a real image-only general pasteboard, the pre-fix Edit → Paste item was disabled. After the fix it was enabled; sending a Command-V `NSEvent` through `NSMenu.performKeyEquivalent` invoked the standard `paste:` action, drew the picture in the card, and left the caret on the blank line below. The user's physical keyboard remains the final hardware confirmation. |
| 71 | The caret on the image line shows its Markdown | **Not run — new** | Click on the drawn image's line. The raw `![](sidenote-attachment://…)` appears and is editable; moving off it brings the picture back. |
| 72 | A copied image from another app pastes | **Not run — new** | Copy an image in Preview or Safari (TIFF/PNG), paste into a note. Same result; the stored file is a `.png`. |
| 73 | Ordinary text paste is unchanged | **Not run — new** | Copy text from any app and paste. The text is inserted exactly as before; no file is written under `attachments/`. |
| 74 | One ⌘Z takes a paste back | **Not run — new** | Paste an image, press ⌘Z once. The whole insertion is gone. (The orphaned file staying on disk is by design; see below.) |
| 75 | Resizing the card refits the image | **Not run — new** | Drag the card's resize grip. The picture rescales to the new width, keeping its ratio. |
| 76 | Deleting the note deletes its images | **Not run — new** | Paste an image, note the folder under `~/Library/Application Support/SideNote/attachments/`, delete the note, confirm the folder is gone. |
| 77 | A broken reference is readable, not blank | **Not run — new** | Remove an attachment file by hand and reopen the note. The line shows its raw Markdown rather than a gap. |
| 78 | An image survives a relaunch | **Not run — new** | Paste an image, quit SideNote, relaunch, open the note. The picture is still drawn. |

### Isolated runtime verification and remaining manual checks

The 531-test run covers the store, parser, caret arithmetic, Command-V
recognition, paste, undo and autosave counts, fallbacks, scaling, reserved line
height, note ownership, and preview refresh. Codex also launched a temporary
build with a unique bundle id, an in-memory note store, unique defaults, and a
temporary attachment root. It backed up the user's general pasteboard, placed a
copied PNG on it, called the production `paste(_:)` path, and captured the card:
the actual blue screenshot pixels were visible at the expected aspect ratio and
the caret was on the blank line below. The original pasteboard was restored
afterward. The exact test process was stopped and the temporary source,
DerivedData, attachments, and pasteboard backup were moved recoverably to
`~/.Trash/SideNote-image-paste-runtime-20260906-1835-*`.

What remains manual:

- **The physical keyboard is still the final boundary.** The follow-up pass
  reproduced the user's failure: AppKit's Edit → Paste menu item existed, but
  `NSTextView` disabled it because the clipboard held only an image. Sending
  `paste:` directly worked. The fix overrides AppKit's menu and generic command
  validation only when this editable note can store the image. Afterward the
  same menu item was enabled and an actual Command-V `NSEvent` sent through
  `NSMenu.performKeyEquivalent` inserted and rendered the image. The desktop
  tool cannot originate a hardware keystroke, so the user's retry remains the
  last physical confirmation rather than an untested software hop.
- **Clicking the rendered pixels could not be targeted reliably through the
  borderless Retina window.** Caret-on-image source reveal and moving away to
  restore the preview are covered by `ImagePasteTests`; row 71 remains the
  visual mouse check.
- **Undoing a paste leaves the file on disk.** Deliberate: undo is a text
  operation, and deleting the file would make a redo — or a paste of the same
  image into another note — reference something gone. The orphan is removed with
  the note. A sweep of files no body references is the upgrade path if pasted
  images ever become common enough for it to matter.
- **Very large images are untested at scale.** A capture of a 6K display is a
  few megabytes; the store writes it whole and the view loads it whole, scaled
  only for display. Downsampling on write is the upgrade path if that becomes a
  problem.

## Language setting (한국어 / English)

Settings gains `언어` / Language: Follow System (default), `한국어`, `English`.
Stored as `appLanguage` in the same defaults domain; an absent or unknown value
reads back as Follow System. Every user-facing string the app draws - the
menu-bar menu, the settings window, tab tooltips and labels, the note card,
footer tooltips and accessibility labels, the colour names, the delete
confirmation, and the body editor's VoiceOver label - is looked up from
`Sources/SideNote/Localizable.xcstrings` (39 keys, Korean and English). The
Korean wording is unchanged, character for character.

### Proven automatically

- `AppSettingsTests`: the default is Follow System; the choice persists
  across instances; `"fr"` and a non-string stored value fall back to Follow
  System.
- `LocalizationTests`: the compiled `ko.lproj` and `en.lproj` tables have the
  same key set with no empty value; every `localized("…")` key in
  `Sources/SideNote` exists in the catalog; switching `Localizer.shared`
  changes `localized`, `PanelSide`, `MarkdownInsertion`, and the untitled-note
  placeholder at once.
- `NoteStoreTests` and `NoteTabTitleTests` pin Korean before asserting `새 노트`,
  so the suite passes on a machine with any system language.
- 537 tests, 1 skipped (pre-existing), 0 failures.

### Rendering check

A throwaway test (not committed) hosted `SettingsView` in an `NSHostingView`
backed by a temporary defaults suite - no real settings, no note store - and
captured the same window before and after switching the language, without
recreating the view: `docs/images/settings-ko.png` and
`docs/images/settings-en.png`. The labels changed in place, which is the live
re-render path the rest of the UI uses.

### Deliberate design decisions

- **Applies live, no relaunch.** `Localizer` is `@Observable`; every view body
  that looks a string up reads its current bundle, so SwiftUI re-renders on a
  change. The body text view's VoiceOver label is re-applied in
  `updateNSView`.
- **Picker choices are written in their own language** (`한국어`, `English`),
  so someone who picked a language they cannot read can find the way back.
- **Follow System falls back to English** (`developmentLanguage: en`) when
  neither Korean nor English is in the macOS language list.
- **Strings macOS draws itself** (the Settings window title, text-field context
  menus) follow the system language, not this setting.
- **An untitled tab in English reads `Note`** (superseded: it used to elide to
  `New N…`). See "Untitled tab label" below.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 79 | The menu-bar menu follows the setting live | **Not run — new** | Switch to English in Settings, then open the menu-bar menu: `New Note`, `Open Notes`, `Settings…`, `Quit SideNote`. Switch back: Korean again, no relaunch. |
| 80 | An open card follows the setting live | **Not run — new** | Pin a card open, switch the language, hover the footer: tooltips, the `고정`/`Pin` pill, the `⋯` menu and the delete confirmation are in the new language. |
| 81 | The choice survives a relaunch | **Not run — new** | Pick English, quit, relaunch: still English. |

## Menu bar → 설정 brings the Settings window to the front

The owner reported that menu bar → `설정` did nothing visible. On the installed
main build the Settings window was created (`SideNote Settings`, on screen,
layer 0), but behind the frontmost app: SideNote is an accessory app and
`SettingsLink` does not activate it.

### Fix

`MenuBarContent` replaces `SettingsLink` with a `Button` that calls
`NSApp.activate()`, then `@Environment(\.openSettings)`. On the next main-actor
turn it finds the window by SwiftUI's `Settings`-scene identifier
`com_apple_SwiftUI_Settings_window` and calls `makeKeyAndOrderFront`. That
also raises a Settings window that is already open behind other windows. The
label is still `localized("menu.settings")`, and the identifier is still
`menu-settings`. The identifier string comes from the OS's SwiftUI binary,
read from the dyld shared cache.

### Proven automatically

`SettingsWindowTests` checks that the lookup returns only the window that
carries the Settings-scene identifier.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 82 | `설정` opens Settings in front of another app | **Not run — new** | Make Safari frontmost, then choose menu bar → `설정`. The Settings window appears in front and has focus. |
| 83 | `설정` raises an already-open Settings window | **Not run — new** | Open Settings, click Safari so Settings goes behind it, then choose `설정` again. The same window comes to the front, and no second window opens. |

These were not run, because the running app opens the real notes store.

## Settings window: localized title and real keyboard focus

Two follow-ups the owner found by hand on the installed build after the two
sections above.

1. With 언어 = English the title bar still said `SideNote 설정`. That is the
   `Settings` scene's default title, which follows the macOS language, not the
   app's.
2. Menu bar → `설정` drew the Settings window above Safari, but Safari stayed
   the frontmost process (System Events), so typing still went to Safari.
   Cooperative `NSApp.activate()` does not take focus from the menu-bar item
   of an accessory app.

### Fix

- `SettingsView` sets `.navigationTitle(localized("settings.windowTitle"))`
  (`SideNote 설정` / `SideNote Settings`, new key in `Localizable.xcstrings`).
  `Localizer` is observable, so the title changes as soon as the language
  changes, while the window is open, and again when it opens. A scratch SwiftUI
  app on this macOS confirmed that `.navigationTitle` on `Settings` content
  sets the window title, updates it live, and overrides a title set from
  AppKit.
- `SettingsWindow.show(using:)` replaces the menu button's inline code. It
  calls `NSApp.activate(ignoringOtherApps: true)` before `openSettings()`, and
  again on the next main-actor turn just before `makeKeyAndOrderFront`. The
  second call is needed because the window exists only then, and the menu is
  still closing. A window that is already open is raised the same way. The
  deprecated call goes through a private `@MainActor` protocol, so the build
  stays free of warnings.

### Proven automatically

`LocalizationTests.testSettingsWindowTitleFollowsAppLanguage` checks that the
title key reads `SideNote 설정` in Korean and `SideNote Settings` in English.
`testEverySourceKeyIsInTheCatalog` and `testKoreanAndEnglishHaveTheSameKeys`
cover the new key. Activation and focus need a real menu-bar click, so they are
manual.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 84 | The title follows the app language when Settings opens | **Not run — new** | Set 언어 = English, close Settings, and reopen it: the title is `SideNote Settings`. Set 한국어 and reopen: `SideNote 설정`. Also try both with `시스템 설정 따르기`. |
| 85 | The title follows the app language live | **Not run — new** | With Settings open, switch 언어 between 한국어 and English. The title bar changes at once, with no reopen. |
| 86 | `설정` takes keyboard focus from another app | **Not run — new** | Make Safari frontmost and click its address bar. Click the menu-bar item, then `설정`. The Settings window comes to the front, SideNote is the frontmost process (`osascript -e 'tell application "System Events" to name of first process whose frontmost is true'`), and Tab or arrow keys act on Settings rather than Safari. |
| 87 | `설정` focuses an already-open Settings window | **Not run — new** | Open Settings, click Safari, then choose `설정` again. The same window comes to the front with focus, and no second window opens. |

Rows 82 and 83 remain valid. Rows 86 and 87 also require keyboard focus. None
of these were run, because the running app opens the real notes store.

## Untitled tab label

The upright tab stacks one character per 12 pt line in a 94 pt tab, so it holds
six characters (`Note.tabTitleLimit`). English `New Note` is eight and elided
to `New N…`. A layout change cannot fit eight upright characters, so the tab
now has its own placeholder key, `note.untitledTab`: English `Note`, Korean
`새 노트` (unchanged). Everywhere with room (editor header, tooltip,
accessibility label, menus) still uses `note.untitled` / `New Note`. Real
titles longer than six characters still elide with `…` on purpose.

### Automated

- `NoteTabTitleTests.testTheUntitledTabLabelFitsInEveryLanguage`: for Korean
  and English, the untitled tab label fits `tabTitleLimit` and has no `…`;
  English reads `Note` while `displayTitle` stays `New Note`.
- `make generate`, `make build`, `make test` (540 tests, 1 skipped as before,
  0 failures), `git diff --check`: pass.
- Rendered `NoteTabView` offscreen (`ImageRenderer`, throwaway test, in-memory
  store) for both languages: the English untitled tab reads `N o t e`, the
  Korean one `새 노트`, and a long title elides as `Groce…`.

### Manual acceptance checklist — new rows

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 82 | English untitled tab reads cleanly | **Not run — new** | Set English, create a note, leave the title empty: the tab reads `Note` with no `…`; hovering shows `New Note`. Switch to Korean: `새 노트`. |

## Rename to Hemnote and SideNote data migration

The app is now `Hemnote.app`, bundle id `io.github.troller4727.Hemnote`
(tests `io.github.troller4727.HemnoteTests`). Sections above predate the rename
and keep the names they ran under.

### Automated — completed

| Command | Result |
| --- | --- |
| `xcodegen generate` | Created `Hemnote.xcodeproj` |
| `xcodebuild -project Hemnote.xcodeproj -scheme Hemnote -configuration Debug -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **` |
| `xcodebuild ... test` | 551 tests, 1 foreground-only AppKit test skipped, 0 failures; afterwards `~/Library/Application Support/Hemnote` does not exist and `defaults read io.github.troller4727.Hemnote` is empty |
| `git diff --check` | Clean |

`LegacyMigrationTests` (temporary directories and throwaway defaults suites,
never the real store): copies store + `-wal` + `-shm` + `attachments/` and
keeps the old folder; never overwrites an existing `Hemnote` folder; no-op with
no old folder; a copied SwiftData store opens with its notes and unrewritten
`sidenote-attachment://` body; settings copied once and a later change
survives; an already-configured domain is left alone; the old domain is read by
name via `persistentDomain(forName:)`; no old domain is a no-op.

`TestHostIsolationTests`: the unit tests are hosted by Hemnote.app, and when
hosted (only `XCTestConfigurationFilePath`, read once; not
`NSClassFromString("XCTestCase")`, which system frameworks make true in a
normal launch and which skipped `controller.start()`) the app skips the
migration and uses an in-memory store, a `…testhost` defaults suite, and a
temporary attachment root, so `make test` never copies the real SideNote
folder, writes the real defaults domain, or touches the login item. Launch at
login is re-registered after a migration only when the running bundle sits
directly in `/Applications` or `~/Applications`, never from DerivedData.

Smoke launch of the Debug build under bundle id
`io.github.troller4727.Hemnote.smoketest`, opened with `open -n --env
HOME=<tmp> --env CFFIXED_USER_HOME=<tmp>`: the store was created under the
temporary home; System Events lists the status item (`menu bar item 1 of menu
bar 2`, items 새 노트 / 노트 열기 / 설정 / Hemnote 종료); after 새 노트 and 노트
열기, `CGWindowListCopyWindowInfo` lists layer-101 Hemnote panels, one on
screen. Defaults ignore `CFFIXED_USER_HOME` (they went to the real
`…smoketest` domain, deleted afterwards), hence the separate bundle id.
Launching the binary directly rather than through `open` shows no `menu bar 2`
in System Events even for the unmodified `main` build, so that is not a
usable check.

### Manual — still to run (with a backup of `~/Library/Application Support/SideNote`)

| Check | Expected |
| --- | --- |
| Quit SideNote, launch Hemnote for the first time | `~/Library/Application Support/Hemnote/` exists with `SideNote.store`, `-wal`/`-shm` if present, and `attachments/`; `…/SideNote/` is unchanged |
| Notes and tab order | Same notes, titles, colors, pins, and order as in SideNote |
| Pasted images | Images in existing notes still render |
| Settings | Side, trigger width, delays, card size, per-tab positions and per-note sizes, language match SideNote; `defaults read io.github.troller4727.Hemnote migratedFromSideNote` is `1` |
| Launch at login (if it was on) | Hemnote listed in System Settings → General → Login Items; starts after logging in again |
| Second launch | Nothing copied again; a setting changed in Hemnote stays changed |
| Menu bar and Settings | "Quit Hemnote"/"Hemnote 종료" and "Hemnote Settings"/"Hemnote 설정" |
