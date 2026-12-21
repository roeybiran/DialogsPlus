import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Dependencies
import DependenciesMacros
import OSLog
import RBKit

// MARK: - DialogNavigationClient

@DependencyClient
nonisolated struct DialogNavigationClient: Sendable {
  var navigate: @MainActor @Sendable (_ dialog: ActiveDialog, _ path: String) async -> Void
  var reactivateApp: @MainActor @Sendable (_ pid: pid_t) -> Void
}

// MARK: DependencyKey

nonisolated extension DialogNavigationClient: DependencyKey {
  static let liveValue = Self(
    navigate: { dialog, path in
      await LiveDialogNavigator.shared.navigate(dialog: dialog, to: path)
    },
    reactivateApp: { pid in
      @Dependency(\.nsRunningApplicationClient) var nsRunningApplicationClient
      guard let app = nsRunningApplicationClient.initWithPID(pid) else { return }
      NSApp.yieldActivation(to: app)
      _ = nsRunningApplicationClient.activate(app, .activateIgnoringOtherApps)
    },
  )

  static let testValue = Self()
}

nonisolated extension DependencyValues {
  var dialogNavigationClient: DialogNavigationClient {
    get { self[DialogNavigationClient.self] }
    set { self[DialogNavigationClient.self] = newValue }
  }
}

// MARK: - LiveDialogNavigator

private final class LiveDialogNavigator {

  // MARK: Internal

  static let shared = LiveDialogNavigator()

  func navigate(dialog: ActiveDialog, to path: String) async {
    guard let app = nsRunningApplicationClient.initWithPID(dialog.pid), !app.isTerminated else {
      Self.logger.warning("Target app pid \(dialog.pid) is no longer running")
      return
    }

    NSApp.yieldActivation(to: app)
    _ = nsRunningApplicationClient.activate(app, .activateIgnoringOtherApps)
    try? await continuousClock.sleep(for: .milliseconds(70))

    let savedPasteboardItems = snapshotPasteboard()
    nsPasteboardClient.clearContents()
    _ = nsPasteboardClient.setString(path, .string)
    try? await continuousClock.sleep(for: .milliseconds(25))

    postKeyCombo(keyCode: CGKeyCode(kVK_ANSI_V), flags: [.maskCommand])

    try? await continuousClock.sleep(for: .milliseconds(150))
    restorePasteboard(savedPasteboardItems)

    Self.logger.info("Pasted folder path into \(dialog.appName, privacy: .public) dialog: \(path, privacy: .private)")
  }

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "Navigation")

  @Dependency(\.cgEventClient) private var cgEventClient
  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.nsPasteboardClient) private var nsPasteboardClient
  @Dependency(\.nsRunningApplicationClient) private var nsRunningApplicationClient

  private func postKeyCombo(keyCode: CGKeyCode, flags: CGEventFlags) {
    let source = CGEventSource(stateID: .hidSystemState)
    guard
      let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
      let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
    else {
      return
    }

    keyDown.flags = flags
    keyUp.flags = flags
    keyDown.setIntegerValueField(.eventSourceUserData, value: HotkeyClient.syntheticEventTag)
    keyUp.setIntegerValueField(.eventSourceUserData, value: HotkeyClient.syntheticEventTag)

    cgEventClient.post(event: keyDown, tap: .cgSessionEventTap)
    cgEventClient.post(event: keyUp, tap: .cgSessionEventTap)
  }

  private func snapshotPasteboard() -> [[NSPasteboard.PasteboardType: Data]] {
    guard let items = NSPasteboard.general.pasteboardItems else { return [] }
    return items.map { item in
      var dict = [NSPasteboard.PasteboardType: Data]()
      for type in item.types {
        if let data = item.data(forType: type) {
          dict[type] = data
        }
      }
      return dict
    }
  }

  private func restorePasteboard(_ snapshot: [[NSPasteboard.PasteboardType: Data]]) {
    nsPasteboardClient.clearContents()
    guard !snapshot.isEmpty else { return }

    let items: [NSPasteboardItem] = snapshot.map { dict in
      let item = NSPasteboardItem()
      for (type, data) in dict {
        item.setData(data, forType: type)
      }
      return item
    }
    NSPasteboard.general.writeObjects(items)
  }
}
