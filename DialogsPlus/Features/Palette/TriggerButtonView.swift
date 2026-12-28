import AppKit

final class TriggerButtonView: NSView {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    self.onTap = onTap
    super.init(frame: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize))
    wantsLayer = true
    toolTip = "Go to Folder"

    iconView.image = NSImage(resource: .dialogButton)
    iconView.imageScaling = .scaleProportionallyUpOrDown
    iconView.setAccessibilityLabel("Go to Folder")
    iconView.translatesAutoresizingMaskIntoConstraints = false

    if #available(macOS 26, *) {
      let glassView = NSGlassEffectView(frame: bounds)
      glassView.style = .regular
      glassView.cornerRadius = MorphingPalettePositioner.buttonSize.height / 2
      glassView.autoresizingMask = [.width, .height]
      if #available(macOS 27, *) {
        glassView.effectIsInteractive = true
      }

      let contentContainer = NSView(frame: glassView.bounds)
      contentContainer.autoresizingMask = [.width, .height]
      contentContainer.addSubview(iconView)
      glassView.contentView = contentContainer
      addSubview(glassView)

      NSLayoutConstraint.activate([
        iconView.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
        iconView.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor),
        iconView.widthAnchor.constraint(equalToConstant: .TRIGGER_BUTTON_ICON_SIZE),
        iconView.heightAnchor.constraint(equalToConstant: .TRIGGER_BUTTON_ICON_SIZE),
      ])
    } else {
      let fallback = BorderedVisualEffectView(frame: bounds)
      fallback.material = .popover
      fallback.blendingMode = .behindWindow
      fallback.state = .active
      fallback.wantsLayer = true
      fallback.layer?.masksToBounds = true
      fallback.layer?.cornerRadius = MorphingPalettePositioner.buttonSize.height / 2
      fallback.layer?.borderWidth = .PALETTE_BACKDROP_BORDER_WIDTH
      fallback.updateBorderColor()
      fallback.autoresizingMask = [.width, .height]
      addSubview(fallback)

      hoverOverlayView.wantsLayer = true
      hoverOverlayView.layer?.cornerRadius = MorphingPalettePositioner.buttonSize.height / 2
      hoverOverlayView.frame = bounds
      hoverOverlayView.autoresizingMask = [.width, .height]
      addSubview(hoverOverlayView)
      addSubview(iconView)

      NSLayoutConstraint.activate([
        iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
        iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        iconView.widthAnchor.constraint(equalToConstant: .TRIGGER_BUTTON_ICON_SIZE),
        iconView.heightAnchor.constraint(equalToConstant: .TRIGGER_BUTTON_ICON_SIZE),
      ])
    }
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
    if #unavailable(macOS 27) {
      hoverOverlayView.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(.TRIGGER_BUTTON_HOVER_ALPHA).cgColor
    }
  }

  override func mouseExited(with _: NSEvent) {
    if #unavailable(macOS 27) {
      hoverOverlayView.layer?.backgroundColor = NSColor.clear.cgColor
    }
  }

  override func mouseDown(with _: NSEvent) {
    onTap()
  }

  // MARK: Private

  private let onTap: () -> Void
  private let hoverOverlayView = NSView()
  private let iconView = NSImageView()
  private var trackingArea: NSTrackingArea?
}
