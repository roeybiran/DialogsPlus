import AppKit

final class FolderResultCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    iconView.imageScaling = .scaleProportionallyDown
    iconView.translatesAutoresizingMaskIntoConstraints = false

    nameLabel.font = .systemFont(ofSize: 13, weight: .medium)
    nameLabel.lineBreakMode = .byTruncatingTail
    nameLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    nameLabel.translatesAutoresizingMaskIntoConstraints = false

    pathLabel.font = .systemFont(ofSize: 11)
    pathLabel.lineBreakMode = .byTruncatingHead
    pathLabel.alignment = .right
    pathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    pathLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
    pathLabel.translatesAutoresizingMaskIntoConstraints = false

    addSubview(iconView)
    addSubview(nameLabel)
    addSubview(pathLabel)

    NSLayoutConstraint.activate([
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: 16),
      iconView.heightAnchor.constraint(equalToConstant: 16),

      nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
      nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

      pathLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: 12),
      pathLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
      pathLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(icon: NSImage, name: String, parentPath: String, isSelected: Bool) {
    iconView.image = icon
    nameLabel.stringValue = name
    pathLabel.stringValue = parentPath
    setSelected(isSelected)
  }

  func setSelected(_ isSelected: Bool) {
    nameLabel.textColor = isSelected ? .white : .labelColor
    pathLabel.textColor = isSelected ? NSColor.white.withAlphaComponent(0.82) : .secondaryLabelColor
  }

  // MARK: Private

  private let iconView = NSImageView()
  private let nameLabel = NSTextField(labelWithString: "")
  private let pathLabel = NSTextField(labelWithString: "")
}
