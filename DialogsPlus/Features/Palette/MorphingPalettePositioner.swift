import CoreGraphics

nonisolated enum MorphingPalettePositioner {
  static let buttonSize = CGSize.triggerButtonSize

  static func buttonFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    size: CGSize = buttonSize,
  ) -> CGRect {
    let rawX = dialogRect.maxX - .triggerButtonRightInset - size.width
    let rawY = dialogRect.maxY - .triggerButtonTopInset - size.height

    let x = min(
      max(rawX, visibleFrame.minX + .triggerButtonScreenPadding),
      visibleFrame.maxX - size.width - .triggerButtonScreenPadding,
    )
    let y = min(
      max(rawY, visibleFrame.minY + .triggerButtonScreenPadding),
      visibleFrame.maxY - size.height - .triggerButtonScreenPadding,
    )

    return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)
  }

  static func expandedFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    preferredSize: CGSize = FolderPaletteContentView.preferredSize,
  ) -> CGRect {
    let maxDialogWidth = max(.paletteMinWidth, dialogRect.width - .paletteDialogHorizontalInset)
    let maxDialogHeight = max(.paletteMinHeight, dialogRect.height - .paletteDialogVerticalInset)
    let width = min(preferredSize.width, maxDialogWidth, visibleFrame.width - .paletteScreenPadding * 2)
    let height = max(
      .paletteMinHeight,
      min(preferredSize.height, maxDialogHeight, visibleFrame.height - .paletteScreenPadding * 2),
    )

    let rawX = dialogRect.midX - width / 2
    let rawY = dialogRect.maxY - .paletteToolbarOffset - height

    let x = min(
      max(rawX, visibleFrame.minX + .paletteScreenPadding),
      visibleFrame.maxX - width - .paletteScreenPadding,
    )
    let y = min(
      max(rawY, visibleFrame.minY + .paletteScreenPadding),
      visibleFrame.maxY - height - .paletteScreenPadding,
    )

    return CGRect(x: round(x), y: round(y), width: round(width), height: round(height))
  }
}
