import AppKit
import ComposableArchitecture
import RBKit

// MARK: - FolderPaletteContentView

final class FolderPaletteContentView: NSView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {

  // MARK: Lifecycle

  init(store: StoreOf<FolderPalette>, popUpButton: NSPopUpButton? = nil) {
    self.store = store
    self.popUpButton = popUpButton
    super.init(frame: NSRect(origin: .zero, size: Self.preferredSize))
    wantsLayer = true

    setupViews()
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

  nonisolated static let preferredSize = CGSize(width: 420, height: 330)
  static let rowHeight: CGFloat = 26
  static let rowSpacing: CGFloat = 1
  static let listVerticalPadding: CGFloat = 6

  func focusSearchField() {
    window?.makeFirstResponder(searchField)
  }

  @objc
  func selectNextScope(_: Any?) {
    store.send(.cycleScope(1))
    focusSearchField()
  }

  @objc
  func selectPreviousScope(_: Any?) {
    store.send(.cycleScope(-1))
    focusSearchField()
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
  private let popUpButton: NSPopUpButton?

  private let searchIconView = NSImageView()
  private let searchField = NSTextField()
  private let spinner = NSProgressIndicator()
  private let closeButton = NSButton()
  private let topDivider = NSBox()
  private let bottomDivider = NSBox()
  private let recentsScopeButton = ScopePillButton(title: FolderPalette.Scope.recents.rawValue)
  private let finderScopeButton = ScopePillButton(title: FolderPalette.Scope.finder.rawValue)
  private let searchScopeButton = ScopePillButton(title: FolderPalette.Scope.search.rawValue)
  private let scrollView = NSScrollView()
  private let tableView = NSTableView()
  private let emptyLabel = NSTextField(labelWithString: "")

  private var observationToken: ObserveToken?
  private var results = [FolderSearchResult]()
  private var selectedIndex = 0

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
      headerContainer.heightAnchor.constraint(equalToConstant: 42),

      topDivider.topAnchor.constraint(equalTo: headerContainer.bottomAnchor),
      topDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
      topDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

      scopeContainer.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
      scopeContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      scopeContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
      scopeContainer.heightAnchor.constraint(equalToConstant: 32),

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
    searchIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
    searchIconView.contentTintColor = .secondaryLabelColor
    searchIconView.translatesAutoresizingMaskIntoConstraints = false

    searchField.placeholderString = "Go to Folder"
    searchField.font = .systemFont(ofSize: 14)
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

    closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")
    closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .regular)
    closeButton.contentTintColor = .secondaryLabelColor
    closeButton.isBordered = false
    closeButton.bezelStyle = .inline
    closeButton.toolTip = "Close (Esc)"
    closeButton.target = self
    closeButton.action = #selector(closeButtonClicked)
    closeButton.translatesAutoresizingMaskIntoConstraints = false

    for subview in [searchIconView, searchField, spinner, closeButton] {
      container.addSubview(subview)
    }

    var constraints: [NSLayoutConstraint] = [
      searchIconView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 13),
      searchIconView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchIconView.widthAnchor.constraint(equalToConstant: 16),
      searchIconView.heightAnchor.constraint(equalToConstant: 16),

      searchField.leadingAnchor.constraint(equalTo: searchIconView.trailingAnchor, constant: 8),
      searchField.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchField.trailingAnchor.constraint(equalTo: spinner.leadingAnchor, constant: -6),

      spinner.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -6),
      spinner.centerYAnchor.constraint(equalTo: container.centerYAnchor),

      closeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      closeButton.widthAnchor.constraint(equalToConstant: 18),
      closeButton.heightAnchor.constraint(equalToConstant: 18),
    ]

    if let popUpButton {
      popUpButton.removeFromSuperview()
      popUpButton.isBordered = false
      popUpButton.translatesAutoresizingMaskIntoConstraints = false
      container.addSubview(popUpButton)
      constraints.append(contentsOf: [
        closeButton.trailingAnchor.constraint(equalTo: popUpButton.leadingAnchor, constant: -4),
        popUpButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
        popUpButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      ])
    } else {
      constraints.append(
        closeButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12)
      )
    }

    NSLayoutConstraint.activate(constraints)

    return container
  }

  private func makeScopeBar() -> NSView {
    let container = NSView()

    recentsScopeButton.target = self
    recentsScopeButton.action = #selector(recentsScopeClicked)
    recentsScopeButton.translatesAutoresizingMaskIntoConstraints = false

    finderScopeButton.target = self
    finderScopeButton.action = #selector(finderScopeClicked)
    finderScopeButton.translatesAutoresizingMaskIntoConstraints = false

    searchScopeButton.target = self
    searchScopeButton.action = #selector(searchScopeClicked)
    searchScopeButton.translatesAutoresizingMaskIntoConstraints = false

    container.addSubview(recentsScopeButton)
    container.addSubview(finderScopeButton)
    container.addSubview(searchScopeButton)

    NSLayoutConstraint.activate([
      recentsScopeButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
      recentsScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      recentsScopeButton.heightAnchor.constraint(equalToConstant: 21),

      finderScopeButton.leadingAnchor.constraint(equalTo: recentsScopeButton.trailingAnchor, constant: 4),
      finderScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      finderScopeButton.heightAnchor.constraint(equalToConstant: 21),

      searchScopeButton.leadingAnchor.constraint(equalTo: finderScopeButton.trailingAnchor, constant: 4),
      searchScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchScopeButton.heightAnchor.constraint(equalToConstant: 21),
    ])

    return container
  }

  private func setupDivider(_ box: NSBox) {
    box.boxType = .separator
  }

  private func updateAdaptiveColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      recentsScopeButton.updateAppearance()
      finderScopeButton.updateAppearance()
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
    scrollView.hasVerticalScroller = true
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
    } else {
      spinner.stopAnimation(nil)
    }

    recentsScopeButton.isSelectedScope = store.selectedScope == .recents
    finderScopeButton.isSelectedScope = store.selectedScope == .finder
    searchScopeButton.isSelectedScope = store.selectedScope == .search

    let newResults = Array(store.results)
    let resultsChanged = newResults != results
    let selectionChanged = store.selectedIndex != selectedIndex
    results = newResults
    selectedIndex = store.selectedIndex

    if resultsChanged {
      tableView.reloadData()
    }

    if results.isEmpty {
      scrollView.isHidden = true
      emptyLabel.isHidden = false
      if store.isSearching {
        emptyLabel.stringValue = store.selectedScope == .finder ? "Loading Finder windows…" : "Searching…"
      } else {
        switch store.selectedScope {
        case .recents:
          emptyLabel.stringValue = "No recent folders"
        case .finder:
          emptyLabel.stringValue = "No open Finder windows"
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
  private func closeButtonClicked() {
    store.send(.escapeKeyPressed)
  }

  @objc
  private func recentsScopeClicked() {
    store.send(.scopeSelected(.recents))
  }

  @objc
  private func finderScopeClicked() {
    store.send(.scopeSelected(.finder))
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
