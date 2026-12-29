<p align="center">
  <img src=".github/icon.png" width="128" height="128" alt="DialogsPlus app icon" />
</p>

<h1 align="center">DialogsPlus</h1>

<p align="center">
  <strong>Enhancements for the Mac's Open &amp; Save dialogs</strong>
</p>

---

Starting with **macOS Monterey (macOS 12)**, Apple finally upgraded their open/save dialogs’ *Go to Folder* feature (invoked through `⇧⌘G`) from a fire-and-forget path text field into an interactive search popover. Apple could have cooked on this one, and instead we got a half-assed implementation. When rumors of the upgrade started and prior to the release, I envisioned a mini Spotlight inside the dialog, hooked to its actual database, along with recents and favorites. Alas, it didn’t happen. This small utility is my attempt at fixing that.

## Features

- Becomes active only when an open/save dialog is detected, summonable through a transient global hotkey (defaults to `⇧⌘G`), floating button, the menu bar, or the dock.
- Start typing to immediately filter through the Finder’s recent folders, its windows, and Spotlight search. Selecting a file or folder will switch the dialog to that location.
- **Keyboard-first**: everything’s reachable with the keyboard, right from the search field.

## ROADMAP

See [ROADMAP.md](ROADMAP.md) for planned features and future ideas.
