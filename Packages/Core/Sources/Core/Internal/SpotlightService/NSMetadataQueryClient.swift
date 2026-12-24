import Dependencies
import DependenciesMacros
@preconcurrency import Foundation

// MARK: - NSMetadataQueryClient

@DependencyClient
nonisolated struct NSMetadataQueryClient: Sendable {
  var disableUpdates: @MainActor @Sendable (_ query: NSMetadataQuery) -> Void
  var enableUpdates: @MainActor @Sendable (_ query: NSMetadataQuery) -> Void
  var results: @MainActor @Sendable (_ query: NSMetadataQuery) -> [Any] = { _ in [] }
  var start: @MainActor @Sendable (_ query: NSMetadataQuery) -> Bool = { _ in false }
  var stop: @MainActor @Sendable (_ query: NSMetadataQuery) -> Void
}

// MARK: nonisolated

extension NSMetadataQueryClient: nonisolated DependencyKey {
  nonisolated static let liveValue = Self(
    disableUpdates: { $0.disableUpdates() },
    enableUpdates: { $0.enableUpdates() },
    results: { $0.results },
    start: { $0.start() },
    stop: { $0.stop() },
  )

  nonisolated static let testValue = Self()
}

nonisolated extension DependencyValues {
  var nsMetadataQueryClient: NSMetadataQueryClient {
    get { self[NSMetadataQueryClient.self] }
    set { self[NSMetadataQueryClient.self] = newValue }
  }
}
