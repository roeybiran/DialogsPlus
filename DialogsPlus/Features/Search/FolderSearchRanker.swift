import Foundation

enum FolderSearchRanker {

  // MARK: Internal

  static func rank(
    _ candidates: [FolderSearchResult],
    for query: String,
    limit: Int = 20,
  ) -> [FolderSearchResult] {
    let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

    // Deduplicate by standardized path, keeping the most recent metadata if duplicated.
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

  // MARK: Private

  private static func score(_ result: FolderSearchResult, normalizedQuery: String) -> Int {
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

  private static func matchesWordBoundary(name: String, query: String) -> Bool {
    let delimiters = CharacterSet.alphanumerics.inverted
    let parts = name.components(separatedBy: delimiters)
    return parts.contains { $0.hasPrefix(query) }
  }

  private static func isLowSignalPath(_ path: String) -> Bool {
    path.contains("/.")
      || path.contains("/Library/")
      || path.contains("/node_modules/")
      || path.contains("/DerivedData/")
  }

  private static func pathDepth(_ path: String) -> Int {
    path.split(separator: "/").count
  }
}
