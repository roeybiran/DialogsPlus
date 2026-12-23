import AppKit
import Clocks
import Dependencies
import DependenciesTestSupport
import Foundation
import RBKit
import Testing
@testable import Core

struct FolderSearchTests {

  // MARK: Internal

  @Test
  func `ranks exact, prefix, word-boundary, and substring matches in order`() async {
    let items = [
      SpotlightFolderItem(path: "/Users/test/myplusdir", name: "myplusdir", lastUsedDate: nil),
      SpotlightFolderItem(path: "/Users/test/my-plus", name: "my-plus", lastUsedDate: nil),
      SpotlightFolderItem(path: "/Users/test/plus-tools", name: "plus-tools", lastUsedDate: nil),
      SpotlightFolderItem(path: "/Users/test/Plus", name: "Plus", lastUsedDate: nil),
    ]

    let ranked = await searchWithStubbedSpotlight(query: "plus", items: items)
    #expect(ranked.map(\.name) == ["Plus", "plus-tools", "my-plus", "myplusdir"])
  }

  @Test
  func `demotes low-signal paths like Library and node_modules`() async {
    let items = [
      SpotlightFolderItem(path: "/Users/test/Library/Caches/dev", name: "dev", lastUsedDate: Date()),
      SpotlightFolderItem(path: "/Users/test/dev", name: "dev", lastUsedDate: nil),
    ]

    let ranked = await searchWithStubbedSpotlight(query: "dev", items: items)
    #expect(ranked.map(\.path) == ["/Users/test/dev", "/Users/test/Library/Caches/dev"])
  }

  @Test
  func `deduplicates standardized paths and keeps newer date`() async {
    let older = Date(timeIntervalSince1970: 100)
    let newer = Date(timeIntervalSince1970: 200)
    let items = [
      SpotlightFolderItem(path: "/Users/test/Projects", name: "Projects", lastUsedDate: older),
      SpotlightFolderItem(path: "/Users/test/Projects/", name: "Projects", lastUsedDate: newer),
    ]

    let ranked = await searchWithStubbedSpotlight(query: "proj", items: items)
    #expect(ranked.count == 1)
    #expect(ranked.first?.lastUsedDate == newer)
  }

  @Test
  func `direct path search expands tilde and lists matching subdirectories`() async throws {
    let tempHome = FileManager.default.temporaryDirectory
      .appendingPathComponent("DialogsPlusTests-\(UUID().uuidString)")
    let alphaDir = tempHome.appendingPathComponent("Alpha")
    let alpineDir = tempHome.appendingPathComponent("Alpine")
    let betaDir = tempHome.appendingPathComponent("Beta")

    try FileManager.default.createDirectory(at: alphaDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: alpineDir, withIntermediateDirectories: true)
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

    #expect(results.map(\.name) == ["Alpha", "Alpine"])
  }

  @Test
  func `finder recent folders service prioritizes bookmarks, filters non-dirs, and deduplicates`() async {
    let bookmarkA = Data("a".utf8)
    let bookmarkB = Data("b".utf8)
    let validDirs: Set = [
      "/Users/roey/Desktop",
      "/Users/roey/Developer",
      "/Users/roey/Downloads",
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
            ["name": "Developer", "file-bookmark": bookmarkB],
          ] as CFArray

        case "GoToFieldHistory":
          [
            "~/Developer",
            "/Users/roey/Downloads/image.png",
            "~/Downloads",
          ] as CFArray

        default:
          nil
        }
      }
      $0.urlClient.resolvingBookmarkData = { data, _, _, _ in
        if data == bookmarkA { return URL(fileURLWithPath: "/Users/roey/Desktop") }
        if data == bookmarkB { return URL(fileURLWithPath: "/Users/roey/Developer") }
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
      "/Users/roey/Downloads",
    ])
  }

  @Test
  func `finder windows service reads open windows, filters non-dirs, and deduplicates`() async {
    let validDirs: Set = [
      "/Users/roey/Developer/DialogsPlus",
      "/Users/roey/Desktop",
    ]
    let axClient = AXClientMock()
    let runLoopClient = CFRunLoopClientMock()
    let appElement = UIElementMock(id: "finder")
    let win1 = UIElementMock(id: "win1")
    let win2 = UIElementMock(id: "win2")
    let win3 = UIElementMock(id: "win3")
    let win4 = UIElementMock(id: "win4")

    let docByWindow: [UIElementMock: String] = [
      win1: "file:///Users/roey/Developer/DialogsPlus/",
      win2: "file:///Users/roey/Desktop/notes.txt",
      win3: "file:///Users/roey/Desktop/",
      win4: "file:///Users/roey/Developer/DialogsPlus",
    ]

    axClient._application = { _ in appElement }
    axClient._getAXValueTypeID = { AXValueGetTypeID() }
    axClient._observerCreate = { _, _, _ in .apiDisabled }
    axClient._attributeValue = { element, attribute, outValue in
      if element == appElement, attribute as String == AttributeName.windows.rawValue {
        outValue.pointee = [win1, win2, win3, win4] as CFArray
        return .success
      }
      if attribute as String == AttributeName.document.rawValue, let doc = docByWindow[element] {
        outValue.pointee = doc as CFString
        return .success
      }
      return .attributeUnsupported
    }
    axClient._attributeValueMultiple = { _, attributes, _, outValues in
      let names = (attributes as? [String]) ?? []
      let values: [AnyObject] = names.map { name in
        switch name {
        case AttributeName.role.rawValue:
          Role.window.rawValue as CFString
        case AttributeName.subrole.rawValue:
          SubRole.standardWindow.rawValue as CFString
        case AttributeName.identifier.rawValue:
          "FinderWindow" as CFString
        default:
          NSNull()
        }
      }
      outValues.pointee = values as CFArray
      return .success
    }

    let folders = await withDependencies {
      $0.continuousClock = ImmediateClock()
      $0.appWatcherClient.events = { AsyncStream { $0.finish() } }
      $0.nsRunningApplicationClient.runningApplications = { _ in [NSRunningApplication.current] }
      $0.urlClient.resourceValues = { url, _ in
        URLResourceValuesWrapper(isDirectory: validDirs.contains(url.path))
      }
    } operation: {
      let service = FinderWindowsService(axClient: axClient, runLoopClient: runLoopClient)
      let stream = await service.start()
      var iterator = stream.makeAsyncIterator()
      return await iterator.next() ?? []
    }

    #expect(folders.map(\.path) == [
      "/Users/roey/Developer/DialogsPlus",
      "/Users/roey/Desktop",
    ])
    #expect(folders.map(\.name) == ["DialogsPlus", "Desktop"])
  }

  // MARK: Private

  private func searchWithStubbedSpotlight(
    query: String,
    items: [SpotlightFolderItem],
  ) async -> [FolderSearchResult] {
    await withDependencies {
      $0.fileManagerClient.homeDirectoryForCurrentUser = { URL(fileURLWithPath: "/Users/test") }
      $0.spotlightQueryClient.searchFolders = { _ in
        AsyncStream { continuation in
          continuation.yield(SpotlightQueryUpdate(items: items, isFinished: true))
          continuation.finish()
        }
      }
    } operation: {
      let service = SpotlightService()
      var received = [FolderSearchResult]()
      for await update in await service.search(query) {
        received = update.results
      }
      return received
    }
  }
}
