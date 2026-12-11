import AppKit

/// The app runs as an agent (LSUIElement), so this menu only shows while a window
/// of ours is key (e.g. Settings). It still provides the standard key equivalents.
enum MainMenu {

  // MARK: Internal

  static func make() -> NSMenu {
    let mainMenu = NSMenu()
    mainMenu.addItem(submenuItem(appMenu()))
    mainMenu.addItem(submenuItem(editMenu()))
    mainMenu.addItem(submenuItem(windowMenu()))
    return mainMenu
  }

  // MARK: Private

  private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
    let item = NSMenuItem()
    item.submenu = menu
    return item
  }

  private static func appMenu() -> NSMenu {
    let name = ProcessInfo.processInfo.processName
    let menu = NSMenu(title: name)
    menu.addItem(
      withTitle: "About \(name)",
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "",
    )
    menu.addItem(.separator())
    menu.addItem(withTitle: "Hide \(name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    let hideOthers = menu.addItem(
      withTitle: "Hide Others",
      action: #selector(NSApplication.hideOtherApplications(_:)),
      keyEquivalent: "h",
    )
    hideOthers.keyEquivalentModifierMask = [.command, .option]
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    return menu
  }

  private static func editMenu() -> NSMenu {
    let menu = NSMenu(title: "Edit")
    menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
    menu.addItem(.separator())
    menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    return menu
  }

  private static func windowMenu() -> NSMenu {
    let menu = NSMenu(title: "Window")
    menu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.windowsMenu = menu
    return menu
  }
}
