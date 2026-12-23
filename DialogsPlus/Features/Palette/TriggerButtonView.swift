import AppKit

final class TriggerButtonView: NSView {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    self.onTap = onTap
    super.init(frame: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize))
    wantsLayer = true
    toolTip = "Go to Folder (⇧⌘G)"

    iconView.image = NSImage(resource: .dialogButton)
    iconView.setAccessibilityLabel("Go to Folder")
    iconView.translatesAutoresizingMaskIntoConstraints = false

    addSubview(iconView)

    NSLayoutConstraint.activate([
      iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil,
    )
    addTrackingArea(area)
    trackingArea = area
  }

  override func mouseEntered(with _: NSEvent) {
    layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
  }

  override func mouseExited(with _: NSEvent) {
    layer?.backgroundColor = NSColor.clear.cgColor
  }

  override func mouseDown(with _: NSEvent) {
    onTap()
  }

  // MARK: Private

  private let onTap: () -> Void
  private let iconView = NSImageView()
  private var trackingArea: NSTrackingArea?
}
