# SideNote contributor instructions

## Product source of truth

Read `docs/MVP_SPEC.md` before changing product behavior. Do not expand the MVP
with cloud sync, accounts, AI features, rich text, images, or analytics.

Markdown is in scope: the note body stays verbatim Markdown source in one
always-editable `NSTextView`, with transient attributes styling that source in
place. Parse it locally with Foundation - no package dependency, no network,
no persisted rich text, and no data migration. Keep the UTF-16 span parser pure
so it stays unit-testable and never hide or replace syntax characters in a way
that breaks caret-to-source offsets.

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
- All user data is local. Do not add network dependencies or telemetry.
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
