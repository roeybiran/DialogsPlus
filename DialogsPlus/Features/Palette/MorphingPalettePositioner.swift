import CoreGraphics

nonisolated enum MorphingPalettePositioner {
  static let buttonSize = CGSize(width: 26, height: 26)

  static func buttonFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    size: CGSize = buttonSize,
  ) -> CGRect {
    let rightInset: CGFloat = 12
    let topInset: CGFloat = 12
    let screenPadding: CGFloat = 8

    let rawX = dialogRect.maxX - rightInset - size.width
    let rawY = dialogRect.maxY - topInset - size.height

    let x = min(max(rawX, visibleFrame.minX + screenPadding), visibleFrame.maxX - size.width - screenPadding)
    let y = min(max(rawY, visibleFrame.minY + screenPadding), visibleFrame.maxY - size.height - screenPadding)

    return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)
  }

  static func expandedFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    preferredSize: CGSize = FolderPaletteContentView.preferredSize,
  ) -> CGRect {
    let screenPadding: CGFloat = 12
    let toolbarOffset: CGFloat = 48

    let maxDialogWidth = max(280, dialogRect.width - 40)
    let maxDialogHeight = max(220, dialogRect.height - 64)
    let width = min(preferredSize.width, maxDialogWidth, visibleFrame.width - screenPadding * 2)
    let height = min(preferredSize.height, maxDialogHeight, visibleFrame.height - screenPadding * 2)

    let rawX = dialogRect.midX - width / 2
    let rawY = dialogRect.maxY - toolbarOffset - height

    let x = min(max(rawX, visibleFrame.minX + screenPadding), visibleFrame.maxX - width - screenPadding)
    let y = min(max(rawY, visibleFrame.minY + screenPadding), visibleFrame.maxY - height - screenPadding)

    return CGRect(x: round(x), y: round(y), width: round(width), height: round(height))
  }
}
