import Foundation

@MainActor
final class LiveSpotlightQuerySession {

  // MARK: Lifecycle

  init(queryText: String, continuation: AsyncStream<SpotlightQueryUpdate>.Continuation) {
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
  private let continuation: AsyncStream<SpotlightQueryUpdate>.Continuation
  private let query = NSMetadataQuery()
  private var observers = [NSObjectProtocol]()

  private func emit(isFinished: Bool) {
    query.disableUpdates()
    defer { query.enableUpdates() }

    let count = min(query.resultCount, 250)
    var items = [SpotlightFolderItem]()
    items.reserveCapacity(count)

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
      items.append(SpotlightFolderItem(path: path, name: name, lastUsedDate: lastUsed))
    }

    continuation.yield(SpotlightQueryUpdate(items: items, isFinished: isFinished))
  }
}
