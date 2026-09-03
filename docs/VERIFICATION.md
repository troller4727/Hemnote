# SideNote MVP verification

Environment: macOS 26.6.2 (25G83), Xcode 26.6 (17F113), Swift 6.3.3,
XcodeGen 2.46.0. Branch `sidenote-claude-implementation`.

## Automated — completed

All commands run from a clean checkout of this worktree.

| Command | Result |
| --- | --- |
| `xcodegen generate` | Created `SideNote.xcodeproj` |
| `xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **`, no warnings from `Sources/` |
| `xcodebuild ... test` | `** TEST SUCCEEDED **` — 173 tests, 0 failures |
| `xcodebuild ... analyze` | `** ANALYZE SUCCEEDED **`, no analyzer findings |
| `git diff --check` | Clean, no output |

### Test coverage against the spec's required list

| Required coverage | Suite | Tests |
| --- | --- | --- |
| Left and right visible/hidden panel geometry | `PanelGeometryTests` | 28 |
| Peek height for zero/one/many notes, top anchor, usable-height cap and scroll | `PanelGeometryTests` | `testNoNotesMeansNothingToPeekAt`, `testOneNotePeeksAtExactlyOneTab`, `testAFewNotesPeekAtTheirCombinedHeight`, `testManyNotesCapThePeekToTheUsableHeightAndScroll`, `testPeekIsTopAnchoredInsideTheUsableFrame`, `testACappedPeekStillClearsTheMenuBarAndDock`, `testPeekingMirrorsAcrossSides`, `testTheExpandedEditorKeepsTheFullUsableHeight` |
| Markdown block parsing | `MarkdownParserTests` | 24 |
| Notes open in `편집` so typing works at once | `NoteEditorModeTests` | 6 |
| The body editor survives a tab switch instead of being rebuilt | `NoteEditorFocusTests` | 1 |
| Switching side while peeking and while a note is open | `PanelStateMachineTests` | `testSwitchingSideWhilePeeking…`, `…WhileANoteIsOpen…`, `…WhilePinned…`, `…WhileHidden…` |
| Reveal/hide delay cancellation and pinned behavior | `PanelStateMachineTests` | `testLeavingBeforeTheDelayCancelsTheReveal`, `testReentryCancelsThePendingHide`, `testReenteringTheTriggerZoneAlsoCancels…`, `testPinnedPanelSurvivesThePointerLeaving`, `testSelectingANoteDisarmsAPendingReveal` |
| Exactly one selected note | `PanelStateMachineTests` | `testOnlyOneNoteIsEverSelected`, `testHiddenAndPeekingHaveNoSelection` |
| External-vs-internal multi-display edge classification | `ScreenEdgeResolverTests`, `EdgeMonitorTests` | 17 + 19 |
| Settings persistence and invalid-value fallback | `AppSettingsTests` | 14 |
| Note CRUD and ordering in an in-memory SwiftData container | `NoteStoreTests` | 17 |

Suite totals: `AppSettingsTests` 14, `ClickClassifierTests` 8,
`EdgeMonitorTests` 19, `MarkdownParserTests` 24, `NoteEditorFocusTests` 1,
`NoteEditorModeTests` 6, `NoteStoreTests` 17, `PanelGeometryTests` 28,
`PanelStateMachineTests` 28, `PanelWindowTests` 6, `PresentationFenceTests` 5,
`ScreenEdgeResolverTests` 17. Total 173, up from 131 before the peek/Markdown
change; no prior test was removed.

Tests use no timers and no sleeps: `PanelStateMachine` takes timer expiry as an
input event, and `EdgeMonitor` classifies injected pointer locations against
injected `ScreenSnapshot`s, so results are deterministic. The one exception is
`NoteEditorFocusTests`, which hosts the real `PanelRootView` in a real
`KeyablePanel` and has to let SwiftUI render. It polls for the rendered body
text rather than sleeping a fixed amount, returns as soon as the condition
holds — 0.11 s in practice — and gives up instead of hanging.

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

The Codex run below predates the peek-rail and Markdown change and covers the
131-test state of the branch. Its findings still hold; its counts do not.

After the Claude implementation and review fixes were complete, Codex repeated
the build from a separate DerivedData directory. The result bundle reports 131
tests passed, 0 failed, and 0 skipped. A separate clean analyzer build also
finished with `** ANALYZE SUCCEEDED **`, and `git diff --check` was clean.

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

Rows 2 and 3 are the reported failure, which returned `focusedElementId 0`
before the fix. An intermediate build without `await Task.yield()` fixed the tab
rows but left `편집` focused on `AXOutline`, the rail list — that build is what
established the yield's necessity rather than a guess about it.

**Scope and honesty.** This exercised a single display, with the panel already
expanded and the app already active. It did not cover the first reveal from a
cold peek with another app frontmost, nor real mouse clicks — `AXPress` is not a
click. Checklist rows 3 and 18 below stay the human check for those.

**Store impact.** The check ran against the app's real store: an attempt to
redirect it with `HOME` failed, because `applicationSupportDirectory` resolves
from the account, not the environment. Ten empty untitled notes are left in
`Application Support/SideNote/SideNote.store`. The pre-review store was empty, so
all ten are disposable test data; removing the directory recoverably is the
owner's call and is not done here.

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
Markdown with a local preview. The pure parts are asserted; every visual and
click-through claim needs a runtime pass.

| Behavior | Proven automatically | Still needs runtime verification |
| --- | --- | --- |
| Peek window height | `PanelGeometryTests` asserts the peeking frame is exactly `noteCount × (tabHeight + tabSpacing)`, top-anchored at `usableFrame.maxY - inset`, and capped to the usable height. Reverting to the old full-height frame fails 3 of them | That the rendered `List` really occupies that pitch, so no tab is clipped and no empty strip remains |
| Empty state | `hasPeekContent` is `false` at zero notes and `SideNoteController` dismisses instead of presenting | That edge hover with an empty store shows nothing and creates no window |
| Click-through beside the tabs | Not assertable here: it is an AppKit hit-testing property of a transparent window region | Clicking the screen edge above/below the tab stack must reach the app underneath |
| Tab shape and flushness | Frames are asserted flush to `displayFrame.minX`/`maxX` for both sides | That only the inward corners are rounded, at the larger radius, with transparent gaps, and that the material paints behind the editor only |
| Reorder, selection, pin, color | Unchanged code paths, covered by `NoteStoreTests` and `PanelStateMachineTests` | Drag-to-reorder still works inside the shrink-wrapped window |
| Markdown preview | `MarkdownParserTests` covers every supported block, and `NoteEditorModeTests` covers the "always opens in `편집`" rule | That `미리보기` renders, is selectable and scrollable, and that switching back to `편집` shows the untouched source |
| New note from the editor | Button wired to the same `controller.newNote()` as the menu command | The toolbar `+` and `새 노트` both create and open a note |

No data migration was needed: `Note.body` keeps its type and contents, and the
preview only reads it. No package, no network call, and no protected-permission
API was added — the `grep` in the static checks above still returns no matches.

## Codex review findings — status

Nine defects were confirmed by independent Codex reviews. All nine are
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
| 14 | The peek shows only tabs, sized to them | **Not run — new** | With one note, hover the edge. Exactly one tab appears, hanging from the top of the usable area. There is no material slab, no full-height strip, and no `+` button. Repeat with four notes and with more notes than fit: the stack must cap at the usable height and scroll. |
| 15 | Clicks beside the tabs reach the app underneath | **Not run — new** | While peeking with one note, click the screen edge well below the tab. A window behind SideNote must receive that click; the peek must not swallow it. |
| 16 | Tab shape mirrors and stays flush | **Not run — new** | For each `표시 위치`, confirm the tabs touch the physical edge, that only the inward corners are rounded, that the gaps between tabs show the desktop through, and that opening a note paints the material behind the editor only. |
| 17 | Reorder still works in the shrink-wrapped window | **Not run — new** | With three notes peeking, drag the middle tab to the top. The order must persist across a relaunch. |
| 18 | `편집` / `미리보기` behaves | **Partly passed — focus re-tested above** | Open a note, type Markdown covering a heading, a list, a quote, a link, inline code, a fenced block and a rule. Switch to `미리보기`: it renders, text is selectable, long content scrolls. Switch back: the source is byte-identical. Click another tab: the editor opens in `편집` and accepts typing at once. |
| 19 | New note from the editor toolbar | **Not run — new** | With a note open, click `+` in the toolbar. A new note is created, selected, and ready for typing, exactly as `새 노트` does. |

## Definition of done

| Criterion | Status |
| --- | --- |
| Builds from a clean checkout | Met |
| Automated tests pass | Met — 173/173 |
| Manual checklist recorded with results | Recorded above; rows 2 and 3 passed in Codex runtime checks before this change. Rows 14–19 are new and **not** run. The remaining hardware scenarios are **not** marked passed |
| No runtime network call | Met |
| No protected-permission request | Met by static inspection; row 6 confirms on hardware |
