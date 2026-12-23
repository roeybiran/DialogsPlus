import Dependencies
import DependenciesMacros
import Foundation

// MARK: - SpotlightQueryClient

@DependencyClient
nonisolated struct SpotlightQueryClient: Sendable {
  var searchFolders: @MainActor @Sendable (_ query: String) -> AsyncStream<SpotlightQueryUpdate> = { _ in
    AsyncStream { $0.finish() }
  }
}

// MARK: nonisolated

extension SpotlightQueryClient: nonisolated DependencyKey {
  nonisolated static let liveValue = Self(
    searchFolders: { queryText in
      AsyncStream { continuation in
        let session = LiveSpotlightQuerySession(queryText: queryText, continuation: continuation)
        session.start()

        continuation.onTermination = { _ in
          Task { @MainActor in
            session.stop()
          }
        }
      }
    }
  )

  nonisolated static let testValue = Self()
}

nonisolated extension DependencyValues {
  var spotlightQueryClient: SpotlightQueryClient {
    get { self[SpotlightQueryClient.self] }
    set { self[SpotlightQueryClient.self] = newValue }
  }
}
