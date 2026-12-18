import Carbon.HIToolbox
import CoreGraphics
import Dependencies
import DependenciesMacros
import os
import OSLog
import RBKit

// MARK: - HotkeyClient

@DependencyClient
nonisolated struct HotkeyClient: Sendable {
  /// Magic tag placed on synthetic `CGEvent`s posted by `DialogNavigationClient` so this tap lets them through.
  static let syntheticEventTag: Int64 = 0x4450_4C55_5301

  var events: @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } }
  var setArmed: @Sendable (_ isArmed: Bool) -> Void
}

// MARK: DependencyKey

nonisolated extension HotkeyClient: DependencyKey {

  // MARK: Internal

  static let liveValue = Self(
    events: {
      AsyncStream { continuation in
        let setupTask = Task {
          @Dependency(\.eventTapManagerClient) var eventTapManagerClient

          await eventTapManagerClient.add(
            id: Self.tapID,
            events: [.keyDown],
            place: .headInsertEventTap,
          ) { type, event in
            guard type == .keyDown else { return event }

            // Never intercept synthetic events posted by DialogsPlus itself.
            if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticEventTag {
              return event
            }

            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            guard keyCode == Int64(kVK_ANSI_G) else {
              return event
            }

            let relevantFlags: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]
            guard event.flags.intersection(relevantFlags) == [.maskCommand, .maskShift] else {
              return event
            }

            let isArmed = Self.armedLock.withLock { $0 }
            Self.logger
              .info(
                "⇧⌘G pressed (armed=\(isArmed, privacy: .public), autorepeat=\(event.getIntegerValueField(.keyboardEventAutorepeat)))"
              )
            guard isArmed else {
              return event
            }

            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
              continuation.yield(())
            }
            return nil
          }

          Self.logger.info("Global ⇧⌘G event tap registered via RBKit EventTapManager")
        }

        continuation.onTermination = { _ in
          setupTask.cancel()
          Task {
            @Dependency(\.eventTapManagerClient) var eventTapManagerClient
            await eventTapManagerClient.remove(id: Self.tapID)
          }
        }
      }
    },
    setArmed: { isArmed in
      let previous = Self.armedLock.withLock { current in
        let old = current
        current = isArmed
        return old
      }
      if previous != isArmed {
        Self.logger.info("⇧⌘G tap armed=\(isArmed, privacy: .public)")
      }
    },
  )

  static let testValue = Self()

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "Hotkey")
  private static let tapID = "DialogsPlus.GoToFolderHotkey"
  private static let armedLock = OSAllocatedUnfairLock(initialState: false)

}

nonisolated extension DependencyValues {
  var hotkeyClient: HotkeyClient {
    get { self[HotkeyClient.self] }
    set { self[HotkeyClient.self] = newValue }
  }
}
