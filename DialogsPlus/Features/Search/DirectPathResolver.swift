import Foundation

enum DirectPathResolver {

  // MARK: Internal

  static func isDirectPathQuery(_ query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.hasPrefix("/") || trimmed.hasPrefix("~")
  }

  static func resolve(
    query: String,
    homeDirectory: String = NSHomeDirectory(),
    limit: Int = 20,
  ) -> [FolderSearchResult] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard isDirectPathQuery(trimmed) else { return [] }

    let expanded = expandTilde(trimmed, homeDirectory: homeDirectory)
    let fileManager = FileManager.default

    var results = [FolderSearchResult]()
    var seen = Set<String>()

    var isDir: ObjCBool = false
    if fileManager.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue {
      let standardized = (expanded as NSString).standardizingPath
      let name = standardized == "/" ? "/" : (standardized as NSString).lastPathComponent
      results.append(FolderSearchResult(path: standardized, name: name, lastUsedDate: nil))
      seen.insert(standardized)
    }

    let searchDir: String
    let namePrefix: String
    if expanded.hasSuffix("/") {
      searchDir = expanded
      namePrefix = ""
    } else {
      searchDir = (expanded as NSString).deletingLastPathComponent
      namePrefix = (expanded as NSString).lastPathComponent.lowercased()
    }

    let dirURL = URL(fileURLWithPath: searchDir.isEmpty ? "/" : searchDir)
    let contents =
      (try? fileManager.contentsOfDirectory(
        at: dirURL,
        includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
        options: namePrefix.hasPrefix(".") ? [] : [.skipsHiddenFiles],
      )) ?? []

    let matchingSubdirs = contents
      .filter { url in
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        guard values?.isDirectory == true, values?.isPackage != true else { return false }
        if namePrefix.isEmpty { return true }
        return url.lastPathComponent.lowercased().hasPrefix(namePrefix)
      }
      .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

    for url in matchingSubdirs {
      guard results.count < limit else { break }
      let standardized = (url.path as NSString).standardizingPath
      guard seen.insert(standardized).inserted else { continue }
      results.append(FolderSearchResult(path: standardized, name: url.lastPathComponent, lastUsedDate: nil))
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
