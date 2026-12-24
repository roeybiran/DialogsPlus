import ComposableArchitecture
import Core
import CoreGraphics
import Foundation
import RBKit
import Testing
@testable import DialogsPlus

@MainActor
struct AppFeatureTests {
  @Test
  func `hotkey opens palette when dialog is active and second hotkey dismisses it`() async {
    let dialog = ActiveDialog(pid: 42, appName: "TextEdit", kind: .open, frame: nil)
    let recent = FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop")
    let commands = LockIsolated<[CoreCommand]>([])
    let inputSourceEvents = LockIsolated<[String]>([])

    let store = TestStore(initialState: AppFeature.State()) {
      AppFeature()
    } withDependencies: {
      $0.coreServiceClient.performCommand = { command in
        commands.withValue { $0.append(command) }
      }
      $0.hotKeyManagerClient.setIsEnabled = { _, _ in }
      $0.inputSourceServiceClient.activatePreferredSource = {
        inputSourceEvents.withValue { $0.append("activate") }
      }
      $0.inputSourceServiceClient.restorePreviousSource = {
        inputSourceEvents.withValue { $0.append("restore") }
      }
    }

    await store.send(.coreSnapshotReceived(CoreSnapshot(activeDialog: dialog, recentFolders: [recent]))) {
      $0.activeDialog = dialog
      $0.recentFolders = [recent]
    }

    await store.send(.hotkeyTriggered) {
      $0.palette = FolderPaletteFeature.State(dialog: dialog, recentFolders: [recent], finderWindows: [])
    }

    await store.send(.hotkeyTriggered) {
      $0.palette = nil
    }
    #expect(commands.value == [
      .refresh,
      .reactivateApp(pid: 42),
    ])
    #expect(inputSourceEvents.value == ["activate", "restore"])
  }

  @Test
  func `selecting a folder in palette closes it and navigates dialog`() async {
    let dialog = ActiveDialog(pid: 99, appName: "Preview", kind: .save, frame: nil)
    let folder = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer")
    let commands = LockIsolated<[CoreCommand]>([])

    var initialState = AppFeature.State(activeDialog: dialog)
    initialState.palette = FolderPaletteFeature.State(
      dialog: dialog,
      results: [folder],
    )

    let store = TestStore(initialState: initialState) {
      AppFeature()
    } withDependencies: {
      $0.coreServiceClient.performCommand = { command in
        commands.withValue { $0.append(command) }
      }
      $0.hotKeyManagerClient.setIsEnabled = { _, _ in }
      $0.inputSourceServiceClient.restorePreviousSource = { }
    }

    await store.send(.palette(.returnKeyPressed))
    await store.receive(\.palette.delegate.selectedFolder) {
      $0.palette = nil
    }

    #expect(commands.value == [
      .navigate(dialog: dialog, path: "/Users/roey/Developer")
    ])
  }

  @Test
  func `folder palette debounces search command and applies snapshot results`() async {
    let dialog = ActiveDialog(pid: 7, appName: "TextEdit", kind: .open, frame: nil)
    let clock = TestClock()
    let results = [
      FolderSearchResult(path: "/Users/roey/Developer", name: "Developer"),
      FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop"),
    ]
    let commands = LockIsolated<[CoreCommand]>([])

    var initialState = AppFeature.State(activeDialog: dialog)
    initialState.palette = FolderPaletteFeature.State(dialog: dialog)

    let store = TestStore(initialState: initialState) {
      AppFeature()
    } withDependencies: {
      $0.continuousClock = clock
      $0.coreServiceClient.performCommand = { command in
        commands.withValue { $0.append(command) }
      }
      $0.hotKeyManagerClient.setIsEnabled = { _, _ in }
    }

    await store.send(.palette(.queryChanged("dev"))) {
      $0.palette?.query = "dev"
      $0.palette?.selectedScope = .search
      $0.palette?.isSearching = true
    }

    await clock.advance(by: .milliseconds(90))
    #expect(commands.value == [.searchFolders(query: "dev")])

    await store.send(
      .coreSnapshotReceived(CoreSnapshot(activeDialog: dialog, searchResults: results, isSearching: false))
    ) {
      $0.floatingButtonDialogFrame = nil
      $0.palette?.results = IdentifiedArray(uniqueElements: results)
      $0.palette?.isSearching = false
    }

    await store.send(.palette(.moveSelection(-1)))
    await store.send(.palette(.moveSelection(1))) {
      $0.palette?.selectedIndex = 1
    }
    await store.send(.palette(.moveSelection(1)))
  }

  @Test
  func `folder palette switches between recents and search scopes with query`() async {
    let dialog = ActiveDialog(pid: 11, appName: "TextEdit", kind: .open, frame: nil)
    let clock = TestClock()
    let recent = FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop")
    let searchHit = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer")
    let commands = LockIsolated<[CoreCommand]>([])

    var initialState = AppFeature.State(activeDialog: dialog, recentFolders: [recent])
    initialState.palette = FolderPaletteFeature.State(dialog: dialog, recentFolders: [recent], finderWindows: [])

    let store = TestStore(initialState: initialState) {
      AppFeature()
    } withDependencies: {
      $0.continuousClock = clock
      $0.fileManagerClient.homeDirectoryForCurrentUser = { URL(fileURLWithPath: "/Users/roey") }
      $0.coreServiceClient.performCommand = { command in
        commands.withValue { $0.append(command) }
      }
      $0.hotKeyManagerClient.setIsEnabled = { _, _ in }
    }

    await store.send(.palette(.onAppear)) {
      $0.palette?.homeDirectory = "/Users/roey"
    }
    #expect(commands.value == [.cancelSearch])

    await store.send(.palette(.queryChanged("dev"))) {
      $0.palette?.query = "dev"
      $0.palette?.selectedScope = .search
      $0.palette?.isSearching = true
    }

    await clock.advance(by: .milliseconds(90))
    #expect(commands.value == [.cancelSearch, .searchFolders(query: "dev")])

    await store.send(
      .coreSnapshotReceived(
        CoreSnapshot(activeDialog: dialog, recentFolders: [recent], searchResults: [searchHit], isSearching: false)
      )
    ) {
      $0.palette?.results = [searchHit]
      $0.palette?.isSearching = false
    }

    await store.send(.palette(.queryChanged(""))) {
      $0.palette?.query = ""
      $0.palette?.selectedScope = .recents
      $0.palette?.results = [recent]
    }
    #expect(commands.value == [.cancelSearch, .searchFolders(query: "dev"), .cancelSearch])
  }

  @Test
  func `floating button coalesces dialog movement and opens palette on tap`() async {
    let clock = TestClock()
    let initialFrame = CGRect(x: 100, y: 100, width: 700, height: 420)
    let intermediateFrame = CGRect(x: 180, y: 120, width: 700, height: 420)
    let finalFrame = CGRect(x: 300, y: 160, width: 700, height: 420)

    let initialDialog = ActiveDialog(pid: 50, appName: "TextEdit", kind: .open, frame: initialFrame)
    let movedOnce = ActiveDialog(pid: 50, appName: "TextEdit", kind: .open, frame: intermediateFrame)
    let movedTwice = ActiveDialog(pid: 50, appName: "TextEdit", kind: .open, frame: finalFrame)

    let store = TestStore(initialState: AppFeature.State()) {
      AppFeature()
    } withDependencies: {
      $0.continuousClock = clock
      $0.coreServiceClient.performCommand = { _ in }
      $0.hotKeyManagerClient.setIsEnabled = { _, _ in }
      $0.inputSourceServiceClient.activatePreferredSource = { }
      $0.inputSourceServiceClient.restorePreviousSource = { }
    }

    await store.send(.coreSnapshotReceived(CoreSnapshot(activeDialog: initialDialog))) {
      $0.activeDialog = initialDialog
      $0.floatingButtonDialogFrame = initialFrame
    }

    await store.send(.coreSnapshotReceived(CoreSnapshot(activeDialog: movedOnce))) {
      $0.activeDialog = movedOnce
    }
    await clock.advance(by: .milliseconds(500))

    await store.send(.coreSnapshotReceived(CoreSnapshot(activeDialog: movedTwice))) {
      $0.activeDialog = movedTwice
    }

    await clock.advance(by: AppFeature.buttonPositionCoalesceInterval)
    await store.receive(\.floatingButtonPositionCoalesced) {
      $0.floatingButtonDialogFrame = finalFrame
    }

    await store.send(.floatingButtonTapped) {
      $0.palette = FolderPaletteFeature.State(dialog: movedTwice, recentFolders: [], finderWindows: [])
    }

    await store.send(.paletteResignedKey) {
      $0.palette = nil
    }
  }

  @Test
  func `folder palette displays finder windows immediately when finder scope is selected`() async {
    let dialog = ActiveDialog(pid: 12, appName: "TextEdit", kind: .open, frame: nil)
    let finderFolders = [
      FolderSearchResult(path: "/Users/roey/Developer/DialogsPlus", name: "DialogsPlus"),
      FolderSearchResult(path: "/Users/roey/Downloads", name: "Downloads"),
    ]

    let store = TestStore(
      initialState: FolderPaletteFeature.State(dialog: dialog, recentFolders: [], finderWindows: finderFolders)
    ) {
      FolderPaletteFeature()
    } withDependencies: {
      $0.coreServiceClient.performCommand = { _ in }
    }

    await store.send(.scopeSelected(.finder)) {
      $0.selectedScope = .finder
      $0.results = IdentifiedArray(uniqueElements: finderFolders)
    }

    await store.send(.cycleScope(1))
    await store.receive(\.scopeSelected) {
      $0.selectedScope = .search
      $0.results = []
    }

    await store.send(.cycleScope(-1))
    await store.receive(\.scopeSelected) {
      $0.selectedScope = .finder
      $0.results = IdentifiedArray(uniqueElements: finderFolders)
    }
  }
}
