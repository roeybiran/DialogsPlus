import AppKit

final class FolderResultCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    iconView.imageScaling = .scaleProportionallyDown
    iconView.translatesAutoresizingMaskIntoConstraints = false

    nameLabel.font = .systemFont(ofSize: .paletteCellNameFontSize, weight: .medium)
    nameLabel.textColor = .labelColor
    nameLabel.lineBreakMode = .byTruncatingTail
    nameLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    nameLabel.translatesAutoresizingMaskIntoConstraints = false

    pathLabel.font = .systemFont(ofSize: .paletteCellPathFontSize)
    pathLabel.textColor = .secondaryLabelColor
    pathLabel.lineBreakMode = .byTruncatingHead
    pathLabel.alignment = .right
    pathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    pathLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
    pathLabel.translatesAutoresizingMaskIntoConstraints = false

    addSubview(iconView)
    addSubview(nameLabel)
    addSubview(pathLabel)

    NSLayoutConstraint.activate([
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: .paletteCellHorizontalPadding),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: .paletteCellIconSize),
      iconView.heightAnchor.constraint(equalToConstant: .paletteCellIconSize),

      nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: .paletteCellIconSpacing),
      nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

      pathLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: .paletteCellPathSpacing),
      pathLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -.paletteCellHorizontalPadding),
      pathLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(icon: NSImage, name: String, parentPath: String) {
    iconView.image = icon
    nameLabel.stringValue = name
    pathLabel.stringValue = parentPath
  }

  // MARK: Private

  private let iconView = NSImageView()
  private let nameLabel = NSTextField(labelWithString: "")
  private let pathLabel = NSTextField(labelWithString: "")
}
