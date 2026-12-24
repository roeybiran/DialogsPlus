import ComposableArchitecture
import Core
import Foundation
import RBKit

// MARK: - FolderPaletteFeature

@Reducer
struct FolderPaletteFeature {

  // MARK: Internal

  enum Scope: String, CaseIterable, Equatable, Sendable {
    case recents = "Recents"
    case finder = "Finder Windows"
    case search = "Search"
  }

  @ObservableState
  struct State: Equatable {
    struct EmptyState: Equatable, Sendable {
      let systemImage: String
      let title: String
      let description: String?
    }

    let dialog: ActiveDialog
    var finderWindowFolders = [FolderSearchResult]()
    var homeDirectory = ""
    var isLoadingFinderWindows = false
    var isSearching = false
    var query = ""
    var recentFolders = [FolderSearchResult]()
    var results: IdentifiedArrayOf<FolderSearchResult> = []
    var selectedIndex = 0
    var selectedScope = Scope.recents

    var isSearchActive: Bool {
      !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var selectedRow: Int? {
      results.indices.contains(selectedIndex) ? selectedIndex : nil
    }

    var selectedResult: FolderSearchResult? {
      if let selectedRow {
        return results[selectedRow]
      }
      return results.first
    }

    var emptyState: EmptyState? {
      guard results.isEmpty else { return nil }
      if isSearching {
        return selectedScope == .finder
          ? EmptyState(systemImage: "finder", title: "Loading Finder Windows…", description: nil)
          : EmptyState(systemImage: "magnifyingglass", title: "Searching…", description: nil)
      }
      switch selectedScope {
      case .recents:
        return EmptyState(
          systemImage: "clock",
          title: "No Recent Folders",
          description: "Folders you visit in Finder will appear here.",
        )

      case .finder:
        return EmptyState(
          systemImage: "finder",
          title: "No Open Finder Windows",
          description: "Open a Finder window to jump to its folder.",
        )

      case .search:
        return isSearchActive
          ? EmptyState(
            systemImage: "magnifyingglass",
            title: "No Results",
            description: "Try a different folder name or path.",
          )
          : EmptyState(
            systemImage: "magnifyingglass",
            title: "Search Folders",
            description: "Type a folder name or path like ~/Developer.",
          )
      }
    }

    static func matchingRecentFolders(
      for trimmedQuery: String,
      in recentFolders: [FolderSearchResult],
    ) -> [FolderSearchResult] {
      guard !trimmedQuery.isEmpty else {
        return recentFolders
      }
      return recentFolders.filter {
        $0.name.localizedCaseInsensitiveContains(trimmedQuery)
      }
    }

    static func mergeWithRecentFolders(
      spotlightResults: [FolderSearchResult],
      query: String,
      recentFolders: [FolderSearchResult],
    ) -> [FolderSearchResult] {
      let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
        return spotlightResults
      }

      let leadingRecents = matchingRecentFolders(for: trimmed, in: recentFolders)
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
      isLoadingFinderWindows = snapshot.isLoadingFinderWindows
      switch selectedScope {
      case .recents:
        results = IdentifiedArray(uniqueElements: snapshot.recentFolders)
        isSearching = false

      case .finder:
        results = IdentifiedArray(uniqueElements: snapshot.finderWindows)
        isSearching = snapshot.isLoadingFinderWindows

      case .search:
        let merged = Self.mergeWithRecentFolders(
          spotlightResults: snapshot.searchResults,
          query: query,
          recentFolders: snapshot.recentFolders,
        )
        results = IdentifiedArray(uniqueElements: merged)
        isSearching = snapshot.isSearching
      }
      if selectedIndex >= results.count {
        selectedIndex = 0
      }
    }

  }

  enum Action {
    case clearQueryButtonTapped
    case cycleScope(Int)
    case delegate(Delegate)
    case escapeKeyPressed
    case moveSelection(Int)
    case onAppear
    case queryChanged(String)
    case resultRowTapped(FolderSearchResult)
    case returnKeyPressed
    case scopeSelected(Scope)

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
        state.selectedScope = .recents
        state.selectedIndex = 0
        return runSearch(query: "", state: &state)

      case .cycleScope(let delta):
        let scopes = Scope.allCases
        guard let currentIndex = scopes.firstIndex(of: state.selectedScope) else { return .none }
        let nextIndex = (currentIndex + delta + scopes.count) % scopes.count
        return .send(.scopeSelected(scopes[nextIndex]))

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

      case .onAppear:
        state.homeDirectory = fileManagerClient.homeDirectoryForCurrentUser().path
        state.selectedScope = state.isSearchActive ? .search : .recents
        return runSearch(query: state.query, state: &state)

      case .queryChanged(let query):
        guard state.query != query else { return .none }
        state.query = query
        state.selectedIndex = 0
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        state.selectedScope = trimmed.isEmpty ? .recents : .search
        return runSearch(query: query, state: &state)

      case .resultRowTapped(let result):
        return .merge(
          .cancel(id: CancelID.searchDebounce),
          .send(.delegate(.selectedFolder(state.dialog, result.path))),
        )

      case .returnKeyPressed:
        guard let selected = state.selectedResult else { return .none }
        return .merge(
          .cancel(id: CancelID.searchDebounce),
          .send(.delegate(.selectedFolder(state.dialog, selected.path))),
        )

      case .scopeSelected(let scope):
        guard state.selectedScope != scope else { return .none }
        state.selectedScope = scope
        state.selectedIndex = 0
        switch scope {
        case .recents:
          state.query = ""
          state.isSearching = false
          state.results = IdentifiedArray(uniqueElements: state.recentFolders)
          return cancelSearchEffect()

        case .finder:
          state.query = ""
          state.isSearching = state.isLoadingFinderWindows
          state.results = IdentifiedArray(uniqueElements: state.finderWindowFolders)
          return cancelSearchEffect()

        case .search:
          if state.isSearchActive {
            return runSearch(query: state.query, state: &state)
          }
          state.isSearching = false
          state.results = []
          return cancelSearchEffect()
        }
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

  private func runSearch(query: String, state: inout State) -> Effect<Action> {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

    if trimmed.isEmpty {
      state.isSearching = false
      state.results =
        switch state.selectedScope {
        case .recents:
          IdentifiedArray(uniqueElements: state.recentFolders)
        case .finder:
          IdentifiedArray(uniqueElements: state.finderWindowFolders)
        case .search:
          []
        }
      return cancelSearchEffect()
    }

    let isDirectPath = trimmed.hasPrefix("/") || trimmed.hasPrefix("~")
    state.isSearching = !isDirectPath

    if !isDirectPath {
      let matchingRecents = State.matchingRecentFolders(for: trimmed, in: state.recentFolders)
      if !matchingRecents.isEmpty {
        state.results = IdentifiedArray(uniqueElements: matchingRecents)
      }
    }

    return .run { [continuousClock, coreServiceClient] _ in
      if !isDirectPath {
        try await continuousClock.sleep(for: .searchDebounceInterval)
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
    results = IdentifiedArray(uniqueElements: recentFolders)
  }
}
