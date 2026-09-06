# SideNote contributor instructions

## Product source of truth

Read `docs/MVP_SPEC.md` before changing product behavior. Do not expand the MVP
with cloud sync, accounts, AI features, rich text, or analytics.

Images are in scope in exactly one narrow form: a macOS screen capture or a
copied PNG/TIFF pasted with ⌘V into the body. It is stored as a PNG file the app
owns and referenced from the body as ordinary `![](…)` Markdown source, so there
is still no rich text and nothing binary in the store. Remote images, general
rich text, and file drag-and-drop stay out of scope.

Markdown is in scope: the note body stays verbatim Markdown source in one
always-editable `NSTextView`, with transient attributes styling that source in
place. Parse it locally with Foundation - no package dependency, no network,
no persisted rich text, and no data migration. Keep the UTF-16 span parser pure
so it stays unit-testable.

The body is an Obsidian-style live preview: on lines the caret and selection are
not on, syntax markers are **concealed** and task boxes are drawn as checkboxes;
the task item's leading list bullet is concealed too, so the square is its only
preview marker;
the caret's own line shows its exact raw Markdown so it stays directly editable,
and losing focus puts the whole note back into preview. Conceal by suppressing a
*glyph* (`NSLayoutManager` glyph generation), never by rewriting the text: the
stored body is always the verbatim source, so a caret offset stays a source
offset and no offset conversion is ever needed. Keep the decision of what is
concealed and what Enter continues in the pure UTF-16 model, not in the view.

## Implementation ownership

- Claude owns the first implementation on its worktree.
- Codex independently reviews the branch, runs tests, and validates behavior.
- Keep commits narrow and describe user-visible behavior in commit messages.
- Do not edit another agent's checkout directly.

## Engineering requirements

- Prefer SwiftUI for views and AppKit only where macOS panel/event behavior needs
  it.
- Keep edge classification and panel geometry in pure, unit-testable types.
- Keep AppKit window lifecycle out of SwiftUI view bodies.
- All user data is local. Do not add network dependencies or telemetry. An
  image in a body loads only through the app's own `sidenote-attachment` scheme
  and only from inside the attachment root; `http`, `https`, and arbitrary
  `file:` URLs must never be fetched.
- Do not request Accessibility, Input Monitoring, or Screen Recording permission.
- Add accessibility identifiers to controls needed for UI verification.
- Track `project.yml`; regenerate the Xcode project deterministically.
- Use strict Swift concurrency where practical and keep UI state on `MainActor`.

## Before handoff

- Generate the project from a clean state.
- Build the Debug application with `xcodebuild`.
- Run all unit tests.
- Run `git diff --check`.
- Update `README.md` with exact build, test, and local installation steps.
- Record completed and still-manual acceptance checks in `docs/VERIFICATION.md`.
