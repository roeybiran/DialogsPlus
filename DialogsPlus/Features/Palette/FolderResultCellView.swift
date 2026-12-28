import AppKit

final class FolderResultCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    iconView.imageScaling = .scaleProportionallyDown
    iconView.translatesAutoresizingMaskIntoConstraints = false

    nameLabel.font = Self.nameFont
    nameLabel.textColor = .labelColor
    nameLabel.lineBreakMode = .byTruncatingTail
    nameLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    nameLabel.translatesAutoresizingMaskIntoConstraints = false

    pathLabel.font = Self.pathFont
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
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: .PALETTE_CELL_HORIZONTAL_PADDING),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: .PALETTE_CELL_ICON_SIZE),
      iconView.heightAnchor.constraint(equalToConstant: .PALETTE_CELL_ICON_SIZE),

      nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: .PALETTE_CELL_ICON_SPACING),
      nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

      pathLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: .PALETTE_CELL_PATH_SPACING),
      pathLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -.PALETTE_CELL_HORIZONTAL_PADDING),
      pathLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(
    icon: NSImage,
    name: String,
    nameMatchRanges: [NSRange],
    parentPath: String,
    parentPathMatchRanges: [NSRange],
  ) {
    iconView.image = icon
    nameLabel.attributedStringValue = Self.highlightedString(
      name,
      font: Self.nameFont,
      highlightFont: Self.nameHighlightFont,
      color: .labelColor,
      paragraphStyle: Self.nameParagraphStyle,
      matchRanges: nameMatchRanges,
    )
    pathLabel.attributedStringValue = Self.highlightedString(
      parentPath,
      font: Self.pathFont,
      highlightFont: Self.pathHighlightFont,
      color: .secondaryLabelColor,
      paragraphStyle: Self.pathParagraphStyle,
      matchRanges: parentPathMatchRanges,
    )
  }

  // MARK: Private

  private static let nameFont = NSFont.systemFont(ofSize: .PALETTE_CELL_NAME_FONT_SIZE, weight: .regular)
  private static let nameHighlightFont = NSFont.systemFont(ofSize: .PALETTE_CELL_NAME_FONT_SIZE, weight: .bold)
  private static let pathFont = NSFont.systemFont(ofSize: .PALETTE_CELL_PATH_FONT_SIZE, weight: .regular)
  private static let pathHighlightFont = NSFont.systemFont(ofSize: .PALETTE_CELL_PATH_FONT_SIZE, weight: .bold)

  private static let nameParagraphStyle: NSParagraphStyle = {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    return style
  }()

  private static let pathParagraphStyle: NSParagraphStyle = {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingHead
    style.alignment = .right
    return style
  }()

  private let iconView = NSImageView()
  private let nameLabel = NSTextField(labelWithString: "")
  private let pathLabel = NSTextField(labelWithString: "")

  private static func highlightedString(
    _ text: String,
    font: NSFont,
    highlightFont: NSFont,
    color: NSColor,
    paragraphStyle: NSParagraphStyle,
    matchRanges: [NSRange],
  ) -> NSAttributedString {
    let attributed = NSMutableAttributedString(
      string: text,
      attributes: [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: paragraphStyle,
      ],
    )
    for range in matchRanges {
      attributed.addAttributes(
        [
          .font: highlightFont,
          .underlineStyle: NSUnderlineStyle.single.rawValue,
        ],
        range: range,
      )
    }
    return attributed
  }
}
