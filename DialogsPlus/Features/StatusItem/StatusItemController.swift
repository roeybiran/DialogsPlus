import AppKit
import ComposableArchitecture

final class StatusItemController: NSObject, NSMenuDelegate {

  // MARK: Lifecycle

  init(store: StoreOf<AppFeature>) {
    self.store = store
    super.init()
    statusItem.button?.image = NSImage(
      systemSymbolName: "folder.badge.gearshape",
      accessibilityDescription: "DialogsPlus",
    )
    menu.delegate = self
    statusItem.menu = menu
  }

  // MARK: Internal

  /// Rebuilt on every open so the permission and listener state are always current.
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()

    if store.isAccessibilityGranted {
      let shortcutTitle =
        store.isHotkeyActive
          ? "⇧⌘G Active in Open/Save Dialogs"
          : "Accessibility Granted (Shortcut Inactive)"
      menu.addItem(withTitle: shortcutTitle, action: nil, keyEquivalent: "")

      #if DEBUG
      if let dialog = store.activeDialog {
        menu.addItem(
          withTitle: "Detected: \(dialog.appName) (\(dialog.kind.rawValue))",
          action: nil,
          keyEquivalent: "",
        )
      }
      #endif
    } else {
      let item = menu.addItem(
        withTitle: "Grant Accessibility Access…",
        action: #selector(grantAccessibility),
        keyEquivalent: "",
      )
      item.target = self
    }

    menu.addItem(.separator())
    let about = menu.addItem(withTitle: "About DialogsPlus", action: #selector(showAbout), keyEquivalent: "")
    about.target = self
    menu.addItem(withTitle: "Quit DialogsPlus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
  }

  // MARK: Private

  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let menu = NSMenu()
  private let store: StoreOf<AppFeature>

  @objc
  private func grantAccessibility() {
    store.send(.grantAccessibilityButtonTapped)
  }

  @objc
  private func showAbout() {
    NSApp.activate()
    NSApp.orderFrontStandardAboutPanel(nil)
  }
}
