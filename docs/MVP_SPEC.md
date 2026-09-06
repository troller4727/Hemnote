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
2. `peeking`: entering the configured edge reveals the note tabs, each at its
   own place on that edge.
3. `open(noteID)`: clicking a tab slides that note's compact card inward,
   aligned to the tab that was clicked.
4. `pinned(noteID)`: the selected note remains visible when the pointer leaves.

Only one note card may be open at a time. Selecting another tab replaces the
current note in the same card and re-aligns it to the new tab.

### Clicking a tab is a toggle

Clicking a tab whose card is **already open** closes just that card and returns
to `peeking`: the tabs stay on the edge and nothing is dismissed. Clicking the
same tab again opens it. Clicking a *different* tab still switches the one card
rather than closing it.

- The toggle works from `open` and from `pinned`. Closing from `pinned` returns
  to `peeking`, so the tabs then follow the ordinary hide delay.
- Only the panel state changes. The note's persisted `isPinned` flag is written
  by the pin control alone, so a pinned note closed this way reopens pinned.
- A completed drag is never a click: it must not open, close, or toggle
  anything.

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

### Resizing the card

The open card carries a resize grip at its lower **inward** corner - bottom-left
on the right edge, bottom-right on the left - and dragging it resizes that note's
card.

- The card is anchored on two sides: its outer edge to the physical screen edge,
  its top to the selected tab. Only the inward and lower edges move, so the
  card/tab relationship the spec already requires is preserved at every size.
- Dragging inward widens and dragging down heightens, mirrored with the panel
  side. The drag is measured against `NSEvent.mouseLocation`, because the card
  resizes under the pointer and a view-space translation would collapse toward
  zero - the same reason a tab drag does.
- The size is clamped to the existing card width and height ranges, and then to
  what the display can hold: the room beside the tab column and the usable
  vertical box. A display too small for the smallest allowed card yields what
  fits rather than an inverted range.
- The live card follows the pointer directly, without the reveal slide's queued
  animation. The value is written to settings once, at drag end.
- The size belongs to the **note**, not to the app: selecting another tab shows
  that note's own size, and deleting a note forgets its size along with its tab
  placement.
- The grip is a real accessibility element with a label, the current size as its
  value, and increment/decrement actions, so the card can be resized without a
  pointer.
- The grip is inside the existing card window. No window is added and none grows,
  so the compact separate-window click-through is unchanged.

### Vertical placement of each tab

Tabs do not have to live in one stack at the top of the edge. **Each tab carries
its own vertical placement** and is dragged on its own.

- Every tab is its own drag handle. Pressing a tab and moving vertically slides
  *that tab* to a new place on the same edge, where it stays. The other tabs do
  not move.
- There is no separate drag handle, no rail background, and no window spanning
  the tabs. A permanent slab beside or between the tabs would swallow clicks
  meant for the app underneath, which is the one thing the shrink-wrapped
  windows exist to avoid.
- A press that never travels more than 3 points is still an ordinary click and
  toggles its note. A completed drag never opens or closes one.
- Each placement is persisted as a **normalized** `0...1` fraction of the free
  vertical room, not a point offset: `0` puts the tab flush with the top of the
  usable frame, `1` flush with the bottom. Placements are stored per note id
  under one `tabPositions` key. A defaults domain written before that key existed
  initially reads back an empty set. On the first controller start, each missing
  entry is recorded at its legacy-compatible fallback position. This changes no
  note or SwiftData schema, preserves the old on-screen layout, and prevents a
  later create, delete, or reorder from moving any existing tab.
- A note with no stored placement falls back to a **deterministic legacy
  layout**: tab `n` lands on the exact pixel the old single rail put it on,
  anchored by the old `railPosition` setting, which is still read so a rail the
  user had already dragged comes back where they left it. Once there are more
  tabs than fit - where the old rail scrolled - the fallback spreads them evenly
  over the whole travel instead, because separate windows cannot scroll and
  piling them up would strand tabs underneath each other.
- A new note takes the next legacy row, nudged clear if a dragged tab already
  occupies it, and that placement is recorded at creation. Creating a note never
  moves an existing one.
- Every tab is clamped completely inside the usable vertical area at every
  position. On a usable box shorter than one tab there is no free room and
  dragging moves nothing - the movement degrades to zero rather than pushing the
  tab off screen. Unlike the old rail, a tab's travel does not shrink as notes
  are added.
- Because it is a fraction of the free room, the same stored value places a tab
  proportionally on a different display and with or without a Dock.
- A dropped tab that would sit exactly under another is nudged to the nearest
  free placement so at least `minimumTabExposure` (24 pt) of it stays clickable -
  **where room permits**. On a packed edge with no free placement the drop is
  honoured as-is. Only the dropped tab is ever moved.
- The open card follows a drag **only when the tab being dragged is its own**.
  Dragging any other tab leaves the card where it is. The moving windows skip the
  reveal slide's queued animation; the value is written to settings once, at drag
  end.
- Reordering tabs is the same gesture with `Option` held. The mode is decided
  once, when the drag is recognised, so releasing the key mid-drag does not
  switch it. Vertical placement and stored note order stay separate concepts:
  moving a tab never renumbers a note, and reordering never rewrites a stored
  placement.

### Multiple displays and Spaces

- Use the display containing the pointer at the moment the trigger fires.
- Edge comparisons use `NSEvent.mouseLocation` and each `NSScreen.frame`.
- Treat each display's chosen outer edge as eligible; internal shared edges must
  not reveal a panel when another display continues immediately beyond them.
- Position every window within the selected display's usable vertical frame.
- The tabs and card should follow the current Space and remain eligible beside
  full-screen apps where AppKit permits it.

## Windows and event monitoring

- Use AppKit `NSPanel`s managed by a dedicated `PanelCoordinator`.
- Host SwiftUI content through `NSHostingView` or `NSHostingController`.
- There is **one shrink-wrapped window per painted box**, never a wide slab:
  - one *tab* window per note, exactly `railWidth` by `tabHeight`, placed by that
    note's own vertical position;
  - the *card*, shown only while a note is open.
  A single window covering several of them would have to span the union of
  wherever those boxes sit, leaving a tall transparent region between them. That
  region still intercepts every click that lands in it, which is exactly what
  the peek exists to avoid. This is why tabs became separate windows when they
  gained independent placement: a full-height transparent rail is not an
  acceptable structure, however convenient.
- The peek windows must not activate the app merely because they appear.
- While peeking, each tab window is exactly one tab tall and placed inside the
  usable frame by its own position. A full-height window that is merely
  transparent is not acceptable: it would still intercept clicks along the whole
  screen edge.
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
- delete with confirmation
- reorder tabs (`Option`-drag a tab)
- select tab color from a small fixed palette
- pin/unpin the current note

### Markdown

The body is Markdown source, stored verbatim. There is no rendered copy and no
data migration: every existing plain-text note is already valid Markdown.

There is **one body, always editable**. The note is not switched between an
editor and a renderer: the Markdown is styled live, in place, on the same text
the user is typing. There is no mode control, nothing is ever read-only, and
typing, selecting, undoing, and the footer's insertions work at every moment.

- The body is an autosaving `NSTextView` over the raw source. It is not a SwiftUI
  `TextEditor`: the footer needs the caret and selection to place Markdown
  markers around them, macOS 14 exposes neither from SwiftUI, and the live
  styling needs the text storage. Smart quotes, dashes, and text replacement are
  off - they corrupt Markdown.
- Opening or switching notes hands the focus back to that same text view, so a
  tab click still accepts typing immediately.
- Styling is **display only**: font weight and size, colour, background tint and
  underline applied to the text storage, plus glyph suppression and one drawn
  control. Nothing inserts, removes, or rewrites a character, so a caret offset
  is a source offset at every moment and the selection maps onto the bytes it
  appears to.
- Supported live: headings, bold, italic, inline code, links, unordered and
  ordered lists, task items, block quotes, fenced code blocks, and horizontal
  rules.

#### Live preview: conceal and reveal

The body reads as a document and edits as source, one line at a time.

- On every line the caret and selection are **not** on, syntax markers are
  **concealed**: the `#` of a heading, the `**` and `*` of emphasis, the
  backticks, the `>` of a quote, and a link's brackets and URL. What is left is
  the text, styled.
- The line the caret is on - and every line a selection touches - shows its
  **exact raw Markdown**, so it can be edited directly, character for character.
  Moving the caret to another line hands the source over to that line.
- Losing focus reveals nothing: an unfocused card is wholly in preview.
- A task box is not zero-width concealed. Its three characters keep their
  monospaced width and are painted clear, and the view **draws a square
  checkbox** over exactly that space - empty, or filled with a tick when the
  item is checked. The task item's leading list bullet is zero-width concealed,
  so preview shows the square alone. On the line being edited the raw `- [ ]`
  comes back instead, with the box on its own tinted plate.
- Concealment is **glyph suppression**, not editing: the concealed characters
  generate `NSGlyphProperty.null` glyphs, which draw nothing and take no width.
  The text storage still holds every character. `Note.body` is the verbatim
  source at every moment, ⌘Z is unaffected, and nothing is migrated.
- A fence line (` ``` `) is never concealed. It is nothing *but* syntax, so
  hiding it would leave a blank line where the block's edge is, and an unclosed
  fence would vanish while it was being typed. Nothing inside a fence is
  concealed either.
- What is concealed is decided by a pure function of source plus selection
  (`MarkdownStyler.concealedRanges`), in the same UTF-16 offsets as the spans.
- The source-to-span model (`MarkdownStyler`) is pure, deterministic, and works
  in **UTF-16 offsets** - the unit `NSTextView` and `NSTextStorage` speak - so
  the AppKit bridge converts nothing and a CRLF or an emoji cannot shift a range.
  There is no second parser and no rendered copy. No package dependency and no
  network.
- Restyling preserves the selection and the caret, registers no undo action,
  resets typing attributes to plain so a keystroke after a heading is not itself
  a heading, and is skipped while an input method is composing - a Hangul
  composition carries its own marked-text attributes and rewriting them would
  cancel it.
- Attribute-only edits to the text storage post no text-change notification, so
  styling can never loop back into a model write.

#### Interactive checklists in the body

An unordered-list item written as a GFM task item - `- [ ] text` or
`- [x] text`, with any of the three list markers - shows its box as a distinct,
recognisable run, and clicking that box toggles the item at once.

- Only the three characters `[`, its state, and `]` are the click target. The
  rest of the line is ordinary editable, selectable text, and an ordinary
  bullet, an ordered-list item, and every other line have no click behavior at
  all. A click that lands past the end of a line toggles nothing.
- Only a single click toggles; a double- or triple-click selects, as anywhere
  else in the body. Typing over the marker with the keyboard works too - it is
  just text.
- A toggle rewrites **one character**: the one between the brackets. Indentation,
  the list marker, the spacing, and the item's own text come back byte for byte,
  and `Note.body` remains the single source of truth - there is no rendered copy
  and nothing to migrate.
- Each box is identified by its **UTF-16 offset in the source**, not by its text
  or its ordinal, so two items reading the same words toggle independently.
- The write goes through the same text-input path as typing: it is undoable and
  it autosaves exactly once, through the same change notification. An offset that
  no longer sits between the brackets of a real task item - including one now
  inside a fenced code block - is refused rather than applied.
- `[x]` and `[X]` both read as checked; a toggle writes lowercase `[x]`.

#### Enter continues the list

Pressing `Return` inside a list item starts the next item instead of an empty
line. The rule is a pure function of source plus caret
(`MarkdownEditing.listContinuation`); the view only delivers it.

- After a **task item** with text, Enter inserts a newline, the same
  indentation and list marker, and a **fresh unchecked** `[ ]` - even when the
  item it followed was checked. Finishing something starts something unfinished.
- After an **unordered** item, the same marker is repeated verbatim: `-`, `*`,
  or `+`, with its indentation.
- After an **ordered** item, the number counts on - `9.` to `10.`, `10.` to
  `11.` - keeping the indentation and the `.` or `)` delimiter it was written
  with.
- Enter on an item that has **no text** leaves the list: the empty prefix is
  removed and the caret lands at the start of the line. Nothing is inserted.
  Trailing spaces do not count as text.
- Text that only *looks* like a list because it sits inside a **fenced code
  block** is left exactly as typed.
- Everything else keeps native behavior: Enter in plain prose, in a heading, in
  a quote, over a **selection**, and with the caret inside the marker itself.
- The edit goes through the same `shouldChangeText`/`didChangeText` path as
  typing, so it is **one** step of ⌘Z and **one** autosave, and the caret ends
  after the new marker ready to type.

#### Markdown insertion controls

The card footer offers compact controls that insert Markdown **source**: heading,
bold, italic, inline code, bullet list, checklist, and link. They are not rich
text - each one writes characters the live styling already understands. They are
always enabled, because the body is always editable.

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

#### Pasted images

⌘V of a macOS screen capture, or of a PNG/TIFF copied from another app, inserts
that image into the body. This is the one image feature in the MVP; remote
images, general rich text, and file drag-and-drop remain deferred.

- **What is stored.** The bytes are normalized to PNG and written to
  `~/Library/Application Support/SideNote/attachments/<note id>/<uuid>.png`.
  Both path components are UUIDs the app generated, so nothing from the
  clipboard ever reaches the file system as a path. Nothing binary goes into the
  SwiftData store and the schema is unchanged.
- **What the note holds.** Only Markdown source, exactly as before:
  `![](sidenote-attachment://<note id>/<uuid>.png)`. The scheme is the app's own,
  so a body cannot name an arbitrary path.
- **Where it lands.** The insertion replaces the selection, takes a line of its
  own, and leaves the caret on the line **below** it - the caret's line is the
  one showing raw Markdown, so a caret left on the image line would show its
  source instead of the picture.
- **When it fails.** A clipboard that cannot be read, an image that will not
  encode, or a disk that will not take the file leaves the body byte for byte
  unchanged. Nothing is written to the note until the file is safely on disk.
- **Everything else pastes as it always did.** A pasteboard offering plain text
  is never treated as an image, so ordinary paste is untouched.
- The insertion goes through the same `shouldChangeText`/`didChangeText` path as
  typing: **one** step of ⌘Z and **one** autosave.
- Deleting a note removes that note's whole attachment directory, after the same
  containment check every read goes through.

#### Images in the live preview

An image line follows the same rule as every other construct: off the caret's
line it is presentation, on the caret's line it is source.

- Off the caret's line, the whole `![](…)` run's glyphs are suppressed, the line
  fragment is grown to the image's height, and the picture is drawn there,
  scaled down to the body width with its aspect ratio kept and capped in height.
  An image smaller than the body is never blown up.
- On the caret's line the run is raw Markdown again, directly editable.
- This is a transient TextKit presentation. The text storage always holds the
  verbatim source, so a caret offset is still a source offset and ⌘Z is
  unaffected.
- **Only the app's own attachments load.** `http`, `https`, arbitrary `file:`
  URLs, anything that is not `<uuid>/<uuid>.png`, and anything that resolves
  outside the attachment root all load nothing - the run simply stays visible as
  the raw Markdown it is. There is no network access at any point.
- A missing or corrupt file behaves the same way: the source is shown, nothing
  crashes.

Rich text, remote images, file drag-and-drop, iCloud sync, and collaboration are
explicitly deferred. The data model should not prevent adding them later.

## App shell and settings

- Run as a menu-bar utility without a normal Dock icon by default.
- Menu-bar commands: `새 노트`, `노트 열기`, `설정`, `SideNote 종료`.
- Settings: display side, trigger width, reveal delay, hide delay, card width,
  card height, and `로그인 시 실행`. Per-tab vertical placements and per-note card
  sizes are persisted too, but they are set by dragging a tab or the card's
  resize grip, not from the settings form.
- Default side: right.
- Default card width: 285 points; user range: 280...600.
- Default card height: 300 points; user range: 200...700. A defaults domain
  written before this key existed simply reads the default back - nothing is
  migrated.
- Default tab position: 0 (top); stored range 0...1. The legacy `railPosition`
  key is still read as the fallback layout's anchor and is no longer written.
- Per-note card sizes live under `cardWidths` and `cardHeights`, keyed by note
  id and validated entry by entry against the same width and height ranges. A
  note with no entry - which is every note in a defaults domain written before
  those keys existed - falls back to the global `panelWidth` and `cardHeight`,
  so it opens at exactly the size it always did. Nothing is migrated and the
  SwiftData schema is unchanged.
- Register launch-at-login with `SMAppService.mainApp` only after the user enables
  the setting.

## Visual direction

- A compact edge note, not a full-height sidebar: a solid pastel card with
  rounded inward corners and a restrained shadow.
- Geometry: 32 pt tab column, 94 pt tab height, 6 pt gap between tabs of the
  default layout, 24 pt minimum exposure between a dropped tab and its
  neighbours, 12 pt corner radius, and a card sized by settings (285 x 300 pt by
  default).
- The hidden edge shows nothing. Peeking shows only the colored tabs and their
  short titles - no rail background, no material slab, and no `+` button.
- Opening shows one compact card whose top edge meets the selected tab's top
  edge - wherever the user has placed that tab - clamped so it never leaves the
  usable frame. It never becomes a full-screen-height editor. The card sits
  beside its own tab.
- The selected tab and its open card share one pastel; unselected tabs sit one
  shade back.
- Tab titles run down the tab as upright stacked characters, elided to fit. The
  elision is derived - the stored title is never shortened.
- Tabs stay flush against the configured physical screen edge, and only their
  free inward end is rounded: on the right a tab rounds its left corners and
  leaves the right square; on the left this mirrors.
- The **card** background is rounded evenly instead: the same `cornerRadius` on
  all four corners, identical on the left and right edge. The tab edge shapes are
  unchanged.
- The card's background and its rounded corners belong to the card only and must
  not paint behind the tabs.
- New notes come from the card footer's overflow menu and the menu-bar command.
- Animation target: 180...240 ms with an ease-out curve.
- Respect Reduce Motion by using an immediate or cross-fade transition.
- Support light and dark appearance.

## Architecture boundaries

- `EdgeMonitor`: event monitors, pointer/display resolution, trigger decisions.
- `PanelGeometry`: pure calculations for the tab and card frames, hidden and
  visible, on both edges, including a tab's own vertical placement, the drag
  arithmetic behind it, the deterministic fallback layout, the drop resolution
  that keeps a dropped tab reachable, and the reorder row arithmetic.
- `PanelCoordinator`: AppKit lifecycle and animation for the per-tab panels and
  the card panel only.
- `MarkdownEditing`: pure Markdown source insertions and their caret rules, and
  the pure Enter-continues-the-list edit.
- `MarkdownChecklist`: the pure one-character checkbox toggle.
- `NoteStore`: SwiftData CRUD and ordering.
- `MarkdownStyler`: the pure UTF-16 source-to-style-span model, the task-box
  offsets, the list item a line begins, and which ranges preview conceals.
- `LiveMarkdownTextView` / `MarkdownStyleApplier`: the narrow AppKit bridge that
  applies those spans to the text storage, suppresses the concealed glyphs,
  draws the checkboxes, delivers the Enter edit, and turns a click on a task box
  into a one-character edit.
- SwiftUI views: tabs, editor, menu, and settings; no global event logic.
- `AppSettings`: persisted user defaults with typed validation.

## Required verification

Automated tests must cover:

- left and right visible/hidden tab-window geometry
- one window per tab for zero, one, and many notes; the default layout's top
  anchor; and the spread that replaces the old scrolling cap
- a tab's vertical placement at top, middle, and bottom; its clamping inside the
  usable frame on several screen shapes; the zero-slack case on a box shorter
  than one tab; the drag-to-position arithmetic; the fact that one tab's frame
  depends on nothing but its own position; and that the card follows a tab to
  every placement
- the deterministic legacy fallback layout: that it reproduces the old rail
  pixel for pixel at every anchor, that it clamps an out-of-range index, and that
  it spreads rather than piles up past the fitting point
- drop resolution: an untouched drop on free room, a nudge clear of a buried
  drop, the nearest-free-side choice, the packed-edge case where the drop stands,
  and that only the dropped tab is affected
- per-tab position persistence, an absent key, a broken entry, and forgetting a
  deleted note's placement
- materializing legacy fallback positions before a create, delete, or reorder so
  every unaffected tab keeps exactly the same position
- the tab-click toggle: opening, closing only the card, reopening, doing both
  from `pinned` without touching the note's stored pin, and switching to a
  different tab instead of closing
- the card's alignment to the selected tab and its clamping inside the visible
  screen, on both edges, for zero, one, and many notes
- the pure Markdown insertion transformations and their caret rules
- the source-to-span model: every supported construct, the outermost-first
  ordering the applier depends on, precedence between overlapping constructs
  (a rule over a list marker, code over emphasis, emphasis nested in emphasis, a
  link label styled in its own right), malformed syntax that must style nothing,
  and that a scan never rewrites the source
- span offsets under Unicode and CRLF: that every emitted range addresses whole
  composed characters and that a surrogate pair or a `\r\n` earlier in the note
  does not shift one
- the live text view: that styling changes no character, that a heading, bold,
  italic, code, a fenced block, and a task box each land as attributes, that the
  style is *removed* again when the syntax is deleted, that restyling preserves
  the selection and the caret, registers no undo action, resets typing
  attributes, follows the card's ink, and is skipped mid-composition
- concealment as a pure function: which markers hide with no selection, that the
  caret's line and every line a selection touches stay raw, that a fence line and
  everything inside a fence are never concealed, that no text character and no
  task box is ever concealed, that a stale selection past the end is clamped, and
  that the ranges do not shift for an emoji or a CRLF earlier in the note
- concealment in the live view: that a concealed marker generates a `.null`
  glyph and so takes no width, that the source is unchanged either way, that
  moving the caret moves which line is raw, that losing focus conceals the whole
  note, that a task box is painted clear in preview and gets its plate back on
  the edited line, and that the checkbox is drawn square and centred inside the
  three characters it stands for
- Enter continuation as a pure function: indentation, all three unordered
  markers, a checked task starting a fresh unchecked one, ordered items with `.`
  and `)` and multi-digit ordinals, leaving the list from an empty task, bullet
  and numbered item, a caret in the middle of an item, CRLF and emoji offsets,
  and everything it must decline - prose, headings, quotes, rules, a selection, a
  caret inside the marker, and list-looking text inside a fence
- Enter in the live view: that a continued item is one step of ⌘Z, autosaves
  exactly once, is refused on a read-only view, and that plain Enter and Enter
  over a selection keep native behavior
- task-item parsing: both states, every list marker, an empty item, text that
  only looks like a box, an ordered item that is never one, one inside a fenced
  block, and the marker offsets under indentation, multibyte text, and CRLF
- the checkbox toggle: that it flips one character and leaves the rest of the
  source identical, that it is its own inverse, that two identical items toggle
  independently, that a stale or junk offset writes nothing, and that in the live
  view it is undoable and autosaves exactly once
- checkbox hit mapping: that only the three marker characters are a click
  target, that every index inside a box finds that box, and that duplicate items
  map to their own marker
- the resize arithmetic on both edges: direction, mirroring, clamping to the
  settings ranges and to the display, a non-finite drag distance, and that a
  resized card keeps its screen edge, its tab alignment, and the usable frame
- per-note card size persistence, the global fallback for a note that was never
  resized, an absent key, a broken entry, one write per drop, and forgetting a
  deleted note's size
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

- Safari or Finder remains active while edge hover reveals the tabs.
- Both left and right settings work without relaunching.
- A tab click opens only its note and permits typing immediately.
- The panel stays on the display where it was triggered.
- Changing Space, entering a full-screen app, and using Stage Manager do not
  produce a stranded or permanently visible panel.
- No protected macOS permission prompt appears.
- Relaunch preserves notes, order, colors, pin state, and settings.
- Dragging one tab up or down moves only that tab and leaves it there; every
  other tab stays exactly where it was.
- Dragging the selected tab carries its open card along; dragging any other tab
  leaves the card still.
- Dropping a tab on top of another leaves a clickable strip of both showing.
- A completed drag does not open or close a note, and a plain click still does.
- Clicking the open tab again closes only its card and leaves the tabs peeking;
  clicking it once more reopens it, still pinned if it was pinned.
- Clicking a different tab switches the one card instead of closing it.
- The card's four corners share one radius on both the left and right edge.
- The dragged placements survive quitting and relaunching the app, and notes
  that were never dragged come back in the same order and place they were in
  before the upgrade.
- With one note the peek shows one tab-sized window, not full height, and clicks
  beside and between tabs reach the app underneath.
- An open card is compact, aligned to its tab, and clicks above and below it
  reach the app underneath.
- With no notes edge hover shows nothing at all.
- The body styles Markdown live while staying editable: typing, selecting,
  ⌘Z, and the footer's insertion controls work at every moment, and the stored
  source is unchanged apart from what was typed.
- Lines away from the caret hide their `#`, `**`, backticks, `>`, and link
  brackets, and their task items show a drawn checkbox. Clicking into a line
  brings that line's raw Markdown back; moving off it hides the markers again;
  clicking away from the body puts the whole note into preview.
- Pressing Enter at the end of `- [x] done` produces `- [ ] `, at the end of
  `9. nine` produces `10. `, and on an empty item clears the marker instead of
  making another. One ⌘Z takes the whole continuation back.
- Typing Korean into the body composes and commits normally, and the committed
  text picks up its styling.
- Clicking a task item's checkbox toggles it at once; two identically worded
  items toggle independently; clicking or selecting the item's *text* toggles
  nothing, and neither does a click past the end of the line.
- Dragging the card's corner grip resizes it smoothly, keeps it on its edge and
  its tab, and the size survives a relaunch.
- Each note remembers its own card size: switching tabs switches the size.

## Definition of done

The MVP is done only when the app builds from a clean checkout, automated tests
pass, the manual checklist is recorded with results, and no runtime network call
or protected-permission request is present.
