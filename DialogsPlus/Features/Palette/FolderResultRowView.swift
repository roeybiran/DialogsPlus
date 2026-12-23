import AppKit

final class FolderResultRowView: NSTableRowView {
  override func drawSelection(in _: NSRect) {
    guard selectionHighlightStyle != .none else { return }
    let insetRect = bounds.insetBy(dx: 5, dy: 0.5)
    let path = NSBezierPath(roundedRect: insetRect, xRadius: 6, yRadius: 6)
    NSColor.controlAccentColor.setFill()
    path.fill()
  }
}
