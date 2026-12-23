import Foundation

nonisolated struct SpotlightFolderItem: Equatable, Sendable {
  let path: String
  let name: String
  let lastUsedDate: Date?
}
