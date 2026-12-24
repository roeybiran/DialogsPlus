import HotKeyRecorder
import RBKit
import SwiftUI

struct OnboardingView: View {
  var body: some View {
    HotKeyRecorderView(configuration: HotKeyConfiguration(id: .TOGGLE_PALETTE, title: "Keyboard shortcut:"))
  }
}
