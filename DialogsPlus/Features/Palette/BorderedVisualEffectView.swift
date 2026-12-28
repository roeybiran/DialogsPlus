import AppKit

final class BorderedVisualEffectView: NSVisualEffectView {
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBorderColor()
  }

  func updateBorderColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.borderColor = NSColor.labelColor.withAlphaComponent(.PALETTE_BACKDROP_BORDER_ALPHA).cgColor
    }
  }
}
