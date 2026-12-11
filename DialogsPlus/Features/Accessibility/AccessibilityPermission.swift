import AppKit
import ApplicationServices

/// DialogsPlus needs Accessibility access to detect and drive Open/Save dialogs in other apps.
enum AccessibilityPermission {
  static var isGranted: Bool {
    AXIsProcessTrusted()
  }

  /// Shows the system prompt that points the user to Privacy & Security > Accessibility.
  static func request() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
  }

  static func openSystemSettings() {
    guard
      let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    else { return }
    NSWorkspace.shared.open(url)
  }
}
