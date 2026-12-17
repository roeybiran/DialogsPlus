import Foundation
import Testing
@testable import DialogsPlus

@MainActor
struct FolderSearchTests {
  @Test
  func `ranks exact, prefix, word-boundary, and substring matches in order`() {
    let candidates = [
      FolderSearchResult(path: "/Users/test/myplusdir", name: "myplusdir", lastUsedDate: nil),
      FolderSearchResult(path: "/Users/test/my-plus", name: "my-plus", lastUsedDate: nil),
      FolderSearchResult(path: "/Users/test/plus-tools", name: "plus-tools", lastUsedDate: nil),
      FolderSearchResult(path: "/Users/test/Plus", name: "Plus", lastUsedDate: nil),
    ]

    let ranked = FolderSearchRanker.rank(candidates, for: "plus")
    #expect(ranked.map(\.name) == ["Plus", "plus-tools", "my-plus", "myplusdir"])
  }

  @Test
  func `demotes low-signal paths like Library and node_modules`() {
    let candidates = [
      FolderSearchResult(path: "/Users/test/Library/Caches/dev", name: "dev", lastUsedDate: Date()),
      FolderSearchResult(path: "/Users/test/dev", name: "dev", lastUsedDate: nil),
    ]

    let ranked = FolderSearchRanker.rank(candidates, for: "dev")
    #expect(ranked.map(\.path) == ["/Users/test/dev", "/Users/test/Library/Caches/dev"])
  }

  @Test
  func `deduplicates standardized paths and keeps newer date`() {
    let older = Date(timeIntervalSince1970: 100)
    let newer = Date(timeIntervalSince1970: 200)
    let candidates = [
      FolderSearchResult(path: "/Users/test/Projects", name: "Projects", lastUsedDate: older),
      FolderSearchResult(path: "/Users/test/Projects/", name: "Projects", lastUsedDate: newer),
    ]

    let ranked = FolderSearchRanker.rank(candidates, for: "proj")
    #expect(ranked.count == 1)
    #expect(ranked.first?.lastUsedDate == newer)
  }

  @Test
  func `abbreviates home directory in parent path`() {
    let home = "/Users/roey"
    let directChild = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer", lastUsedDate: nil)
    let nested = FolderSearchResult(path: "/Users/roey/Developer/DialogsPlus", name: "DialogsPlus", lastUsedDate: nil)
    let rootChild = FolderSearchResult(path: "/Applications", name: "Applications", lastUsedDate: nil)

    #expect(directChild.abbreviatedParentPath(homeDirectory: home) == "~")
    #expect(nested.abbreviatedParentPath(homeDirectory: home) == "~/Developer")
    #expect(rootChild.abbreviatedParentPath(homeDirectory: home) == "/")
  }

  @Test
  func `direct path resolver expands tilde and lists matching subdirectories`() throws {
    let tempHome = FileManager.default.temporaryDirectory
      .appendingPathComponent("DialogsPlusTests-\(UUID().uuidString)")
    let alphaDir = tempHome.appendingPathComponent("Alpha")
    let alpineDir = tempHome.appendingPathComponent("Alpine")
    let betaDir = tempHome.appendingPathComponent("Beta")

    try FileManager.default.createDirectory(at: alphaDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: alpineDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: betaDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempHome) }

    #expect(DirectPathResolver.isDirectPathQuery("~/Alp"))
    #expect(!DirectPathResolver.isDirectPathQuery("Alp"))

    let results = DirectPathResolver.resolve(query: "~/Alp", homeDirectory: tempHome.path)
    #expect(results.map(\.name) == ["Alpha", "Alpine"])
  }

  @Test
  func `finder recent folders parser prioritizes bookmarks, filters non-dirs, and deduplicates`() {
    let bookmarkA = Data("a".utf8)
    let bookmarkB = Data("b".utf8)
    let validDirs: Set = [
      "/Users/roey/Desktop",
      "/Users/roey/Developer",
      "/Users/roey/Downloads",
    ]

    let parsed = FinderRecentFoldersParser.parse(
      bookmarks: [
        (name: "Desktop", data: bookmarkA),
        (name: "Developer", data: bookmarkB),
      ],
      historyPaths: [
        "~/Developer",
        "/Users/roey/Downloads/image.png",
        "~/Downloads",
      ],
      resolveBookmark: { data in
        if data == bookmarkA { return "/Users/roey/Desktop" }
        if data == bookmarkB { return "/Users/roey/Developer" }
        return nil
      },
      isDirectory: { validDirs.contains($0) },
      homeDirectory: "/Users/roey",
    )

    #expect(parsed.map(\.path) == [
      "/Users/roey/Desktop",
      "/Users/roey/Developer",
      "/Users/roey/Downloads",
    ])
  }

  @Test
  func `finder windows parser normalizes paths, filters non-dirs, and deduplicates`() {
    let validDirs: Set = [
      "/Users/roey/Developer/DialogsPlus",
      "/Users/roey/Desktop",
    ]

    let parsed = FinderWindowsParser.parse(
      rawPaths: [
        "/Users/roey/Developer/DialogsPlus/",
        "",
        "/Users/roey/Desktop/notes.txt",
        "/Users/roey/Desktop/",
        "/Users/roey/Developer/DialogsPlus",
      ],
      isDirectory: { validDirs.contains($0) },
    )

    #expect(parsed.map(\.path) == [
      "/Users/roey/Developer/DialogsPlus",
      "/Users/roey/Desktop",
    ])
    #expect(parsed.map(\.name) == ["DialogsPlus", "Desktop"])
  }
}
