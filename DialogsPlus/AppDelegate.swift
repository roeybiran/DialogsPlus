import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItemController: StatusItemController?

  func applicationDidFinishLaunching(_: Notification) {
    NSApp.mainMenu = MainMenu.make()
    statusItemController = StatusItemController()

    if !AccessibilityPermission.isGranted {
      AccessibilityPermission.request()
    }
  }
}
