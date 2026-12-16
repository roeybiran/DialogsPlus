import AppKit
import ComposableArchitecture
import RBKit

// MARK: - FolderPaletteContentView

final class FolderPaletteContentView: NSView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {

  // MARK: Lifecycle

  init(store: StoreOf<FolderPalette>, onIdealHeightChange: @escaping (CGFloat) -> Void) {
    self.store = store
    self.onIdealHeightChange = onIdealHeightChange
    super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 180))
    wantsLayer = true

    setupViews()
    // Send .onAppear BEFORE starting observation so initial recent folders are populated
    // synchronously and `idealHeight` is exact on the very first frame.
    store.send(.onAppear)
    startObserving()
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    observationToken?.cancel()
  }

  // MARK: Internal

  nonisolated static let width: CGFloat = 320
  static let maxListHeight: CGFloat = 260
  static let rowHeight: CGFloat = 25
  static let rowSpacing: CGFloat = 1
  static let listVerticalPadding: CGFloat = 5

  var idealHeight: CGFloat {
    let headerHeight: CGFloat = 36
    let scopeBarHeight: CGFloat = 30
    let dividersHeight: CGFloat = 2
    let listHeight: CGFloat =
      results.isEmpty
        ? 48
        : min(
          CGFloat(results.count) * (Self.rowHeight + Self.rowSpacing) + Self.listVerticalPadding * 2,
          Self.maxListHeight,
        )
    return headerHeight + scopeBarHeight + dividersHeight + listHeight
  }

  func focusSearchField() {
    window?.makeFirstResponder(searchField)
  }

  func controlTextDidChange(_: Notification) {
    let text = searchField.stringValue
    if text != store.query {
      store.send(.queryChanged(text))
    }
  }

  func control(_: NSControl, textView _: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
    switch commandSelector {
    case #selector(NSResponder.moveUp(_:)):
      store.send(.moveSelection(-1))
      return true

    case #selector(NSResponder.moveDown(_:)):
      store.send(.moveSelection(1))
      return true

    case #selector(NSResponder.insertNewline(_:)):
      store.send(.returnKeyPressed)
      return true

    case #selector(NSResponder.cancelOperation(_:)):
      store.send(.escapeKeyPressed)
      return true

    default:
      return false
    }
  }

  func numberOfRows(in _: NSTableView) -> Int {
    results.count
  }

  func tableView(_ tableView: NSTableView, viewFor _: NSTableColumn?, row: Int) -> NSView? {
    guard results.indices.contains(row) else { return nil }
    let result = results[row]
    let identifier = NSUserInterfaceItemIdentifier("FolderResultCell")
    let cell =
      (tableView.makeView(withIdentifier: identifier, owner: self) as? FolderResultCellView)
        ?? FolderResultCellView(identifier: identifier)

    let icon = nsWorkspaceClient.icon(forFile: result.path)
    cell.configure(
      icon: icon,
      name: result.name,
      parentPath: result.abbreviatedParentPath(),
      isSelected: row == selectedIndex,
    )
    return cell
  }

  func tableView(_: NSTableView, rowViewForRow _: Int) -> NSTableRowView? {
    FolderResultRowView()
  }

  func tableView(_: NSTableView, heightOfRow _: Int) -> CGFloat {
    Self.rowHeight
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateAdaptiveColors()
  }

  // MARK: Private

  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

  private let store: StoreOf<FolderPalette>
  private let onIdealHeightChange: (CGFloat) -> Void

  private let searchIconView = NSImageView()
  private let searchField = NSTextField()
  private let spinner = NSProgressIndicator()
  private let clearButton = NSButton()
  private let topDivider = NSBox()
  private let bottomDivider = NSBox()
  private let recentsScopeButton = ScopePillButton(title: FolderPalette.Scope.recents.rawValue)
  private let searchScopeButton = ScopePillButton(title: FolderPalette.Scope.search.rawValue)
  private let scrollView = NSScrollView()
  private let tableView = NSTableView()
  private let emptyLabel = NSTextField(labelWithString: "")

  private var observationToken: ObserveToken?
  private var results = [FolderSearchResult]()
  private var selectedIndex = 0
  private var lastReportedHeight: CGFloat = 0

  private func setupViews() {
    let headerContainer = makeSearchHeader()
    let scopeContainer = makeScopeBar()
    setupDivider(topDivider)
    setupDivider(bottomDivider)
    setupTableView()

    emptyLabel.font = .systemFont(ofSize: 12)
    emptyLabel.textColor = .secondaryLabelColor
    emptyLabel.alignment = .center
    emptyLabel.isHidden = true

    for subview in [headerContainer, topDivider, scopeContainer, bottomDivider, scrollView, emptyLabel] {
      subview.translatesAutoresizingMaskIntoConstraints = false
      addSubview(subview)
    }

    NSLayoutConstraint.activate([
      headerContainer.topAnchor.constraint(equalTo: topAnchor),
      headerContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      headerContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
      headerContainer.heightAnchor.constraint(equalToConstant: 36),

      topDivider.topAnchor.constraint(equalTo: headerContainer.bottomAnchor),
      topDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
      topDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

      scopeContainer.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
      scopeContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      scopeContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
      scopeContainer.heightAnchor.constraint(equalToConstant: 30),

      bottomDivider.topAnchor.constraint(equalTo: scopeContainer.bottomAnchor),
      bottomDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
      bottomDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

      scrollView.topAnchor.constraint(equalTo: bottomDivider.bottomAnchor),
      scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
      scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

      emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
      emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
    ])

    updateAdaptiveColors()
  }

  private func makeSearchHeader() -> NSView {
    let container = NSView()

    searchIconView.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")
    searchIconView.symbolConfiguration = .init(pointSize: 13, weight: .medium)
    searchIconView.contentTintColor = .secondaryLabelColor
    searchIconView.translatesAutoresizingMaskIntoConstraints = false

    searchField.placeholderString = "Go to folder…"
    searchField.font = .systemFont(ofSize: 13.5)
    searchField.isBordered = false
    searchField.drawsBackground = false
    searchField.focusRingType = .none
    searchField.usesSingleLineMode = true
    searchField.cell?.isScrollable = true
    searchField.delegate = self
    searchField.translatesAutoresizingMaskIntoConstraints = false

    spinner.style = .spinning
    spinner.controlSize = .mini
    spinner.isDisplayedWhenStopped = false
    spinner.translatesAutoresizingMaskIntoConstraints = false

    clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear")
    clearButton.symbolConfiguration = .init(pointSize: 12.5, weight: .regular)
    clearButton.contentTintColor = .secondaryLabelColor
    clearButton.isBordered = false
    clearButton.bezelStyle = .inline
    clearButton.target = self
    clearButton.action = #selector(clearButtonClicked)
    clearButton.isHidden = true
    clearButton.translatesAutoresizingMaskIntoConstraints = false

    for subview in [searchIconView, searchField, spinner, clearButton] {
      container.addSubview(subview)
    }

    NSLayoutConstraint.activate([
      searchIconView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 11),
      searchIconView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchIconView.widthAnchor.constraint(equalToConstant: 15),
      searchIconView.heightAnchor.constraint(equalToConstant: 15),

      searchField.leadingAnchor.constraint(equalTo: searchIconView.trailingAnchor, constant: 7),
      searchField.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchField.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -6),

      clearButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
      clearButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      clearButton.widthAnchor.constraint(equalToConstant: 16),
      clearButton.heightAnchor.constraint(equalToConstant: 16),

      spinner.centerXAnchor.constraint(equalTo: clearButton.centerXAnchor),
      spinner.centerYAnchor.constraint(equalTo: clearButton.centerYAnchor),
    ])

    return container
  }

  private func makeScopeBar() -> NSView {
    let container = NSView()

    recentsScopeButton.target = self
    recentsScopeButton.action = #selector(recentsScopeClicked)
    recentsScopeButton.translatesAutoresizingMaskIntoConstraints = false

    searchScopeButton.target = self
    searchScopeButton.action = #selector(searchScopeClicked)
    searchScopeButton.translatesAutoresizingMaskIntoConstraints = false

    container.addSubview(recentsScopeButton)
    container.addSubview(searchScopeButton)

    NSLayoutConstraint.activate([
      recentsScopeButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 9),
      recentsScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      recentsScopeButton.heightAnchor.constraint(equalToConstant: 20),

      searchScopeButton.leadingAnchor.constraint(equalTo: recentsScopeButton.trailingAnchor, constant: 4),
      searchScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchScopeButton.heightAnchor.constraint(equalToConstant: 20),
    ])

    return container
  }

  private func setupDivider(_ box: NSBox) {
    box.boxType = .separator
  }

  private func updateAdaptiveColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      recentsScopeButton.updateAppearance()
      searchScopeButton.updateAppearance()
    }
  }

  private func setupTableView() {
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("FolderColumn"))
    column.resizingMask = .autoresizingMask
    tableView.addTableColumn(column)
    tableView.headerView = nil
    tableView.backgroundColor = .clear
    tableView.selectionHighlightStyle = .regular
    tableView.intercellSpacing = NSSize(width: 0, height: Self.rowSpacing)
    tableView.rowSizeStyle = .custom
    tableView.style = .plain
    tableView.dataSource = self
    tableView.delegate = self
    tableView.target = self
    tableView.action = #selector(tableRowClicked)

    scrollView.documentView = tableView
    scrollView.drawsBackground = false
    scrollView.scrollerStyle = .overlay
    scrollView.automaticallyAdjustsContentInsets = false
    scrollView.contentInsets = NSEdgeInsets(top: Self.listVerticalPadding, left: 0, bottom: Self.listVerticalPadding, right: 0)
    scrollView.hasVerticalScroller = false
    scrollView.autohidesScrollers = true
  }

  private func startObserving() {
    observationToken = observe { [weak self] in
      guard let self else { return }
      render()
    }
  }

  private func render() {
    if searchField.stringValue != store.query {
      searchField.stringValue = store.query
    }

    if store.isSearching {
      spinner.startAnimation(nil)
      clearButton.isHidden = true
    } else {
      spinner.stopAnimation(nil)
      clearButton.isHidden = store.query.isEmpty
    }

    recentsScopeButton.isSelectedScope = store.selectedScope == .recents
    searchScopeButton.isSelectedScope = store.selectedScope == .search

    let newResults = Array(store.results)
    let resultsChanged = newResults != results
    let selectionChanged = store.selectedIndex != selectedIndex
    results = newResults
    selectedIndex = store.selectedIndex

    let contentHeight = CGFloat(results.count) * (Self.rowHeight + Self.rowSpacing) + Self.listVerticalPadding * 2
    scrollView.hasVerticalScroller = contentHeight > Self.maxListHeight

    if resultsChanged {
      tableView.reloadData()
    }

    if results.isEmpty {
      scrollView.isHidden = true
      emptyLabel.isHidden = false
      if store.isSearching {
        emptyLabel.stringValue = "Searching…"
      } else {
        switch store.selectedScope {
        case .recents:
          emptyLabel.stringValue = "No recent folders"
        case .search:
          emptyLabel.stringValue = store.isSearchActive ? "No matching folders" : "Type to search folders…"
        }
      }
    } else {
      scrollView.isHidden = false
      emptyLabel.isHidden = true

      if results.indices.contains(selectedIndex) {
        if tableView.selectedRow != selectedIndex {
          tableView.selectRowIndexes(IndexSet(integer: selectedIndex), byExtendingSelection: false)
        }
        if selectionChanged || resultsChanged {
          tableView.scrollRowToVisible(selectedIndex)
          refreshVisibleRowSelectionColors()
        }
      }
    }

    let nextHeight = idealHeight
    if abs(nextHeight - lastReportedHeight) >= 1 {
      lastReportedHeight = nextHeight
      onIdealHeightChange(nextHeight)
    }
  }

  private func refreshVisibleRowSelectionColors() {
    let visibleRange = tableView.rows(in: tableView.visibleRect)
    guard visibleRange.location != NSNotFound else { return }
    for row in visibleRange.location..<(visibleRange.location + visibleRange.length) {
      if let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? FolderResultCellView {
        cell.setSelected(row == selectedIndex)
      }
    }
  }

  @objc
  private func clearButtonClicked() {
    store.send(.clearQueryButtonTapped)
  }

  @objc
  private func recentsScopeClicked() {
    store.send(.scopeSelected(.recents))
  }

  @objc
  private func searchScopeClicked() {
    store.send(.scopeSelected(.search))
    focusSearchField()
  }

  @objc
  private func tableRowClicked() {
    let row = tableView.clickedRow
    guard results.indices.contains(row) else { return }
    store.send(.resultRowTapped(results[row]))
  }
}

// MARK: - ScopePillButton

private final class ScopePillButton: NSButton {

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

// MARK: - FolderResultRowView

private final class FolderResultRowView: NSTableRowView {
  override func drawSelection(in _: NSRect) {
    guard selectionHighlightStyle != .none else { return }
    let insetRect = bounds.insetBy(dx: 5, dy: 0.5)
    let path = NSBezierPath(roundedRect: insetRect, xRadius: 6, yRadius: 6)
    NSColor.controlAccentColor.setFill()
    path.fill()
  }
}

// MARK: - FolderResultCellView

private final class FolderResultCellView: NSTableCellView {

  // MARK: Lifecycle

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    iconView.imageScaling = .scaleProportionallyDown
    iconView.translatesAutoresizingMaskIntoConstraints = false

    nameLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
    nameLabel.lineBreakMode = .byTruncatingTail
    nameLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    nameLabel.translatesAutoresizingMaskIntoConstraints = false

    pathLabel.font = .systemFont(ofSize: 10.5)
    pathLabel.lineBreakMode = .byTruncatingHead
    pathLabel.alignment = .right
    pathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    pathLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
    pathLabel.translatesAutoresizingMaskIntoConstraints = false

    addSubview(iconView)
    addSubview(nameLabel)
    addSubview(pathLabel)

    NSLayoutConstraint.activate([
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: 16),
      iconView.heightAnchor.constraint(equalToConstant: 16),

      nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 7),
      nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

      pathLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: 10),
      pathLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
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
