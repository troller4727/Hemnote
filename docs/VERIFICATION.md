# SideNote MVP verification

Environment: macOS 26.6.2 (25G83), Xcode 26.6 (17F113), Swift 6.3.3,
XcodeGen 2.46.0. Branch `sidenote-claude-implementation`.

## Automated — completed

All commands run from a clean checkout of this worktree.

| Command | Result |
| --- | --- |
| `xcodegen generate` | Created `SideNote.xcodeproj` |
| `xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **`, no warnings from `Sources/` |
| `xcodebuild ... test` | `** TEST SUCCEEDED **` — 131 tests, 0 failures |
| `xcodebuild ... analyze` | `** ANALYZE SUCCEEDED **`, no analyzer findings |
| `git diff --check` | Clean, no output |

### Test coverage against the spec's required list

| Required coverage | Suite | Tests |
| --- | --- | --- |
| Left and right visible/hidden panel geometry | `PanelGeometryTests` | 17 |
| Switching side while peeking and while a note is open | `PanelStateMachineTests` | `testSwitchingSideWhilePeeking…`, `…WhileANoteIsOpen…`, `…WhilePinned…`, `…WhileHidden…` |
| Reveal/hide delay cancellation and pinned behavior | `PanelStateMachineTests` | `testLeavingBeforeTheDelayCancelsTheReveal`, `testReentryCancelsThePendingHide`, `testReenteringTheTriggerZoneAlsoCancels…`, `testPinnedPanelSurvivesThePointerLeaving`, `testSelectingANoteDisarmsAPendingReveal` |
| Exactly one selected note | `PanelStateMachineTests` | `testOnlyOneNoteIsEverSelected`, `testHiddenAndPeekingHaveNoSelection` |
| External-vs-internal multi-display edge classification | `ScreenEdgeResolverTests`, `EdgeMonitorTests` | 17 + 19 |
| Settings persistence and invalid-value fallback | `AppSettingsTests` | 14 |
| Note CRUD and ordering in an in-memory SwiftData container | `NoteStoreTests` | 17 |

Suite totals: `AppSettingsTests` 14, `ClickClassifierTests` 8,
`EdgeMonitorTests` 19, `NoteStoreTests` 17, `PanelGeometryTests` 17,
`PanelStateMachineTests` 28, `PanelWindowTests` 6, `PresentationFenceTests` 5,
`ScreenEdgeResolverTests` 17. Total 131.

Tests use no timers and no sleeps: `PanelStateMachine` takes timer expiry as an
input event, and `EdgeMonitor` classifies injected pointer locations against
injected `ScreenSnapshot`s, so results are deterministic.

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

## Codex review findings — status

Nine defects were confirmed by independent Codex reviews. All nine are
fixed on this branch. Finding 9 is a flaw Codex reproduced at runtime in the
patch for finding 7. The rightmost column separates what this run proved from
what still needs a human or an automation client on real hardware.

| # | Defect | Fix | Evidence |
| --- | --- | --- | --- |
| 1 | `NoteStore` used `ModelConfiguration(isStoredInMemoryOnly:)` with no URL, so production notes landed in the shared `Application Support/default.store` | Explicit `ModelConfiguration(url:)` under `Application Support/SideNote/SideNote.store`; directory created on demand; `directory:` parameter keeps tests isolated and the path testable; in-memory stores report `storeURL == nil` | **Verified at runtime.** `lsof` on the running app shows only the SideNote store; the pre-existing `default.store` is byte-identical after the run. No migration and no deletion of unrelated data. 6 tests in `NoteStoreTests` |
| 2 | A borderless non-activating `NSPanel` refuses key status, so after a tab click AX reported no frontmost/main/focused window and keyboard injection failed `window_not_focused` | `KeyablePanel` overrides `canBecomeKey`/`canBecomeMain`; the editor takes focus via `.task(id: note.id)` after presentation, and the panel view carries `.id(note.id)` so switching tabs re-establishes focus. `.nonactivatingPanel` is retained, so peeking still does not activate the app | **Partly verified.** `PanelWindowTests` proves a plain borderless panel cannot become key, that `KeyablePanel` can, and that `makeKeyAndOrderFront` really yields `isKeyWindow` in a live AppKit run. **Codex must re-test** the end-to-end AX/keyboard-injection path against the running app |
| 3 | Numeric `AppSettings` setters notified `onChange` from inside `write` before assigning the backing storage, so observers read the previous value | `persist` now clamps, assigns, writes to `UserDefaults`, then notifies — in that order | **Verified.** 4 tests in `AppSettingsTests` assert the callback sees each new clamped value and the already-persisted default |
| 4 | Selecting a note ignored `Note.isPinned`, so a note pinned before a relaunch came back unpinned, and an unpinned note inherited the previous note's pin | `PanelEvent.selectNote(id:pinned:)` carries the persisted flag; the controller passes `note.isPinned`; panel state now follows the selected note | **Verified.** 3 regression tests in `PanelStateMachineTests` plus the existing pin/unpin cases |
| 5 | The dismiss animation's completion unconditionally ordered the panel out, so a rapid present after a dismiss was hidden by the stale completion | `PresentationFence` issues a monotonic token per present/dismiss; the completion orders out only while its token is current | **Verified.** 5 tests in `PresentationFenceTests` cover the stale-token, burst, and never-reused cases |
| 6 | `ScreenEdgeResolver` rejected an entire display edge when a neighbour overlapped any part of its height, killing the exposed portion of a partially shared edge | `isEdgeExposed(at:of:in:side:)` replaces the display-wide check and is evaluated at the pointer's `y`; `triggeredScreenIndex` uses it. The display-wide API is gone — nothing needed it | **Verified.** 6 new tests in `ScreenEdgeResolverTests` cover short, tall, and vertically offset neighbours and the half-open segment boundaries |
| 7 | Only a global mouse-down monitor existed, so a click in another SideNote window such as Settings was never treated as `clickedOutside` | A local mouse-down monitor was added; both monitors route through `handleClick(at:)`, which emits `clickedOutside` only when the click misses the visible panel | **Superseded by finding 9.** The local monitor was right; classifying its clicks by screen point was not |
| 8 | `PanelGeometry` took one rectangle for both axes and the controller passed `visibleFrame`, so with a left or right Dock the trigger zone stayed on the physical edge while the rail anchored to the Dock-inset edge | `PanelGeometry` now takes the whole `ScreenSnapshot`: X comes from `displayFrame` (`NSScreen.frame`), Y and height from `usableFrame` (`NSScreen.visibleFrame`), per the spec. The ambiguous single-rectangle initialiser is gone, so the two frames cannot be mixed up | **Verified.** 8 new tests in `PanelGeometryTests` cover left-Dock and right-Dock for both panel sides, a bottom Dock, and that the rail always intersects the trigger strip. Reverting X to `visibleFrame` fails 10 of them |
| 9 | The finding-7 patch classified every click by screen point. Codex reproduced the failure live: the panel occupied x 1328–1754, y −1038–−12, Settings opened on top at x 1322–1702, y −828–−525, and a real click at (1500, −700) landed in Settings but was suppressed as "inside the panel", leaving it visible past 1 s | Local clicks are classified by window identity instead. `ClickClassifier` matches `NSEvent.windowNumber` against the panel's `NSWindow.windowNumber`, exposed by `PanelCoordinator.panelWindowNumber` and wired through the controller; only a click AppKit delivered to the panel window counts as inside. Clicks from other apps carry no window identity and keep the conservative point-based path | **Verified.** 8 tests in `ClickClassifierTests` and 11 in `EdgeMonitorTests`, including the repro's exact coordinates. Reverting local clicks to point-only fails 10 of them |

## Manual acceptance checklist — still manual

These need a human at a real Mac with two displays; they cannot be asserted from
this headless run. Each row lists what to do and what to look for.

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 1 | Safari or Finder remains active while edge hover reveals the rail | **Not run** | Activate Safari, move the pointer to the configured edge, hold past the reveal delay. The rail appears; Safari stays frontmost (its menu bar and title bar stay active). |
| 2 | Both left and right settings work without relaunching | **Not run** | `설정` → `표시 위치` → `왼쪽`, close Settings, hover the left edge. Switch back to `오른쪽` and hover the right edge. No relaunch in between. |
| 3 | A tab click opens only its note and permits typing immediately | **Not run — re-test for finding 2** | With the rail up, click a tab. Exactly one note appears; start typing without another click — text lands in the body. Click a second tab; the first note is replaced, not stacked. Confirm AX reports the panel as the focused window and that keyboard injection no longer fails `window_not_focused`. |
| 4 | The panel stays on the display where it was triggered | **Not run — re-test for finding 6** | With two displays, trigger on the secondary display's outer edge. The rail and panel appear there and stay there. The shared internal edge reveals nothing, but with displays of different heights or a vertical offset the *exposed* part of that edge must still reveal the rail. |
| 5 | Space change, full-screen app, and Stage Manager leave no stranded panel | **Not run** | Reveal the rail, switch Spaces, enter a full-screen app, toggle Stage Manager. The panel must not be stranded on the old Space or stuck permanently visible. |
| 6 | No protected macOS permission prompt appears | **Not run** | On a Mac that has never run SideNote, launch it and exercise edge hover, tab clicks, and Escape. No Accessibility / Input Monitoring / Screen Recording prompt should appear, and `System Settings → Privacy & Security` should not list SideNote. |
| 7 | Relaunch preserves notes, order, colors, pin state, and settings | **Not run — re-test for findings 1 and 4** | Create three notes, reorder them, recolor one, pin one, change the side and panel width. Quit from the menu bar, relaunch, and confirm every value survived. Selecting the pinned note must come back pinned: it stays visible when the pointer leaves. |
| 8 | `로그인 시 실행` registers only after the user enables it | **Not run** | Confirm SideNote is absent from `System Settings → General → Login Items` before enabling. Enable `로그인 시 실행`; it appears. Disable it; it disappears. |
| 9 | Reduce Motion uses an immediate transition | **Not run** | `System Settings → Accessibility → Display → Reduce Motion` on, then hover the edge. The rail appears without the slide. |
| 10 | Light and dark appearance | **Not run** | Toggle `System Settings → Appearance`. The panel material, tab colors, and editor text stay legible in both. |
| 13 | A left or right Dock does not detach the rail from the edge | **Not run — re-test for finding 8** | Move the Dock to the left, then to the right (`System Settings → Desktop & Dock → Position on screen`). For both `표시 위치` settings the rail must appear flush against the physical screen edge the pointer triggered, not offset by the Dock's width, and must still clear the menu bar vertically. |
| 11 | Clicking in Settings hides an unpinned panel | **Not run — re-test for findings 7 and 9** | Open a note, then open `설정` **positioned so it overlaps the panel** and click inside it. The unpinned panel hides after the hide delay. Clicking inside the note editor, and clicking a rail tab, must never hide it. |
| 12 | Rapid hide-then-reveal leaves no stranded panel | **Not run — re-test for finding 5** | Move the pointer off the panel and back onto the edge within the hide delay, repeatedly. The panel must end up visible, never ordered out by the interrupted dismiss. |

## Definition of done

| Criterion | Status |
| --- | --- |
| Builds from a clean checkout | Met |
| Automated tests pass | Met — 131/131 |
| Manual checklist recorded with results | Recorded above; rows 1–13 still require a human on real hardware. The checklist is **not** marked passed |
| No runtime network call | Met |
| No protected-permission request | Met by static inspection; row 6 confirms on hardware |
