import AppKit
import ComposableArchitecture
import Foundation
import PermissionsKit
import RBMenuBarApp
import SwiftUI

final class AppDelegate: RBMenuBarAppDelegate<GeneralSettingsView, OnboardingView> {

  // MARK: Internal

  override func makeRBMenuBarAppConfig() -> RBMenuBarAppConfig<GeneralSettingsView, OnboardingView> {
    let websiteURL = URL(string: "https://github.com/roeybiran/DialogsPlus")!
    return RBMenuBarAppConfig(
      statusItemImage: .named("StatusItem"),
      permissions: [
        .accessibility(reason: "Detect and navigate Open and Save dialogs in other apps.")
      ],
      menuItems: makeGeneralMenuItems(),
      websiteURL: websiteURL,
      helpURL: websiteURL,
      acknowledgements: [
        Acknowledgement(name: "Sparkle", url: URL(string: "https://github.com/sparkle-project/Sparkle")!),
        Acknowledgement(
          name: "The Composable Architecture",
          url: URL(string: "https://github.com/pointfreeco/swift-composable-architecture")!,
        ),
      ],
      onboarding: RBMenuBarAppConfig.Onboarding(customView: OnboardingView()),
      leadingGeneralSettingsView: GeneralSettingsView(),
      showsPreferredScreenSetting: false,
      showsInputSourceSetting: true,
    )
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)

    paletteController = MorphingPaletteController(store: store, generalMenuButton: generalMenuButton)

    observationToken = observe { [weak self] in
      guard let self else { return }
      paletteController?.sync(
        dialogFrame: store.floatingButtonDialogFrame,
        paletteStore: store.scope(state: \.palette, action: \.palette),
      )
    }

    store.send(.didFinishLaunching)
  }

  @objc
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

  private func makeGeneralMenuItems() -> [NSMenuItem] {
    let nextTab = NSMenuItem(
      title: "Next Tab",
      action: #selector(FolderPaletteContentView.selectNextScope(_:)),
      keyEquivalent: "\t",
    )
    nextTab.keyEquivalentModifierMask = [.control]
    nextTab.allowsKeyEquivalentWhenHidden = true

    let previousTab = NSMenuItem(
      title: "Previous Tab",
      action: #selector(FolderPaletteContentView.selectPreviousScope(_:)),
      keyEquivalent: String(UnicodeScalar(NSBackTabCharacter)!),
    )
    previousTab.keyEquivalentModifierMask = [.control, .shift]
    previousTab.allowsKeyEquivalentWhenHidden = true

    return [nextTab, previousTab]
  }
}
