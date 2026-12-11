import AppKit

final class StatusItemController: NSObject, NSMenuDelegate {
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let menu = NSMenu()

  override init() {
    super.init()
    statusItem.button?.image = NSImage(
      systemSymbolName: "folder.badge.gearshape",
      accessibilityDescription: "DialogsPlus",
    )
    menu.delegate = self
    statusItem.menu = menu
  }

  // Rebuilt on every open so the permission state is always current.
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()

    if AccessibilityPermission.isGranted {
      menu.addItem(withTitle: "Accessibility Access Granted", action: nil, keyEquivalent: "")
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

  @objc
  private func grantAccessibility() {
    AccessibilityPermission.request()
    AccessibilityPermission.openSystemSettings()
  }

  @objc
  private func showAbout() {
    NSApp.activate()
    NSApp.orderFrontStandardAboutPanel(nil)
  }
}
