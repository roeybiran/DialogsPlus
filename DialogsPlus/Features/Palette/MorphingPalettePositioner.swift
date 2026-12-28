import CoreGraphics

nonisolated enum MorphingPalettePositioner {
  static let buttonSize = CGSize.TRIGGER_BUTTON_SIZE

  static func buttonFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    size: CGSize = buttonSize,
  ) -> CGRect {
    let rawX = dialogRect.maxX - .TRIGGER_BUTTON_RIGHT_INSET - size.width
    let rawY = dialogRect.maxY - .TRIGGER_BUTTON_TOP_INSET - size.height

    let x = min(
      max(rawX, visibleFrame.minX + .TRIGGER_BUTTON_SCREEN_PADDING),
      visibleFrame.maxX - size.width - .TRIGGER_BUTTON_SCREEN_PADDING,
    )
    let y = min(
      max(rawY, visibleFrame.minY + .TRIGGER_BUTTON_SCREEN_PADDING),
      visibleFrame.maxY - size.height - .TRIGGER_BUTTON_SCREEN_PADDING,
    )

    return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)
  }

  static func expandedFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    preferredSize: CGSize = FolderPaletteContentView.preferredSize,
  ) -> CGRect {
    let maxDialogWidth = max(.PALETTE_MIN_WIDTH, dialogRect.width - .PALETTE_DIALOG_HORIZONTAL_INSET)
    let maxDialogHeight = max(.PALETTE_MIN_HEIGHT, dialogRect.height - .PALETTE_DIALOG_VERTICAL_INSET)
    let width = min(preferredSize.width, maxDialogWidth, visibleFrame.width - .PALETTE_SCREEN_PADDING * 2)
    let height = max(
      .PALETTE_MIN_HEIGHT,
      min(preferredSize.height, maxDialogHeight, visibleFrame.height - .PALETTE_SCREEN_PADDING * 2),
    )

    let rawX = dialogRect.midX - width / 2
    let rawY = dialogRect.maxY - .PALETTE_TOOLBAR_OFFSET - height

    let x = min(
      max(rawX, visibleFrame.minX + .PALETTE_SCREEN_PADDING),
      visibleFrame.maxX - width - .PALETTE_SCREEN_PADDING,
    )
    let y = min(
      max(rawY, visibleFrame.minY + .PALETTE_SCREEN_PADDING),
      visibleFrame.maxY - height - .PALETTE_SCREEN_PADDING,
    )

    return CGRect(x: round(x), y: round(y), width: round(width), height: round(height))
  }
}
