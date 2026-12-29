import AppKit
import ComposableArchitecture
import Core
import Foundation
import RBKit

@Reducer
struct AppFeature {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    @Shared(.appStorage(.AUTO_CONFIRM_DIALOG_KEY)) var autoConfirmDialog = false
    var activeDialog: ActiveDialog?
    var finderWindows = [FolderSearchResult]()
    var floatingButtonDialogFrame: CGRect?
    var isAccessibilityGranted = false
    var isHotkeyActive = false
    var isLoadingFinderWindows = false
    var palette: FolderPaletteFeature.State?
    var recentFolders = [FolderSearchResult]()
    var shouldAnimatePaletteDismissal = true

    var canTogglePalette: Bool {
      activeDialog != nil || palette != nil
    }

    var statusItemTooltip: String {
      if let dialog = activeDialog ?? palette?.dialog {
        "Active (\(dialog.appName))"
      } else {
        "No Open or Save dialog detected"
      }
    }
  }

  enum Action {
    case coreSnapshotReceived(CoreSnapshot)
    case didFinishLaunching
    case didTerminate
    case escapeDismissRecoveryElapsed
    case escapePressedWhileDialogActive
    case floatingButtonPositionCoalesced(CGRect?)
    case floatingButtonTapped
    case hotkeyTriggered
    case palette(FolderPaletteFeature.Action)
    case paletteResignedKey
    case permissionGranted
    case togglePaletteMenuItemClicked
  }

  static let BUTTON_POSITION_COALESCE_INTERVAL = Duration.BUTTON_POSITION_COALESCE_INTERVAL

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .coreSnapshotReceived(let snapshot):
        let previousDialog = state.activeDialog
        state.activeDialog = snapshot.activeDialog
        state.recentFolders = snapshot.recentFolders
        state.finderWindows = snapshot.finderWindows
        state.isLoadingFinderWindows = snapshot.isLoadingFinderWindows
        state.palette?.applySnapshot(snapshot)

        let shouldArm = state.activeDialog != nil || state.palette != nil

        return .merge(
          state.activeDialog == nil ? .cancel(id: CancelID.escapeDismissRecovery) : .none,
          setHotKeyEnabled(shouldArm),
          syncFloatingButton(
            state: &state,
            previousDialog: previousDialog,
            newDialog: snapshot.activeDialog,
          ),
          syncDialogEscapeMonitor(state: state),
        )

      case .didFinishLaunching:
        state.isAccessibilityGranted = axClient.isProcessTrusted(usePrompt: false)
        let hotKeySetupEffect = Effect<Action>.run { [hotKeyManagerClient] _ in
          await hotKeyManagerClient.registerDefaults(defaults: [
            .TOGGLE_PALETTE: .DEFAULT_TOGGLE_PALETTE
          ])
          await hotKeyManagerClient.start()
          await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: false)
        }
        let inputSourceEffect = Effect<Action>.run { [inputSourceServiceClient] _ in
          for await _ in await inputSourceServiceClient.start() { }
        }
        .cancellable(id: CancelID.inputSourceService, cancelInFlight: true)

        if state.isAccessibilityGranted {
          return .merge(
            hotKeySetupEffect,
            inputSourceEffect,
            startServices(state: &state),
          )
        }

        return .merge(
          hotKeySetupEffect,
          inputSourceEffect,
          .run { [axClient, continuousClock] send in
            for await _ in continuousClock.timer(interval: .ACCESSIBILITY_PERMISSION_POLL_INTERVAL) {
              if axClient.isProcessTrusted(usePrompt: false) {
                await send(.permissionGranted)
                return
              }
            }
          }
          .cancellable(id: CancelID.permissionPoll, cancelInFlight: true),
        )

      case .didTerminate:
        state.floatingButtonDialogFrame = nil
        state.isHotkeyActive = false
        state.palette = nil
        return .merge(
          .run { [hotKeyManagerClient] _ in
            await hotKeyManagerClient.stop()
          },
          .cancel(id: CancelID.buttonPositionCoalesce),
          .cancel(id: CancelID.coreSnapshot),
          .cancel(id: CancelID.dialogEscapeKey),
          .cancel(id: CancelID.escapeDismissRecovery),
          .cancel(id: CancelID.hotkey),
          .cancel(id: CancelID.inputSourceService),
          .cancel(id: CancelID.permissionPoll),
        )

      case .escapeDismissRecoveryElapsed:
        guard let dialog = state.activeDialog, state.palette == nil, state.floatingButtonDialogFrame == nil else {
          return .none
        }
        state.floatingButtonDialogFrame = dialog.frame
        return syncDialogEscapeMonitor(state: state)

      case .escapePressedWhileDialogActive:
        guard state.palette == nil, state.floatingButtonDialogFrame != nil else { return .none }
        state.floatingButtonDialogFrame = nil
        return .merge(
          .cancel(id: CancelID.buttonPositionCoalesce),
          .cancel(id: CancelID.dialogEscapeKey),
          .run { [continuousClock] send in
            try await continuousClock.sleep(for: .ESCAPE_DISMISS_RECOVERY_INTERVAL)
            await send(.escapeDismissRecoveryElapsed)
          }
          .cancellable(id: CancelID.escapeDismissRecovery, cancelInFlight: true),
        )

      case .floatingButtonPositionCoalesced(let frame):
        guard state.activeDialog != nil else { return .none }
        state.floatingButtonDialogFrame = frame
        return syncDialogEscapeMonitor(state: state)

      case .floatingButtonTapped:
        return togglePalette(state: &state)

      case .hotkeyTriggered:
        return togglePalette(state: &state)

      case .palette(.delegate(.dismissed(let reactivateTarget))):
        let pid = state.palette?.dialog.pid
        state.palette = nil
        state.shouldAnimatePaletteDismissal = true
        let isEnabled = state.activeDialog != nil
        return .merge(
          syncDialogEscapeMonitor(state: state),
          .run { [hotKeyManagerClient] _ in
            await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          },
          .run { [inputSourceServiceClient] _ in
            await inputSourceServiceClient.restorePreviousSource()
          },
          .run { [coreServiceClient] _ in
            if reactivateTarget, let pid {
              await coreServiceClient.performCommand(command: .reactivateApp(pid: pid))
            }
          },
        )

      case .palette(.delegate(.selectedFolder(let dialog, let path))):
        state.palette = nil
        state.shouldAnimatePaletteDismissal = false
        let isEnabled = state.activeDialog != nil
        let shouldConfirm = state.autoConfirmDialog
        return .merge(
          syncDialogEscapeMonitor(state: state),
          .run { [hotKeyManagerClient] _ in
            await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          },
          .run { [inputSourceServiceClient] _ in
            await inputSourceServiceClient.restorePreviousSource()
          },
          .run { [coreServiceClient] _ in
            await coreServiceClient.performCommand(command: .navigate(dialog: dialog, path: path, confirm: shouldConfirm))
          },
        )

      case .palette:
        return .none

      case .paletteResignedKey:
        guard state.palette != nil else { return .none }
        state.palette = nil
        state.shouldAnimatePaletteDismissal = true
        let isEnabled = state.activeDialog != nil
        return .merge(
          syncDialogEscapeMonitor(state: state),
          .run { [hotKeyManagerClient] _ in
            await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          },
          .run { [coreServiceClient] _ in
            await coreServiceClient.performCommand(command: .cancelSearch)
          },
          .run { [inputSourceServiceClient] _ in
            await inputSourceServiceClient.restorePreviousSource()
          },
        )

      case .permissionGranted:
        guard !state.isAccessibilityGranted else { return .none }
        state.isAccessibilityGranted = true
        return .merge(
          .cancel(id: CancelID.permissionPoll),
          startServices(state: &state),
        )

      case .togglePaletteMenuItemClicked:
        return togglePalette(state: &state)
      }
    }
    .ifLet(\.palette, action: \.palette) {
      FolderPaletteFeature()
    }
  }

  // MARK: Private

  private nonisolated enum CancelID: Hashable {
    case buttonPositionCoalesce
    case coreSnapshot
    case dialogEscapeKey
    case escapeDismissRecovery
    case hotkey
    case inputSourceService
    case permissionPoll
  }

  @Dependency(\.axClient) private var axClient
  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.coreServiceClient) private var coreServiceClient
  @Dependency(\.hotKeyManagerClient) private var hotKeyManagerClient
  @Dependency(\.inputSourceServiceClient) private var inputSourceServiceClient
  @Dependency(\.nsEventClient) private var nsEventClient
  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

  private func syncDialogEscapeMonitor(state: State) -> Effect<Action> {
    guard
      let dialog = state.activeDialog,
      state.palette == nil,
      state.floatingButtonDialogFrame != nil
    else {
      return .cancel(id: CancelID.dialogEscapeKey)
    }
    let dialogPID = dialog.pid
    return .run { [nsEventClient, nsWorkspaceClient] send in
      for await event in await nsEventClient.globalEvents(mask: [.keyDown]) {
        if
          case .key(let keyEvent) = event.eventType,
          keyEvent.keyCode == .ESCAPE_KEY_CODE,
          nsWorkspaceClient.frontmostApplication()?.processIdentifier == dialogPID
        {
          await send(.escapePressedWhileDialogActive)
          return
        }
      }
    }
    .cancellable(id: CancelID.dialogEscapeKey, cancelInFlight: true)
  }

  private func setHotKeyEnabled(_ isEnabled: Bool) -> Effect<Action> {
    .run { [hotKeyManagerClient] _ in
      await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
    }
  }

  private func togglePalette(state: inout State) -> Effect<Action> {
    if let openDialog = state.palette?.dialog {
      state.palette = nil
      state.shouldAnimatePaletteDismissal = true
      let isEnabled = state.activeDialog != nil
      return .merge(
        syncDialogEscapeMonitor(state: state),
        .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
          await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          await inputSourceServiceClient.restorePreviousSource()
          await coreServiceClient.performCommand(command: .reactivateApp(pid: openDialog.pid))
        },
      )
    }

    guard let dialog = state.activeDialog else {
      return .none
    }
    if state.floatingButtonDialogFrame == nil {
      state.floatingButtonDialogFrame = dialog.frame
    }
    state.shouldAnimatePaletteDismissal = true
    state.palette = FolderPaletteFeature.State(
      dialog: dialog,
      recentFolders: state.recentFolders,
      finderWindows: state.finderWindows,
      isLoadingFinderWindows: state.isLoadingFinderWindows,
    )
    return .merge(
      .cancel(id: CancelID.dialogEscapeKey),
      .cancel(id: CancelID.escapeDismissRecovery),
      .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
        await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: true)
        await inputSourceServiceClient.activatePreferredSource()
        await coreServiceClient.performCommand(command: .refresh)
      },
    )
  }

  private func syncFloatingButton(
    state: inout State,
    previousDialog: ActiveDialog?,
    newDialog: ActiveDialog?,
  ) -> Effect<Action> {
    guard let newDialog else {
      state.floatingButtonDialogFrame = nil
      return .cancel(id: CancelID.buttonPositionCoalesce)
    }

    let isNewDialog = previousDialog?.pid != newDialog.pid || state.floatingButtonDialogFrame == nil
    if isNewDialog {
      state.floatingButtonDialogFrame = newDialog.frame
      return .cancel(id: CancelID.buttonPositionCoalesce)
    }

    guard newDialog.frame != state.floatingButtonDialogFrame else {
      return .cancel(id: CancelID.buttonPositionCoalesce)
    }

    let targetFrame = newDialog.frame
    return .run { [continuousClock] send in
      try await continuousClock.sleep(for: Self.BUTTON_POSITION_COALESCE_INTERVAL)
      await send(.floatingButtonPositionCoalesced(targetFrame))
    }
    .cancellable(id: CancelID.buttonPositionCoalesce, cancelInFlight: true)
  }

  private func startServices(state: inout State) -> Effect<Action> {
    state.isHotkeyActive = true
    return .merge(
      .run { [coreServiceClient] send in
        for await snapshot in await coreServiceClient.start() {
          await send(.coreSnapshotReceived(snapshot))
        }
      }
      .cancellable(id: CancelID.coreSnapshot, cancelInFlight: true),
      .run { [hotKeyManagerClient] send in
        for await event in await hotKeyManagerClient.presses(id: .TOGGLE_PALETTE) where event == .keyDown {
          await send(.hotkeyTriggered)
        }
      }
      .cancellable(id: CancelID.hotkey, cancelInFlight: true),
    )
  }
}
