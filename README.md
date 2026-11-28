# Hemnote

A local-only, Mac-only notes utility. Move the pointer to a configured screen edge
and a slim vertical rail of note tabs appears; click a tab and that note slides
in from the same edge.

<p align="center">
  <img src="docs/images/hemnote.png" alt="Hemnote: the tab rail on the left screen edge with a note card open, showing a Markdown checklist in live preview" width="480">
</p>

Everything stays on the Mac: no account, no server, no analytics, no AI or API
dependency at runtime. Hemnote requests no Accessibility, Input Monitoring, or
Screen Recording permission.

See [`docs/MVP_SPEC.md`](docs/MVP_SPEC.md) for the product contract and
[`docs/VERIFICATION.md`](docs/VERIFICATION.md) for verification results.

## Requirements

- macOS 14 or later (built and verified on macOS 26.6)
- Xcode 26.6 / Swift 6.3
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

`Hemnote.xcodeproj` is generated, not tracked. `project.yml` is the source of
truth.

## Build, test, install

```sh
make generate   # regenerate Hemnote.xcodeproj from project.yml
make build      # build the Debug app
make test       # run all unit tests
make analyze    # static analyzer
make check      # git diff --check (whitespace, conflict markers)
make            # generate + build + test
make install    # build, then copy Hemnote.app into /Applications
```

The exact commands behind those targets:

```sh
xcodegen generate
xcodebuild -project Hemnote.xcodeproj -scheme Hemnote -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Hemnote.xcodeproj -scheme Hemnote -configuration Debug -destination 'platform=macOS' test
xcodebuild -project Hemnote.xcodeproj -scheme Hemnote -configuration Debug -destination 'platform=macOS' analyze
git diff --check
```

### Local installation

```sh
make install
open /Applications/Hemnote.app
```

Hemnote runs as a menu-bar utility with no Dock icon. Look for the note icon in
the menu bar. To remove it: quit from the menu, then `rm -rf /Applications/Hemnote.app`.

Notes live in the app's own SwiftData store at
`~/Library/Application Support/Hemnote/SideNote.store` (created on first
launch; the file keeps its pre-rename name). Hemnote never reads or writes the
shared `~/Library/Application Support/default.store`.

### Upgrading from SideNote

Hemnote was called SideNote (`com.sidenote.SideNote`). Quit SideNote, then
launch Hemnote once; before anything is opened it:

- copies `~/Library/Application Support/SideNote/` (store, `-wal`, `-shm`,
  `attachments/`) to `…/Hemnote/`, only if `…/Hemnote/` does not exist yet. The
  old folder is left untouched; delete it yourself once your notes look right.
- copies the settings from the `com.sidenote.SideNote` defaults domain, only if
  Hemnote has none of its own yet, then sets `migratedFromSideNote` so it never
  runs again. If launch at login was on, Hemnote registers itself as the login
  item.

Existing `sidenote-attachment://` image links keep working unchanged.

## Using it

| Action | How |
| --- | --- |
| Peek the rail | Move the pointer to the configured screen edge and hold for the reveal delay |
| Open a note | Click its colored tab; the editor takes keystrokes immediately |
| Keep it open | Click the pin button in the editor toolbar |
| Close it | `Escape`, click outside, or move the pointer away (unpinned only) |
| New note | Menu bar → **New Note** (⌘N), or `+` at the bottom of the rail |
| Reorder tabs | Drag a tab up or down in the rail |
| Tab color | Editor toolbar → color dot |
| Delete | Editor toolbar → trash, then confirm |

Menu-bar commands: **New Note**, **Open Notes**, **Settings…**, **Quit Hemnote**.

Settings: **Position** (Left/Right), **Trigger Width** (2–16 pt),
**Reveal Delay**, **Hide Delay**, **Card Width** (280–600 pt), **Card Height**
(200–700 pt), **Launch at Login**, and **Language**. Changing the position
applies immediately, without relaunching.

Language: **Follow System** (default), **Korean**, or **English**. Follow System
uses Korean when Korean is in the macOS preferred-language list ahead of
English, and English otherwise. The switch applies immediately to the menu-bar
menu, the Settings window (including its title), the tabs, and the note card; no
relaunch is needed. Every string lives in `Sources/Hemnote/Localizable.xcstrings`.
Strings macOS draws itself, such as the text field's context menu, keep
following the system language.

## Layout

| Path | Role |
| --- | --- |
| `Sources/Hemnote/PanelGeometry.swift` | Pure left/right hidden and visible frame math: physical edge for X, usable frame for height |
| `Sources/Hemnote/ScreenEdgeResolver.swift` | Per-segment external vs. internal multi-display edge classification |
| `Sources/Hemnote/PanelState.swift` | `hidden`/`peeking`/`open`/`pinned` reducer and its effects |
| `Sources/Hemnote/EdgeMonitor.swift` | Global + local `NSEvent` monitors, pointer zone and click classification |
| `Sources/Hemnote/PanelCoordinator.swift` | `NSPanel` lifecycle and slide animation only |
| `Sources/Hemnote/NoteStore.swift` | SwiftData CRUD, tab ordering, and store location |
| `Sources/Hemnote/AppSettings.swift` | Persisted settings with typed validation |
| `Sources/Hemnote/HemnoteController.swift` | Wiring, reveal/hide timers, launch-at-login |
| `Sources/Hemnote/*View.swift` | SwiftUI rail, editor, settings, and menu |
| `Tests/HemnoteTests/` | Unit tests (no timers, no sleeps) |

## Scope

Note bodies are plain Markdown source with an Obsidian-style live preview,
including checklists and screen captures or copied images pasted with ⌘V.
Rich text, remote images, iCloud sync, collaboration, accounts, and analytics
are out of scope.

## License

[MIT](LICENSE)
