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
          if batch.contains(where: { $0.path.hasSuffix(.FINDER_PREFERENCES_FILENAME) }) {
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
    let bundleID = String.FINDER_BUNDLE_ID as CFString
    _ = cfPreferencesClient.appSynchronize(applicationID: bundleID)

    let rawBookmarks =
      (cfPreferencesClient
        .copyAppValue(key: String.FINDER_RECENT_FOLDERS_KEY as CFString, applicationID: bundleID) as? [[String: Any]])
      ?? []

    var results = [FolderSearchResult]()
    var seen = Set<String>()

    for entry in rawBookmarks {
      guard let data = entry[.FINDER_BOOKMARK_KEY] as? Data else { continue }
      var isStale = false
      guard
        let resolvedURL = try? urlClient.resolvingBookmarkData(
          bookmarkData: data,
          options: [.withoutUI, .withoutMounting],
          relativeTo: nil,
          bookmarkDataIsStale: &isStale,
        )
      else { continue }
      let standardized = (resolvedURL.path as NSString).standardizingPath
      guard isDirectory(atPath: standardized), seen.insert(standardized).inserted else { continue }

      let fallbackName = standardized == "/" ? "/" : (standardized as NSString).lastPathComponent
      let entryName = entry[.FINDER_BOOKMARK_NAME_KEY] as? String
      let name = (entryName?.isEmpty == false ? entryName : nil) ?? fallbackName
      results.append(FolderSearchResult(path: standardized, name: name))
    }

    return results
  }

  private func isDirectory(atPath path: String) -> Bool {
    (try? urlClient.resourceValues(url: URL(fileURLWithPath: path), keys: [.isDirectoryKey]).isDirectory) == true
  }
}
