@preconcurrency import CoreFoundation
import Dependencies
import DependenciesMacros

// MARK: - CFPreferencesClient

@DependencyClient
nonisolated struct CFPreferencesClient: Sendable {
  var appSynchronize: @Sendable (_ applicationID: CFString) -> Bool = { _ in false }
  var copyAppValue: @Sendable (_ key: CFString, _ applicationID: CFString) -> CFPropertyList?
}

// MARK: nonisolated

extension CFPreferencesClient: nonisolated DependencyKey {
  nonisolated static let liveValue = Self(
    appSynchronize: CFPreferencesAppSynchronize,
    copyAppValue: CFPreferencesCopyAppValue,
  )

  nonisolated static let testValue = Self()
}

nonisolated extension DependencyValues {
  var cfPreferencesClient: CFPreferencesClient {
    get { self[CFPreferencesClient.self] }
    set { self[CFPreferencesClient.self] = newValue }
  }
}
