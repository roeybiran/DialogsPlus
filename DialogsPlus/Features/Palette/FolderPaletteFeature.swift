import ComposableArchitecture
import Core
import Foundation
import RBKit

// MARK: - FolderPaletteFeature

@Reducer
struct FolderPaletteFeature {

  // MARK: Internal

  enum Section: String, CaseIterable, Hashable, Sendable {
    case recents = "Recent Folders"
    case finderWindows = "Windows"
    case search = "Spotlight"
    case noResults = ""

    var showsFinderIcon: Bool {
      switch self {
      case .recents, .finderWindows:
        true
      case .search, .noResults:
        false
      }
    }
  }

  enum Row: Hashable, Sendable {
    case folder(FolderSearchResult)
    case loading(Section)
    case noResults
  }

  struct SectionGroup: Equatable, Sendable {
    let section: Section
    let items: [FolderSearchResult]
    var isLoading = false

    var rows: [Row] {
      if items.isEmpty, isLoading {
        return [.loading(section)]
      }
      return items.map(Row.folder)
    }
  }

  @ObservableState
  struct State: Equatable {

    // MARK: Internal

    static let loadingTitle = "Loading…"
    static let noResultsTitle = "No results in any category. Select to clear query."

    let dialog: ActiveDialog
    var finderWindowFolders = [FolderSearchResult]()
    var homeDirectory = ""
    var isLoadingFinderWindows = false
    var isSearching = false
    var query = ""
    var recentFolders = [FolderSearchResult]()
    var spotlightResults = [FolderSearchResult]()
    var sections = [SectionGroup]()
    var results: IdentifiedArrayOf<FolderSearchResult> = []
    var selectedIndex = 0

    var isSearchActive: Bool {
      !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isBusy: Bool {
      isSearching || isLoadingFinderWindows
    }

    var showsNoResultsRow: Bool {
      results.isEmpty && !isBusy
    }

    var selectedRow: Row? {
      if showsNoResultsRow {
        return .noResults
      }
      if let selectedResult {
        return .folder(selectedResult)
      }
      return nil
    }

    var selectedResult: FolderSearchResult? {
      guard results.indices.contains(selectedIndex) else { return results.first }
      return results[selectedIndex]
    }

    var preferredPaletteHeight: CGFloat {
      let headerAndDivider = CGFloat.PALETTE_HEADER_HEIGHT + .PALETTE_DIVIDER_HEIGHT
      let listHeight: CGFloat
      if showsNoResultsRow {
        listHeight = .PALETTE_ROW_HEIGHT + .PALETTE_INSET_TABLE_VERTICAL_PADDING
      } else {
        let rowCount = sections.reduce(0) { $0 + $1.rows.count }
        let sectionSpacing = CGFloat(max(0, sections.count - 1)) * .PALETTE_SECTION_GROUP_SPACING
        listHeight =
          CGFloat(sections.count) * (.PALETTE_SECTION_HEADER_HEIGHT + .PALETTE_ROW_SPACING)
            + CGFloat(rowCount) * (.PALETTE_ROW_HEIGHT + .PALETTE_ROW_SPACING)
            + sectionSpacing
            + .PALETTE_INSET_TABLE_VERTICAL_PADDING
      }
      return min(CGSize.PALETTE_PREFERRED_SIZE.height, max(.PALETTE_MIN_HEIGHT, headerAndDivider + listHeight))
    }

    static func filterWithFuzzyKit(
      _ folders: [FolderSearchResult],
      query: String,
    ) -> [FolderSearchResult] {
      let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else {
        return folders
      }

      return folders
        .enumerated()
        .compactMap { index, folder -> (index: Int, rank: Double, folder: FolderSearchResult)? in
          let nameRank = folder.name.rank(for: trimmed).rank
          let pathRank = folder.path.rank(for: trimmed).rank * .FUZZY_PATH_RANK_WEIGHT
          let bestRank = max(nameRank, pathRank)
          guard bestRank > 0 else { return nil }
          return (index: index, rank: bestRank, folder: folder)
        }
        .sorted { lhs, rhs in
          if lhs.rank != rhs.rank {
            return lhs.rank > rhs.rank
          }
          return lhs.index < rhs.index
        }
        .map(\.folder)
    }

    func nameMatchRanges(for result: FolderSearchResult) -> [NSRange] {
      let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return [] }
      let score = result.name.rank(for: trimmed)
      guard score.rank > 0 else { return [] }
      return Self.nsRanges(from: score.ranges, in: result.name)
    }

    func parentPathMatchRanges(for result: FolderSearchResult) -> [NSRange] {
      let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty, result.name.rank(for: trimmed).rank == 0 else { return [] }
      let parent = parentPath(for: result)
      let score = parent.rank(for: trimmed)
      guard score.rank > 0 else { return [] }
      return Self.nsRanges(from: score.ranges, in: parent)
    }

    func parentPath(for result: FolderSearchResult) -> String {
      let rawParent = (result.path as NSString).deletingLastPathComponent
      guard !rawParent.isEmpty else { return "/" }
      guard !homeDirectory.isEmpty else { return rawParent }
      if rawParent == homeDirectory {
        return "~"
      }
      if rawParent.hasPrefix(homeDirectory + "/") {
        return "~" + rawParent.dropFirst(homeDirectory.count)
      }
      return rawParent
    }

    mutating func applySnapshot(_ snapshot: CoreSnapshot) {
      recentFolders = snapshot.recentFolders
      finderWindowFolders = snapshot.finderWindows
      spotlightResults = snapshot.searchResults
      isSearching = snapshot.isSearching
      isLoadingFinderWindows = snapshot.isLoadingFinderWindows
      rebuildSections()
    }

    mutating func rebuildSections() {
      let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
      let isDirectPath = trimmed.hasPrefix("/") || trimmed.hasPrefix("~")

      var newSections = [SectionGroup]()
      var seen = Set<String>()

      func appendUnique(
        _ candidates: [FolderSearchResult],
        to section: Section,
        isLoading: Bool = false,
      ) {
        let unique = candidates.filter { seen.insert(($0.path as NSString).standardizingPath).inserted }
        if !unique.isEmpty || isLoading {
          newSections.append(SectionGroup(section: section, items: unique, isLoading: isLoading))
        }
      }

      if isDirectPath {
        appendUnique(spotlightResults, to: .search, isLoading: isSearching)
      } else {
        appendUnique(Self.filterWithFuzzyKit(recentFolders, query: trimmed), to: .recents)
        appendUnique(
          Self.filterWithFuzzyKit(finderWindowFolders, query: trimmed),
          to: .finderWindows,
          isLoading: isLoadingFinderWindows,
        )
        if !trimmed.isEmpty {
          appendUnique(spotlightResults, to: .search, isLoading: isSearching)
        }
      }

      sections = newSections
      results = IdentifiedArray(uniqueElements: newSections.flatMap(\.items))
      if selectedIndex >= results.count {
        selectedIndex = 0
      }
    }

    // MARK: Private

    private static func nsRanges(from ranges: [Range<Int>], in string: String) -> [NSRange] {
      ranges.compactMap { range in
        guard
          range.lowerBound >= 0,
          range.upperBound <= string.count,
          let start = string.index(string.startIndex, offsetBy: range.lowerBound, limitedBy: string.endIndex),
          let end = string.index(string.startIndex, offsetBy: range.upperBound, limitedBy: string.endIndex)
        else {
          return nil
        }
        return NSRange(start..<end, in: string)
      }
    }
  }

  enum Action {
    case clearQueryButtonTapped
    case delegate(Delegate)
    case escapeKeyPressed
    case moveSelection(Int)
    case noResultsRowTapped
    case onAppear
    case queryChanged(String)
    case resultRowTapped(FolderSearchResult)
    case returnKeyPressed

    @CasePathable
    enum Delegate {
      case dismissed(reactivateTarget: Bool)
      case selectedFolder(ActiveDialog, String)
    }
  }

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .clearQueryButtonTapped:
        state.query = ""
        state.selectedIndex = 0
        return applyQuery(state: &state)

      case .delegate:
        return .none

      case .escapeKeyPressed:
        return .merge(
          .cancel(id: CancelID.searchDebounce),
          .send(.delegate(.dismissed(reactivateTarget: true))),
        )

      case .moveSelection(let delta):
        guard !state.results.isEmpty else {
          state.selectedIndex = 0
          return .none
        }
        state.selectedIndex = min(max(state.selectedIndex + delta, 0), state.results.count - 1)
        return .none

      case .noResultsRowTapped:
        guard !state.query.isEmpty else { return .none }
        state.query = ""
        state.selectedIndex = 0
        return applyQuery(state: &state)

      case .onAppear:
        state.homeDirectory = fileManagerClient.homeDirectoryForCurrentUser().path
        return applyQuery(state: &state)

      case .queryChanged(let query):
        guard state.query != query else { return .none }
        state.query = query
        state.selectedIndex = 0
        return applyQuery(state: &state)

      case .resultRowTapped(let result):
        return .merge(
          .cancel(id: CancelID.searchDebounce),
          .send(.delegate(.selectedFolder(state.dialog, result.path))),
        )

      case .returnKeyPressed:
        if state.showsNoResultsRow {
          guard !state.query.isEmpty else { return .none }
          state.query = ""
          state.selectedIndex = 0
          return applyQuery(state: &state)
        }
        guard let selected = state.selectedResult else { return .none }
        return .merge(
          .cancel(id: CancelID.searchDebounce),
          .send(.delegate(.selectedFolder(state.dialog, selected.path))),
        )
      }
    }
  }

  // MARK: Private

  private nonisolated enum CancelID: Hashable {
    case searchDebounce
  }

  @Dependency(\.continuousClock) private var continuousClock
  @Dependency(\.coreServiceClient) private var coreServiceClient
  @Dependency(\.fileManagerClient) private var fileManagerClient

  private func cancelSearchEffect() -> Effect<Action> {
    .merge(
      .cancel(id: CancelID.searchDebounce),
      .run { [coreServiceClient] _ in
        await coreServiceClient.performCommand(command: .cancelSearch)
      },
    )
  }

  private func applyQuery(state: inout State) -> Effect<Action> {
    let trimmed = state.query.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !trimmed.isEmpty else {
      state.isSearching = false
      state.spotlightResults = []
      state.rebuildSections()
      return cancelSearchEffect()
    }

    let isDirectPath = trimmed.hasPrefix("/") || trimmed.hasPrefix("~")
    state.isSearching = !isDirectPath
    state.spotlightResults = []
    state.rebuildSections()

    let query = state.query
    return .run { [continuousClock, coreServiceClient] _ in
      if !isDirectPath {
        try await continuousClock.sleep(for: .SEARCH_DEBOUNCE_INTERVAL)
      }
      await coreServiceClient.performCommand(command: .searchFolders(query: query))
    }
    .cancellable(id: CancelID.searchDebounce, cancelInFlight: true)
  }
}

extension FolderPaletteFeature.State {
  init(
    dialog: ActiveDialog,
    recentFolders: [FolderSearchResult],
    finderWindows: [FolderSearchResult],
    isLoadingFinderWindows: Bool = false,
  ) {
    self.dialog = dialog
    self.recentFolders = recentFolders
    finderWindowFolders = finderWindows
    self.isLoadingFinderWindows = isLoadingFinderWindows
    rebuildSections()
  }
}
