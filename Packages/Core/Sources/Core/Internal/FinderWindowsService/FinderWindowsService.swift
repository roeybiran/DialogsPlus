import Dependencies
import Foundation
import RBKit

private let observedFinderNotifications: [AXNotification] = [
  .windowCreated,
  .uiElementDestroyed,
  .focusedWindowChanged,
  .mainWindowChanged,
  .titleChanged,
]

// MARK: - FinderWindowsService

actor FinderWindowsService<AXClient: AXClientProtocol, RunLoopClient: CFRunLoopClientProtocol>
  where AXClient.RunLoopSource == RunLoopClient.RunLoopSource
{

  // MARK: Lifecycle

  init(axClient: AXClient, runLoopClient: RunLoopClient) {
    self.axClient = axClient
    axObserverManager = AXObserverManager(client: axClient, runLoopClient: runLoopClient)
  }

  deinit {
    watcherTask?.cancel()
    axTask?.cancel()
  }

  // MARK: Internal

  func start() -> AsyncStream<[FolderSearchResult]> {
    stop()
    let (stream, continuation) = AsyncStream.makeStream(of: [FolderSearchResult].self)
    self.continuation = continuation

    if let pid = currentFinderPID() {
      observedFinderPID = pid
      observeFinder(pid: pid)
    }
    refresh()

    watcherTask = Task { [weak self] in
      guard let self else { return }
      let events = await appWatcherClient.events()
      for await event in events {
        if Task.isCancelled { break }
        switch event {
        case .launched(let apps):
          if let finder = apps.first(where: { $0.bundleIdentifier == "com.apple.finder" }) {
            await handleFinderRunning(pid: finder.processIdentifier)
          }

        case .activated(let app):
          if app.bundleIdentifier == "com.apple.finder" {
            await handleFinderRunning(pid: app.processIdentifier)
          }

        case .terminated(let app):
          if app.bundleIdentifier == "com.apple.finder" {
            await handleFinderTerminated()
          }

        default:
          break
        }
      }
    }

    continuation.onTermination = { [weak self] _ in
      Task {
        await self?.stop()
      }
    }

    return stream
  }

  func refresh() {
    let folders: [FolderSearchResult] =
      if let pid = observedFinderPID ?? currentFinderPID() {
        readOpenFolders(finderPID: pid)
      } else {
        []
      }

    guard folders != lastEmitted else { return }
    lastEmitted = folders
    continuation?.yield(folders)
  }

  // MARK: Private

  @Dependency(\.appWatcherClient) private var appWatcherClient
  @Dependency(\.nsRunningApplicationClient) private var nsRunningApplicationClient
  @Dependency(\.urlClient) private var urlClient

  private let axClient: AXClient
  private let axObserverManager: AXObserverManager<AXClient, RunLoopClient>

  private var observedFinderPID: pid_t?
  private var lastEmitted: [FolderSearchResult]?
  private var watcherTask: Task<Void, Never>?
  private var axTask: Task<Void, Never>?
  private var continuation: AsyncStream<[FolderSearchResult]>.Continuation?

  private func stop() {
    watcherTask?.cancel()
    watcherTask = nil
    axTask?.cancel()
    axTask = nil
    observedFinderPID = nil
    lastEmitted = nil
    continuation = nil
  }

  private func currentFinderPID() -> pid_t? {
    nsRunningApplicationClient
      .runningApplications(withBundleIdentifier: "com.apple.finder")
      .first?
      .processIdentifier
  }

  private func handleFinderRunning(pid: pid_t) {
    if observedFinderPID != pid {
      observedFinderPID = pid
      observeFinder(pid: pid)
    }
    refresh()
  }

  private func handleFinderTerminated() {
    axTask?.cancel()
    axTask = nil
    observedFinderPID = nil
    refresh()
  }

  private func observeFinder(pid: pid_t) {
    axTask?.cancel()
    axTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await withRetryingOnAXTimeout(retryingEvery: .milliseconds(250), until: .seconds(5)) {
          try await self.axObserverManager.createObserver(process: pid)
        }
        let appElement = axClient.application(pid: pid)
        for notification in observedFinderNotifications {
          try? await axObserverManager.add(notification: notification, to: pid, element: appElement)
        }
        for try await _ in await axObserverManager.notifications(for: pid) {
          if Task.isCancelled { break }
          await refresh()
        }
      } catch { }
    }
  }

  private func readOpenFolders(finderPID: pid_t) -> [FolderSearchResult] {
    let appElement = axClient.application(pid: finderPID)
    let windows = (try? axClient.attributeValue(element: appElement, for: axClient.windows)) ?? []

    var paths = [String]()
    for window in windows {
      guard isFinderBrowserWindow(window) else { continue }
      if let path = folderPath(for: window) {
        paths.append(path)
      }
    }

    return normalize(rawPaths: paths)
  }

  private func normalize(rawPaths: [String]) -> [FolderSearchResult] {
    var seen = Set<String>()
    var results = [FolderSearchResult]()

    for raw in rawPaths {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
      let isDir = (try? urlClient.resourceValues(url: URL(fileURLWithPath: standardized), keys: [.isDirectoryKey]).isDirectory) ==
        true
      guard isDir, seen.insert(standardized).inserted else { continue }

      let name = (standardized as NSString).lastPathComponent
      let displayName = name.isEmpty ? standardized : name
      results.append(FolderSearchResult(path: standardized, name: displayName))
    }

    return results
  }

  private func isFinderBrowserWindow(_ window: AXClient.UIElement) -> Bool {
    let (role, subrole, identifier) =
      (try? axClient.attributeValue(element: window, for: .role, .subrole, .identifier)) ?? (nil, nil, nil)
    guard role == Role.window.rawValue else { return false }
    if identifier == "FinderWindow" {
      return true
    }
    return subrole == SubRole.standardWindow.rawValue
  }

  private func folderPath(for window: AXClient.UIElement) -> String? {
    if let docPath = documentPath(for: window) {
      return docPath
    }

    var pathBarLastURL: URL?
    var browserElement: AXClient.UIElement?
    var queue: [(AXClient.UIElement, Int)] = [(window, 0)]
    var visited = 0

    while !queue.isEmpty, visited < 300 {
      let (element, depth) = queue.removeFirst()
      visited += 1

      let (role, identifier) =
        (try? axClient.attributeValue(element: element, for: .role, .identifier)) ?? (nil, nil)

      if role == Role.list.rawValue {
        let children = (try? axClient.attributeValue(element: element, for: axClient.children)) ?? []
        let urls = children.compactMap { try? axClient.attributeValue(element: $0, for: .URL) }
        if let lastURL = urls.last {
          pathBarLastURL = lastURL
          break
        }
      }

      if browserElement == nil {
        if
          identifier == "ListView" || identifier == "IconView" || identifier == "ColumnView" || identifier == "GalleryView"
          || role == Role.outline.rawValue || role == Role.browser.rawValue
        {
          if identifier != "_NS:8" {
            browserElement = element
          }
        }
      }

      guard depth < 5 else { continue }
      let children = (try? axClient.attributeValue(element: element, for: axClient.children)) ?? []
      for child in children.prefix(25) {
        queue.append((child, depth + 1))
      }
    }

    if let pathBarLastURL {
      return pathBarLastURL.standardizedFileURL.path
    }

    if let browserElement, let itemURL = firstItemURL(in: browserElement) {
      return itemURL.standardizedFileURL.deletingLastPathComponent().path
    }

    return nil
  }

  private func firstItemURL(in browser: AXClient.UIElement) -> URL? {
    let rows = (try? axClient.attributeValue(element: browser, for: axClient.rows)) ?? []
    let items = rows.isEmpty ? ((try? axClient.attributeValue(element: browser, for: axClient.children)) ?? []) : rows

    for row in items.prefix(5) {
      var queue: [(AXClient.UIElement, Int)] = [(row, 0)]
      var visited = 0
      while !queue.isEmpty, visited < 40 {
        let (element, depth) = queue.removeFirst()
        visited += 1
        if let url = try? axClient.attributeValue(element: element, for: .URL) {
          return url
        }
        guard depth < 4 else { continue }
        let children = (try? axClient.attributeValue(element: element, for: axClient.children)) ?? []
        for child in children.prefix(10) {
          queue.append((child, depth + 1))
        }
      }
    }

    return nil
  }

  private func documentPath(for window: AXClient.UIElement) -> String? {
    guard let string = try? axClient.attributeValue(element: window, for: .document) else {
      return nil
    }
    if let url = URL(string: string), url.isFileURL {
      return url.standardizedFileURL.path
    }
    return string
  }
}
