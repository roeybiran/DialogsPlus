# Roadmap

- [x] Detect Open/Save dialogs across apps via the Accessibility API
- [x] Dialog-scoped palette with Finder recent folders, open Finder windows, and Mac-wide Spotlight search (files & folders)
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
