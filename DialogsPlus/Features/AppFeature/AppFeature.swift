import ComposableArchitecture
import Foundation
import RBKit

@Reducer
struct AppFeature {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    var activeDialog: ActiveDialog?
    var floatingButtonDialogFrame: CGRect?
    var isAccessibilityGranted = false
    var isHotkeyActive = false
    var palette: FolderPalette.State?
  }

  enum Action {
    case activeDialogChanged(ActiveDialog?)
    case didFinishLaunching
    case didTerminate
    case floatingButtonPositionCoalesced(CGRect?)
    case floatingButtonTapped
    case grantAccessibilityButtonTapped
    case hotkeyTriggered
    case palette(FolderPalette.Action)
    case paletteResignedKey
    case permissionGranted
  }

  static let buttonPositionCoalesceInterval = Duration.seconds(1.5)

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .activeDialogChanged(let dialog):
        let previousDialog = state.activeDialog
        state.activeDialog = dialog
        let shouldArm = state.activeDialog != nil || state.palette != nil
        let armEffect = Effect<Action>.run { [hotkeyClient] _ in
          hotkeyClient.setArmed(isArmed: shouldArm)
        }

        let buttonEffect = syncFloatingButton(
          state: &state,
          previousDialog: previousDialog,
          newDialog: dialog,
        )
        return .merge(armEffect, buttonEffect)

      case .didFinishLaunching:
        state.isAccessibilityGranted = accessibilityPermissionClient.isGranted()
        let inputSourceEffect = Effect<Action>.run { [inputSourceServiceClient] _ in
          for await _ in await inputSourceServiceClient.start() { }
        }
        .cancellable(id: CancelID.inputSourceService, cancelInFlight: true)

        if state.isAccessibilityGranted {
          return .merge(
            inputSourceEffect,
            startServices(state: &state),
          )
        }

        return .merge(
          inputSourceEffect,
          .run { [accessibilityPermissionClient] _ in
            accessibilityPermissionClient.request()
          },
          .run { [accessibilityPermissionClient, continuousClock] send in
            for await _ in continuousClock.timer(interval: .seconds(1)) {
              if accessibilityPermissionClient.isGranted() {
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
          .cancel(id: CancelID.buttonPositionCoalesce),
          .cancel(id: CancelID.inputSourceService),
          .cancel(id: CancelID.permissionPoll),
          .cancel(id: CancelID.dialogDetection),
          .cancel(id: CancelID.hotkey),
        )

      case .floatingButtonPositionCoalesced(let frame):
        guard state.activeDialog != nil else { return .none }
        state.floatingButtonDialogFrame = frame
        return .none

      case .floatingButtonTapped:
        return togglePalette(state: &state)

      case .grantAccessibilityButtonTapped:
        return .run { [accessibilityPermissionClient] _ in
          accessibilityPermissionClient.request()
          accessibilityPermissionClient.openSystemSettings()
        }

      case .hotkeyTriggered:
        return togglePalette(state: &state)

      case .palette(.delegate(.dismissed(let reactivateTarget))):
        let pid = state.palette?.dialog.pid
        state.palette = nil
        let shouldArm = state.activeDialog != nil
        return .run { [dialogNavigationClient, hotkeyClient, inputSourceServiceClient] _ in
          hotkeyClient.setArmed(isArmed: shouldArm)
          await inputSourceServiceClient.restorePreviousSource()
          if reactivateTarget, let pid {
            await dialogNavigationClient.reactivateApp(pid: pid)
          }
        }

      case .palette(.delegate(.selectedFolder(let dialog, let path))):
        state.palette = nil
        let shouldArm = state.activeDialog != nil
        return .run { [dialogNavigationClient, hotkeyClient, inputSourceServiceClient] _ in
          hotkeyClient.setArmed(isArmed: shouldArm)
          await inputSourceServiceClient.restorePreviousSource()
          await dialogNavigationClient.navigate(dialog: dialog, path: path)
        }

      case .palette:
        return .none

      case .paletteResignedKey:
        guard state.palette != nil else { return .none }
        state.palette = nil
        let shouldArm = state.activeDialog != nil
        return .run { [hotkeyClient, inputSourceServiceClient] _ in
          hotkeyClient.setArmed(isArmed: shouldArm)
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
      FolderPalette()
    }
  }

  // MARK: Private

  private nonisolated enum CancelID: Hashable {
    case buttonPositionCoalesce
    case dialogDetection
    case hotkey
    case inputSourceService
    case permissionPoll
  }

  @Dependency(\.accessibilityPermissionClient) private var accessibilityPermissionClient
  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.dialogDetectionClient) private var dialogDetectionClient
  @Dependency(\.dialogNavigationClient) private var dialogNavigationClient
  @Dependency(\.hotkeyClient) private var hotkeyClient
  @Dependency(\.inputSourceServiceClient) private var inputSourceServiceClient

  private func togglePalette(state: inout State) -> Effect<Action> {
    if let openDialog = state.palette?.dialog {
      state.palette = nil
      let shouldArm = state.activeDialog != nil
      return .run { [dialogNavigationClient, hotkeyClient, inputSourceServiceClient] _ in
        hotkeyClient.setArmed(isArmed: shouldArm)
        await inputSourceServiceClient.restorePreviousSource()
        await dialogNavigationClient.reactivateApp(pid: openDialog.pid)
      }
    }

    guard let dialog = state.activeDialog ?? dialogDetectionClient.refresh() else {
      return .none
    }
    state.activeDialog = dialog
    if state.floatingButtonDialogFrame == nil {
      state.floatingButtonDialogFrame = dialog.frame
    }
    state.palette = FolderPalette.State(dialog: dialog)
    return .run { [hotkeyClient, inputSourceServiceClient] _ in
      hotkeyClient.setArmed(isArmed: true)
      await inputSourceServiceClient.activatePreferredSource()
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
      .run { [dialogDetectionClient] send in
        for await dialog in await dialogDetectionClient.activeDialogs() {
          await send(.activeDialogChanged(dialog))
        }
      }
      .cancellable(id: CancelID.dialogDetection, cancelInFlight: true),
      .run { [hotkeyClient] send in
        for await _ in hotkeyClient.events() {
          await send(.hotkeyTriggered)
        }
      }
      .cancellable(id: CancelID.hotkey, cancelInFlight: true),
    )
  }
}
