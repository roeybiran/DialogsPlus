import AppKit

final class LoadingRowCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    spinner.style = .spinning
    spinner.controlSize = .mini
    spinner.translatesAutoresizingMaskIntoConstraints = false

    label.font = .systemFont(ofSize: .PALETTE_CELL_NAME_FONT_SIZE)
    label.textColor = .secondaryLabelColor
    label.lineBreakMode = .byTruncatingTail
    label.translatesAutoresizingMaskIntoConstraints = false

    addSubview(spinner)
    addSubview(label)

    NSLayoutConstraint.activate([
      spinner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: .PALETTE_CELL_HORIZONTAL_PADDING),
      spinner.centerYAnchor.constraint(equalTo: centerYAnchor),

      label.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: .PALETTE_CELL_ICON_SPACING),
      label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -.PALETTE_CELL_HORIZONTAL_PADDING),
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
    spinner.startAnimation(nil)
  }

  override func prepareForReuse() {
    super.prepareForReuse()
    spinner.stopAnimation(nil)
  }

  // MARK: Private

  private let spinner = NSProgressIndicator()
  private let label = NSTextField(labelWithString: "")
}
