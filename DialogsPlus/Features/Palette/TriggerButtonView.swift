import AppKit

final class TriggerButtonView: NSView {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    self.onTap = onTap
    super.init(frame: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize))
    wantsLayer = true
    toolTip = "Go to Folder"

    let backgroundView = makeBackgroundView()
    backgroundView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(backgroundView)

    hoverOverlayView.wantsLayer = true
    hoverOverlayView.layer?.cornerRadius = MorphingPalettePositioner.buttonSize.height / 2
    hoverOverlayView.translatesAutoresizingMaskIntoConstraints = false

    iconView.image = NSImage(resource: .dialogButton)
    iconView.imageScaling = .scaleProportionallyUpOrDown
    iconView.setAccessibilityLabel("Go to Folder")
    iconView.translatesAutoresizingMaskIntoConstraints = false

    if #available(macOS 26, *), let glassView = backgroundView as? NSGlassEffectView {
      let contentContainer = NSView()
      contentContainer.addSubview(hoverOverlayView)
      contentContainer.addSubview(iconView)
      glassView.contentView = contentContainer
      NSLayoutConstraint.activate([
        hoverOverlayView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
        hoverOverlayView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
        hoverOverlayView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
        hoverOverlayView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

        iconView.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
        iconView.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor),
        iconView.widthAnchor.constraint(equalToConstant: .triggerButtonIconSize),
        iconView.heightAnchor.constraint(equalToConstant: .triggerButtonIconSize),
      ])
    } else {
      addSubview(hoverOverlayView)
      addSubview(iconView)
      NSLayoutConstraint.activate([
        hoverOverlayView.topAnchor.constraint(equalTo: topAnchor),
        hoverOverlayView.leadingAnchor.constraint(equalTo: leadingAnchor),
        hoverOverlayView.trailingAnchor.constraint(equalTo: trailingAnchor),
        hoverOverlayView.bottomAnchor.constraint(equalTo: bottomAnchor),

        iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
        iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        iconView.widthAnchor.constraint(equalToConstant: .triggerButtonIconSize),
        iconView.heightAnchor.constraint(equalToConstant: .triggerButtonIconSize),
      ])
    }

    NSLayoutConstraint.activate([
      backgroundView.topAnchor.constraint(equalTo: topAnchor),
      backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
      backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
      backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),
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
    hoverOverlayView.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(.triggerButtonHoverAlpha).cgColor
  }

  override func mouseExited(with _: NSEvent) {
    hoverOverlayView.layer?.backgroundColor = NSColor.clear.cgColor
  }

  override func mouseDown(with _: NSEvent) {
    onTap()
  }

  // MARK: Private

  private let onTap: () -> Void
  private let hoverOverlayView = NSView()
  private let iconView = NSImageView()
  private var trackingArea: NSTrackingArea?

  private func makeBackgroundView() -> NSView {
    if #available(macOS 26, *) {
      let glassView = NSGlassEffectView(frame: bounds)
      glassView.cornerRadius = MorphingPalettePositioner.buttonSize.height / 2
      return glassView
    }
    let fallback = BorderedVisualEffectView(frame: bounds)
    fallback.material = .popover
    fallback.blendingMode = .behindWindow
    fallback.state = .active
    fallback.wantsLayer = true
    fallback.layer?.masksToBounds = true
    fallback.layer?.cornerRadius = MorphingPalettePositioner.buttonSize.height / 2
    fallback.layer?.borderWidth = .paletteBackdropBorderWidth
    fallback.updateBorderColor()
    return fallback
  }
}
