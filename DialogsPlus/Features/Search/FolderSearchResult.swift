import Foundation

struct FolderSearchResult: Identifiable, Hashable, Sendable {
  let path: String
  let name: String
  let lastUsedDate: Date?

  var id: String {
    path
  }

  func abbreviatedParentPath(homeDirectory: String = NSHomeDirectory()) -> String {
    let parent = (path as NSString).deletingLastPathComponent
    if parent == homeDirectory {
      return "~"
    }
    if parent.hasPrefix(homeDirectory + "/") {
      return "~" + parent.dropFirst(homeDirectory.count)
    }
    return parent.isEmpty ? "/" : parent
  }
}
