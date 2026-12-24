import AppKit

final class PalettePlaceholderView: NSView {

  // MARK: Lifecycle

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)

    iconView.contentTintColor = .tertiaryLabelColor
    iconView.symbolConfiguration = NSImage.SymbolConfiguration(
      pointSize: .palettePlaceholderIconPointSize,
      weight: .regular,
    )

    titleLabel.font = .systemFont(ofSize: .palettePlaceholderTitleFontSize, weight: .semibold)
    titleLabel.textColor = .secondaryLabelColor
    titleLabel.alignment = .center

    descriptionLabel.font = .systemFont(ofSize: .palettePlaceholderDescriptionFontSize)
    descriptionLabel.textColor = .tertiaryLabelColor
    descriptionLabel.alignment = .center
    descriptionLabel.maximumNumberOfLines = 2
    descriptionLabel.preferredMaxLayoutWidth = .palettePlaceholderDescriptionMaxWidth

    let stackView = NSStackView(views: [iconView, titleLabel, descriptionLabel])
    stackView.orientation = .vertical
    stackView.alignment = .centerX
    stackView.spacing = .palettePlaceholderStackSpacing
    stackView.translatesAutoresizingMaskIntoConstraints = false

    addSubview(stackView)

    NSLayoutConstraint.activate([
      stackView.topAnchor.constraint(equalTo: topAnchor),
      stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
      stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
      stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
      descriptionLabel.widthAnchor.constraint(lessThanOrEqualToConstant: .palettePlaceholderDescriptionMaxWidth),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(systemImage: String, title: String, description: String?) {
    iconView.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title)
    titleLabel.stringValue = title
    descriptionLabel.stringValue = description ?? ""
    descriptionLabel.isHidden = description == nil
  }

  // MARK: Private

  private let iconView = NSImageView()
  private let titleLabel = NSTextField(labelWithString: "")
  private let descriptionLabel = NSTextField(wrappingLabelWithString: "")
}
