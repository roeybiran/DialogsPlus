import Dependencies
import Foundation
import RBKit

actor FinderRecentFoldersService {

  // MARK: Lifecycle

  deinit {
    watchTask?.cancel()
  }

  // MARK: Internal

  func start() -> AsyncStream<[FolderSearchResult]> {
    stop()
    let (stream, continuation) = AsyncStream.makeStream(of: [FolderSearchResult].self)
    self.continuation = continuation

    refresh()

    let preferencesDir = fileManagerClient
      .homeDirectoryForCurrentUser()
      .appendingPathComponent(.PREFERENCES_RELATIVE_PATH)
      .path

    let events = pathWatcherClient.events(
      paths: [preferencesDir],
      latency: .PREFERENCES_PATH_WATCHER_LATENCY,
      queue: nil,
      sinceWhen: nil,
      flags: nil,
    )

    watchTask = Task { [weak self] in
      do {
        for try await batch in events {
          if Task.isCancelled { break }
          if batch.contains(where: {
            $0.path.hasSuffix(.FINDER_PREFERENCES_FILENAME)
              || $0.path.hasSuffix(.OPEN_AND_SAVE_PANEL_PREFERENCES_FILENAME)
          }) {
            await self?.refresh()
          }
        }
      } catch { }
    }

    continuation.onTermination = { [weak self] _ in
      Task {
        await self?.stop()
      }
    }

    return stream
  }

  func refresh() {
    let folders = readRecentFolders()
    guard folders != lastEmitted else { return }
    lastEmitted = folders
    continuation?.yield(folders)
  }

  // MARK: Private

  @Dependency(\.cfPreferencesClient) private var cfPreferencesClient
  @Dependency(\.fileManagerClient) private var fileManagerClient
  @Dependency(\.pathWatcherClient) private var pathWatcherClient
  @Dependency(\.urlClient) private var urlClient

  private var watchTask: Task<Void, Never>?
  private var lastEmitted: [FolderSearchResult]?
  private var continuation: AsyncStream<[FolderSearchResult]>.Continuation?

  private func stop() {
    watchTask?.cancel()
    watchTask = nil
    lastEmitted = nil
    continuation = nil
  }

  private func readRecentFolders() -> [FolderSearchResult] {
    let finderBundleID = String.FINDER_BUNDLE_ID as CFString
    _ = cfPreferencesClient.appSynchronize(applicationID: finderBundleID)
    let rawFinderBookmarks =
      (cfPreferencesClient
        .copyAppValue(key: String.FINDER_RECENT_FOLDERS_KEY as CFString, applicationID: finderBundleID) as? [[String: Any]])
      ?? []

    let panelBundleID = String.OPEN_AND_SAVE_PANEL_SERVICE_BUNDLE_ID as CFString
    _ = cfPreferencesClient.appSynchronize(applicationID: panelBundleID)
    let rawPanelBookmarks =
      (cfPreferencesClient
        .copyAppValue(key: String.OPEN_AND_SAVE_PANEL_RECENT_PLACES_KEY as CFString, applicationID: panelBundleID) as? [Data])
      ?? []

    var entries = [(data: Data, name: String?)]()
    entries.reserveCapacity(rawFinderBookmarks.count + rawPanelBookmarks.count)
    for entry in rawFinderBookmarks {
      if let data = entry[.FINDER_BOOKMARK_KEY] as? Data {
        let name = entry[.FINDER_BOOKMARK_NAME_KEY] as? String
        entries.append((data: data, name: name?.isEmpty == false ? name : nil))
      }
    }
    for data in rawPanelBookmarks {
      entries.append((data: data, name: nil))
    }

    var results = [(index: Int, result: FolderSearchResult)]()
    var seen = Set<String>()

    for (index, entry) in entries.enumerated() {
      var isStale = false
      guard
        let resolvedURL = try? urlClient.resolvingBookmarkData(
          bookmarkData: entry.data,
          options: [.withoutUI, .withoutMounting],
          relativeTo: nil,
          bookmarkDataIsStale: &isStale,
        )
      else { continue }

      let standardized = (resolvedURL.path as NSString).standardizingPath
      guard seen.insert(standardized).inserted else { continue }

      let values = try? urlClient.resourceValues(
        url: URL(fileURLWithPath: standardized),
        keys: [.isDirectoryKey, .contentAccessDateKey],
      )
      guard values?.isDirectory == true else { continue }

      let fallbackName = standardized == "/" ? "/" : (standardized as NSString).lastPathComponent
      let result = FolderSearchResult(
        path: standardized,
        name: entry.name ?? fallbackName,
        lastUsedDate: values?.contentAccessDate,
      )
      results.append((index: index, result: result))
    }

    return results
      .sorted { lhs, rhs in
        let lhsDate = lhs.result.lastUsedDate ?? .distantPast
        let rhsDate = rhs.result.lastUsedDate ?? .distantPast
        if lhsDate != rhsDate {
          return lhsDate > rhsDate
        }
        return lhs.index < rhs.index
      }
      .map(\.result)
  }
}
