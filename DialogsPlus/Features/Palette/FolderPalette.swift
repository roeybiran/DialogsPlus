import ComposableArchitecture
import Foundation

@Reducer
struct FolderPalette {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    let dialog: ActiveDialog
    var isSearching = false
    var query = ""
    var results: IdentifiedArrayOf<FolderSearchResult> = []
    var selectedIndex = 0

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
        let count = state.results.count
        state.selectedIndex = (state.selectedIndex + delta + count) % count
        return .none

      case .onAppear:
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
        state.results = IdentifiedArray(uniqueElements: update.results)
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
  @Dependency(\.folderSearchClient) private var folderSearchClient

  private func runSearch(query: String, state: inout State) -> Effect<Action> {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let shouldDebounce = !trimmed.isEmpty && !DirectPathResolver.isDirectPathQuery(trimmed)
    state.isSearching = !DirectPathResolver.isDirectPathQuery(trimmed)

    return .run { [clock, folderSearchClient] send in
      if shouldDebounce {
        try await clock.sleep(for: .milliseconds(90))
      }
      for await update in await folderSearchClient.search(query) {
        await send(.searchResultsUpdated(update))
      }
    }
    .cancellable(id: CancelID.search, cancelInFlight: true)
  }
}
