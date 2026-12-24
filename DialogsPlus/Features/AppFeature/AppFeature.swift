import ComposableArchitecture
import Core
import Foundation
import RBKit

@Reducer
struct AppFeature {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    var activeDialog: ActiveDialog?
    var finderWindows = [FolderSearchResult]()
    var floatingButtonDialogFrame: CGRect?
    var isAccessibilityGranted = false
    var isHotkeyActive = false
    var isLoadingFinderWindows = false
    var palette: FolderPaletteFeature.State?
    var recentFolders = [FolderSearchResult]()
  }

  enum Action {
    case coreSnapshotReceived(CoreSnapshot)
    case didFinishLaunching
    case didTerminate
    case floatingButtonPositionCoalesced(CGRect?)
    case floatingButtonTapped
    case hotkeyTriggered
    case palette(FolderPaletteFeature.Action)
    case paletteResignedKey
    case permissionGranted
  }

  static let buttonPositionCoalesceInterval = Duration.buttonPositionCoalesceInterval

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
          setHotKeyEnabled(shouldArm),
          syncFloatingButton(
            state: &state,
            previousDialog: previousDialog,
            newDialog: snapshot.activeDialog,
          ),
        )

      case .didFinishLaunching:
        state.isAccessibilityGranted = axClient.isProcessTrusted()
        let hotKeySetupEffect = Effect<Action>.run { [hotKeyManagerClient] _ in
          await hotKeyManagerClient.registerDefaults(defaults: [
            .TOGGLE_PALETTE: .defaultTogglePalette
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
            for await _ in continuousClock.timer(interval: .accessibilityPermissionPollInterval) {
              if axClient.isProcessTrusted() {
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
          .cancel(id: CancelID.hotkey),
          .cancel(id: CancelID.inputSourceService),
          .cancel(id: CancelID.permissionPoll),
        )

      case .floatingButtonPositionCoalesced(let frame):
        guard state.activeDialog != nil else { return .none }
        state.floatingButtonDialogFrame = frame
        return .none

      case .floatingButtonTapped:
        return togglePalette(state: &state)

      case .hotkeyTriggered:
        return togglePalette(state: &state)

      case .palette(.delegate(.dismissed(let reactivateTarget))):
        let pid = state.palette?.dialog.pid
        state.palette = nil
        let isEnabled = state.activeDialog != nil
        return .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
          await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          await inputSourceServiceClient.restorePreviousSource()
          if reactivateTarget, let pid {
            await coreServiceClient.performCommand(command: .reactivateApp(pid: pid))
          }
        }

      case .palette(.delegate(.selectedFolder(let dialog, let path))):
        state.palette = nil
        let isEnabled = state.activeDialog != nil
        return .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
          await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          await inputSourceServiceClient.restorePreviousSource()
          await coreServiceClient.performCommand(command: .navigate(dialog: dialog, path: path))
        }

      case .palette:
        return .none

      case .paletteResignedKey:
        guard state.palette != nil else { return .none }
        state.palette = nil
        let isEnabled = state.activeDialog != nil
        return .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
          await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
          await coreServiceClient.performCommand(command: .cancelSearch)
          await inputSourceServiceClient.restorePreviousSource()
        }

      case .permissionGranted:
        guard !state.isAccessibilityGranted else { return .none }
        state.isAccessibilityGranted = true
        return .merge(
          .cancel(id: CancelID.permissionPoll),
          startServices(state: &state),
        )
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
    case hotkey
    case inputSourceService
    case permissionPoll
  }

  @Dependency(\.axClient) private var axClient
  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.coreServiceClient) private var coreServiceClient
  @Dependency(\.hotKeyManagerClient) private var hotKeyManagerClient
  @Dependency(\.inputSourceServiceClient) private var inputSourceServiceClient

  private func setHotKeyEnabled(_ isEnabled: Bool) -> Effect<Action> {
    .run { [hotKeyManagerClient] _ in
      await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
    }
  }

  private func togglePalette(state: inout State) -> Effect<Action> {
    if let openDialog = state.palette?.dialog {
      state.palette = nil
      let isEnabled = state.activeDialog != nil
      return .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
        await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: isEnabled)
        await inputSourceServiceClient.restorePreviousSource()
        await coreServiceClient.performCommand(command: .reactivateApp(pid: openDialog.pid))
      }
    }

    guard let dialog = state.activeDialog else {
      return .none
    }
    if state.floatingButtonDialogFrame == nil {
      state.floatingButtonDialogFrame = dialog.frame
    }
    state.palette = FolderPaletteFeature.State(
      dialog: dialog,
      recentFolders: state.recentFolders,
      finderWindows: state.finderWindows,
      isLoadingFinderWindows: state.isLoadingFinderWindows,
    )
    return .run { [coreServiceClient, hotKeyManagerClient, inputSourceServiceClient] _ in
      await hotKeyManagerClient.setIsEnabled(id: .TOGGLE_PALETTE, isEnabled: true)
      await inputSourceServiceClient.activatePreferredSource()
      await coreServiceClient.performCommand(command: .refresh)
    }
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
      try await continuousClock.sleep(for: Self.buttonPositionCoalesceInterval)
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
