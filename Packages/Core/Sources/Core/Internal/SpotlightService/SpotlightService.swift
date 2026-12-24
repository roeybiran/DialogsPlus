import Dependencies
@preconcurrency import Foundation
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
      let resolved = resolveDirectPath(query: trimmed, homeDirectory: home, limit: .spotlightResultLimit)
      return AsyncStream { continuation in
        continuation.yield((results: resolved, isFinished: true))
        continuation.finish()
      }
    }

    let cutoff: Date? = trimmed.isEmpty
      ? (calendar.date(byAdding: .day, value: .spotlightRecentCutoffDays, to: now) ?? now)
      : nil
    let notificationCenter = notificationCenter
    let nsMetadataQueryClient = nsMetadataQueryClient
    let (stream, continuation) = AsyncStream.makeStream(of: (results: [FolderSearchResult], isFinished: Bool).self)
    let stop: @MainActor @Sendable () -> Void = await MainActor.run {
      let query = NSMetadataQuery()
      query.predicate = Self.makePredicate(for: trimmed, cutoff: cutoff)
      query.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemLastUsedDateKey, ascending: false)]

      let emit: @MainActor (Bool) -> Void = { isFinished in
        nsMetadataQueryClient.disableUpdates(query: query)
        let rawResults = nsMetadataQueryClient.results(query: query)
        nsMetadataQueryClient.enableUpdates(query: query)
        let items = (rawResults as? [NSMetadataItem]) ?? []
        let candidates = Self.extractFolders(from: items, maxCount: .spotlightMaxExtractedItems)
        let ranked = Self.rank(candidates, for: trimmed, limit: .spotlightResultLimit)
        continuation.yield((results: ranked, isFinished: isFinished))
      }

      let finishObserver = notificationCenter.addObserver(
        forName: .NSMetadataQueryDidFinishGathering,
        object: query,
        queue: .main,
      ) { _ in
        MainActor.assumeIsolated { emit(true) }
      }
      let updateObserver = notificationCenter.addObserver(
        forName: .NSMetadataQueryDidUpdate,
        object: query,
        queue: .main,
      ) { _ in
        MainActor.assumeIsolated { emit(false) }
      }

      _ = nsMetadataQueryClient.start(query: query)

      return { @MainActor in
        notificationCenter.removeObserver(finishObserver)
        notificationCenter.removeObserver(updateObserver)
        nsMetadataQueryClient.stop(query: query)
      }
    }

    continuation.onTermination = { _ in
      Task { @MainActor in
        stop()
      }
    }

    return stream
  }

  // MARK: Private

  @Dependency(\.calendar) private var calendar
  @Dependency(\.date.now) private var now
  @Dependency(\.fileManagerClient) private var fileManagerClient
  @Dependency(\.notificationCenter) private var notificationCenter
  @Dependency(\.nsMetadataQueryClient) private var nsMetadataQueryClient
  @Dependency(\.urlClient) private var urlClient

  @MainActor
  private static func makePredicate(for queryText: String, cutoff: Date?) -> NSPredicate {
    if queryText.isEmpty, let cutoff {
      return NSPredicate(
        format: "%K == %@ AND %K >= %@",
        NSMetadataItemContentTypeKey,
        "public.folder",
        NSMetadataItemLastUsedDateKey,
        cutoff as NSDate,
      )
    }

    return NSPredicate(
      format: "%K == %@ AND (%K CONTAINS[cd] %@ OR %K CONTAINS[cd] %@)",
      NSMetadataItemContentTypeKey,
      "public.folder",
      NSMetadataItemDisplayNameKey,
      queryText,
      NSMetadataItemFSNameKey,
      queryText,
    )
  }

  @MainActor
  private static func extractFolders(from items: [NSMetadataItem], maxCount: Int) -> [FolderSearchResult] {
    items.prefix(maxCount).compactMap { item in
      guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String else {
        return nil
      }
      let name =
        (item.value(forAttribute: NSMetadataItemDisplayNameKey) as? String)
          ?? (path as NSString).lastPathComponent
      let lastUsedDate = item.value(forAttribute: NSMetadataItemLastUsedDateKey) as? Date
      return FolderSearchResult(path: path, name: name, lastUsedDate: lastUsedDate)
    }
  }

  private static func rank(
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

  private static func score(_ result: FolderSearchResult, normalizedQuery: String) -> Int {
    var penalty = isLowSignalPath(result.path) ? Int.spotlightLowSignalPathPenalty : 0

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

}
