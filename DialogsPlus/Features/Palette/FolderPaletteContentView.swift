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

  nonisolated static let preferredSize = CGSize.PALETTE_PREFERRED_SIZE
  static let rowHeight = CGFloat.PALETTE_ROW_HEIGHT
  static let rowSpacing = CGFloat.PALETTE_ROW_SPACING

  func focusSearchField() {
    window?.makeFirstResponder(searchField)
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

  func tableView(_: NSTableView, shouldSelectRow row: Int) -> Bool {
    switch dataSource?.itemIdentifier(forRow: row) {
    case .folder, .noResults:
      true
    case .loading, nil:
      false
    }
  }

  func tableView(_: NSTableView, heightOfRow row: Int) -> CGFloat {
    dataSource?.itemIdentifier(forRow: row) == nil ? .PALETTE_SECTION_HEADER_HEIGHT : Self.rowHeight
  }

  // MARK: Private

  private static let cellIdentifier = NSUserInterfaceItemIdentifier("FolderResultCell")
  private static let headerIdentifier = NSUserInterfaceItemIdentifier("FolderSectionHeader")
  private static let loadingIdentifier = NSUserInterfaceItemIdentifier("LoadingRowCell")
  private static let noResultsIdentifier = NSUserInterfaceItemIdentifier("NoResultsCell")

  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

  private let store: StoreOf<FolderPaletteFeature>
  private let popUpButton: NSPopUpButton?

  private let searchIconView = NSImageView()
  private let searchField = NSTextField()
  private let closeButton = NSButton()
  private let topDivider = NSBox.separator()
  private let scrollView = FadingOverlayScrollView()
  private let tableView = NSTableView()

  private var dataSource: NSTableViewDiffableDataSource<FolderPaletteFeature.Section, FolderPaletteFeature.Row>?
  private var observationToken: ObserveToken?
  private var lastRenderedSections = [FolderPaletteFeature.SectionGroup]()
  private var lastRenderedShowsNoResults = false
  private var lastRenderedQuery = ""

  private lazy var finderIcon: NSImage? = nsWorkspaceClient
    .urlForApplication(withBundleIdentifier: .FINDER_BUNDLE_ID)
    .map { nsWorkspaceClient.icon(forFile: $0.path) }

  private func setupViews() {
    let headerContainer = makeSearchHeader()
    setupTableView()

    for subview in [headerContainer, topDivider, scrollView] {
      subview.translatesAutoresizingMaskIntoConstraints = false
      addSubview(subview)
    }

    NSLayoutConstraint.activate([
      headerContainer.topAnchor.constraint(equalTo: topAnchor),
      headerContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      headerContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
      headerContainer.heightAnchor.constraint(equalToConstant: .PALETTE_HEADER_HEIGHT),

      topDivider.topAnchor.constraint(equalTo: headerContainer.bottomAnchor),
      topDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
      topDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

      scrollView.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
      scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
      scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  private func makeSearchHeader() -> NSView {
    let container = NSView()

    searchIconView.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")
    searchIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: .PALETTE_SEARCH_ICON_POINT_SIZE, weight: .medium)
    searchIconView.contentTintColor = .secondaryLabelColor
    searchIconView.translatesAutoresizingMaskIntoConstraints = false

    searchField.placeholderString = "Go to Folder"
    searchField.font = .systemFont(ofSize: .PALETTE_SEARCH_FIELD_FONT_SIZE)
    searchField.isBordered = false
    searchField.drawsBackground = false
    searchField.focusRingType = .none
    searchField.usesSingleLineMode = true
    searchField.cell?.isScrollable = true
    searchField.delegate = self
    searchField.translatesAutoresizingMaskIntoConstraints = false

    closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")
    closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: .PALETTE_SEARCH_ICON_POINT_SIZE, weight: .regular)
    closeButton.contentTintColor = .secondaryLabelColor
    closeButton.isBordered = false
    closeButton.bezelStyle = .inline
    closeButton.toolTip = "Close (Esc)"
    closeButton.target = self
    closeButton.action = #selector(closeButtonClicked)
    closeButton.translatesAutoresizingMaskIntoConstraints = false

    for subview in [searchIconView, searchField, closeButton] {
      container.addSubview(subview)
    }

    var constraints: [NSLayoutConstraint] = [
      searchIconView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 13),
      searchIconView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchIconView.widthAnchor.constraint(equalToConstant: .PALETTE_SEARCH_ICON_SIZE),
      searchIconView.heightAnchor.constraint(equalToConstant: .PALETTE_SEARCH_ICON_SIZE),

      searchField.leadingAnchor.constraint(equalTo: searchIconView.trailingAnchor, constant: 8),
      searchField.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      searchField.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -6),

      closeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      closeButton.widthAnchor.constraint(equalToConstant: .PALETTE_CLOSE_BUTTON_SIZE),
      closeButton.heightAnchor.constraint(equalToConstant: .PALETTE_CLOSE_BUTTON_SIZE),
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
    tableView.floatsGroupRows = false
    tableView.delegate = self
    tableView.target = self
    tableView.action = #selector(tableRowClicked)

    dataSource = NSTableViewDiffableDataSource<FolderPaletteFeature.Section, FolderPaletteFeature.Row>(
      tableView: tableView
    ) { [weak self] tableView, _, _, row in
      guard let self else { return NSView() }
      switch row {
      case .folder(let result):
        let cell =
          (tableView.makeView(withIdentifier: Self.cellIdentifier, owner: self) as? FolderResultCellView)
            ?? FolderResultCellView(identifier: Self.cellIdentifier)
        let icon = nsWorkspaceClient.icon(forFile: result.path)
        cell.configure(
          icon: icon,
          name: result.name,
          nameMatchRanges: store.state.nameMatchRanges(for: result),
          parentPath: store.state.parentPath(for: result),
          parentPathMatchRanges: store.state.parentPathMatchRanges(for: result),
        )
        return cell

      case .loading:
        let cell =
          (tableView.makeView(withIdentifier: Self.loadingIdentifier, owner: self) as? LoadingRowCellView)
            ?? LoadingRowCellView(identifier: Self.loadingIdentifier)
        cell.configure(title: FolderPaletteFeature.State.loadingTitle)
        return cell

      case .noResults:
        let cell =
          (tableView.makeView(withIdentifier: Self.noResultsIdentifier, owner: self) as? NoResultsCellView)
            ?? NoResultsCellView(identifier: Self.noResultsIdentifier)
        cell.configure(title: FolderPaletteFeature.State.noResultsTitle)
        return cell
      }
    }

    scrollView.documentView = tableView
    scrollView.drawsBackground = false
    scrollView.hasVerticalScroller = true
    scrollView.autohidesScrollers = true
  }

  private func makeSectionHeaderView(
    tableView: NSTableView,
    row _: Int,
    section: FolderPaletteFeature.Section,
  ) -> NSView {
    let header =
      (tableView.makeView(withIdentifier: Self.headerIdentifier, owner: self) as? FolderSectionHeaderCellView)
        ?? FolderSectionHeaderCellView(identifier: Self.headerIdentifier)
    header.configure(title: section.rawValue, icon: section.showsFinderIcon ? finderIcon : nil)
    return header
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

    let newSections = store.sections
    let showsNoResults = store.showsNoResultsRow
    let sectionsChanged = newSections != lastRenderedSections || showsNoResults != lastRenderedShowsNoResults
    let queryChanged = store.query != lastRenderedQuery
    lastRenderedSections = newSections
    lastRenderedShowsNoResults = showsNoResults
    lastRenderedQuery = store.query

    if sectionsChanged || queryChanged {
      dataSource?.sectionHeaderViewProvider = showsNoResults
        ? nil
        : { [weak self] tableView, row, section in
          guard let self else { return NSView() }
          return makeSectionHeaderView(tableView: tableView, row: row, section: section)
        }

      var snapshot = NSDiffableDataSourceSnapshot<FolderPaletteFeature.Section, FolderPaletteFeature.Row>()
      if showsNoResults {
        snapshot.appendSections([.noResults])
        snapshot.appendItems([.noResults], toSection: .noResults)
      } else {
        for group in newSections {
          snapshot.appendSections([group.section])
          snapshot.appendItems(group.rows, toSection: group.section)
        }
        if queryChanged {
          let allFolderRows = newSections.flatMap(\.items).map(FolderPaletteFeature.Row.folder)
          if !allFolderRows.isEmpty {
            snapshot.reloadItems(allFolderRows)
          }
        }
      }
      dataSource?.apply(snapshot, animatingDifferences: false)
    }

    if
      let selectedRow = store.selectedRow,
      let tableRow = dataSource?.row(forItemIdentifier: selectedRow),
      tableRow >= 0
    {
      let selectionChanged = tableView.selectedRow != tableRow
      if selectionChanged {
        tableView.selectRowIndexes(IndexSet(integer: tableRow), byExtendingSelection: false)
      }
      if selectionChanged || sectionsChanged {
        tableView.scrollRowToVisible(tableRow)
      }
    }
  }

  @objc
  private func closeButtonClicked() {
    store.send(.escapeKeyPressed)
  }

  @objc
  private func tableRowClicked() {
    guard let row = dataSource?.itemIdentifier(forRow: tableView.clickedRow) else { return }
    switch row {
    case .folder(let result):
      store.send(.resultRowTapped(result))
    case .loading:
      break
    case .noResults:
      store.send(.noResultsRowTapped)
    }
  }
}
