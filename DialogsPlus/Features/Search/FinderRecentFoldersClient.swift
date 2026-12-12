import CoreFoundation
import Dependencies
import DependenciesMacros
import Foundation

// MARK: - FinderRecentFoldersClient

@DependencyClient
nonisolated struct FinderRecentFoldersClient: Sendable {
  var recentFolders: @Sendable () -> [FolderSearchResult] = { [] }
}

// MARK: DependencyKey

nonisolated extension FinderRecentFoldersClient: DependencyKey {

  static var liveValue: Self {
    Self(
      recentFolders: {
        let finderBundleID = "com.apple.finder" as CFString
        CFPreferencesAppSynchronize(finderBundleID)

        let rawBookmarks =
          (CFPreferencesCopyAppValue("FXRecentFolders" as CFString, finderBundleID) as? [[String: Any]]) ?? []
        let bookmarks: [(name: String?, data: Data)] = rawBookmarks.compactMap { entry in
          guard let data = entry["file-bookmark"] as? Data else { return nil }
          return (name: entry["name"] as? String, data: data)
        }

        let historyPaths =
          (CFPreferencesCopyAppValue("GoToFieldHistory" as CFString, finderBundleID) as? [String]) ?? []

        let fileManager = FileManager.default
        return FinderRecentFoldersParser.parse(
          bookmarks: bookmarks,
          historyPaths: historyPaths,
          resolveBookmark: { data in
            var isStale = false
            return try? URL(
              resolvingBookmarkData: data,
              options: [.withoutUI, .withoutMounting],
              relativeTo: nil,
              bookmarkDataIsStale: &isStale,
            ).path
          },
          isDirectory: { path in
            var isDir: ObjCBool = false
            return fileManager.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
          },
        )
      }
    )
  }

  static var testValue: Self {
    Self()
  }
}

nonisolated extension DependencyValues {
  var finderRecentFoldersClient: FinderRecentFoldersClient {
    get { self[FinderRecentFoldersClient.self] }
    set { self[FinderRecentFoldersClient.self] = newValue }
  }
}

// MARK: - FinderRecentFoldersParser

nonisolated enum FinderRecentFoldersParser {

  // MARK: Internal

  static func parse(
    bookmarks: [(name: String?, data: Data)],
    historyPaths: [String],
    resolveBookmark: (Data) -> String?,
    isDirectory: (String) -> Bool,
    homeDirectory: String = NSHomeDirectory(),
  ) -> [FolderSearchResult] {
    var results = [FolderSearchResult]()
    var seen = Set<String>()

    for entry in bookmarks {
      guard let rawPath = resolveBookmark(entry.data) else { continue }
      let standardized = (rawPath as NSString).standardizingPath
      guard isDirectory(standardized), seen.insert(standardized).inserted else { continue }

      let fallbackName = standardized == "/" ? "/" : (standardized as NSString).lastPathComponent
      let name = (entry.name?.isEmpty == false ? entry.name : nil) ?? fallbackName
      results.append(FolderSearchResult(path: standardized, name: name, lastUsedDate: nil))
    }

    for rawPath in historyPaths {
      let expanded = expandTilde(rawPath, homeDirectory: homeDirectory)
      let standardized = (expanded as NSString).standardizingPath
      guard isDirectory(standardized), seen.insert(standardized).inserted else { continue }

      let name = standardized == "/" ? "/" : (standardized as NSString).lastPathComponent
      results.append(FolderSearchResult(path: standardized, name: name, lastUsedDate: nil))
    }

    return results
  }

  // MARK: Private

  private static func expandTilde(_ path: String, homeDirectory: String) -> String {
    if path == "~" {
      return homeDirectory
    }
    if path.hasPrefix("~/") {
      return homeDirectory + String(path.dropFirst())
    }
    return path
  }
}
