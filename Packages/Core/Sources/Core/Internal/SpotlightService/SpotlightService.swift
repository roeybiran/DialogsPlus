import Dependencies
import Foundation
import RBKit

actor SpotlightService {

  // MARK: Internal

  static func isDirectPathQuery(_ query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.hasPrefix("/") || trimmed.hasPrefix("~")
  }

  func search(_ rawQuery: String) async -> AsyncStream<(results: [FolderSearchResult], isFinished: Bool)> {
    let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    let home = fileManagerClient.homeDirectoryForCurrentUser().path

    if Self.isDirectPathQuery(trimmed) {
      let resolved = resolveDirectPath(query: trimmed, homeDirectory: home, limit: 20)
      return AsyncStream { continuation in
        continuation.yield((results: resolved, isFinished: true))
        continuation.finish()
      }
    }

    let rawStream = await spotlightQueryClient.searchFolders(query: trimmed)
    return AsyncStream { continuation in
      let task = Task {
        for await update in rawStream {
          let candidates = update.items.map {
            FolderSearchResult(
              path: $0.path,
              name: $0.name,
              lastUsedDate: $0.lastUsedDate,
            )
          }
          let ranked = rank(candidates, for: trimmed, limit: 20)
          continuation.yield((results: ranked, isFinished: update.isFinished))
        }
        continuation.finish()
      }

      continuation.onTermination = { _ in
        task.cancel()
      }
    }
  }

  // MARK: Private

  @Dependency(\.fileManagerClient) private var fileManagerClient
  @Dependency(\.spotlightQueryClient) private var spotlightQueryClient
  @Dependency(\.urlClient) private var urlClient

  private func resolveDirectPath(
    query: String,
    homeDirectory: String,
    limit: Int,
  ) -> [FolderSearchResult] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard Self.isDirectPathQuery(trimmed) else { return [] }

    let expanded = expandTilde(trimmed, homeDirectory: homeDirectory)
    var results = [FolderSearchResult]()
    var seen = Set<String>()

    let isExpandedDir =
      (try? urlClient.resourceValues(url: URL(fileURLWithPath: expanded), keys: [.isDirectoryKey]).isDirectory) == true
    if isExpandedDir {
      let standardized = (expanded as NSString).standardizingPath
      let name = standardized == "/" ? "/" : (standardized as NSString).lastPathComponent
      results.append(FolderSearchResult(path: standardized, name: name))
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
      (try? fileManagerClient.contentsOfDirectory(
        url: dirURL,
        keys: [.isDirectoryKey, .isPackageKey],
        options: namePrefix.hasPrefix(".") ? [] : [.skipsHiddenFiles],
      )) ?? []

    let matchingSubdirs = contents
      .filter { url in
        let values = try? urlClient.resourceValues(url: url, keys: [.isDirectoryKey, .isPackageKey])
        guard values?.isDirectory == true, values?.isPackage != true else { return false }
        if namePrefix.isEmpty { return true }
        return url.lastPathComponent.lowercased().hasPrefix(namePrefix)
      }
      .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

    for url in matchingSubdirs {
      guard results.count < limit else { break }
      let standardized = (url.path as NSString).standardizingPath
      guard seen.insert(standardized).inserted else { continue }
      results.append(FolderSearchResult(path: standardized, name: url.lastPathComponent))
    }

    return results
  }

  private func expandTilde(_ path: String, homeDirectory: String) -> String {
    if path == "~" {
      return homeDirectory
    }
    if path.hasPrefix("~/") {
      return homeDirectory + String(path.dropFirst())
    }
    return path
  }

  private func rank(
    _ candidates: [FolderSearchResult],
    for query: String,
    limit: Int,
  ) -> [FolderSearchResult] {
    let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

    var uniqueByPath = [String: FolderSearchResult]()
    for candidate in candidates {
      let key = (candidate.path as NSString).standardizingPath
      if let existing = uniqueByPath[key] {
        let existingDate = existing.lastUsedDate ?? .distantPast
        let newDate = candidate.lastUsedDate ?? .distantPast
        if newDate > existingDate {
          uniqueByPath[key] = candidate
        }
      } else {
        uniqueByPath[key] = candidate
      }
    }

    let sorted = uniqueByPath.values.sorted { lhs, rhs in
      let lhsScore = score(lhs, normalizedQuery: normalizedQuery)
      let rhsScore = score(rhs, normalizedQuery: normalizedQuery)
      if lhsScore != rhsScore {
        return lhsScore < rhsScore
      }

      let lhsDate = lhs.lastUsedDate ?? .distantPast
      let rhsDate = rhs.lastUsedDate ?? .distantPast
      if lhsDate != rhsDate {
        return lhsDate > rhsDate
      }

      let lhsDepth = pathDepth(lhs.path)
      let rhsDepth = pathDepth(rhs.path)
      if lhsDepth != rhsDepth {
        return lhsDepth < rhsDepth
      }

      return lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
    }

    return Array(sorted.prefix(limit))
  }

  private func score(_ result: FolderSearchResult, normalizedQuery: String) -> Int {
    var penalty = isLowSignalPath(result.path) ? 10 : 0

    guard !normalizedQuery.isEmpty else {
      return penalty
    }

    let name = result.name.lowercased()
    if name == normalizedQuery {
      penalty += 0
    } else if name.hasPrefix(normalizedQuery) {
      penalty += 1
    } else if matchesWordBoundary(name: name, query: normalizedQuery) {
      penalty += 2
    } else if name.contains(normalizedQuery) {
      penalty += 3
    } else {
      penalty += 4
    }

    return penalty
  }

  private func matchesWordBoundary(name: String, query: String) -> Bool {
    let delimiters = CharacterSet.alphanumerics.inverted
    let parts = name.components(separatedBy: delimiters)
    return parts.contains { $0.hasPrefix(query) }
  }

  private func isLowSignalPath(_ path: String) -> Bool {
    path.contains("/.")
      || path.contains("/Library/")
      || path.contains("/node_modules/")
      || path.contains("/DerivedData/")
  }

  private func pathDepth(_ path: String) -> Int {
    path.split(separator: "/").count
  }
}
