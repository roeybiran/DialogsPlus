import Dependencies
import DependenciesMacros
import Foundation
import RBKit

// MARK: - CoreServiceClient

@DependencyClient
public nonisolated struct CoreServiceClient: Sendable {
  public var start: @Sendable () async -> AsyncStream<CoreSnapshot> = {
    AsyncStream { $0.finish() }
  }

  public var performCommand: @Sendable (_ command: CoreCommand) async -> Void
}

// MARK: nonisolated

extension CoreServiceClient: nonisolated DependencyKey {

  // MARK: Public

  public nonisolated static let liveValue = Self(
    start: { await Self.service.start() },
    performCommand: { await Self.service.performCommand($0) },
  )

  public nonisolated static let testValue = Self()

  // MARK: Private

  private static let service = CoreService(
    axClient: AXClientLive(),
    runLoopClient: CFRunLoopClientLive.Main(),
  )
}

nonisolated extension DependencyValues {
  public var coreServiceClient: CoreServiceClient {
    get { self[CoreServiceClient.self] }
    set { self[CoreServiceClient.self] = newValue }
  }
}
