import ComposableArchitecture
import Foundation

@Reducer
struct FolderPalette {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    let dialog: ActiveDialog
    var finderRecentFolders = [FolderSearchResult]()
    var isSearching = false
    var query = ""
    var results: IdentifiedArrayOf<FolderSearchResult> = []
    var selectedIndex = 0

    var isSearchActive: Bool {
      !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var sectionHeaderTitle: String {
      isSearchActive ? "Search Results" : "Recent Folders"
    }

    var selectedResult: FolderSearchResult? {
      guard results.indices.contains(selectedIndex) else { return results.first }
      return results[selectedIndex]
    }
  }

  enum Action {
    case clearQueryButtonTapped
    case delegate(Delegate)
    case escapeKeyPressed
    case moveSelection(Int)
    case onAppear
    case queryChanged(String)
    case resultRowTapped(FolderSearchResult)
    case returnKeyPressed
    case searchResultsUpdated(FolderSearchUpdate)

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
        return runSearch(query: "", state: &state)

      case .delegate:
        return .none

      case .escapeKeyPressed:
        return .merge(
          .cancel(id: CancelID.search),
          .send(.delegate(.dismissed(reactivateTarget: true))),
        )

      case .moveSelection(let delta):
        guard !state.results.isEmpty else {
          state.selectedIndex = 0
          return .none
        }
        state.selectedIndex = min(max(state.selectedIndex + delta, 0), state.results.count - 1)
        return .none

      case .onAppear:
        state.finderRecentFolders = finderRecentFoldersClient.recentFolders()
        return runSearch(query: state.query, state: &state)

      case .queryChanged(let query):
        state.query = query
        state.selectedIndex = 0
        return runSearch(query: query, state: &state)

      case .resultRowTapped(let result):
        return .merge(
          .cancel(id: CancelID.search),
          .send(.delegate(.selectedFolder(state.dialog, result.path))),
        )

      case .returnKeyPressed:
        guard let selected = state.selectedResult else { return .none }
        return .merge(
          .cancel(id: CancelID.search),
          .send(.delegate(.selectedFolder(state.dialog, selected.path))),
        )

      case .searchResultsUpdated(let update):
        let merged = mergeWithFinderRecents(
          spotlightResults: update.results,
          query: state.query,
          finderRecents: state.finderRecentFolders,
        )
        state.results = IdentifiedArray(uniqueElements: merged)
        if state.selectedIndex >= state.results.count {
          state.selectedIndex = 0
        }
        if update.isFinished {
          state.isSearching = false
        }
        return .none
      }
    }
  }

  // MARK: Private

  private nonisolated enum CancelID: Hashable {
    case search
  }

  @Dependency(\.continuousClock) private var clock
  @Dependency(\.finderRecentFoldersClient) private var finderRecentFoldersClient
  @Dependency(\.folderSearchClient) private var folderSearchClient

  private func runSearch(query: String, state: inout State) -> Effect<Action> {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

    if trimmed.isEmpty {
      state.isSearching = false
      state.results = IdentifiedArray(uniqueElements: state.finderRecentFolders)
      return .cancel(id: CancelID.search)
    }

    let isDirectPath = DirectPathResolver.isDirectPathQuery(trimmed)
    state.isSearching = !isDirectPath

    if !isDirectPath {
      let matchingRecents = matchingFinderRecents(for: trimmed, in: state.finderRecentFolders)
      if !matchingRecents.isEmpty {
        state.results = IdentifiedArray(uniqueElements: matchingRecents)
      }
    }

    return .run { [clock, folderSearchClient] send in
      if !isDirectPath {
        try await clock.sleep(for: .milliseconds(90))
      }
      for await update in await folderSearchClient.search(query) {
        await send(.searchResultsUpdated(update))
      }
    }
    .cancellable(id: CancelID.search, cancelInFlight: true)
  }

  private func matchingFinderRecents(
    for trimmedQuery: String,
    in finderRecents: [FolderSearchResult],
  ) -> [FolderSearchResult] {
    guard !trimmedQuery.isEmpty else {
      return finderRecents
    }
    return finderRecents.filter {
      $0.name.localizedCaseInsensitiveContains(trimmedQuery)
    }
  }

  private func mergeWithFinderRecents(
    spotlightResults: [FolderSearchResult],
    query: String,
    finderRecents: [FolderSearchResult],
  ) -> [FolderSearchResult] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if DirectPathResolver.isDirectPathQuery(trimmed) {
      return spotlightResults
    }

    let leadingRecents = matchingFinderRecents(for: trimmed, in: finderRecents)
    var seen = Set(leadingRecents.map { ($0.path as NSString).standardizingPath })
    var merged = leadingRecents

    for result in spotlightResults {
      let key = (result.path as NSString).standardizingPath
      if seen.insert(key).inserted {
        merged.append(result)
      }
    }

    return merged
  }
}
