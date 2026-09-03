# SideNote

A private, Mac-only notes utility. Move the pointer to a configured screen edge
and a slim vertical stack of note tabs appears; click a tab and that note slides
in from the same edge. Note bodies are Markdown, rendered locally.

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
| Open a note | Click its colored tab; the editor takes keystrokes immediately |
| Keep it open | Click the pin button in the editor toolbar |
| Close it | `Escape`, click outside, or move the pointer away (unpinned only) |
| New note | Menu bar → `새 노트` (⌘N), or `+` in the editor toolbar |
| Render Markdown | Editor → `미리보기`; `편집` returns to the source |
| Reorder tabs | Drag a tab up or down |
| Tab color | Editor toolbar → color dot |
| Delete | Editor toolbar → trash, then confirm |

Peeking shows only the colored tabs: the window is exactly as tall as the tab
stack and hangs from the top of the usable screen area, so clicks beside the tabs
reach whatever is underneath. With no notes, edge hover shows nothing at all -
create the first note from the menu bar.

Menu-bar commands: `새 노트`, `노트 열기`, `설정`, `SideNote 종료`.

Settings (`설정`): `표시 위치` (왼쪽/오른쪽), trigger-zone width (2–16 pt),
reveal delay, hide delay, panel width (280–600 pt), and `로그인 시 실행`.
Changing the display side applies immediately, without relaunching.

### Markdown

A note's body is Markdown source, stored verbatim; there is nothing to migrate
and nothing is downloaded. `편집` is a plain autosaving text editor over that
source and `미리보기` renders it read-only, selectable and scrollable. A note
always opens in `편집`, so typing works the moment a tab is clicked.

Preview covers headings, paragraphs, bold, italic, links, unordered and ordered
lists, block quotes, inline code, fenced code blocks, and horizontal rules. Block
structure comes from a pure local parser; inline spans come from Foundation's
`AttributedString(markdown:)`.

## Layout

| Path | Role |
| --- | --- |
| `Sources/SideNote/PanelGeometry.swift` | Pure left/right hidden and visible frame math: physical edge for X, usable frame for height, tab stack for the peeking height |
| `Sources/SideNote/ScreenEdgeResolver.swift` | Per-segment external vs. internal multi-display edge classification |
| `Sources/SideNote/PanelState.swift` | `hidden`/`peeking`/`open`/`pinned` reducer and its effects |
| `Sources/SideNote/EdgeMonitor.swift` | Global + local `NSEvent` monitors, pointer zone and click classification |
| `Sources/SideNote/PanelCoordinator.swift` | `NSPanel` lifecycle and slide animation only |
| `Sources/SideNote/NoteStore.swift` | SwiftData CRUD, tab ordering, and store location |
| `Sources/SideNote/Markdown.swift` | Pure Markdown block parser for the preview |
| `Sources/SideNote/NotePreviewView.swift` | Markdown preview and the edit/preview mode state |
| `Sources/SideNote/AppSettings.swift` | Persisted settings with typed validation |
| `Sources/SideNote/SideNoteController.swift` | Wiring, reveal/hide timers, launch-at-login |
| `Sources/SideNote/*View.swift` | SwiftUI tabs, editor, settings, and menu |
| `Tests/SideNoteTests/` | Unit tests (no timers, no sleeps) |

## Scope

Rich text, checklists, images, iCloud sync, collaboration, accounts, and
analytics are explicitly out of scope for the MVP. Markdown is limited to the
local preview described above.
