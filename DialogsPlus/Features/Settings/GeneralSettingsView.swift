import HotKeyRecorder
import RBKit
import SwiftUI

struct GeneralSettingsView: View {

  // MARK: Internal

  var body: some View {
    Section {
      HotKeyRecorderView(configuration: HotKeyConfiguration(id: .TOGGLE_PALETTE, title: "Keyboard shortcut"))
      Toggle(isOn: $autoConfirmDialog) {
        Text("Confirm dialog after selecting item")
        Text("Automatically confirm the Open or Save dialog after jumping to the selected path.")
      }
    }
  }

  // MARK: Private

  @AppStorage(.AUTO_CONFIRM_DIALOG_KEY) private var autoConfirmDialog = false
}
