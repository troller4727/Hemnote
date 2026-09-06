# SideNote

A private, Mac-only notes utility. Move the pointer to a configured screen edge
and your note tabs appear, each one placed wherever you dragged it down that
edge; click a tab and that note slides in from the same edge as a compact pastel
card aligned to its tab, at whatever size you dragged that note's card to. Note
bodies are Markdown, styled live in an always-editable body that hides its
markers on the lines you are not editing, with checklists you tick right where
you typed them.

Everything stays on the Mac: no account, no server, no analytics, no AI or API
dependency at runtime. SideNote requests no Accessibility, Input Monitoring, or
Screen Recording permission.

See [`docs/MVP_SPEC.md`](docs/MVP_SPEC.md) for the product contract and
[`docs/VERIFICATION.md`](docs/VERIFICATION.md) for verification results.

## Requirements

- macOS 14 or later (built and verified on macOS 26.6)
- Xcode 26.6 / Swift 6.3
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

`SideNote.xcodeproj` is generated, not tracked. `project.yml` is the source of
truth.

## Build, test, install

```sh
make generate   # regenerate SideNote.xcodeproj from project.yml
make build      # build the Debug app
make test       # run all unit tests
make analyze    # static analyzer
make check      # git diff --check (whitespace, conflict markers)
make            # generate + build + test
make install    # build, then copy SideNote.app into /Applications
```

The exact commands behind those targets:

```sh
xcodegen generate
xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' build
xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' test
xcodebuild -project SideNote.xcodeproj -scheme SideNote -configuration Debug -destination 'platform=macOS' analyze
git diff --check
```

### Local installation

```sh
make install
open /Applications/SideNote.app
```

SideNote runs as a menu-bar utility with no Dock icon. Look for the note icon in
the menu bar. To remove it: quit from the menu, then `rm -rf /Applications/SideNote.app`.

Notes live in the app's own SwiftData store at
`~/Library/Application Support/SideNote/SideNote.store` (created on first
launch). SideNote never reads or writes the shared
`~/Library/Application Support/default.store`.

## Using it

| Action | How |
| --- | --- |
| Peek the tabs | Move the pointer to the configured screen edge and hold for the reveal delay |
| Open a note | Click its colored tab; the card opens beside it and takes keystrokes immediately |
| Close the card | Click the open tab again; the tabs stay peeking, and clicking it once more reopens it |
| Keep it open | Click the `고정` pill in the card footer |
| Close it | `Escape`, click outside, or move the pointer away (unpinned only) |
| New note | Menu bar → `새 노트` (⌘N), or card footer → `⋯` → `새 노트` |
| Insert Markdown | Card footer: `#` heading, **B** bold, *I* italic, `</>` inline code, bullet list, checklist, link |
| Tick a checklist | Click the `[ ]` of a `- [ ]` item, right in the body |
| Resize the card | Drag the hatched grip at the card's lower inward corner |
| Move one tab | Drag that tab up or down; it stays where you drop it and no other tab moves |
| Reorder tabs | `Option`-drag a tab up or down |
| Tab color | Card footer → `⋯` → `탭 색상` |
| Delete | Card footer → `⋯` → `삭제`, then confirm |

Peeking shows only the colored tabs. Each tab is its **own** window, exactly one
tab tall, sitting wherever you last put it in the usable screen area - so clicks
beside and between the tabs reach whatever is underneath. With no notes, edge
hover shows nothing at all - create the first note from the menu bar.

### Placing a tab

Every tab is its own drag handle. Press one and move up or down: that tab follows
the pointer and stays where you drop it, across relaunches. **Only the tab you
pressed moves** - the rest stay exactly where they were. Release without moving
and it is still an ordinary click; a drag never opens or closes a note. There is
no separate handle to grab, on purpose: a slab beside the tabs would swallow
clicks meant for the app underneath.

Each placement is stored as a fraction of the free vertical room rather than a
pixel offset, so it means the same thing on a laptop panel and an external
display, with or without a Dock. A tab is clamped inside the usable area at both
ends. Unlike the old whole-rail placement, a tab's travel does not shrink as you
add notes.

Drop a tab straight on top of another and it is nudged just far enough to leave a
clickable strip of both showing - where there is room; on an edge already packed
with tabs the drop stands as-is. Only the tab you dropped is ever moved.

On the first launch after upgrading, existing notes keep the old stacked layout
exactly: tab by tab, one below the other, hanging from wherever the whole rail
used to be placed. SideNote immediately records those as individual positions,
so creating, deleting, or reordering a note cannot shift the remaining tabs. A
new note lands on the next row down, clear of any tab already sitting there.
Once there are more notes than fit down the edge, the initial layout spreads them
over the full height instead of stacking them off screen.

The open card follows a drag only when you are dragging **its own** tab; drag any
other tab and the card stays put.

Reordering is the same drag with `Option` held, which is the one gesture
trade-off: the tabs belong to their own drag, so row drag-and-drop was replaced
by an `Option`-drag that snaps to the nearest row. Tab order and tab placement
stay entirely separate - moving a tab never renumbers a note, and reordering
never moves a tab you placed by hand.

### Resizing the card

The open card has a small hatched grip in its lower **inward** corner - bottom
left on the right edge, bottom right on the left. Drag it and the card resizes
live: inward widens it, downward heightens it. The card stays flush against the
screen edge and its top stays on its tab, because those are the two edges that
do not move.

The size is clamped to the same 280-600 pt width and 200-700 pt height as the
settings sliders, and then to what the display can actually hold, so a drag
cannot push the card off screen. VoiceOver can resize it too: the grip is an
adjustable element that reports the current size and grows or shrinks it in
20 pt steps.

**Each note remembers its own size.** Click another tab and the card switches to
that note's size; a note you have never resized opens at the `카드 너비` and
`카드 높이` from `설정`, which is exactly what every note did before. Sizes are
stored per note id in your settings file, not in the note itself, so nothing in
the notes database changed and there is nothing to migrate. Deleting a note
forgets its size.

### Opening and closing

Clicking a tab opens its note. Clicking that **same** tab again closes just the
card and leaves the tabs peeking; click it once more and it opens again, still
pinned if you had pinned it - closing the card never changes the note's own pin.
Clicking a *different* tab switches the one card to that note instead of closing
anything.

Opening a note adds one more separate window: a compact 285 × 300 pt pastel card
whose top edge meets its tab, clamped so it never leaves the visible screen. It
is not a full-height editor, and because every tab and the card are separate
shrink-wrapped windows rather than one, clicks above and below the card still
reach the app underneath. The selected tab and its card share one pastel. The
card is evenly rounded - the same radius on all four corners, on both edges -
while the tabs keep their square outer edge against the screen.

Menu-bar commands: `새 노트`, `노트 열기`, `설정`, `SideNote 종료`.

Settings (`설정`): `표시 위치` (왼쪽/오른쪽), trigger-zone width (2–16 pt),
reveal delay, hide delay, card width (280–600 pt), card height (200–700 pt), and
`로그인 시 실행`. Each tab's vertical placement is persisted alongside them but is
set by dragging that tab, not from this form. Changing the display side applies
immediately, without relaunching. A settings file written by an older build keeps
every value it had and simply picks up the defaults for the new ones.

### Markdown

A note's body is Markdown source, stored verbatim; there is nothing to migrate
and nothing is downloaded.

**The body is always editable and always styled.** There is no preview pane and
no mode switch: headings grow, bold goes bold, code goes monospaced, and quotes
go italic - on the very characters you are typing. Typing, selecting, ⌘Z, and
the footer's controls work at every moment, because nothing is ever read-only.

**It reads as a document and edits as source, one line at a time.** On the lines
you are not on, the markers get out of the way: the `#`, the `**`, the
backticks, the `>`, a link's brackets and URL are hidden, and a task item shows a
drawn checkbox without a separate list bullet. Put the caret on a line - or
select across it - and that line
shows its exact raw Markdown again, ready to edit character for character. Move
off it and the markers go back into hiding; click away from the body and the
whole note reads as a document.

Hidden is only hidden: the note file still holds every character it always did.
A concealed marker draws nothing and takes no width, but it is still in the text,
still in ⌘Z, and one arrow key away from being visible. Nothing is rendered into
a second copy and nothing is migrated.

Live styling covers headings, bold, italic, inline code, links, unordered and
ordered lists, task items, block quotes, fenced code blocks, and horizontal
rules. It is derived from a pure, deterministic local model that maps the source
to UTF-16 style spans - the same unit the text view uses, so a `🗒️` or a
Windows `\r\n` in your note cannot shift anything by one.

**Enter continues the list.** At the end of `- [x] done` it starts `- [ ] ` - a
fresh, unchecked item, because finishing one thing usually means starting
another. `- milk` continues as `- `, `9. nine` as `10. `, keeping whatever
indentation and `.`/`)` you wrote. Press Enter on an item you have not typed
anything into and it drops the marker instead of adding another, which is how
you leave the list. One ⌘Z takes the whole thing back, and text that only looks
like a list because it is inside a ``` block is left exactly as typed.

The footer's formatting controls insert Markdown *source*, never rich text.
Wrapping controls (bold, italic, inline code) wrap the selection and keep it
selected, put the caret between the markers when there is no selection, and
unwrap an already wrapped selection. Line controls (heading, bullet, checklist)
apply to every line the selection touches and toggle off when all of them already
carry the marker. `link` writes `[text](url)` with the caret in the empty slot.
Each transformation is a pure function of source plus selection.

**Checklists tick in place.** Click the checkbox of an item written `- [ ] text`
or `- [x] text` and it flips immediately and autosaves. Only those three
characters are a click target - the rest of the line is ordinary editable text, so clicking
the words puts the caret there and double-clicking still selects a word. You can
also just type over the marker.

A tick rewrites exactly one character of your note: the one between the
brackets. Indentation, the list marker, the spacing, and the wording all come
back byte for byte, and two items reading the same words tick independently,
because each box is identified by where it sits in the source rather than by
what it says. It goes through the ordinary editing path, so ⌘Z undoes it.

**Paste a screenshot.** Take a macOS screen capture (or copy an image out of
another app) and press ⌘V in the note body. The picture is saved as a PNG the app
owns and the note gains one line of ordinary Markdown -
`![](sidenote-attachment://…)`. It shows as the image right away: the insertion
takes a line of its own and the caret lands on the line below it, because the
caret's line is the one that shows raw source. Put the caret back on that line
and you get the Markdown again, to edit or delete like any other text.

Files live in `~/Library/Application Support/SideNote/attachments/<note>/<file>.png`,
both names generated UUIDs, and deleting a note deletes its images with it.
Nothing binary goes into the note database. A paste that cannot be read or
cannot be written leaves your note exactly as it was, and one ⌘Z takes a
successful one back.

Only SideNote's own attachments are ever loaded. A body pointing at `http`,
`https`, or any other file on your Mac loads nothing and simply shows its
Markdown - there is still no network access anywhere in the app. A picture whose
file is missing or damaged shows its Markdown too, rather than failing.

Ordinary text paste is untouched: a clipboard carrying text is never treated as
an image.

## Layout

| Path | Role |
| --- | --- |
| `Sources/SideNote/PanelGeometry.swift` | Pure left/right hidden and visible frame math for every window: physical edge for X, usable frame for height, each tab's own normalized position for where it sits, the deterministic fallback layout, the drop resolution that keeps a dropped tab reachable, the selected tab for the card's alignment, plus the drag and reorder arithmetic |
| `Sources/SideNote/ScreenEdgeResolver.swift` | Per-segment external vs. internal multi-display edge classification |
| `Sources/SideNote/PanelState.swift` | `hidden`/`peeking`/`open`/`pinned` reducer and its effects |
| `Sources/SideNote/EdgeMonitor.swift` | Global + local `NSEvent` monitors, pointer zone and click classification |
| `Sources/SideNote/PanelCoordinator.swift` | Lifecycle and slide animation for the per-tab and card `NSPanel`s only |
| `Sources/SideNote/NoteStore.swift` | SwiftData CRUD, tab ordering, and store location |
| `Sources/SideNote/Markdown.swift` | The pure UTF-16 source-to-style-span model (`MarkdownStyler`), the images a body carries, the ranges preview conceals, the list item a line begins, and the one-character checkbox toggle (`MarkdownChecklist`) |
| `Sources/SideNote/MarkdownEditing.swift` | Pure Markdown source insertions and their caret rules, the pure Enter-continues-the-list edit, and the pure pasted-image insertion |
| `Sources/SideNote/NoteAttachmentStore.swift` | Where a pasted image is written, under generated UUID names, and the parse-then-contain check that decides which URLs a body may load at all. The root is injectable, so tests never touch the real one |
| `Sources/SideNote/MarkdownTextView.swift` | The always-editable, live-styled `NSTextView` body: the span-to-attribute applier, the glyph suppression that conceals markers off the caret's line, the drawn checkboxes, the drawn images and the line height they reserve, ⌘V of an image, Enter-continues-the-list, the task-box click bridge, and the bridge that applies an insertion at the live caret |
| `Sources/SideNote/AppSettings.swift` | Persisted settings with typed validation, including the per-note tab placements and card sizes |
| `Sources/SideNote/SideNoteController.swift` | Wiring, reveal/hide timers, launch-at-login |
| `Sources/SideNote/NoteTabView.swift` | One tab window's content, and the one gesture that separates a click, a tab drag, and an `Option` reorder |
| `Sources/SideNote/NoteCardView.swift` | The card window's content: title, body, the compact footer, and the corner resize grip |
| `Sources/SideNote/SettingsView.swift` | Settings form |
| `Tests/SideNoteTests/` | Unit tests (no timers, no sleeps) |

## Scope

Rich text, remote images, file drag-and-drop, iCloud sync, collaboration,
accounts, and analytics are explicitly out of scope for the MVP. Checklists are
Markdown source (`- [ ]`) whose box is clickable in place; there is no separate
task model, no due dates, and no completion state outside the note's own text.
Images are in scope only as a local ⌘V paste stored as a file and referenced from
the body as `![](…)` source - there is no rich text and nothing binary in the
note database. Markdown is limited to the local live editing described above.
