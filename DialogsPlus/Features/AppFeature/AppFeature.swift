import ComposableArchitecture
import Foundation

@Reducer
struct AppFeature {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    var activeDialog: ActiveDialog?
    var isAccessibilityGranted = false
    var isHotkeyActive = false
    var palette: FolderPalette.State?
  }

  enum Action {
    case activeDialogChanged(ActiveDialog?)
    case didFinishLaunching
    case didTerminate
    case grantAccessibilityButtonTapped
    case hotkeyTriggered
    case palette(FolderPalette.Action)
    case paletteResignedKey
    case permissionGranted
  }

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .activeDialogChanged(let dialog):
        state.activeDialog = dialog
        let shouldArm = state.activeDialog != nil || state.palette != nil
        return .run { [hotkeyClient] _ in
          hotkeyClient.setArmed(shouldArm)
        }

      case .didFinishLaunching:
        state.isAccessibilityGranted = accessibilityPermissionClient.isGranted()
        if state.isAccessibilityGranted {
          return startServices(state: &state)
        }

        return .merge(
          .run { [accessibilityPermissionClient] _ in
            accessibilityPermissionClient.request()
          },
          .run { [accessibilityPermissionClient, clock] send in
            for await _ in clock.timer(interval: .seconds(1)) {
              if accessibilityPermissionClient.isGranted() {
                await send(.permissionGranted)
                return
              }
            }
          }
          .cancellable(id: CancelID.permissionPoll, cancelInFlight: true),
        )

      case .didTerminate:
        state.isHotkeyActive = false
        state.palette = nil
        return .merge(
          .cancel(id: CancelID.permissionPoll),
          .cancel(id: CancelID.dialogDetection),
          .cancel(id: CancelID.hotkey),
        )

      case .grantAccessibilityButtonTapped:
        return .run { [accessibilityPermissionClient] _ in
          accessibilityPermissionClient.request()
          accessibilityPermissionClient.openSystemSettings()
        }

      case .hotkeyTriggered:
        if let openDialog = state.palette?.dialog {
          state.palette = nil
          let shouldArm = state.activeDialog != nil
          return .run { [dialogNavigationClient, hotkeyClient] _ in
            hotkeyClient.setArmed(shouldArm)
            await dialogNavigationClient.reactivateApp(openDialog.pid)
          }
        }

        guard let dialog = state.activeDialog ?? dialogDetectionClient.refresh() else {
          return .none
        }
        state.activeDialog = dialog
        state.palette = FolderPalette.State(dialog: dialog)
        return .run { [hotkeyClient] _ in
          hotkeyClient.setArmed(true)
        }

      case .palette(.delegate(.dismissed(let reactivateTarget))):
        let pid = state.palette?.dialog.pid
        state.palette = nil
        let shouldArm = state.activeDialog != nil
        return .run { [dialogNavigationClient, hotkeyClient] _ in
          hotkeyClient.setArmed(shouldArm)
          if reactivateTarget, let pid {
            await dialogNavigationClient.reactivateApp(pid)
          }
        }

      case .palette(.delegate(.selectedFolder(let dialog, let path))):
        state.palette = nil
        let shouldArm = state.activeDialog != nil
        return .run { [dialogNavigationClient, hotkeyClient] _ in
          hotkeyClient.setArmed(shouldArm)
          await dialogNavigationClient.navigate(dialog, path)
        }

      case .palette:
        return .none

      case .paletteResignedKey:
        guard state.palette != nil else { return .none }
        state.palette = nil
        let shouldArm = state.activeDialog != nil
        return .run { [hotkeyClient] _ in
          hotkeyClient.setArmed(shouldArm)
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
    case dialogDetection
    case hotkey
    case permissionPoll
  }

  @Dependency(\.accessibilityPermissionClient) private var accessibilityPermissionClient
  @Dependency(\.continuousClock) private var clock
  @Dependency(\.dialogDetectionClient) private var dialogDetectionClient
  @Dependency(\.dialogNavigationClient) private var dialogNavigationClient
  @Dependency(\.hotkeyClient) private var hotkeyClient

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
