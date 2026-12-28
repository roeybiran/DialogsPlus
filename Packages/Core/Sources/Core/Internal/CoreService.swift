import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Dependencies
import Foundation
import OSLog
import RBKit

actor CoreService<AXClient: AXClientProtocol, RunLoopClient: CFRunLoopClientProtocol>
  where AXClient.RunLoopSource == RunLoopClient.RunLoopSource
{

  // MARK: Lifecycle

  init(axClient: AXClient, runLoopClient: RunLoopClient) {
    dialogDetectionService = DialogDetectionService(axClient: axClient, runLoopClient: runLoopClient)
  }

  deinit {
    searchTask?.cancel()
    finderWindowsTask?.cancel()
    for task in streamTasks {
      task.cancel()
    }
  }

  // MARK: Internal

  func start() async -> AsyncStream<CoreSnapshot> {
    stopTasks()
    state = State()
    sessionID += 1
    let currentSessionID = sessionID

    let (stream, continuation) = AsyncStream.makeStream(of: CoreSnapshot.self)
    self.continuation = continuation

    let dialogUpdates = await dialogDetectionService.start()
    guard sessionID == currentSessionID else {
      continuation.finish()
      return stream
    }

    let recentFolderUpdates = await finderRecentFoldersService.start()
    guard sessionID == currentSessionID else {
      continuation.finish()
      return stream
    }

    let dialogTask = Task { [weak self] in
      for await dialog in dialogUpdates {
        if Task.isCancelled { break }
        await self?.updateActiveDialog(dialog, sessionID: currentSessionID)
      }
    }

    let recentsTask = Task { [weak self] in
      for await folders in recentFolderUpdates {
        if Task.isCancelled { break }
        await self?.updateRecentFolders(folders, sessionID: currentSessionID)
      }
    }

    streamTasks = [dialogTask, recentsTask]

    let capturedTasks = streamTasks
    continuation.onTermination = { [weak self] _ in
      for task in capturedTasks {
        task.cancel()
      }
      Task {
        await self?.stopIfSessionMatches(currentSessionID)
      }
    }

    emitSnapshotIfChanged(force: true, ifSessionMatches: currentSessionID)
    refreshFinderWindowsInBackground(sessionID: currentSessionID)
    return stream
  }

  func performCommand(_ command: CoreCommand) async {
    switch command {
    case .cancelSearch:
      cancelSearch()

    case .navigate(let dialog, let path, let confirm):
      cancelSearch()
      await navigate(dialog: dialog, to: path, confirm: confirm)

    case .reactivateApp(let pid):
      cancelSearch()
      await reactivateApp(pid: pid)

    case .refresh:
      await dialogDetectionService.refresh()
      refreshFinderWindowsInBackground(sessionID: sessionID)
      Task { [finderRecentFoldersService] in
        await finderRecentFoldersService.refresh()
      }

    case .searchFolders(let query):
      await startSearch(query: query)
    }
  }

  // MARK: Private

  private struct State {
    var activeDialog: ActiveDialog?
    var recentFolders = [FolderSearchResult]()
    var finderWindows = [FolderSearchResult]()
    var searchResults = [FolderSearchResult]()
    var isSearching = false
    var isLoadingFinderWindows = false
    var lastEmittedSnapshot: CoreSnapshot?
  }

  @Dependency(\.cgEventClient) private var cgEventClient
  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.nsApplicationClient) private var nsApplicationClient
  @Dependency(\.nsPasteboardClient) private var nsPasteboardClient
  @Dependency(\.nsRunningApplicationClient) private var nsRunningApplicationClient

  private let dialogDetectionService: DialogDetectionService<AXClient, RunLoopClient>
  private let finderRecentFoldersService = FinderRecentFoldersService()
  private let finderWindowsService = FinderWindowsService()
  private let spotlightService = SpotlightService()

  private var state = State()
  private var continuation: AsyncStream<CoreSnapshot>.Continuation?
  private var sessionID = 0
  private var searchGeneration = 0
  private var searchTask: Task<Void, Never>?
  private var finderWindowsTask: Task<Void, Never>?
  private var streamTasks = [Task<Void, Never>]()

  private func navigate(dialog: ActiveDialog, to path: String, confirm: Bool) async {
    guard let app = nsRunningApplicationClient.initWithPID(dialog.pid), !app.isTerminated else {
      CORE_SERVICE_LOGGER.warning("Target app pid \(dialog.pid) is no longer running")
      return
    }

    await reactivateApp(pid: dialog.pid)
    try? await continuousClock.sleep(for: .NAVIGATION_REACTIVATION_DELAY)

    let savedPasteboardItems = snapshotPasteboard()
    nsPasteboardClient.clearContents()
    _ = nsPasteboardClient.setString(path, .string)
    try? await continuousClock.sleep(for: .NAVIGATION_PASTEBOARD_DELAY)

    postKeyCombo(keyCode: CGKeyCode(kVK_ANSI_V), flags: [.maskCommand])

    if confirm {
      try? await continuousClock.sleep(for: .NAVIGATION_CONFIRM_DELAY)
      postKeyCombo(keyCode: CGKeyCode(kVK_Return), flags: [])
    }

    let clock = continuousClock
    Task { [weak self] in
      try? await clock.sleep(for: .NAVIGATION_PASTEBOARD_RESTORE_DELAY)
      await self?.restorePasteboard(savedPasteboardItems)
    }

    CORE_SERVICE_LOGGER.info("Pasted folder path into \(dialog.appName, privacy: .public) dialog: \(path, privacy: .private)")
  }

  private func reactivateApp(pid: pid_t) async {
    guard let app = nsRunningApplicationClient.initWithPID(pid) else { return }
    let nsApplicationClient = nsApplicationClient
    await MainActor.run {
      nsApplicationClient.yieldActivation(to: app)
    }
    _ = nsRunningApplicationClient.activate(app, [])
  }

  private func postKeyCombo(keyCode: CGKeyCode, flags: CGEventFlags) {
    let source = CGEventSource(stateID: .hidSystemState)
    guard
      let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
      let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
    else {
      return
    }

    keyDown.flags = flags
    keyUp.flags = flags

    cgEventClient.post(event: keyDown, tap: .cgSessionEventTap)
    cgEventClient.post(event: keyUp, tap: .cgSessionEventTap)
  }

  private func snapshotPasteboard() -> [[NSPasteboard.PasteboardType: Data]] {
    (nsPasteboardClient.pasteboardItems() ?? []).map { item in
      var dict = [NSPasteboard.PasteboardType: Data]()
      for type in item.types {
        if let data = item.data(forType: type) {
          dict[type] = data
        }
      }
      return dict
    }
  }

  private func restorePasteboard(_ snapshot: [[NSPasteboard.PasteboardType: Data]]) {
    nsPasteboardClient.clearContents()
    guard !snapshot.isEmpty else { return }

    let items: [NSPasteboardItem] = snapshot.map { dict in
      let item = NSPasteboardItem()
      for (type, data) in dict {
        item.setData(data, forType: type)
      }
      return item
    }
    _ = nsPasteboardClient.writeObjects(objects: items)
  }

  private func startSearch(query: String) async {
    searchTask?.cancel()
    searchGeneration += 1
    let generation = searchGeneration
    let currentSessionID = sessionID

    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      state.searchResults = []
      state.isSearching = false
      emitSnapshotIfChanged(ifSessionMatches: currentSessionID)
      return
    }

    state.isSearching = true
    emitSnapshotIfChanged(ifSessionMatches: currentSessionID)

    let updates = await spotlightService.search(trimmed)
    guard searchGeneration == generation, sessionID == currentSessionID else { return }

    searchTask = Task { [weak self] in
      for await update in updates {
        if Task.isCancelled { break }
        await self?.applySearchUpdate(
          results: update.results,
          isFinished: update.isFinished,
          generation: generation,
          sessionID: currentSessionID,
        )
      }
    }
  }

  private func cancelSearch() {
    searchTask?.cancel()
    searchTask = nil
    searchGeneration += 1
    state.searchResults = []
    state.isSearching = false
    emitSnapshotIfChanged(ifSessionMatches: sessionID)
  }

  private func applySearchUpdate(
    results: [FolderSearchResult],
    isFinished: Bool,
    generation: Int,
    sessionID: Int,
  ) {
    guard searchGeneration == generation, self.sessionID == sessionID else { return }
    state.searchResults = results
    if isFinished {
      state.isSearching = false
    }
    emitSnapshotIfChanged(ifSessionMatches: sessionID)
  }

  private func updateActiveDialog(_ dialog: ActiveDialog?, sessionID: Int) {
    guard self.sessionID == sessionID else { return }
    let didOpenNewDialog = state.activeDialog == nil && dialog != nil
    state.activeDialog = dialog
    emitSnapshotIfChanged(ifSessionMatches: sessionID)
    if didOpenNewDialog {
      refreshFinderWindowsInBackground(sessionID: sessionID)
      Task { [finderRecentFoldersService] in
        await finderRecentFoldersService.refresh()
      }
    }
  }

  private func updateFinderWindows(_ folders: [FolderSearchResult], sessionID: Int) {
    guard self.sessionID == sessionID else { return }
    state.finderWindows = folders
    state.isLoadingFinderWindows = false
    emitSnapshotIfChanged(ifSessionMatches: sessionID)
  }

  private func refreshFinderWindowsInBackground(sessionID: Int) {
    finderWindowsTask?.cancel()
    state.isLoadingFinderWindows = true
    emitSnapshotIfChanged(ifSessionMatches: sessionID)
    let finderWindowsService = finderWindowsService
    finderWindowsTask = Task.detached(priority: .utility) { [weak self] in
      let folders = finderWindowsService.openFolders()
      guard !Task.isCancelled else { return }
      await self?.updateFinderWindows(folders, sessionID: sessionID)
    }
  }

  private func updateRecentFolders(_ folders: [FolderSearchResult], sessionID: Int) {
    guard self.sessionID == sessionID else { return }
    state.recentFolders = folders
    emitSnapshotIfChanged(ifSessionMatches: sessionID)
  }

  private func emitSnapshotIfChanged(force: Bool = false, ifSessionMatches sessionID: Int) {
    guard self.sessionID == sessionID else { return }
    let snapshot = CoreSnapshot(
      activeDialog: state.activeDialog,
      recentFolders: state.recentFolders,
      finderWindows: state.finderWindows,
      searchResults: state.searchResults,
      isSearching: state.isSearching,
      isLoadingFinderWindows: state.isLoadingFinderWindows,
    )
    if !force, snapshot == state.lastEmittedSnapshot {
      return
    }
    state.lastEmittedSnapshot = snapshot
    continuation?.yield(snapshot)
  }

  private func stopIfSessionMatches(_ sessionID: Int) {
    guard self.sessionID == sessionID else { return }
    stopTasks()
    continuation = nil
  }

  private func stopTasks() {
    searchTask?.cancel()
    searchTask = nil
    finderWindowsTask?.cancel()
    finderWindowsTask = nil
    for task in streamTasks {
      task.cancel()
    }
    streamTasks.removeAll()
  }
}
