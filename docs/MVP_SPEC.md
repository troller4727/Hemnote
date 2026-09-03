# SideNote MVP specification

## Product goal

SideNote is a private, Mac-only notes utility. Moving the pointer to a configured
screen edge reveals a slim vertical stack of note tabs. Clicking a tab slides
only that note into view from the same edge. Notes and settings stay on the Mac;
the app has no account, server, analytics, or AI/API dependency at runtime.

## Supported environment

- Native macOS app built with SwiftUI and AppKit.
- Deployment target: macOS 14 or later.
- Project generation: XcodeGen (`project.yml`).
- Local development tools currently available: Xcode 26.6, Swift 6.3, XcodeGen.

## Core interaction

The interaction is a small state machine:

1. `hidden`: no note content is visible.
2. `peeking`: entering the configured edge reveals the vertical tab stack.
3. `open(noteID)`: clicking a tab slides that note's compact card inward,
   aligned to the tab that was clicked.
4. `pinned(noteID)`: the selected note remains visible when the pointer leaves.

Only one note card may be open at a time. Selecting another tab replaces the
current note in the same card and re-aligns it to the new tab.

### Edge behavior

- `PanelSide` has exactly two persisted values: `left` and `right`.
- Settings exposes a segmented control labelled `표시 위치` with `왼쪽` and
  `오른쪽` choices.
- Changing the side takes effect immediately without restarting the app.
- The pointer trigger, tab stack, panel placement, rounded corners, shadow, and
  slide animation all mirror together.
- Left: the tabs and card enter from `screen.frame.minX` and slide rightward.
- Right: the tabs and card enter from `screen.frame.maxX` and slide leftward.
- The trigger zone is 6 points wide by default and configurable from 2...16.
- A 120 ms reveal delay prevents accidental activation while crossing displays.
- A 400 ms delayed hide begins after the pointer leaves both tabs and panel.
  Re-entry cancels the pending hide.
- `Escape` hides an unpinned panel. Clicking outside hides it after the same
  delay. Editing must never close the panel unexpectedly.

### Vertical placement of the rail

The tab stack does not have to live at the top of the edge.

- The whole rail is draggable by its tabs. Pressing anywhere on the stack and
  moving vertically slides the rail - and the open card with it - to a new place
  on the same edge, where it stays.
- There is no separate drag handle and no rail background. A permanent slab
  beside the tabs would swallow clicks meant for the app underneath, which is the
  one thing the shrink-wrapped rail exists to avoid.
- A press that never travels more than 3 points is still an ordinary click and
  opens its note. A completed drag never opens a note.
- The placement is persisted as a **normalized** `0...1` fraction of the free
  vertical room, not a point offset: `0` is flush with the top of the usable
  frame, `1` flush with the bottom. Default `0`, which is exactly where the rail
  used to be nailed. A defaults domain written before the key existed reads the
  default back; nothing is migrated.
- The rail is clamped completely inside the usable vertical area at every
  position. Once the tabs fill the available height there is no free room left
  and dragging moves nothing - the movement degrades to zero rather than pushing
  tabs off screen.
- Because it is a fraction of the free room, the same stored value places the
  rail proportionally on a different display, at a different note count, and with
  or without a Dock.
- The rail and the card move together during the drag, without the reveal slide's
  queued animation. The value is written to settings once, at drag end.
- Reordering tabs is the same gesture with `Option` held. The mode is decided
  once, when the drag is recognised, so releasing the key mid-drag does not
  switch it. Vertical placement and stored note order stay separate concepts:
  moving the rail never renumbers a note.

### Multiple displays and Spaces

- Use the display containing the pointer at the moment the trigger fires.
- Edge comparisons use `NSEvent.mouseLocation` and each `NSScreen.frame`.
- Treat each display's chosen outer edge as eligible; internal shared edges must
  not reveal a panel when another display continues immediately beyond them.
- Position both windows within the selected display's usable vertical frame.
- The tabs and card should follow the current Space and remain eligible beside
  full-screen apps where AppKit permits it.

## Windows and event monitoring

- Use AppKit `NSPanel`s managed by a dedicated `PanelCoordinator`.
- Host SwiftUI content through `NSHostingView` or `NSHostingController`.
- There are **two** edge windows, never one wide slab:
  - the *rail*, shrink-wrapped to the tab stack;
  - the *card*, shown only while a note is open.
  A single window covering both would have to span the union of the tab stack
  and the short card, leaving a tall transparent region beside the card. That
  region still intercepts every click that lands in it, which is exactly what
  the peek rail exists to avoid.
- The peek window must not activate the app merely because it appears.
- While peeking, the rail is shrink-wrapped to the tab stack's exact height and
  placed inside the usable frame by the user's rail position, capped to the
  usable height. A full-height window that is merely transparent is not
  acceptable: it would still intercept clicks along the whole screen edge.
- With no notes, edge hover shows no window at all.
- Clicks are classified against *every* on-screen edge window, by window
  identity for local events and by frame for events from other applications.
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
- Markdown source body
- tab color token
- sort order
- created date
- updated date
- pinned state

The MVP supports:

- create note
- edit title and Markdown body with autosave
- switch the body between `편집` and `미리보기`
- delete with confirmation
- reorder tabs (`Option`-drag a tab)
- select tab color from a small fixed palette
- pin/unpin the current note

### Markdown

The body is Markdown source, stored verbatim. There is no rendered copy and no
data migration: every existing plain-text note is already valid Markdown.

- The editor offers an accessible `편집` / `미리보기` control.
- `편집` is an autosaving plain-text `NSTextView` over the raw source. It is not
  a SwiftUI `TextEditor`: the footer needs the caret and selection to place
  Markdown markers around them, and macOS 14 exposes neither from SwiftUI.
  Smart quotes, dashes, and text replacement are off - they corrupt Markdown.
- Opening or switching notes always returns to `편집`, so a tab click still
  accepts typing immediately.
- `미리보기` renders the source locally and is selectable and scrollable. It
  never writes back.
- Preview supports headings, paragraphs, bold, italic, links, unordered and
  ordered lists, block quotes, inline code, fenced code blocks, and horizontal
  rules.
- Block structure is parsed by a pure, deterministic local parser
  (`MarkdownParser`); inline spans come from Foundation's
  `AttributedString(markdown:)`. No package dependency and no network.

#### Markdown insertion controls

The card footer offers compact controls that insert Markdown **source**: heading,
bold, italic, inline code, bullet list, checklist, and link. They are not rich
text - each one writes characters the preview already understands.

- Wrapping controls (bold, italic, inline code) wrap the selection and keep it
  selected; with no selection the caret lands between the markers; re-applying
  to an already wrapped selection unwraps it.
- Line controls (heading, bullet list, checklist) apply to every line the
  selection touches, and toggle off when all of those lines already carry the
  marker. With no selection the caret keeps its place in the line.
- `link` writes `[text](url)`: the caret lands in the URL slot when there was a
  selection, and in the label slot when there was not.
- Every transformation is a pure function of `(source, selection)` so the caret
  rules are unit-testable without a text view.

Rich text, images, iCloud sync, and collaboration are explicitly deferred. The
data model should not prevent adding them later.

## App shell and settings

- Run as a menu-bar utility without a normal Dock icon by default.
- Menu-bar commands: `새 노트`, `노트 열기`, `설정`, `SideNote 종료`.
- Settings: display side, trigger width, reveal delay, hide delay, card width,
  card height, and `로그인 시 실행`. The rail's vertical placement is persisted
  too, but it is set by dragging the rail, not from the settings form.
- Default side: right.
- Default card width: 285 points; user range: 280...600.
- Default card height: 300 points; user range: 200...700. A defaults domain
  written before this key existed simply reads the default back - nothing is
  migrated.
- Default rail position: 0 (top); stored range 0...1.
- Register launch-at-login with `SMAppService.mainApp` only after the user enables
  the setting.

## Visual direction

- A compact edge note, not a full-height sidebar: a solid pastel card with
  rounded inward corners and a restrained shadow.
- Geometry: 32 pt tab column, 94 pt tab height, 6 pt transparent gap between
  tabs, 12 pt inward corner radius, and a card sized by settings (285 x 300 pt
  by default).
- The hidden edge shows nothing. Peeking shows only the colored tabs and their
  short titles - no rail background, no material slab, and no `+` button.
- Opening shows one compact card whose top edge meets the selected tab's top
  edge - wherever the user has placed the rail - clamped so it never leaves the
  usable frame. It never becomes a
  full-screen-height editor. The tabs stay attached beside it.
- The selected tab and its open card share one pastel; unselected tabs sit one
  shade back.
- Tab titles run down the tab as upright stacked characters, elided to fit. The
  elision is derived - the stored title is never shortened.
- Tabs and the card stay flush against the configured physical screen edge. Only
  the free inward end is rounded: on the right the card and tabs round their
  left corners and leave the right square; on the left this mirrors.
- The card's background and rounded inward corners belong to the card only and
  must not paint behind the tabs.
- New notes come from the card footer's overflow menu and the menu-bar command.
- Animation target: 180...240 ms with an ease-out curve.
- Respect Reduce Motion by using an immediate or cross-fade transition.
- Support light and dark appearance.

## Architecture boundaries

- `EdgeMonitor`: event monitors, pointer/display resolution, trigger decisions.
- `PanelGeometry`: pure calculations for the rail and card frames, hidden and
  visible, on both edges, including the rail's vertical placement, the drag
  arithmetic behind it, and the reorder row arithmetic.
- `PanelCoordinator`: AppKit lifecycle and animation for both panels only.
- `MarkdownEditing`: pure Markdown source insertions and their caret rules.
- `NoteStore`: SwiftData CRUD and ordering.
- `MarkdownParser`: pure Markdown block parsing for the preview.
- SwiftUI views: tabs, editor, preview, menu, and settings; no global event logic.
- `AppSettings`: persisted user defaults with typed validation.

## Required verification

Automated tests must cover:

- left and right visible/hidden rail geometry
- the peeking height for zero, one, and many notes, its top anchor, and the
  usable-height cap that turns into scrolling
- the rail's vertical placement at top, middle, and bottom; its clamping inside
  the usable frame on several screen shapes; the zero-slack case where a full
  tab stack cannot move; the drag-to-position arithmetic; and the fact that the
  card follows the rail to every placement
- rail-position persistence, its default, and its invalid-value fallback
- the card's alignment to the selected tab and its clamping inside the visible
  screen, on both edges, for zero, one, and many notes
- the pure Markdown insertion transformations and their caret rules
- Markdown block parsing and the "notes open in `편집`" rule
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
- Dragging the tab stack up or down moves the whole rail there and leaves it
  there; the open card stays aligned to its tab throughout.
- A completed drag does not open a note, and a plain click still does.
- The dragged placement survives quitting and relaunching the app.
- With one note the peek window is one tab tall, not full height, and clicks
  beside it reach the app underneath.
- An open card is compact, aligned to its tab, and clicks above and below it
  reach the app underneath.
- With no notes edge hover shows nothing at all.
- `미리보기` renders the note and leaves the stored source unchanged.

## Definition of done

The MVP is done only when the app builds from a clean checkout, automated tests
pass, the manual checklist is recorded with results, and no runtime network call
or protected-permission request is present.
