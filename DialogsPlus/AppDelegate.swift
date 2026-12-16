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

    paletteController = MorphingPaletteController(store: store)

    observationToken = observe { [weak self] in
      guard let self else { return }
      paletteController?.sync(
        dialogAXFrame: store.floatingButtonDialogFrame,
        paletteStore: store.scope(state: \.palette, action: \.palette),
      )
    }

    store.send(.didFinishLaunching)
  }

  func applicationWillTerminate(_: Notification) {
    observationToken?.cancel()
    observationToken = nil
    paletteController?.hideAll()
    store.send(.didTerminate)
  }

  // MARK: Private

  private let store = Store(initialState: AppFeature.State()) {
    AppFeature()
  }

  private var paletteController: MorphingPaletteController?
  private var observationToken: ObserveToken?
}
