import AppKit
import Dependencies
import OSLog
import RBKit

actor DialogDetectionService<AXClient: AXClientProtocol, RunLoopClient: CFRunLoopClientProtocol>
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
    coalesceTask?.cancel()
  }

  // MARK: Internal

  func start() -> AsyncStream<ActiveDialog?> {
    stop()
    let (stream, continuation) = AsyncStream.makeStream(of: ActiveDialog?.self)
    self.continuation = continuation

    let nsWorkspaceClient = nsWorkspaceClient
    watcherTask = Task { [weak self] in
      guard let self else { return }
      let frontmost = await MainActor.run {
        nsWorkspaceClient.frontmostApplication()
      }
      await handleActivatedApp(frontmost)

      let events = await appWatcherClient.events()
      for await event in events {
        if Task.isCancelled { break }
        switch event {
        case .activated(let app):
          await handleActivatedApp(app)

        case .hidden(let app), .terminated(let app):
          await handleDeactivatedApp(pid: app.processIdentifier)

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

  @discardableResult
  func refresh() -> ActiveDialog? {
    guard let observedApp else {
      emit(nil)
      return nil
    }
    let detected = detectDialog(pid: observedApp.pid, appName: observedApp.name)
    emit(detected)
    return detected
  }

  // MARK: Private

  private struct ObservedApp: Equatable {
    let pid: pid_t
    let name: String
  }

  @Dependency(\.appWatcherClient) private var appWatcherClient
  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.nsRunningApplicationClient) private var nsRunningApplicationClient
  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient
  @Dependency(\.screenClient) private var screenClient

  private let axClient: AXClient
  private let axObserverManager: AXObserverManager<AXClient, RunLoopClient>

  private var observedApp: ObservedApp?
  private var lastEmitted: ActiveDialog?
  private var watcherTask: Task<Void, Never>?
  private var axTask: Task<Void, Never>?
  private var coalesceTask: Task<Void, Never>?
  private var hasPendingNotification = false
  private var continuation: AsyncStream<ActiveDialog?>.Continuation?

  private func stop() {
    watcherTask?.cancel()
    watcherTask = nil
    axTask?.cancel()
    axTask = nil
    coalesceTask?.cancel()
    coalesceTask = nil
    hasPendingNotification = false
    observedApp = nil
    lastEmitted = nil
    continuation = nil
  }

  private func handleActivatedApp(_ app: NSRunningApplication?) {
    guard let app else {
      axTask?.cancel()
      axTask = nil
      observedApp = nil
      emit(nil)
      return
    }

    let pid = app.processIdentifier
    if pid == nsRunningApplicationClient.current().processIdentifier {
      return
    }

    let name = app.localizedName ?? .UNKNOWN_APP_NAME
    let next = ObservedApp(pid: pid, name: name)
    if observedApp != next {
      observedApp = next
      observeAXNotifications(pid: pid, appName: name)
    }

    refresh()
  }

  private func handleDeactivatedApp(pid: pid_t) {
    guard observedApp?.pid == pid else { return }
    axTask?.cancel()
    axTask = nil
    observedApp = nil
    emit(nil)
  }

  private func observeAXNotifications(pid: pid_t, appName: String) {
    axTask?.cancel()

    axTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await withRetryingOnAXTimeout(retryingEvery: .AX_OBSERVER_RETRY_INTERVAL, until: .AX_OBSERVER_RETRY_TIMEOUT) {
          try await self.axObserverManager.createObserver(process: pid)
        }
        let appElement = axClient.application(pid: pid)
        for notification in OBSERVED_DIALOG_NOTIFICATIONS {
          try? await axObserverManager.add(notification: notification, to: pid, element: appElement)
        }
        for try await _ in await axObserverManager.notifications(for: pid) {
          if Task.isCancelled { break }
          await handleAXNotification()
        }
      } catch is CancellationError {
        return
      } catch {
        DIALOG_DETECTION_LOGGER
          .debug("AXObserver failed for \(appName, privacy: .public): \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  private func handleAXNotification() {
    if coalesceTask == nil {
      refresh()
      let clock = continuousClock
      coalesceTask = Task { [weak self] in
        try? await clock.sleep(for: .AX_NOTIFICATION_COALESCE_INTERVAL)
        await self?.finishAXCoalesce()
      }
    } else {
      hasPendingNotification = true
    }
  }

  private func finishAXCoalesce() {
    coalesceTask = nil
    if hasPendingNotification {
      hasPendingNotification = false
      refresh()
    }
  }

  private func detectDialog(pid: pid_t, appName: String) -> ActiveDialog? {
    let appElement = axClient.application(pid: pid)

    var candidates = [AXClient.UIElement]()
    if let focusedWindow = try? axClient.attributeValue(element: appElement, for: axClient.focusedWindow) {
      candidates.append(contentsOf: attachedSheets(of: focusedWindow))
      candidates.append(focusedWindow)
    }

    if candidates.isEmpty {
      let windows = (try? axClient.attributeValue(element: appElement, for: axClient.windows)) ?? []
      for window in windows.prefix(.MAX_FALLBACK_DIALOG_WINDOWS) {
        candidates.append(contentsOf: attachedSheets(of: window))
        candidates.append(window)
      }
    }

    for candidate in candidates {
      if let kind = classify(candidate) {
        let frame = frameAttribute(of: candidate)
        return ActiveDialog(
          pid: pid,
          appName: appName,
          kind: kind,
          frame: frame,
        )
      }
    }

    return nil
  }

  private func classify(_ element: AXClient.UIElement, maxNodes: Int = .MAX_DIALOG_INSPECTION_NODES) -> DialogKind? {
    let (role, subrole, identifier) =
      (try? axClient.attributeValue(element: element, for: .role, .subrole, .identifier))
        ?? (nil, nil, nil)

    if let identifier {
      if OPEN_PANEL_IDENTIFIERS.contains(identifier) {
        return .open
      }
      if SAVE_PANEL_IDENTIFIERS.contains(identifier) {
        return .save
      }
    }

    let isDialogContainer =
      role == Role.sheet.rawValue
        || (role == Role.window.rawValue && subrole == SubRole.dialog.rawValue)

    guard isDialogContainer else {
      return nil
    }

    var buttonTitles = [String]()
    var hasFileListControl = false
    var queue = (try? axClient.attributeValue(element: element, for: axClient.children)) ?? []
    var visited = 0
    var index = 0

    while index < queue.count, visited < maxNodes {
      let node = queue[index]
      index += 1
      visited += 1

      let (nodeRole, nodeTitle) =
        (try? axClient.attributeValue(element: node, for: .role, .title)) ?? (nil, nil)

      if nodeRole == Role.button.rawValue {
        if let nodeTitle, !nodeTitle.isEmpty {
          buttonTitles.append(nodeTitle)
        }
      } else if nodeRole == Role.outline.rawValue || nodeRole == Role.browser.rawValue {
        hasFileListControl = true
      }

      if visited < maxNodes {
        if let children = try? axClient.attributeValue(element: node, for: axClient.children), !children.isEmpty {
          queue.append(contentsOf: children)
        }
      }
    }

    guard hasFileListControl else {
      return nil
    }

    let normalizedButtons = Set(
      buttonTitles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    )

    guard !normalizedButtons.isDisjoint(with: CANCEL_BUTTON_TITLES) else {
      return nil
    }

    if !normalizedButtons.isDisjoint(with: SAVE_ACTION_BUTTON_TITLES) {
      return .save
    }
    if !normalizedButtons.isDisjoint(with: OPEN_ACTION_BUTTON_TITLES) {
      return .open
    }

    return nil
  }

  private func frameAttribute(of element: AXClient.UIElement) -> CGRect? {
    let axRect: CGRect? =
      if let (origin, size) = try? axClient.attributeValue(element: element, for: .position, .size), let origin, let size {
        CGRect(origin: origin, size: size)
      } else {
        try? axClient.attributeValue(element: element, for: .frame)
      }
    guard let axRect, let primaryHeight = screenClient.screens().first?.frame.height else { return nil }
    return CGRect(
      x: axRect.origin.x,
      y: primaryHeight - axRect.origin.y - axRect.height,
      width: axRect.width,
      height: axRect.height,
    )
  }

  private func attachedSheets(of window: AXClient.UIElement) -> [AXClient.UIElement] {
    let children = (try? axClient.attributeValue(element: window, for: axClient.children)) ?? []
    return children.filter { child in
      (try? axClient.attributeValue(element: child, for: .role)) == Role.sheet.rawValue
    }
  }

  private func emit(_ newDialog: ActiveDialog?) {
    guard newDialog != lastEmitted else { return }
    lastEmitted = newDialog

    if let newDialog {
      DIALOG_DETECTION_LOGGER.info(
        "Detected \(newDialog.kind.rawValue, privacy: .public) dialog in \(newDialog.appName, privacy: .public) (pid \(newDialog.pid))"
      )
    } else {
      DIALOG_DETECTION_LOGGER.debug("No active Open/Save dialog")
    }
    continuation?.yield(newDialog)
  }
}
