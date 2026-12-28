import AppKit

final class FolderSectionHeaderCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    iconView.imageScaling = .scaleProportionallyDown
    iconView.translatesAutoresizingMaskIntoConstraints = false

    titleLabel.font = .systemFont(ofSize: .PALETTE_SECTION_HEADER_FONT_SIZE, weight: .semibold)
    titleLabel.textColor = .secondaryLabelColor
    titleLabel.lineBreakMode = .byTruncatingTail
    titleLabel.translatesAutoresizingMaskIntoConstraints = false

    let stackView = NSStackView(views: [iconView, titleLabel])
    stackView.orientation = .horizontal
    stackView.alignment = .centerY
    stackView.spacing = .PALETTE_SECTION_HEADER_ICON_SPACING
    stackView.translatesAutoresizingMaskIntoConstraints = false

    addSubview(stackView)

    NSLayoutConstraint.activate([
      iconView.widthAnchor.constraint(equalToConstant: .PALETTE_SECTION_HEADER_ICON_SIZE),
      iconView.heightAnchor.constraint(equalToConstant: .PALETTE_SECTION_HEADER_ICON_SIZE),

      stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: .PALETTE_CELL_HORIZONTAL_PADDING),
      stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -.PALETTE_CELL_HORIZONTAL_PADDING),
      stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -.PALETTE_SECTION_HEADER_BOTTOM_PADDING),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(title: String, icon: NSImage? = nil) {
    titleLabel.stringValue = title
    iconView.image = icon
    iconView.isHidden = icon == nil
  }

  // MARK: Private

  private let iconView = NSImageView()
  private let titleLabel = NSTextField(labelWithString: "")
}
