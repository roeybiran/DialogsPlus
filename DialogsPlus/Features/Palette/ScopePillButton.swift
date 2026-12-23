import AppKit

final class ScopePillButton: NSButton {

  // MARK: Lifecycle

  init(title: String) {
    scopeTitle = title
    super.init(frame: .zero)
    isBordered = false
    wantsLayer = true
    layer?.cornerRadius = 5
    setContentHuggingPriority(.required, for: .horizontal)
    updateAppearance()
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  var isSelectedScope = false {
    didSet {
      if isSelectedScope != oldValue {
        updateAppearance()
      }
    }
  }

  override var intrinsicContentSize: NSSize {
    let base = super.intrinsicContentSize
    return NSSize(width: base.width + 14, height: 20)
  }

  func updateAppearance() {
    let font = NSFont.systemFont(ofSize: 11, weight: isSelectedScope ? .semibold : .regular)
    let color: NSColor = isSelectedScope ? .labelColor : .secondaryLabelColor
    attributedTitle = NSAttributedString(
      string: scopeTitle,
      attributes: [.font: font, .foregroundColor: color],
    )
    layer?.backgroundColor =
      isSelectedScope
        ? NSColor.labelColor.withAlphaComponent(0.11).cgColor
        : NSColor.clear.cgColor
    invalidateIntrinsicContentSize()
  }

  // MARK: Private

  private let scopeTitle: String
}
