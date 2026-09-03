# SideNote MVP verification

Environment: macOS 26.6.2 (25G83), Xcode 26.6 (17F113), Swift 6.3.3,
XcodeGen 2.46.0. Branch `sidenote-claude-implementation`.

## Automated — completed

All commands run from a clean checkout of this worktree.

| Command | Result |
| --- | --- |
| `xcodegen generate` | Created `SideNote.xcodeproj` |
| `xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **`, no warnings from `Sources/` |
| `xcodebuild ... test` | `** TEST SUCCEEDED **` — 75 tests, 0 failures |
| `xcodebuild ... analyze` | `** ANALYZE SUCCEEDED **`, no analyzer findings |
| `git diff --check` | Clean, no output |

### Test coverage against the spec's required list

| Required coverage | Suite | Tests |
| --- | --- | --- |
| Left and right visible/hidden panel geometry | `PanelGeometryTests` | 9 |
| Switching side while peeking and while a note is open | `PanelStateMachineTests` | `testSwitchingSideWhilePeeking…`, `…WhileANoteIsOpen…`, `…WhilePinned…`, `…WhileHidden…` |
| Reveal/hide delay cancellation and pinned behavior | `PanelStateMachineTests` | `testLeavingBeforeTheDelayCancelsTheReveal`, `testReentryCancelsThePendingHide`, `testReenteringTheTriggerZoneAlsoCancels…`, `testPinnedPanelSurvivesThePointerLeaving`, `testSelectingANoteDisarmsAPendingReveal` |
| Exactly one selected note | `PanelStateMachineTests` | `testOnlyOneNoteIsEverSelected`, `testHiddenAndPeekingHaveNoSelection` |
| External-vs-internal multi-display edge classification | `ScreenEdgeResolverTests`, `EdgeMonitorTests` | 11 + 8 |
| Settings persistence and invalid-value fallback | `AppSettingsTests` | 10 |
| Note CRUD and ordering in an in-memory SwiftData container | `NoteStoreTests` | 11 |

Suite totals: `AppSettingsTests` 10, `EdgeMonitorTests` 8, `NoteStoreTests` 11,
`PanelGeometryTests` 9, `PanelStateMachineTests` 26, `ScreenEdgeResolverTests` 11.

Tests use no timers and no sleeps: `PanelStateMachine` takes timer expiry as an
input event, and `EdgeMonitor` classifies injected pointer locations against
injected `ScreenSnapshot`s, so results are deterministic.

## Static / structural checks — completed

| Check | How | Result |
| --- | --- | --- |
| No Dock icon; menu-bar utility | `plutil -p SideNote.app/Contents/Info.plist \| grep -i lsuielement` | `"LSUIElement" => true` |
| No network dependency at runtime | `otool -L SideNote.app/Contents/MacOS/SideNote \| grep -iE 'network\|cfnetwork\|socket'` | No network frameworks linked |
| No protected-permission APIs | `grep -rniE 'AXIsProcessTrusted\|CGRequestListenEventAccess\|CGPreflightListenEventAccess\|CGWindowListCreateImage\|IOHIDRequestAccess\|URLSession\|NSURLConnection\|Network\.' Sources/` | No matches |
| App launches and stays resident | Ran `SideNote.app/Contents/MacOS/SideNote` for 6 s | Process alive, empty stderr, no permission prompt |

`EdgeMonitor` uses only `NSEvent.addGlobalMonitorForEvents` / `addLocalMonitorForEvents`
for mouse movement and mouse-down, plus a **local**-only `keyDown` monitor for
Escape. None of these require Accessibility, Input Monitoring, or Screen
Recording. No global keyboard monitor and no `CGEventTap` is installed.

## Manual acceptance checklist — still manual

These need a human at a real Mac with two displays; they cannot be asserted from
this headless run. Each row lists what to do and what to look for.

| # | Check | Status | How to verify |
| --- | --- | --- | --- |
| 1 | Safari or Finder remains active while edge hover reveals the rail | **Not run** | Activate Safari, move the pointer to the configured edge, hold past the reveal delay. The rail appears; Safari stays frontmost (its menu bar and title bar stay active). |
| 2 | Both left and right settings work without relaunching | **Not run** | `설정` → `표시 위치` → `왼쪽`, close Settings, hover the left edge. Switch back to `오른쪽` and hover the right edge. No relaunch in between. |
| 3 | A tab click opens only its note and permits typing immediately | **Not run** | With the rail up, click a tab. Exactly one note appears; start typing without another click — text lands in the body. Click a second tab; the first note is replaced, not stacked. |
| 4 | The panel stays on the display where it was triggered | **Not run** | With two displays, trigger on the secondary display's outer edge. The rail and panel appear there and stay there. Also confirm the shared internal edge between displays reveals nothing. |
| 5 | Space change, full-screen app, and Stage Manager leave no stranded panel | **Not run** | Reveal the rail, switch Spaces, enter a full-screen app, toggle Stage Manager. The panel must not be stranded on the old Space or stuck permanently visible. |
| 6 | No protected macOS permission prompt appears | **Not run** | On a Mac that has never run SideNote, launch it and exercise edge hover, tab clicks, and Escape. No Accessibility / Input Monitoring / Screen Recording prompt should appear, and `System Settings → Privacy & Security` should not list SideNote. |
| 7 | Relaunch preserves notes, order, colors, pin state, and settings | **Not run** | Create three notes, reorder them, recolor one, pin one, change the side and panel width. Quit from the menu bar, relaunch, and confirm every value survived. |
| 8 | `로그인 시 실행` registers only after the user enables it | **Not run** | Confirm SideNote is absent from `System Settings → General → Login Items` before enabling. Enable `로그인 시 실행`; it appears. Disable it; it disappears. |
| 9 | Reduce Motion uses an immediate transition | **Not run** | `System Settings → Accessibility → Display → Reduce Motion` on, then hover the edge. The rail appears without the slide. |
| 10 | Light and dark appearance | **Not run** | Toggle `System Settings → Appearance`. The panel material, tab colors, and editor text stay legible in both. |

## Definition of done

| Criterion | Status |
| --- | --- |
| Builds from a clean checkout | Met |
| Automated tests pass | Met — 75/75 |
| Manual checklist recorded with results | Recorded above; rows 1–10 still require a human on real hardware |
| No runtime network call | Met |
| No protected-permission request | Met by static inspection; row 6 confirms on hardware |
