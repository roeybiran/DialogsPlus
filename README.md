# DialogsPlus

**Take control of your Mac's Open/Save dialog.**

In **macOS Monterey (macOS 12)**, Apple finally upgraded `⇧⌘G` (*Go to Folder*) from a barebones path text field into an interactive search popover. They could have cooked — and didn't. Its search scope is still limited to path-prefix completion and past Go-to-Folder entries, leaving out Mac-wide folder search, Finder's recent folders, favorites, and open Finder windows. It could have been a mini Finder / Spotlight built right into every Open and Save dialog.

**DialogsPlus** is an open-source macOS utility that finishes the job.

## What works today

- **Dialog-scoped `⇧⌘G`**: Intercepts `⇧⌘G` only when a macOS Open or Save dialog is visible (passes through untouched everywhere else). Pressing `⇧⌘G` again or `Esc` dismisses the palette.
- **Finder recent folders first**: Opens directly to your recent Finder folders (`FXRecentFolders` + `GoToFieldHistory`) in a compact, fit-to-content dropdown.
- **Mac-wide Spotlight folder search**: Start typing to search folders across your Mac via Spotlight (with direct `/` and `~` path completion still supported).
- **Instant jump**: Selecting a folder switches the active Open/Save dialog straight to it.

## Roadmap

- [x] Detect Open/Save dialogs across apps via the Accessibility API
- [x] Dialog-scoped `⇧⌘G` palette with Finder recent folders, Mac-wide Spotlight search, and direct path input
- [ ] Favorites and open Finder windows
- [ ] Per-app default folders
- [ ] Floating folder strip beside Open/Save dialogs
- [ ] Signing, notarization, Sparkle updates, and Homebrew cask

## Development

Requires Xcode 26+ and macOS 15.7+. Every build checks linting and formatting, and violations fail it. Xcode asks to trust the `RBLint` plugin the first time.

Fix formatting:

```sh
swift package --package-path Packages/Core --allow-writing-to-directory "$PWD" rb-format
```
