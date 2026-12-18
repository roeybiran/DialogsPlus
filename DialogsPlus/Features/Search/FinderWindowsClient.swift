import AppKit
import ApplicationServices
import Dependencies
import DependenciesMacros
import Foundation
import OSLog

// MARK: - FinderWindowsClient

@DependencyClient
nonisolated struct FinderWindowsClient: Sendable {
  var openFolders: @Sendable () async -> [FolderSearchResult] = { [] }
}

// MARK: DependencyKey

nonisolated extension FinderWindowsClient: DependencyKey {
  static let liveValue = Self(
    openFolders: {
      let finderPID: pid_t? = await MainActor.run {
        NSRunningApplication
          .runningApplications(withBundleIdentifier: "com.apple.finder")
          .first?
          .processIdentifier
      }
      guard let finderPID else { return [] }

      return await Task.detached(priority: .userInitiated) {
        LiveAXFinderWindowsReader.readOpenFolders(finderPID: finderPID)
      }.value
    }
  )

  static let testValue = Self()
}

nonisolated extension DependencyValues {
  var finderWindowsClient: FinderWindowsClient {
    get { self[FinderWindowsClient.self] }
    set { self[FinderWindowsClient.self] = newValue }
  }
}

// MARK: - FinderWindowsParser

nonisolated enum FinderWindowsParser {
  static func parse(
    rawPaths: [String],
    isDirectory: (String) -> Bool = { path in
      var isDir: ObjCBool = false
      return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    },
  ) -> [FolderSearchResult] {
    var seen = Set<String>()
    var results = [FolderSearchResult]()

    for raw in rawPaths {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
      guard isDirectory(standardized), seen.insert(standardized).inserted else { continue }

      let name = (standardized as NSString).lastPathComponent
      let displayName = name.isEmpty ? standardized : name
      results.append(FolderSearchResult(path: standardized, name: displayName, lastUsedDate: nil))
    }

    return results
  }
}

// MARK: - LiveAXFinderWindowsReader

private nonisolated enum LiveAXFinderWindowsReader {

  // MARK: Internal

  static func readOpenFolders(finderPID: pid_t) -> [FolderSearchResult] {
    let appElement = AXUIElementCreateApplication(finderPID)
    guard let windows = copyElementArray(appElement, attribute: kAXWindowsAttribute) else {
      return []
    }

    var paths = [String]()
    for window in windows {
      guard isFinderBrowserWindow(window) else { continue }
      if let path = folderPath(for: window) {
        paths.append(path)
      }
    }

    return FinderWindowsParser.parse(rawPaths: paths)
  }

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "FinderWindows")

  private static func isFinderBrowserWindow(_ window: AXUIElement) -> Bool {
    guard copyString(window, attribute: kAXRoleAttribute) == kAXWindowRole else { return false }
    if copyString(window, attribute: kAXIdentifierAttribute) == "FinderWindow" {
      return true
    }
    return copyString(window, attribute: kAXSubroleAttribute) == kAXStandardWindowSubrole
  }

  private static func folderPath(for window: AXUIElement) -> String? {
    if let docPath = documentPath(for: window) {
      return docPath
    }

    var pathBarLastURL: URL?
    var browserElement: AXUIElement?
    var queue: [(AXUIElement, Int)] = [(window, 0)]
    var visited = 0

    while !queue.isEmpty, visited < 300 {
      let (element, depth) = queue.removeFirst()
      visited += 1

      let role = copyString(element, attribute: kAXRoleAttribute)

      // Finder's Path Bar is an AXList of AXStaticText items whose AXURLs trace root → current folder.
      if role == kAXListRole, let children = copyElementArray(element, attribute: kAXChildrenAttribute) {
        let urls = children.compactMap { copyURL($0, attribute: kAXURLAttribute) }
        if let lastURL = urls.last {
          pathBarLastURL = lastURL
          break
        }
      }

      if browserElement == nil {
        let identifier = copyString(element, attribute: kAXIdentifierAttribute)
        if
          identifier == "ListView" || identifier == "IconView" || identifier == "ColumnView" || identifier == "GalleryView"
          || role == kAXOutlineRole || role == kAXBrowserRole
        {
          if identifier != "_NS:8" { // Skip sidebar outline
            browserElement = element
          }
        }
      }

      guard depth < 5 else { continue }
      if let children = copyElementArray(element, attribute: kAXChildrenAttribute) {
        for child in children.prefix(25) {
          queue.append((child, depth + 1))
        }
      }
    }

    if let pathBarLastURL {
      return pathBarLastURL.standardizedFileURL.path
    }

    // Fallback when Path Bar is hidden: inspect the first item in the file browser and take its parent directory.
    if let browserElement, let itemURL = firstItemURL(in: browserElement) {
      return itemURL.standardizedFileURL.deletingLastPathComponent().path
    }

    return nil
  }

  private static func firstItemURL(in browser: AXUIElement) -> URL? {
    let rows =
      copyElementArray(browser, attribute: kAXRowsAttribute)
        ?? copyElementArray(browser, attribute: kAXChildrenAttribute)
        ?? []

    for row in rows.prefix(5) {
      var queue: [(AXUIElement, Int)] = [(row, 0)]
      var visited = 0
      while !queue.isEmpty, visited < 40 {
        let (element, depth) = queue.removeFirst()
        visited += 1
        if let url = copyURL(element, attribute: kAXURLAttribute) {
          return url
        }
        guard depth < 4 else { continue }
        if let children = copyElementArray(element, attribute: kAXChildrenAttribute) {
          for child in children.prefix(10) {
            queue.append((child, depth + 1))
          }
        }
      }
    }

    return nil
  }

  private static func documentPath(for window: AXUIElement) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(window, kAXDocumentAttribute as CFString, &value) == .success, let value else {
      return nil
    }
    if let url = value as? URL {
      return url.standardizedFileURL.path
    }
    if let string = value as? String {
      if let url = URL(string: string), url.isFileURL {
        return url.standardizedFileURL.path
      }
      return string
    }
    return nil
  }

  private static func copyString(_ element: AXUIElement, attribute: String) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    return value as? String
  }

  private static func copyURL(_ element: AXUIElement, attribute: String) -> URL? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    if let url = value as? URL {
      return url
    }
    if let string = value as? String, let url = URL(string: string), url.isFileURL {
      return url
    }
    return nil
  }

  private static func copyElementArray(_ element: AXUIElement, attribute: String) -> [AXUIElement]? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    return value as? [AXUIElement]
  }
}
