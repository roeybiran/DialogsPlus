import Foundation

public nonisolated struct FolderSearchResult: Identifiable, Hashable, Sendable {

  // MARK: Lifecycle

  public init(
    path: String,
    name: String,
    lastUsedDate: Date? = nil,
  ) {
    self.path = path
    self.name = name
    self.lastUsedDate = lastUsedDate
  }

  // MARK: Public

  public let path: String
  public let name: String
  public let lastUsedDate: Date?

  public var id: String {
    path
  }
}
