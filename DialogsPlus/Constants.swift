import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import RBKit

extension HotKey.ID {
  static let TOGGLE_PALETTE: Self = 1
}

extension HotKey {
  static let defaultTogglePalette = Self(key: .g, modifiers: [.command, .shift])
}

nonisolated extension Duration {
  static let accessibilityPermissionPollInterval = Self.seconds(1)
  static let buttonPositionCoalesceInterval = Self.seconds(1.5)
  static let searchDebounceInterval = Self.milliseconds(90)
}

nonisolated extension TimeInterval {
  static let buttonRepositionAnimationDuration: Self = 0.18
  static let paletteCollapseAnimationDuration: Self = 0.16
  static let paletteExpandAnimationDuration: Self = 0.18
  static let panelDefaultAnimationDuration: Self = 0.15
}

nonisolated extension Double {
  static let fuzzyPathRankWeight: Self = 0.5
}

nonisolated extension UInt16 {
  static let escapeKeyCode = Self(kVK_Escape)
}

nonisolated extension CGSize {
  static let palettePreferredSize = Self(width: 420, height: 330)
  static let triggerButtonSize = Self(width: 36, height: 36)
}

nonisolated extension CGRect {
  static let fallbackScreenVisibleFrame = Self(x: 0, y: 0, width: 1440, height: 900)
}

nonisolated extension CGFloat {
  static let dimmerAlpha: Self = 0.55
  static let dimmerCornerRadius: Self = 16
  static let paletteBackdropBorderAlpha: Self = 0.15
  static let paletteBackdropBorderWidth: Self = 1
  static let paletteCellHorizontalPadding: Self = 6
  static let paletteCellIconSize: Self = 16
  static let paletteCellIconSpacing: Self = 8
  static let paletteCellNameFontSize: Self = 13
  static let paletteCellPathFontSize: Self = 11
  static let paletteCellPathSpacing: Self = 12
  static let paletteCloseButtonSize: Self = 18
  static let paletteCollapsedLegacyCornerRadius: Self = 7
  static let paletteDialogHorizontalInset: Self = 40
  static let paletteDialogVerticalInset: Self = 64
  static let paletteDividerHeight: Self = 1
  static let paletteExpandedCornerRadius: Self = 12
  static let paletteHeaderHeight: Self = 42
  static let paletteInsetTableVerticalPadding: Self = 24
  static let paletteMinHeight: Self = 84
  static let paletteMinWidth: Self = 280
  static let paletteRowHeight: Self = 26
  static let paletteRowSpacing: Self = 1
  static let paletteScreenPadding: Self = 12
  static let paletteSearchFieldFontSize: Self = 14
  static let paletteSearchIconPointSize: Self = 13.5
  static let paletteSearchIconSize: Self = 16
  static let paletteSectionGroupSpacing: Self = 10
  static let paletteSectionHeaderBottomPadding: Self = 2
  static let paletteSectionHeaderFontSize: Self = 11
  static let paletteSectionHeaderHeight: Self = 22
  static let paletteToolbarOffset: Self = 48
  static let triggerButtonHoverAlpha: Self = 0.08
  static let triggerButtonIconSize: Self = 20
  static let triggerButtonRightInset: Self = 12
  static let triggerButtonScreenPadding: Self = 8
  static let triggerButtonTopInset: Self = 12
}
