<p align="center">
  <img src=".github/icon.png" width="128" height="128" alt="DialogsPlus app icon" />
</p>

<h1 align="center">DialogsPlus</h1>

<p align="center">
  <strong>Enhancements for the Mac's Open &amp; Save dialogs</strong>
</p>

---

In **macOS Monterey (macOS 12)**, Apple finally upgraded `⇧⌘G` (*Go to Folder*) from a barebones path text field into an interactive search popover. They could have cooked — and didn't. Its search scope is still limited to path-prefix completion and past Go-to-Folder entries, leaving out Mac-wide folder search, Finder's recent folders, favorites, and open Finder windows. It could have been a mini Finder / Spotlight built right into every Open and Save dialog.

**DialogsPlus** is an open-source macOS utility that finishes the job.

## Features

- **Dialog-scoped shortcut &amp; floating button**: Defaults to `⇧⌘G` (customizable in Settings) and only activates when a macOS Open or Save dialog is visible — passes through untouched everywhere else. Also floats a subtle Liquid Glass trigger button on the dialog that morphs directly into the palette.
- **Recents**: Opens straight to your recent Finder folders (`FXRecentFolders`).
- **Finder Windows**: Jump directly to any folder currently open in Finder.
- **Mac-wide Spotlight search**: Start typing to search folders across your Mac via Spotlight, with direct `/` and `~` path completion still supported.
- **Keyboard-first**: `⌃⇥` / `⌃⇧⇥` to cycle tabs, `↑` / `↓` and `↵` to jump, `Esc` (or clicking outside) to dismiss.
- **Instant jump**: Navigates the active Open/Save dialog straight to the selected folder while preserving your clipboard.

## Permissions

- **Accessibility**: Required to detect Open/Save dialogs across apps, position the trigger button, and navigate dialogs.
- **Automation (Finder)**: Optional — used to list currently open Finder windows in the *Finder Windows* tab.

## Roadmap

- [x] Detect Open/Save dialogs across apps via the Accessibility API
- [x] Dialog-scoped palette with Finder recent folders, open Finder windows, Mac-wide Spotlight search, and direct path input
- [x] Customizable global shortcut and floating Liquid Glass trigger button
- [ ] Favorites
- [ ] Per-app default folders
- [ ] Signing, notarization, Sparkle updates, and Homebrew cask

## Potential Finder Preference Keys (`com.apple.finder`)

Currently DialogsPlus reads `FXRecentFolders` to mirror Finder's **Go → Recent Folders** menu. Other keys in `~/Library/Preferences/com.apple.finder.plist` of potential interest for future features:

| Key | Type | Notes |
| --- | --- | --- |
| `GoToFieldHistory` | `[String]` | Recent paths submitted in Finder's *Go to Folder* (`⇧⌘G`) popover |
| `GoToField` | `String` | Most recent path entered in Finder's *Go to Folder* sheet |
| `RecentMoveAndCopyDestinations` | `[String]` (`file://` URLs) | Last 10 folders files were moved or copied into |
| `NSOSPLastRootDirectory` | `Data` (bookmark) | Last root directory used by Finder in an Open/Save panel |
| `NewWindowTargetPath` | `String` (`file://` URL) | User's configured default Finder new-window folder |
| `SGTRecentFileSearches` | `[Dictionary]` | Recent Finder Spotlight searches |
| `FavoriteTagNames` | `[String]` | Finder favorite tags |
| `FXConnectToLastURL` | `String` | Last connected network server URL |

## Development

Requires **Xcode 26+** and **macOS 15.7+**. Every build runs linting and formatting checks via the `RBLint` build-tool plugin (Xcode will ask to trust the plugin on first build).

Format all files:

```sh
swift package --package-path Packages/Core --allow-writing-to-directory "$PWD" rb-format
```

Run `Core` package tests:

```sh
swift test --package-path Packages/Core
```
