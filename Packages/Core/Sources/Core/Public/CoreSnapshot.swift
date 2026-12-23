import Foundation

public nonisolated struct CoreSnapshot: Equatable, Sendable {
  public init(
    activeDialog: ActiveDialog? = nil,
    recentFolders: [FolderSearchResult] = [],
    finderWindows: [FolderSearchResult] = [],
    searchResults: [FolderSearchResult] = [],
    isSearching: Bool = false,
  ) {
    self.activeDialog = activeDialog
    self.recentFolders = recentFolders
    self.finderWindows = finderWindows
    self.searchResults = searchResults
    self.isSearching = isSearching
  }

  public var activeDialog: ActiveDialog?
  public var recentFolders: [FolderSearchResult]
  public var finderWindows: [FolderSearchResult]
  public var searchResults: [FolderSearchResult]
  public var isSearching: Bool
}
