import AppKit
import ComposableArchitecture

final class AppDelegate: NSObject, NSApplicationDelegate {

  // MARK: Internal

  func applicationDidFinishLaunching(_: Notification) {
    NSApp.mainMenu = MainMenu.make()

    statusItemController = StatusItemController(store: store)
    paletteController = FolderPaletteController { [weak self] in
      self?.store.send(.paletteResignedKey)
    }

    observationToken = observe { [weak self] in
      guard let self else { return }
      if let paletteStore = store.scope(state: \.palette, action: \.palette) {
        if !isPalettePresented {
          isPalettePresented = true
          paletteController?.show(store: paletteStore)
        }
      } else if isPalettePresented {
        isPalettePresented = false
        paletteController?.hide()
      }
    }

    store.send(.didFinishLaunching)
  }

  func applicationWillTerminate(_: Notification) {
    observationToken?.cancel()
    observationToken = nil
    paletteController?.hide()
    store.send(.didTerminate)
  }

  // MARK: Private

  private let store = Store(initialState: AppFeature.State()) {
    AppFeature()
  }

  private var statusItemController: StatusItemController?
  private var paletteController: FolderPaletteController?
  private var observationToken: ObserveToken?
  private var isPalettePresented = false

}
