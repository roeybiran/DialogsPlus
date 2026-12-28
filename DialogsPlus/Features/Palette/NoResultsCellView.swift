import AppKit

final class NoResultsCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    label.font = .systemFont(ofSize: .PALETTE_CELL_NAME_FONT_SIZE)
    label.textColor = .secondaryLabelColor
    label.alignment = .center
    label.lineBreakMode = .byTruncatingTail
    label.translatesAutoresizingMaskIntoConstraints = false

    addSubview(label)

    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: .PALETTE_CELL_HORIZONTAL_PADDING),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -.PALETTE_CELL_HORIZONTAL_PADDING),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(title: String) {
    label.stringValue = title
  }

  // MARK: Private

  private let label = NSTextField(labelWithString: "")
}
