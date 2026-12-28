import AppKit

final class FolderSectionHeaderCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    titleLabel.font = .systemFont(ofSize: .paletteSectionHeaderFontSize, weight: .semibold)
    titleLabel.textColor = .secondaryLabelColor
    titleLabel.lineBreakMode = .byTruncatingTail
    titleLabel.translatesAutoresizingMaskIntoConstraints = false

    addSubview(titleLabel)

    NSLayoutConstraint.activate([
      titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: .paletteCellHorizontalPadding),
      titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -.paletteCellHorizontalPadding),
      titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -.paletteSectionHeaderBottomPadding),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  func configure(title: String) {
    titleLabel.stringValue = title
  }

  // MARK: Private

  private let titleLabel = NSTextField(labelWithString: "")
}
