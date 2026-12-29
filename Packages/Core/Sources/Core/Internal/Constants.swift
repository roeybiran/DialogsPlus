import Foundation
import OSLog
import RBKit

let CORE_SERVICE_LOGGER = Logger(subsystem: .LOGGER_SUBSYSTEM, category: "CoreService")
let DIALOG_DETECTION_LOGGER = Logger(subsystem: .LOGGER_SUBSYSTEM, category: "DialogDetection")

let OPEN_PANEL_IDENTIFIERS: Set = ["open-panel"]
let SAVE_PANEL_IDENTIFIERS: Set = ["save-panel"]
let CANCEL_BUTTON_TITLES: Set = ["cancel"]
let SAVE_ACTION_BUTTON_TITLES: Set = ["save", "export", "replace"]
let OPEN_ACTION_BUTTON_TITLES: Set = ["open", "choose", "select", "import"]

let LOW_SIGNAL_PATH_SEGMENTS = [
  "/.",
  "/Library/",
  "/node_modules/",
  "/DerivedData/",
]

let OBSERVED_DIALOG_NOTIFICATIONS: [AXNotification] = [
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

extension String {
  static let FINDER_BOOKMARK_KEY = "file-bookmark"
  static let FINDER_BOOKMARK_NAME_KEY = "name"
  static let FINDER_BUNDLE_ID = "com.apple.finder"
  static let FINDER_PREFERENCES_FILENAME = "com.apple.finder.plist"
  static let FINDER_RECENT_FOLDERS_KEY = "FXRecentFolders"
  static let LOGGER_SUBSYSTEM = "DialogsPlus"
  static let OPEN_AND_SAVE_PANEL_PREFERENCES_FILENAME = "com.apple.appkit.xpc.openAndSavePanelService.plist"
  static let OPEN_AND_SAVE_PANEL_RECENT_PLACES_KEY = "NSOSPRecentPlaces"
  static let OPEN_AND_SAVE_PANEL_SERVICE_BUNDLE_ID = "com.apple.appkit.xpc.openAndSavePanelService"
  static let PREFERENCES_RELATIVE_PATH = "Library/Preferences"
  static let UNKNOWN_APP_NAME = "Unknown"
}

extension Duration {
  static let AX_NOTIFICATION_COALESCE_INTERVAL = Self.milliseconds(16)
  static let AX_OBSERVER_RETRY_INTERVAL = Self.milliseconds(250)
  static let AX_OBSERVER_RETRY_TIMEOUT = Self.seconds(5)
  static let NAVIGATION_CONFIRM_DELAY = Self.milliseconds(120)
  static let NAVIGATION_PASTEBOARD_DELAY = Self.milliseconds(10)
  static let NAVIGATION_PASTEBOARD_RESTORE_DELAY = Self.milliseconds(150)
  static let NAVIGATION_REACTIVATION_DELAY = Self.milliseconds(30)
}

extension TimeInterval {
  static let PREFERENCES_PATH_WATCHER_LATENCY: Self = 0.5
}

extension Int {
  static let MAX_DIALOG_INSPECTION_NODES = 120
  static let MAX_FALLBACK_DIALOG_WINDOWS = 3
  static let SPOTLIGHT_LOW_SIGNAL_PATH_PENALTY = 10
  static let SPOTLIGHT_MAX_EXTRACTED_ITEMS = 250
  static let SPOTLIGHT_RECENT_CUTOFF_DAYS = -30
  static let SPOTLIGHT_RESULT_LIMIT = 20
}
