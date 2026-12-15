import AppKit
@preconcurrency import ApplicationServices
import Dependencies
import DependenciesMacros
import OSLog
import RBKit

// MARK: - ActiveDialog

struct ActiveDialog: Equatable, Sendable {
  let pid: pid_t
  let appName: String
  let kind: DialogKind
  let frame: CGRect?
}

// MARK: - DialogDetectionClient

@DependencyClient
nonisolated struct DialogDetectionClient: Sendable {
  var activeDialogs: @MainActor @Sendable () -> AsyncStream<ActiveDialog?> = { .init { $0.finish() } }
  var refresh: @MainActor @Sendable () -> ActiveDialog? = { nil }
}

// MARK: DependencyKey

nonisolated extension DialogDetectionClient: DependencyKey {
  static var liveValue: Self {
    Self(
      activeDialogs: { LiveDialogDetector.shared.stream() },
      refresh: { LiveDialogDetector.shared.refresh() },
    )
  }

  static var testValue: Self {
    Self()
  }
}

nonisolated extension DependencyValues {
  var dialogDetectionClient: DialogDetectionClient {
    get { self[DialogDetectionClient.self] }
    set { self[DialogDetectionClient.self] = newValue }
  }
}

// MARK: - LiveDialogDetector

private final class LiveDialogDetector {

  // MARK: Internal

  static let shared = LiveDialogDetector()

  func stream() -> AsyncStream<ActiveDialog?> {
    AsyncStream { continuation in
      self.continuation = continuation
      let watcherTask = Task { [weak self] in
        guard let self else { return }
        @Dependency(\.appWatcherClient) var appWatcherClient
        @Dependency(\.nsWorkspaceClient) var nsWorkspaceClient

        handleActivatedApp(nsWorkspaceClient.frontmostApplication())

        for await event in appWatcherClient.events() {
          switch event {
          case .activated(let app):
            handleActivatedApp(app)

          case .hidden(let app), .terminated(let app):
            if observedApp?.processIdentifier == app.processIdentifier {
              handleActivatedApp(nil)
            }

          default:
            break
          }
        }
      }

      continuation.onTermination = { [weak self] _ in
        watcherTask.cancel()
        Task { @MainActor in
          self?.axTask?.cancel()
          self?.axTask = nil
          self?.observedApp = nil
          self?.continuation = nil
        }
      }
    }
  }

  @discardableResult
  func refresh() -> ActiveDialog? {
    guard let app = observedApp, !app.isTerminated else {
      emit(nil)
      return nil
    }
    let detected = detectDialog(in: app)
    emit(detected)
    return detected
  }

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "DialogDetection")

  private static let observedNotifications: [AXNotification] = [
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

  private let axClient = AXClientLive()
  private lazy var axObserverManager = AXObserverManager(
    client: axClient,
    runLoopClient: CFRunLoopClientLive.Main(),
  )

  private var observedApp: NSRunningApplication?
  private var lastEmitted: ActiveDialog?
  private var axTask: Task<Void, Never>?
  private var continuation: AsyncStream<ActiveDialog?>.Continuation?

  private func handleActivatedApp(_ app: NSRunningApplication?) {
    guard let app else {
      axTask?.cancel()
      axTask = nil
      observedApp = nil
      emit(nil)
      return
    }

    // Ignore our own app activating (e.g., when our search palette opens) so we keep
    // tracking the target app and its dialog.
    @Dependency(\.nsRunningApplicationClient) var nsRunningApplicationClient
    if app.processIdentifier == nsRunningApplicationClient.current().processIdentifier {
      return
    }

    if observedApp?.processIdentifier != app.processIdentifier {
      observedApp = app
      observeAXNotifications(for: app)
    }

    refresh()
  }

  private func observeAXNotifications(for app: NSRunningApplication) {
    axTask?.cancel()
    let pid = app.processIdentifier
    let appName = app.localizedName ?? "Unknown"

    axTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await withRetryingOnAXTimeout(retryingEvery: .milliseconds(250), until: .seconds(5)) {
          try await self.axObserverManager.createObserver(process: pid)
        }
        let appElement = axClient.application(pid: pid)
        for notification in Self.observedNotifications {
          try? await axObserverManager.add(notification: notification, to: pid, element: appElement)
        }
        try await axObserverManager.observe(process: pid) { [weak self] in
          Task { @MainActor in
            self?.refresh()
          }
        }
      } catch is CancellationError {
        return
      } catch {
        Self.logger.debug("AXObserver failed for \(appName, privacy: .public): \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  private func detectDialog(in app: NSRunningApplication) -> ActiveDialog? {
    let appElement = axClient.application(pid: app.processIdentifier)
    let appName = app.localizedName ?? "Unknown"

    var candidates = [AXUIElement]()
    if let focusedWindow = AXHelpers.elementAttribute(appElement, kAXFocusedWindowAttribute) {
      candidates.append(contentsOf: attachedSheets(of: focusedWindow))
      candidates.append(focusedWindow)
    }

    if candidates.isEmpty {
      let windows = AXHelpers.elementArrayAttribute(appElement, kAXWindowsAttribute)
      for window in windows.prefix(3) {
        candidates.append(contentsOf: attachedSheets(of: window))
        candidates.append(window)
      }
    }

    for candidate in candidates {
      let snapshot = DialogClassifier.snapshot(of: candidate)
      if let kind = DialogClassifier.classify(snapshot) {
        let frame = AXHelpers.frameAttribute(candidate)
        return ActiveDialog(
          pid: app.processIdentifier,
          appName: appName,
          kind: kind,
          frame: frame,
        )
      }
    }

    return nil
  }

  private func attachedSheets(of window: AXUIElement) -> [AXUIElement] {
    AXHelpers.elementArrayAttribute(window, kAXChildrenAttribute).filter { child in
      AXHelpers.stringAttribute(child, kAXRoleAttribute) == kAXSheetRole
    }
  }

  private func emit(_ newDialog: ActiveDialog?) {
    guard newDialog != lastEmitted else { return }
    lastEmitted = newDialog

    if let newDialog {
      Self.logger.info(
        "Detected \(newDialog.kind.rawValue, privacy: .public) dialog in \(newDialog.appName, privacy: .public) (pid \(newDialog.pid))"
      )
    } else {
      Self.logger.debug("No active Open/Save dialog")
    }
    continuation?.yield(newDialog)
  }
}

extension AXObserverManager {
  fileprivate func observe(process: pid_t, onEvent: @Sendable () -> Void) async throws {
    for try await _ in notifications(for: process) {
      onEvent()
    }
  }
}
