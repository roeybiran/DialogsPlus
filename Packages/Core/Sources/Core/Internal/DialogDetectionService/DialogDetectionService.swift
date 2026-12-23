import AppKit
import Dependencies
import OSLog
import RBKit

// MARK: - DialogDetectionService

private let dialogDetectionLogger = Logger(subsystem: "DialogsPlus", category: "DialogDetection")

private let observedDialogNotifications: [AXNotification] = [
  .focusedWindowChanged,
  .mainWindowChanged,
  .windowCreated,
  .sheetCreated,
  .uiElementDestroyed,
  .moved,
  .resized,
  .windowMiniaturized,
  .windowDeminiaturized,
]

// MARK: - DialogDetectionService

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
  @Dependency(\.nsRunningApplicationClient) private var nsRunningApplicationClient
  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

  private let axClient: AXClient
  private let axObserverManager: AXObserverManager<AXClient, RunLoopClient>

  private var observedApp: ObservedApp?
  private var lastEmitted: ActiveDialog?
  private var watcherTask: Task<Void, Never>?
  private var axTask: Task<Void, Never>?
  private var continuation: AsyncStream<ActiveDialog?>.Continuation?

  private func stop() {
    watcherTask?.cancel()
    watcherTask = nil
    axTask?.cancel()
    axTask = nil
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

    let name = app.localizedName ?? "Unknown"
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
        try await withRetryingOnAXTimeout(retryingEvery: .milliseconds(250), until: .seconds(5)) {
          try await self.axObserverManager.createObserver(process: pid)
        }
        let appElement = axClient.application(pid: pid)
        for notification in observedDialogNotifications {
          try? await axObserverManager.add(notification: notification, to: pid, element: appElement)
        }
        for try await _ in await axObserverManager.notifications(for: pid) {
          if Task.isCancelled { break }
          await refresh()
        }
      } catch is CancellationError {
        return
      } catch {
        dialogDetectionLogger
          .debug("AXObserver failed for \(appName, privacy: .public): \(error.localizedDescription, privacy: .public)")
      }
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
      for window in windows.prefix(3) {
        candidates.append(contentsOf: attachedSheets(of: window))
        candidates.append(window)
      }
    }

    for candidate in candidates {
      let snapshot = DialogClassifier.snapshot(of: candidate, client: axClient)
      if let kind = DialogClassifier.classify(snapshot) {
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

  private func frameAttribute(of element: AXClient.UIElement) -> CGRect? {
    let axRect: CGRect? =
      if let (origin, size) = try? axClient.attributeValue(element: element, for: .position, .size), let origin, let size {
        CGRect(origin: origin, size: size)
      } else {
        try? axClient.attributeValue(element: element, for: .frame)
      }
    guard let axRect else { return nil }
    let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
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
      dialogDetectionLogger.info(
        "Detected \(newDialog.kind.rawValue, privacy: .public) dialog in \(newDialog.appName, privacy: .public) (pid \(newDialog.pid))"
      )
    } else {
      dialogDetectionLogger.debug("No active Open/Save dialog")
    }
    continuation?.yield(newDialog)
  }
}
