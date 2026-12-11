import AppKit
import Testing
@testable import DialogsPlus

@MainActor
struct MainMenuTests {
  @Test
  func `main menu has app, edit and window menus`() {
    let menu = MainMenu.make()
    #expect(menu.items.compactMap(\.submenu?.title).dropFirst() == ["Edit", "Window"])
  }
}
