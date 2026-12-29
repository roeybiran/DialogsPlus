import HotKeyRecorder
import RBKit
import SwiftUI

struct GeneralSettingsView: View {

  // MARK: Internal

  var body: some View {
    Section {
      HotKeyRecorderView(configuration: HotKeyConfiguration(id: .TOGGLE_PALETTE, title: "Keyboard shortcut"))
      Toggle("Auto confirm dialog after selecting a path, if possible", isOn: $autoConfirmDialog)
    }
  }

  // MARK: Private

  @AppStorage(.AUTO_CONFIRM_DIALOG_KEY) private var autoConfirmDialog = false
}
