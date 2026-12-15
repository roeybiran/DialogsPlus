import AppKit
import ComposableArchitecture
import Foundation
import PermissionsKit
import RBMenuBarApp
import SwiftUI

final class AppDelegate: RBMenuBarAppDelegate<EmptyView, EmptyView> {

  // MARK: Internal

  override func makeRBMenuBarAppConfig() -> RBMenuBarAppConfig<EmptyView, EmptyView> {
    let websiteURL = URL(string: "https://github.com/roeybiran/DialogsPlus")!
    return RBMenuBarAppConfig(
      statusItemImage: .systemSymbol("folder.badge.gearshape", accessibilityDescription: "DialogsPlus"),
      permissions: [
        .accessibility(reason: "Detect and navigate Open and Save dialogs in other apps.")
      ],
      websiteURL: websiteURL,
      helpURL: websiteURL,
      onboarding: .init(),
      showsPreferredScreenSetting: false,
      showsInputSourceSetting: true,
    )
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)

    floatingButtonController = FloatingButtonController { [weak self] in
      self?.store.send(.floatingButtonTapped)
    }
    paletteController = FolderPaletteController { [weak self] in
      self?.store.send(.paletteResignedKey)
    }

    observationToken = observe { [weak self] in
      guard let self else { return }

      floatingButtonController?.update(dialogAXFrame: store.floatingButtonDialogFrame)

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
    floatingButtonController?.hide()
    paletteController?.hide()
    store.send(.didTerminate)
  }

  // MARK: Private

  private let store = Store(initialState: AppFeature.State()) {
    AppFeature()
  }

  private var floatingButtonController: FloatingButtonController?
  private var paletteController: FolderPaletteController?
  private var observationToken: ObserveToken?
  private var isPalettePresented = false
}
