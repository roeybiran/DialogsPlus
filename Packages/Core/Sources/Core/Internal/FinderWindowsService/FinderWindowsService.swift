import Dependencies
@preconcurrency import Foundation
import RBKit

struct FinderWindowsService: Sendable {

  // MARK: Internal

  func openFolders() -> [FolderSearchResult] {
    guard
      !nsRunningApplicationClient.runningApplications(withBundleIdentifier: "com.apple.finder").isEmpty,
      let script = NSAppleScript(source: Self.openFoldersScriptSource)
    else {
      return []
    }

    var error: NSDictionary?
    let descriptor = nsAppleScriptClient.executeAndReturnError(script: script, errorInfo: &error)
    guard error == nil, descriptor.numberOfItems > 0 else {
      return []
    }

    var seen = Set<String>()
    var results = [FolderSearchResult]()

    for index in 1...descriptor.numberOfItems {
      guard let raw = descriptor.atIndex(index)?.stringValue else { continue }
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
      let isDir = (try? urlClient.resourceValues(url: URL(fileURLWithPath: standardized), keys: [.isDirectoryKey]).isDirectory) ==
        true
      guard isDir, seen.insert(standardized).inserted else { continue }

      let name = (standardized as NSString).lastPathComponent
      let displayName = name.isEmpty ? standardized : name
      results.append(FolderSearchResult(path: standardized, name: displayName))
    }

    return results
  }

  // MARK: Private

  private static let openFoldersScriptSource = """
    tell application "Finder"
      set out to {}
      repeat with w in (get every Finder window)
        try
          set end of out to POSIX path of ((target of w) as alias)
        end try
      end repeat
      return out
    end tell
    """

  @Dependency(\.nsAppleScriptClient) private var nsAppleScriptClient
  @Dependency(\.nsRunningApplicationClient) private var nsRunningApplicationClient
  @Dependency(\.urlClient) private var urlClient
}
