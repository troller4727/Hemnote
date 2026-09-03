# SideNote

A private, Mac-only notes utility. Move the pointer to a configured screen edge
and a slim vertical stack of note tabs appears; click a tab and that note slides
in from the same edge as a compact pastel card aligned to its tab. Note bodies
are Markdown, rendered locally.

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
| Keep it open | Click the `고정` pill in the card footer |
| Close it | `Escape`, click outside, or move the pointer away (unpinned only) |
| New note | Menu bar → `새 노트` (⌘N), or card footer → `⋯` → `새 노트` |
| Insert Markdown | Card footer: `#` heading, **B** bold, *I* italic, `</>` inline code, bullet list, checklist, link |
| Render Markdown | Card footer → eye icon; the pencil returns to the source |
| Move the whole rail | Drag the tab stack up or down; it stays where you drop it |
| Reorder tabs | `Option`-drag a tab up or down |
| Tab color | Card footer → `⋯` → `탭 색상` |
| Delete | Card footer → `⋯` → `삭제`, then confirm |

Peeking shows only the colored tabs: the window is exactly as tall as the tab
stack and hangs from wherever you last put it in the usable screen area, so
clicks beside the tabs reach whatever is underneath. With no notes, edge hover
shows nothing at all - create the first note from the menu bar.

### Placing the rail

The tabs are their own drag handle. Press anywhere on the stack and move up or
down: the whole rail follows the pointer, the open card comes with it, and it
stays there - across relaunches. Release without moving and it is still an
ordinary click that opens the note; a drag never opens one. There is no separate
handle to grab, on purpose: a slab beside the tabs would swallow clicks meant for
the app underneath.

The placement is stored as a fraction of the free vertical room rather than a
pixel offset, so it means the same thing on a laptop panel and an external
display, with or without a Dock, and at any number of notes. It starts at the top
and is clamped inside the usable area at both ends. Once you have enough notes to
fill the height there is no free room left, and dragging simply moves nothing.

Reordering is the same drag with `Option` held, which is the one gesture
trade-off: the tabs now belong to the rail's own drag, so row drag-and-drop was
replaced by an `Option`-drag that snaps to the nearest row. Tab order and rail
placement stay entirely separate - moving the rail never renumbers a note.

Opening a note adds a **second**, separate window: a compact 285 × 300 pt pastel
card whose top edge meets the selected tab, clamped so it never leaves the
visible screen. It is not a full-height editor, and because the rail and the card
are two shrink-wrapped windows rather than one, clicks above and below the card
still reach the app underneath. The selected tab and its card share one pastel.

Menu-bar commands: `새 노트`, `노트 열기`, `설정`, `SideNote 종료`.

Settings (`설정`): `표시 위치` (왼쪽/오른쪽), trigger-zone width (2–16 pt),
reveal delay, hide delay, card width (280–600 pt), card height (200–700 pt), and
`로그인 시 실행`. The rail's vertical placement is persisted alongside them but is
set by dragging the rail, not from this form. Changing the display side applies
immediately, without relaunching. A settings file written by an older build keeps
every value it had and simply picks up the defaults for the new ones.

### Markdown

A note's body is Markdown source, stored verbatim; there is nothing to migrate
and nothing is downloaded. `편집` is a plain autosaving text editor over that
source and `미리보기` renders it read-only, selectable and scrollable. A note
always opens in `편집`, so typing works the moment a tab is clicked.

The footer's formatting controls insert Markdown *source*, never rich text.
Wrapping controls (bold, italic, inline code) wrap the selection and keep it
selected, put the caret between the markers when there is no selection, and
unwrap an already wrapped selection. Line controls (heading, bullet, checklist)
apply to every line the selection touches and toggle off when all of them already
carry the marker. `link` writes `[text](url)` with the caret in the empty slot.
Each transformation is a pure function of source plus selection.

Preview covers headings, paragraphs, bold, italic, links, unordered and ordered
lists, block quotes, inline code, fenced code blocks, and horizontal rules. Block
structure comes from a pure local parser; inline spans come from Foundation's
`AttributedString(markdown:)`.

## Layout

| Path | Role |
| --- | --- |
| `Sources/SideNote/PanelGeometry.swift` | Pure left/right hidden and visible frame math for both windows: physical edge for X, usable frame for height, tab stack for the peeking height, the normalized rail position for where that stack sits, selected tab for the card's alignment, plus the drag and reorder arithmetic |
| `Sources/SideNote/ScreenEdgeResolver.swift` | Per-segment external vs. internal multi-display edge classification |
| `Sources/SideNote/PanelState.swift` | `hidden`/`peeking`/`open`/`pinned` reducer and its effects |
| `Sources/SideNote/EdgeMonitor.swift` | Global + local `NSEvent` monitors, pointer zone and click classification |
| `Sources/SideNote/PanelCoordinator.swift` | Lifecycle and slide animation for the rail and card `NSPanel`s only |
| `Sources/SideNote/NoteStore.swift` | SwiftData CRUD, tab ordering, and store location |
| `Sources/SideNote/Markdown.swift` | Pure Markdown block parser for the preview |
| `Sources/SideNote/MarkdownEditing.swift` | Pure Markdown source insertions and their caret rules |
| `Sources/SideNote/MarkdownTextView.swift` | `NSTextView` body editor and the bridge that applies an insertion at the live caret |
| `Sources/SideNote/NotePreviewView.swift` | Markdown preview and the edit/preview mode state |
| `Sources/SideNote/AppSettings.swift` | Persisted settings with typed validation |
| `Sources/SideNote/SideNoteController.swift` | Wiring, reveal/hide timers, launch-at-login |
| `Sources/SideNote/RailView.swift` | The rail window's content: the tab stack, and the one gesture that separates a click, a rail drag, and an `Option` reorder |
| `Sources/SideNote/NoteCardView.swift` | The card window's content: title, body, and the compact footer |
| `Sources/SideNote/SettingsView.swift` | Settings form |
| `Tests/SideNoteTests/` | Unit tests (no timers, no sleeps) |

## Scope

Rich text, images, iCloud sync, collaboration, accounts, and analytics are
explicitly out of scope for the MVP. Checklists exist only as Markdown source
(`- [ ]`), not as interactive controls. Markdown is limited to the local editing
and preview described above.
