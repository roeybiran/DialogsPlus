import HotKeyRecorder
import RBKit
import SwiftUI

struct GeneralSettingsView: View {
  var body: some View {
    Section {
      HotKeyRecorderView(configuration: HotKeyConfiguration(id: .TOGGLE_PALETTE, title: "Keyboard shortcut"))
    }
  }
}
