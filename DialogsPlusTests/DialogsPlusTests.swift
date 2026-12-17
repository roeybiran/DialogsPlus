import AppKit
import RBMenuBarApp
import Testing
@testable import DialogsPlus

@MainActor
struct DialogsPlusTests {
  @Test
  func `app config uses system symbol, accessibility permission, onboarding, and input source setting`() {
    let config = AppDelegate().makeRBMenuBarAppConfig()

    #expect(config.statusItemImage == .systemSymbol("folder.badge.gearshape", accessibilityDescription: "DialogsPlus"))
    #expect(config.permissions.count == 1)
    #expect(config.licensing == nil)
    #expect(config.analyticsAppID == nil)
    #expect(config.onboarding != nil)
    #expect(config.showsInputSourceSetting == true)
    #expect(config.showsPreferredScreenSetting == false)
    #expect(config.helpURL == config.websiteURL)
    #expect(config.menuItems.map(\.title) == ["Next Tab", "Previous Tab"])
    #expect(config.menuItems[0].keyEquivalent == "\t")
    #expect(config.menuItems[0].keyEquivalentModifierMask == [.control])
    #expect(config.menuItems[1].keyEquivalentModifierMask == [.control, .shift])
  }
}
