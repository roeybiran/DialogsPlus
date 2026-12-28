import AppKit

final class DimmerView: NSView {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    self.onTap = onTap
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.black.withAlphaComponent(.DIMMER_ALPHA).cgColor
    layer?.cornerRadius = .DIMMER_CORNER_RADIUS
    layer?.masksToBounds = true
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  override func mouseDown(with _: NSEvent) {
    onTap()
  }

  // MARK: Private

  private let onTap: () -> Void
}
