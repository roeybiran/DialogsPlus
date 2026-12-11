import Dependencies
import DependenciesMacros
import Foundation

// MARK: - FolderSearchUpdate

struct FolderSearchUpdate: Equatable, Sendable {
  let results: [FolderSearchResult]
  let isFinished: Bool
}

// MARK: - FolderSearchClient

@DependencyClient
nonisolated struct FolderSearchClient: Sendable {
  var search: @MainActor @Sendable (_ query: String) -> AsyncStream<FolderSearchUpdate> = { _ in
    .init { $0.finish() }
  }
}

// MARK: DependencyKey

nonisolated extension FolderSearchClient: DependencyKey {
  static var liveValue: Self {
    Self(
      search: { rawQuery in
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        if DirectPathResolver.isDirectPathQuery(trimmed) {
          return AsyncStream { continuation in
            let resolved = DirectPathResolver.resolve(query: trimmed)
            continuation.yield(FolderSearchUpdate(results: resolved, isFinished: true))
            continuation.finish()
          }
        }

        return AsyncStream { continuation in
          let session = LiveSpotlightSearchSession(queryText: trimmed, continuation: continuation)
          session.start()

          continuation.onTermination = { _ in
            Task { @MainActor in
              session.stop()
            }
          }
        }
      }
    )
  }

  static var testValue: Self {
    Self()
  }
}

nonisolated extension DependencyValues {
  var folderSearchClient: FolderSearchClient {
    get { self[FolderSearchClient.self] }
    set { self[FolderSearchClient.self] = newValue }
  }
}

// MARK: - LiveSpotlightSearchSession

private final class LiveSpotlightSearchSession {

  // MARK: Lifecycle

  init(queryText: String, continuation: AsyncStream<FolderSearchUpdate>.Continuation) {
    self.queryText = queryText
    self.continuation = continuation
  }

  // MARK: Internal

  func start() {
    if queryText.isEmpty {
      let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
      query.predicate = NSPredicate(
        format: "%K == %@ AND %K >= %@",
        NSMetadataItemContentTypeKey,
        "public.folder",
        NSMetadataItemLastUsedDateKey,
        cutoff as NSDate,
      )
    } else {
      query.predicate = NSPredicate(
        format: "%K == %@ AND (%K CONTAINS[cd] %@ OR %K CONTAINS[cd] %@)",
        NSMetadataItemContentTypeKey,
        "public.folder",
        NSMetadataItemDisplayNameKey,
        queryText,
        NSMetadataItemFSNameKey,
        queryText,
      )
    }

    query.sortDescriptors = [
      NSSortDescriptor(key: NSMetadataItemLastUsedDateKey, ascending: false)
    ]

    let center = NotificationCenter.default
    let finishObserver = center.addObserver(
      forName: .NSMetadataQueryDidFinishGathering,
      object: query,
      queue: .main,
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.emit(isFinished: true)
      }
    }

    let updateObserver = center.addObserver(
      forName: .NSMetadataQueryDidUpdate,
      object: query,
      queue: .main,
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.emit(isFinished: false)
      }
    }

    observers = [finishObserver, updateObserver]
    query.start()
  }

  func stop() {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
    observers = []
    query.stop()
  }

  // MARK: Private

  private let queryText: String
  private let continuation: AsyncStream<FolderSearchUpdate>.Continuation
  private let query = NSMetadataQuery()
  private var observers = [NSObjectProtocol]()

  private func emit(isFinished: Bool) {
    query.disableUpdates()
    defer { query.enableUpdates() }

    let maxRawItems = 250
    let count = min(query.resultCount, maxRawItems)
    var candidates = [FolderSearchResult]()
    candidates.reserveCapacity(count)

    for index in 0..<count {
      guard
        let item = query.result(at: index) as? NSMetadataItem,
        let path = item.value(forAttribute: NSMetadataItemPathKey) as? String
      else {
        continue
      }
      let name =
        (item.value(forAttribute: NSMetadataItemDisplayNameKey) as? String)
          ?? (path as NSString).lastPathComponent
      let lastUsed = item.value(forAttribute: NSMetadataItemLastUsedDateKey) as? Date
      candidates.append(FolderSearchResult(path: path, name: name, lastUsedDate: lastUsed))
    }

    let ranked = FolderSearchRanker.rank(candidates, for: queryText, limit: 20)
    continuation.yield(FolderSearchUpdate(results: ranked, isFinished: isFinished))
  }
}
