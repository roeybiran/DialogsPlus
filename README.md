# DialogsPlus

An open-source macOS utility that supercharges Open and Save dialogs: jump to favorite,
recent and open Finder folders from any app's file dialog.

## Status

Early scaffold. The app currently runs as a menu bar agent and requests Accessibility access.

## Roadmap

1. Detect Open/Save dialogs in any app via the Accessibility API.
2. Jump the frontmost dialog to a folder (via Go to Folder, ⇧⌘G).
3. Floating folder strip beside the dialog: favorites and recents.
4. Open Finder windows, per-app default folders, and a ⌘J palette.
5. Signing, notarization, Sparkle updates, Homebrew cask.

## Development

Requires Xcode 26+ and macOS 15.7+. Enable the lint pre-commit hook once per clone:

```sh
git config core.hooksPath .githooks
```
