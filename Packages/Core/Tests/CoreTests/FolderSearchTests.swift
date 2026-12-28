import AppKit
import Clocks
import Dependencies
import DependenciesTestSupport
@preconcurrency import Foundation
import RBKit
import Testing
@testable import Core

struct FolderSearchTests {

  // MARK: Internal

  @Test
  func `ranks exact, prefix, word-boundary, and substring matches in order`() async {
    let items: [(String, String, Date?)] = [
      ("/Users/test/myplusdir", "myplusdir", nil),
      ("/Users/test/my-plus", "my-plus", nil),
      ("/Users/test/plus-tools", "plus-tools", nil),
      ("/Users/test/Plus", "Plus", nil),
    ]

    let ranked = await searchWithStubbedSpotlight(query: "plus", items: items)
    #expect(ranked.map(\.name) == ["Plus", "plus-tools", "my-plus", "myplusdir"])
  }

  @Test
  func `demotes low-signal paths like Library and node_modules`() async {
    let items: [(String, String, Date?)] = [
      ("/Users/test/Library/Caches/dev", "dev", Date()),
      ("/Users/test/dev", "dev", nil),
    ]

    let ranked = await searchWithStubbedSpotlight(query: "dev", items: items)
    #expect(ranked.map(\.path) == ["/Users/test/dev", "/Users/test/Library/Caches/dev"])
  }

  @Test
  func `deduplicates standardized paths and keeps newer date`() async {
    let older = Date(timeIntervalSince1970: 100)
    let newer = Date(timeIntervalSince1970: 200)
    let items: [(String, String, Date?)] = [
      ("/Users/test/Projects", "Projects", older),
      ("/Users/test/Projects/", "Projects", newer),
    ]

    let ranked = await searchWithStubbedSpotlight(query: "proj", items: items)
    #expect(ranked.count == 1)
    #expect(ranked.first?.lastUsedDate == newer)
  }

  @Test
  func `direct path search expands tilde and lists matching files and folders`() async throws {
    let tempHome = FileManager.default.temporaryDirectory
      .appendingPathComponent("DialogsPlusTests-\(UUID().uuidString)")
    let alphaDir = tempHome.appendingPathComponent("Alpha")
    let alpineDir = tempHome.appendingPathComponent("Alpine")
    let alphabetFile = tempHome.appendingPathComponent("Alphabet.txt")
    let betaDir = tempHome.appendingPathComponent("Beta")

    try FileManager.default.createDirectory(at: alphaDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: alpineDir, withIntermediateDirectories: true)
    try Data("hi".utf8).write(to: alphabetFile)
    try FileManager.default.createDirectory(at: betaDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempHome) }

    let results = await withDependencies {
      $0.fileManagerClient.homeDirectoryForCurrentUser = { tempHome }
      $0.fileManagerClient.contentsOfDirectory = { url, keys, options in
        try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: options)
      }
      $0.urlClient.resourceValues = { url, keys in
        URLResourceValuesWrapper(try url.resourceValues(forKeys: keys))
      }
    } operation: {
      let service = SpotlightService()
      var received = [FolderSearchResult]()
      for await update in await service.search("~/Alp") {
        received = update.results
      }
      return received
    }

    #expect(results.map(\.name) == ["Alpha", "Alphabet.txt", "Alpine"])
  }

  @Test
  func `finder recent folders service resolves bookmarks, filters non-dirs, and deduplicates`() async {
    let bookmarkA = Data("a".utf8)
    let bookmarkB = Data("b".utf8)
    let bookmarkFile = Data("f".utf8)
    let bookmarkDuplicate = Data("d".utf8)
    let validDirs: Set = [
      "/Users/roey/Desktop",
      "/Users/roey/Developer",
    ]

    let folders = await withDependencies {
      $0.fileManagerClient.homeDirectoryForCurrentUser = { URL(fileURLWithPath: "/Users/roey") }
      $0.pathWatcherClient.watchPathsRecursively = { _, _, _, _, _ in AsyncThrowingStream { $0.finish() } }
      $0.cfPreferencesClient.appSynchronize = { _ in true }
      $0.cfPreferencesClient.copyAppValue = { key, _ in
        switch key as String {
        case "FXRecentFolders":
          [
            ["name": "Desktop", "file-bookmark": bookmarkA],
            ["name": "image.png", "file-bookmark": bookmarkFile],
            ["name": "Developer", "file-bookmark": bookmarkB],
            ["name": "Desktop", "file-bookmark": bookmarkDuplicate],
          ] as CFArray

        default:
          nil
        }
      }
      $0.urlClient.resolvingBookmarkData = { data, _, _, _ in
        if data == bookmarkA { return URL(fileURLWithPath: "/Users/roey/Desktop") }
        if data == bookmarkB { return URL(fileURLWithPath: "/Users/roey/Developer") }
        if data == bookmarkFile { return URL(fileURLWithPath: "/Users/roey/Downloads/image.png") }
        if data == bookmarkDuplicate { return URL(fileURLWithPath: "/Users/roey/Desktop/") }
        throw NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError)
      }
      $0.urlClient.resourceValues = { url, _ in
        URLResourceValuesWrapper(isDirectory: validDirs.contains(url.path))
      }
    } operation: {
      let service = FinderRecentFoldersService()
      let stream = await service.start()
      var iterator = stream.makeAsyncIterator()
      return await iterator.next() ?? []
    }

    #expect(folders.map(\.path) == [
      "/Users/roey/Desktop",
      "/Users/roey/Developer",
    ])
  }

  @Test
  func `finder windows service reads open windows, filters non-dirs, and deduplicates`() {
    let validDirs: Set = [
      "/Users/roey/Developer/DialogsPlus",
      "/Users/roey/Desktop",
    ]
    let returnedPaths = [
      "/Users/roey/Developer/DialogsPlus/",
      "/Users/roey/Desktop/notes.txt",
      "/Users/roey/Desktop/",
      "/Users/roey/Developer/DialogsPlus",
    ]

    let folders = withDependencies {
      $0.nsRunningApplicationClient.runningApplications = { _ in [NSRunningApplication.current] }
      $0.nsAppleScriptClient.executeAndReturnError = { _, _ in
        let list = NSAppleEventDescriptor.list()
        for (index, path) in returnedPaths.enumerated() {
          list.insert(NSAppleEventDescriptor(string: path), at: index + 1)
        }
        return list
      }
      $0.urlClient.resourceValues = { url, _ in
        URLResourceValuesWrapper(isDirectory: validDirs.contains(url.path))
      }
    } operation: {
      FinderWindowsService().openFolders()
    }

    #expect(folders.map(\.path) == [
      "/Users/roey/Developer/DialogsPlus",
      "/Users/roey/Desktop",
    ])
    #expect(folders.map(\.name) == ["DialogsPlus", "Desktop"])
  }

  // MARK: Private

  private final class StubMetadataItem: NSMetadataItem {

    // MARK: Lifecycle

    init(path: String, name: String, lastUsedDate: Date?) {
      values = [
        NSMetadataItemPathKey: path,
        NSMetadataItemDisplayNameKey: name,
        NSMetadataItemLastUsedDateKey: lastUsedDate as Any,
      ]
      super.init()
    }

    // MARK: Internal

    override func value(forAttribute key: String) -> Any? {
      values[key]
    }

    // MARK: Private

    private let values: [String: Any]
  }

  private func searchWithStubbedSpotlight(
    query: String,
    items: [(path: String, name: String, lastUsedDate: Date?)],
  ) async -> [FolderSearchResult] {
    let center = NotificationCenter()
    return await withDependencies {
      $0.fileManagerClient.homeDirectoryForCurrentUser = { URL(fileURLWithPath: "/Users/test") }
      $0.notificationCenter = center
      $0.nsMetadataQueryClient.disableUpdates = { _ in }
      $0.nsMetadataQueryClient.enableUpdates = { _ in }
      $0.nsMetadataQueryClient.stop = { _ in }
      $0.nsMetadataQueryClient.results = { _ in
        items.map {
          StubMetadataItem(path: $0.path, name: $0.name, lastUsedDate: $0.lastUsedDate)
        }
      }
      $0.nsMetadataQueryClient.start = { metadataQuery in
        center.post(name: .NSMetadataQueryDidFinishGathering, object: metadataQuery)
        return true
      }
    } operation: {
      let service = SpotlightService()
      let stream = await service.search(query)
      var iterator = stream.makeAsyncIterator()
      return await iterator.next()?.results ?? []
    }
  }
}
