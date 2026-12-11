import Dependencies
import DependenciesMacros
import Foundation
import RBKit

// MARK: - AccessibilityPermissionClient

/// DialogsPlus needs Accessibility access to detect and drive Open/Save dialogs in other apps.
@DependencyClient
nonisolated struct AccessibilityPermissionClient: Sendable {
  var isGranted: @Sendable () -> Bool = { false }
  var request: @Sendable () -> Void
  var openSystemSettings: @Sendable () -> Void
}

// MARK: DependencyKey

nonisolated extension AccessibilityPermissionClient: DependencyKey {
  static var liveValue: Self {
    Self(
      isGranted: {
        @Dependency(\.axClient) var axClient
        return axClient.isProcessTrusted()
      },
      request: {
        @Dependency(\.axClient) var axClient
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = axClient.isProcessTrustedWithOptions(options)
      },
      openSystemSettings: {
        guard
          let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        @Dependency(\.nsWorkspaceClient) var nsWorkspaceClient
        _ = nsWorkspaceClient.open(url)
      },
    )
  }

  static var testValue: Self {
    Self()
  }
}

nonisolated extension DependencyValues {
  var accessibilityPermissionClient: AccessibilityPermissionClient {
    get { self[AccessibilityPermissionClient.self] }
    set { self[AccessibilityPermissionClient.self] = newValue }
  }
}
