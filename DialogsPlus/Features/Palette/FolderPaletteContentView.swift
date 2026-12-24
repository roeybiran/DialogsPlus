import AppKit
import ComposableArchitecture
import Core
import RBKit

// MARK: - FolderPaletteContentView

final class FolderPaletteContentView: NSView, NSTextFieldDelegate, NSTableViewDelegate {

  // MARK: Lifecycle

  init(store: StoreOf<FolderPaletteFeature>, popUpButton: NSPopUpButton? = nil) {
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

  nonisolated static let preferredSize = CGSize.palettePreferredSize
  static let rowHeight = CGFloat.paletteRowHeight
  static let rowSpacing = CGFloat.paletteRowSpacing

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
    store.send(.queryChanged(searchField.stringValue))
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

  func tableView(_: NSTableView, heightOfRow _: Int) -> CGFloat {
    Self.rowHeight
  }

  // MARK: Private

  private static let cellIdentifier = NSUserInterfaceItemIdentifier("FolderResultCell")

  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

  private let store: StoreOf<FolderPaletteFeature>
  private let popUpButton: NSPopUpButton?

  private let searchIconView = NSImageView()
  private let searchField = NSTextField()
  private let spinner = NSProgressIndicator()
  private let closeButton = NSButton()
  private let topDivider = NSBox.separator()
  private let bottomDivider = NSBox.separator()
  private let recentsScopeButton = NSButton()
  private let finderScopeButton = NSButton()
  private let searchScopeButton = NSButton()
  private let scrollView = NSScrollView()
  private let tableView = NSTableView()
  private let placeholderView = PalettePlaceholderView()

  private var dataSource: NSTableViewDiffableDataSource<Int, FolderSearchResult>?
  private var observationToken: ObserveToken?

  private func setupViews() {
    let headerContainer = makeSearchHeader()
    let scopeContainer = makeScopeBar()
    setupTableView()

    placeholderView.isHidden = true

    for subview in [headerContainer, topDivider, scopeContainer, bottomDivider, scrollView, placeholderView] {
      subview.translatesAutoresizingMaskIntoConstraints = false
      addSubview(subview)
    }

    NSLayoutConstraint.activate([
      headerContainer.topAnchor.constraint(equalTo: topAnchor),
      headerContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      headerContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
      headerContainer.heightAnchor.constraint(equalToConstant: .paletteHeaderHeight),

      topDivider.topAnchor.constraint(equalTo: headerContainer.bottomAnchor),
      topDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
      topDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

      scopeContainer.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
      scopeContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      scopeContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
      scopeContainer.heightAnchor.constraint(equalToConstant: .paletteScopeBarHeight),

      bottomDivider.topAnchor.constraint(equalTo: scopeContainer.bottomAnchor),
      bottomDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
      bottomDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

      scrollView.topAnchor.constraint(equalTo: bottomDivider.bottomAnchor),
      scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
      scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

      placeholderView.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
      placeholderView.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
    ])
  }

  private func makeSearchHeader() -> NSView {
    let container = NSView()

    searchIconView.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")
    searchIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: .paletteSearchIconPointSize, weight: .medium)
    searchIconView.contentTintColor = .secondaryLabelColor
    searchIconView.translatesAutoresizingMaskIntoConstraints = false

    searchField.placeholderString = "Go to Folder"
    searchField.font = .systemFont(ofSize: .paletteSearchFieldFontSize)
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
    closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: .paletteSearchIconPointSize, weight: .regular)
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
      searchIconView.widthAnchor.constraint(equalToConstant: .paletteSearchIconSize),
      searchIconView.heightAnchor.constraint(equalToConstant: .paletteSearchIconSize),

      searchField.leadingAnchor.constraint(equalTo: searchIconView.trailingAnchor, constant: 8),
      searchField.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchField.trailingAnchor.constraint(equalTo: spinner.leadingAnchor, constant: -6),

      spinner.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -6),
      spinner.centerYAnchor.constraint(equalTo: container.centerYAnchor),

      closeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      closeButton.widthAnchor.constraint(equalToConstant: .paletteCloseButtonSize),
      closeButton.heightAnchor.constraint(equalToConstant: .paletteCloseButtonSize),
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

    configureScopeButton(
      recentsScopeButton,
      title: FolderPaletteFeature.Scope.recents.rawValue,
      action: #selector(recentsScopeClicked),
    )
    configureScopeButton(
      finderScopeButton,
      title: FolderPaletteFeature.Scope.finder.rawValue,
      action: #selector(finderScopeClicked),
    )
    configureScopeButton(
      searchScopeButton,
      title: FolderPaletteFeature.Scope.search.rawValue,
      action: #selector(searchScopeClicked),
    )

    container.addSubview(recentsScopeButton)
    container.addSubview(finderScopeButton)
    container.addSubview(searchScopeButton)

    NSLayoutConstraint.activate([
      recentsScopeButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: .paletteScreenPadding),
      recentsScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),

      finderScopeButton.leadingAnchor.constraint(
        equalTo: recentsScopeButton.trailingAnchor,
        constant: .paletteScopeButtonSpacing,
      ),
      finderScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),

      searchScopeButton.leadingAnchor.constraint(equalTo: finderScopeButton.trailingAnchor, constant: .paletteScopeButtonSpacing),
      searchScopeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
    ])

    return container
  }

  private func configureScopeButton(_ button: NSButton, title: String, action: Selector) {
    button.title = title
    button.bezelStyle = .recessed
    button.setButtonType(.pushOnPushOff)
    button.showsBorderOnlyWhileMouseInside = true
    button.controlSize = .small
    button.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
    button.target = self
    button.action = action
    button.translatesAutoresizingMaskIntoConstraints = false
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
    tableView.style = .inset
    tableView.delegate = self
    tableView.target = self
    tableView.action = #selector(tableRowClicked)

    dataSource = NSTableViewDiffableDataSource<Int, FolderSearchResult>(tableView: tableView) {
      [weak self] tableView, _, _, result in
      guard let self else { return NSView() }
      let cell =
        (tableView.makeView(withIdentifier: Self.cellIdentifier, owner: self) as? FolderResultCellView)
          ?? FolderResultCellView(identifier: Self.cellIdentifier)

      let icon = nsWorkspaceClient.icon(forFile: result.path)
      cell.configure(
        icon: icon,
        name: result.name,
        parentPath: store.state.parentPath(for: result),
      )
      return cell
    }

    scrollView.documentView = tableView
    scrollView.drawsBackground = false
    scrollView.scrollerStyle = .overlay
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

    recentsScopeButton.state = store.selectedScope == .recents ? .on : .off
    finderScopeButton.state = store.selectedScope == .finder ? .on : .off
    searchScopeButton.state = store.selectedScope == .search ? .on : .off

    let newResults = Array(store.results)
    let resultsChanged = newResults != (dataSource?.snapshot().itemIdentifiers ?? [])
    if resultsChanged {
      var snapshot = NSDiffableDataSourceSnapshot<Int, FolderSearchResult>()
      snapshot.appendSections([0])
      snapshot.appendItems(newResults, toSection: 0)
      dataSource?.apply(snapshot, animatingDifferences: false)
    }

    if let emptyState = store.emptyState {
      scrollView.isHidden = true
      placeholderView.isHidden = false
      placeholderView.configure(
        systemImage: emptyState.systemImage,
        title: emptyState.title,
        description: emptyState.description,
      )
    } else {
      scrollView.isHidden = false
      placeholderView.isHidden = true
    }

    if let selectedRow = store.selectedRow {
      let selectionChanged = tableView.selectedRow != selectedRow
      if selectionChanged {
        tableView.selectRowIndexes(IndexSet(integer: selectedRow), byExtendingSelection: false)
      }
      if selectionChanged || resultsChanged {
        tableView.scrollRowToVisible(selectedRow)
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
    guard let result = dataSource?.itemIdentifier(forRow: tableView.clickedRow) else { return }
    store.send(.resultRowTapped(result))
  }
}
