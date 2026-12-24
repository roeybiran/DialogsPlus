import Dependencies
import DependenciesMacros
@preconcurrency import Foundation

// MARK: - NSAppleScriptClient

@DependencyClient
nonisolated struct NSAppleScriptClient: Sendable {
  var executeAndReturnError: @Sendable (
    _ script: NSAppleScript,
    _ errorInfo: AutoreleasingUnsafeMutablePointer<NSDictionary?>?,
  ) -> NSAppleEventDescriptor = { _, _ in NSAppleEventDescriptor.null() }
}

// MARK: nonisolated

extension NSAppleScriptClient: nonisolated DependencyKey {
  nonisolated static let liveValue = Self(
    executeAndReturnError: { $0.executeAndReturnError($1) }
  )

  nonisolated static let testValue = Self()
}

nonisolated extension DependencyValues {
  var nsAppleScriptClient: NSAppleScriptClient {
    get { self[NSAppleScriptClient.self] }
    set { self[NSAppleScriptClient.self] = newValue }
  }
}
