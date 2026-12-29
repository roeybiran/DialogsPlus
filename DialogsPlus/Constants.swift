import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import RBKit

extension HotKey.ID {
  static let TOGGLE_PALETTE: Self = 1
}

extension HotKey {
  static let DEFAULT_TOGGLE_PALETTE = Self(key: .g, modifiers: [.command, .shift])
}

nonisolated extension Duration {
  static let ACCESSIBILITY_PERMISSION_POLL_INTERVAL = Self.seconds(1)
  static let BUTTON_POSITION_COALESCE_INTERVAL = Self.seconds(1.5)
  static let ESCAPE_DISMISS_RECOVERY_INTERVAL = Self.milliseconds(250)
  static let SEARCH_DEBOUNCE_INTERVAL = Self.milliseconds(90)
}

nonisolated extension TimeInterval {
  static let BUTTON_APPEAR_ANIMATION_DURATION: Self = 0.2
  static let BUTTON_REPOSITION_ANIMATION_DURATION: Self = 0.18
  static let PALETTE_COLLAPSE_ANIMATION_DURATION: Self = 0.16
  static let PALETTE_EXPAND_ANIMATION_DURATION: Self = 0.18
  static let PANEL_DEFAULT_ANIMATION_DURATION: Self = 0.15
}

nonisolated extension Double {
  static let FUZZY_PATH_RANK_WEIGHT: Self = 0.5
}

nonisolated extension String {
  static let AUTO_CONFIRM_DIALOG_KEY = "autoConfirmDialog"
  static let FINDER_BUNDLE_ID = "com.apple.finder"
}

nonisolated extension UInt16 {
  static let ESCAPE_KEY_CODE = Self(kVK_Escape)
}

nonisolated extension CGSize {
  static let PALETTE_PREFERRED_SIZE = Self(width: 420, height: 330)
  static let TRIGGER_BUTTON_SIZE = Self(width: 36, height: 36)
}

nonisolated extension CGRect {
  static let FALLBACK_SCREEN_VISIBLE_FRAME = Self(x: 0, y: 0, width: 1440, height: 900)
}

nonisolated extension CGFloat {
  static let DIMMER_ALPHA: Self = 0.55
  static let DIMMER_CORNER_RADIUS: Self = 16
  static let PALETTE_BACKDROP_BORDER_ALPHA: Self = 0.15
  static let PALETTE_BACKDROP_BORDER_WIDTH: Self = 1
  static let PALETTE_CELL_HORIZONTAL_PADDING: Self = 6
  static let PALETTE_CELL_ICON_SIZE: Self = 16
  static let PALETTE_CELL_ICON_SPACING: Self = 8
  static let PALETTE_CELL_NAME_FONT_SIZE: Self = 13
  static let PALETTE_CELL_PATH_FONT_SIZE: Self = 11
  static let PALETTE_CELL_PATH_SPACING: Self = 12
  static let PALETTE_CLOSE_BUTTON_SIZE: Self = 18
  static let PALETTE_COLLAPSED_LEGACY_CORNER_RADIUS: Self = 7
  static let PALETTE_DIALOG_HORIZONTAL_INSET: Self = 40
  static let PALETTE_DIALOG_VERTICAL_INSET: Self = 64
  static let PALETTE_DIVIDER_HEIGHT: Self = 1
  static let PALETTE_EXPANDED_CORNER_RADIUS: Self = 12
  static let PALETTE_HEADER_HEIGHT: Self = 42
  static let PALETTE_INSET_TABLE_VERTICAL_PADDING: Self = 24
  static let PALETTE_MIN_HEIGHT: Self = 84
  static let PALETTE_MIN_WIDTH: Self = 280
  static let PALETTE_ROW_HEIGHT: Self = 26
  static let PALETTE_ROW_SPACING: Self = 1
  static let PALETTE_SCREEN_PADDING: Self = 12
  static let PALETTE_SEARCH_FIELD_FONT_SIZE: Self = 14
  static let PALETTE_SEARCH_ICON_POINT_SIZE: Self = 13.5
  static let PALETTE_SEARCH_ICON_SIZE: Self = 16
  static let PALETTE_SECTION_GROUP_SPACING: Self = 10
  static let PALETTE_SECTION_HEADER_BOTTOM_PADDING: Self = 2
  static let PALETTE_SECTION_HEADER_FONT_SIZE: Self = 11
  static let PALETTE_SECTION_HEADER_HEIGHT: Self = 22
  static let PALETTE_SECTION_HEADER_ICON_SIZE: Self = 13
  static let PALETTE_SECTION_HEADER_ICON_SPACING: Self = 5
  static let PALETTE_TOOLBAR_OFFSET: Self = 48
  static let TRIGGER_BUTTON_APPEAR_INITIAL_SCALE: Self = 0.72
  static let TRIGGER_BUTTON_APPEAR_SPRING_DAMPING: Self = 26
  static let TRIGGER_BUTTON_APPEAR_SPRING_STIFFNESS: Self = 380
  static let TRIGGER_BUTTON_HOVER_ALPHA: Self = 0.08
  static let TRIGGER_BUTTON_ICON_SIZE: Self = 20
  static let TRIGGER_BUTTON_RIGHT_INSET: Self = 12
  static let TRIGGER_BUTTON_SCREEN_PADDING: Self = 8
  static let TRIGGER_BUTTON_TOP_INSET: Self = 12
}
