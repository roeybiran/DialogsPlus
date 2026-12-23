import Carbon.HIToolbox
import CoreGraphics
import Dependencies
import os
import OSLog
import RBKit

nonisolated enum GoToFolderHotkeyMonitor {

  // MARK: Internal

  static let tapID = "DialogsPlus.GoToFolderHotkey"

  static func setArmed(_ isArmed: Bool) {
    let previous = armedLock.withLock { current in
      let old = current
      current = isArmed
      return old
    }
    if previous != isArmed {
      logger.info("⇧⌘G tap armed=\(isArmed, privacy: .public)")
    }
  }

  static func events() -> AsyncStream<Void> {
    AsyncStream { continuation in
      let setupTask = Task {
        @Dependency(\.eventTapManagerClient) var eventTapManagerClient

        await eventTapManagerClient.add(
          id: tapID,
          events: [.keyDown],
          place: .headInsertEventTap,
        ) { type, event in
          guard type == .keyDown else { return event }

          let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
          guard keyCode == Int64(kVK_ANSI_G) else {
            return event
          }

          let relevantFlags: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]
          guard event.flags.intersection(relevantFlags) == [.maskCommand, .maskShift] else {
            return event
          }

          let isArmed = armedLock.withLock { $0 }
          guard isArmed else {
            return event
          }

          if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            continuation.yield(())
          }
          return nil
        }

        logger.info("Global ⇧⌘G event tap registered via RBKit EventTapManager")
      }

      continuation.onTermination = { _ in
        setupTask.cancel()
        Task {
          @Dependency(\.eventTapManagerClient) var eventTapManagerClient
          await eventTapManagerClient.remove(id: tapID)
        }
      }
    }
  }

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "Hotkey")
  private static let armedLock = OSAllocatedUnfairLock(initialState: false)
}
