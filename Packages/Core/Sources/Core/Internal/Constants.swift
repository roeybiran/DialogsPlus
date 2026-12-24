import Foundation
import OSLog
import RBKit

let dialogDetectionLogger = Logger(subsystem: "DialogsPlus", category: "DialogDetection")

let openPanelIdentifiers: Set = ["open-panel"]
let savePanelIdentifiers: Set = ["save-panel"]
let cancelButtonTitles: Set = ["cancel"]
let saveActionButtonTitles: Set = ["save", "export", "replace"]
let openActionButtonTitles: Set = ["open", "choose", "select", "import"]

let observedDialogNotifications: [AXNotification] = [
  .focusedWindowChanged,
  .mainWindowChanged,
  .windowCreated,
  .sheetCreated,
  .uiElementDestroyed,
  .moved,
  .resized,
  .windowMiniaturized,
  .windowDeminiaturized,
]

extension Duration {
  static let axNotificationCoalesceInterval = Self.milliseconds(16)
  static let axObserverRetryInterval = Self.milliseconds(250)
  static let axObserverRetryTimeout = Self.seconds(5)
  static let navigationPasteboardDelay = Self.milliseconds(25)
  static let navigationPasteboardRestoreDelay = Self.milliseconds(150)
  static let navigationReactivationDelay = Self.milliseconds(70)
}

extension TimeInterval {
  static let preferencesPathWatcherLatency: Self = 0.5
}

extension Int {
  static let maxDialogInspectionNodes = 120
  static let maxFallbackDialogWindows = 3
  static let spotlightLowSignalPathPenalty = 10
  static let spotlightMaxExtractedItems = 250
  static let spotlightRecentCutoffDays = -30
  static let spotlightResultLimit = 20
}
