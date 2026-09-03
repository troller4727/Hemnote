# SideNote MVP specification

## Product goal

SideNote is a private, Mac-only notes utility. Moving the pointer to a configured
screen edge reveals a slim vertical rail of note tabs. Clicking a tab slides only
that note into view from the same edge. Notes and settings stay on the Mac; the
app has no account, server, analytics, or AI/API dependency at runtime.

## Supported environment

- Native macOS app built with SwiftUI and AppKit.
- Deployment target: macOS 14 or later.
- Project generation: XcodeGen (`project.yml`).
- Local development tools currently available: Xcode 26.6, Swift 6.3, XcodeGen.

## Core interaction

The interaction is a small state machine:

1. `hidden`: no note content is visible.
2. `peeking`: entering the configured edge reveals a narrow vertical tab rail.
3. `open(noteID)`: clicking a tab slides that note panel inward.
4. `pinned(noteID)`: the selected note remains visible when the pointer leaves.

Only one note panel may be open at a time. Selecting another tab replaces the
current note in the same panel.

### Edge behavior

- `PanelSide` has exactly two persisted values: `left` and `right`.
- Settings exposes a segmented control labelled `표시 위치` with `왼쪽` and
  `오른쪽` choices.
- Changing the side takes effect immediately without restarting the app.
- The pointer trigger, peek rail, panel placement, rounded corners, shadow, and
  slide animation all mirror together.
- Left: the rail and panel enter from `screen.frame.minX` and slide rightward.
- Right: the rail and panel enter from `screen.frame.maxX` and slide leftward.
- The trigger zone is 6 points wide by default and configurable from 2...16.
- A 120 ms reveal delay prevents accidental activation while crossing displays.
- A 400 ms delayed hide begins after the pointer leaves both rail and panel.
  Re-entry cancels the pending hide.
- `Escape` hides an unpinned panel. Clicking outside hides it after the same
  delay. Editing must never close the panel unexpectedly.

### Multiple displays and Spaces

- Use the display containing the pointer at the moment the trigger fires.
- Edge comparisons use `NSEvent.mouseLocation` and each `NSScreen.frame`.
- Treat each display's chosen outer edge as eligible; internal shared edges must
  not reveal a panel when another display continues immediately beyond them.
- Position the panel within the selected display's usable vertical frame.
- The rail and panel should follow the current Space and remain eligible beside
  full-screen apps where AppKit permits it.

## Windows and event monitoring

- Use AppKit `NSPanel` managed by a dedicated `PanelCoordinator`.
- Host SwiftUI content through `NSHostingView` or `NSHostingController`.
- The peek rail must not activate the app merely because it appears.
- Clicking a note tab may activate the app and make the editor key.
- Use matching global and local `NSEvent` monitors for mouse movement so edge
  detection works whether this app or another app is active.
- Do not request Accessibility, Input Monitoring, Screen Recording, or network
  permissions for the MVP.
- Do not keep an invisible click-blocking window over the screen edge.
- Window collection behavior must cover ordinary Spaces and full-screen/Stage
  Manager behavior using availability-safe AppKit options.

## Notes and persistence

Use SwiftData for local persistence.

`Note` fields:

- stable UUID
- title
- plain-text body
- tab color token
- sort order
- created date
- updated date
- pinned state

The MVP supports:

- create note
- edit title and body with autosave
- delete with confirmation
- reorder tabs
- select tab color from a small fixed palette
- pin/unpin the current note

Rich text, Markdown rendering, checklists, images, iCloud sync, and collaboration
are explicitly deferred. The data model should not prevent adding them later.

## App shell and settings

- Run as a menu-bar utility without a normal Dock icon by default.
- Menu-bar commands: `새 노트`, `노트 열기`, `설정`, `SideNote 종료`.
- Settings: display side, trigger width, reveal delay, hide delay, panel width,
  and `로그인 시 실행`.
- Default side: right.
- Default panel width: 380 points; user range: 280...600.
- Register launch-at-login with `SMAppService.mainApp` only after the user enables
  the setting.

## Visual direction

- Native macOS material background, rounded inward corners, and a restrained
  shadow rather than a web-style window.
- The hidden edge shows nothing. Peeking shows only colored tabs and short note
  titles. Opening shows the selected note and keeps the rail attached.
- Animation target: 180...240 ms with an ease-out curve.
- Respect Reduce Motion by using an immediate or cross-fade transition.
- Support light and dark appearance.

## Architecture boundaries

- `EdgeMonitor`: event monitors, pointer/display resolution, trigger decisions.
- `PanelGeometry`: pure calculations for left/right hidden and visible frames.
- `PanelCoordinator`: AppKit panel lifecycle and animation only.
- `NoteStore`: SwiftData CRUD and ordering.
- SwiftUI views: rail, editor, menu, and settings; no global event logic.
- `AppSettings`: persisted user defaults with typed validation.

## Required verification

Automated tests must cover:

- left and right visible/hidden panel geometry
- switching side while peeking and while a note is open
- reveal/hide delay cancellation and pinned behavior
- exactly one selected note
- external-vs-internal multi-display edge classification
- settings persistence and invalid-value fallback
- note CRUD and ordering in an in-memory SwiftData container

The repository must provide deterministic commands for:

- generating the Xcode project
- building the Debug app
- running unit tests
- checking formatting or static diagnostics used by the project

Manual acceptance checklist:

- Safari or Finder remains active while edge hover reveals the rail.
- Both left and right settings work without relaunching.
- A tab click opens only its note and permits typing immediately.
- The panel stays on the display where it was triggered.
- Changing Space, entering a full-screen app, and using Stage Manager do not
  produce a stranded or permanently visible panel.
- No protected macOS permission prompt appears.
- Relaunch preserves notes, order, colors, pin state, and settings.

## Definition of done

The MVP is done only when the app builds from a clean checkout, automated tests
pass, the manual checklist is recorded with results, and no runtime network call
or protected-permission request is present.
