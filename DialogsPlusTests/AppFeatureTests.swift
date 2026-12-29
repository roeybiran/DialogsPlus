import AppKit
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
      $0.shouldAnimatePaletteDismissal = false
    }

    #expect(commands.value == [
      .navigate(dialog: dialog, path: "/Users/roey/Developer")
    ])
  }

  @Test
  func `selecting an item with autoConfirmDialog enabled confirms dialog`() async {
    let dialog = ActiveDialog(pid: 99, appName: "Preview", kind: .save, frame: nil)
    let folder = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer")
    let commands = LockIsolated<[CoreCommand]>([])

    var initialState = AppFeature.State(activeDialog: dialog)
    initialState.$autoConfirmDialog.withLock { $0 = true }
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
      $0.shouldAnimatePaletteDismissal = false
    }

    #expect(commands.value == [
      .navigate(dialog: dialog, path: "/Users/roey/Developer", confirm: true)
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
      $0.palette?.isSearching = true
      $0.palette?.sections = [
        FolderPaletteFeature.SectionGroup(section: .search, items: [], isLoading: true)
      ]
    }

    await clock.advance(by: .milliseconds(90))
    #expect(commands.value == [.searchFolders(query: "dev")])

    await store.send(
      .coreSnapshotReceived(CoreSnapshot(activeDialog: dialog, searchResults: results, isSearching: false))
    ) {
      $0.floatingButtonDialogFrame = nil
      $0.palette?.spotlightResults = results
      $0.palette?.sections = [FolderPaletteFeature.SectionGroup(section: .search, items: results)]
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
  func `folder palette groups finder windows, recents, and spotlight search results with fuzzy filtering`() async {
    let dialog = ActiveDialog(pid: 11, appName: "TextEdit", kind: .open, frame: nil)
    let clock = TestClock()
    let finderFolder = FolderSearchResult(path: "/Users/roey/Developer/DialogsPlus", name: "DialogsPlus")
    let desktop = FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop")
    let developer = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer")
    let searchHit = FolderSearchResult(path: "/Users/roey/Documents/DevTools", name: "DevTools")
    let commands = LockIsolated<[CoreCommand]>([])

    var initialState = AppFeature.State(
      activeDialog: dialog,
      finderWindows: [finderFolder],
      recentFolders: [desktop, developer],
    )
    initialState.palette = FolderPaletteFeature.State(
      dialog: dialog,
      recentFolders: [desktop, developer],
      finderWindows: [finderFolder],
    )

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
      $0.palette?.isSearching = true
      $0.palette?.sections = [
        FolderPaletteFeature.SectionGroup(section: .recents, items: [developer]),
        FolderPaletteFeature.SectionGroup(section: .finderWindows, items: [finderFolder]),
        FolderPaletteFeature.SectionGroup(section: .search, items: [], isLoading: true),
      ]
      $0.palette?.results = [developer, finderFolder]
    }

    await clock.advance(by: .milliseconds(90))
    #expect(commands.value == [.cancelSearch, .searchFolders(query: "dev")])

    await store.send(
      .coreSnapshotReceived(
        CoreSnapshot(
          activeDialog: dialog,
          recentFolders: [desktop, developer],
          finderWindows: [finderFolder],
          searchResults: [developer, searchHit],
          isSearching: false,
        )
      )
    ) {
      $0.palette?.spotlightResults = [developer, searchHit]
      $0.palette?.sections = [
        FolderPaletteFeature.SectionGroup(section: .recents, items: [developer]),
        FolderPaletteFeature.SectionGroup(section: .finderWindows, items: [finderFolder]),
        FolderPaletteFeature.SectionGroup(section: .search, items: [searchHit]),
      ]
      $0.palette?.results = [developer, finderFolder, searchHit]
      $0.palette?.isSearching = false
    }
  }

  @Test
  func `floating button coalesces dialog movement and opens palette on tap`() async {
    let clock = TestClock()
    let initialFrame = CGRect(x: 100, y: 100, width: 700, height: 420)
    let intermediateFrame = CGRect(x: 180, y: 120, width: 700, height: 420)
    let finalFrame = CGRect(x: 300, y: 160, width: 700, height: 420)

    let dialogPID = NSRunningApplication.current.processIdentifier
    let initialDialog = ActiveDialog(pid: dialogPID, appName: "TextEdit", kind: .open, frame: initialFrame)
    let movedOnce = ActiveDialog(pid: dialogPID, appName: "TextEdit", kind: .open, frame: intermediateFrame)
    let movedTwice = ActiveDialog(pid: dialogPID, appName: "TextEdit", kind: .open, frame: finalFrame)

    let escapeHandler = LockIsolated<(@MainActor @Sendable (NSEventValue) -> Void)?>(nil)
    let frontmostApp = LockIsolated<NSRunningApplication?>(NSRunningApplication.current)

    let store = TestStore(initialState: AppFeature.State()) {
      AppFeature()
    } withDependencies: {
      $0.continuousClock = clock
      $0.coreServiceClient.performCommand = { _ in }
      $0.hotKeyManagerClient.setIsEnabled = { _, _ in }
      $0.inputSourceServiceClient.activatePreferredSource = { }
      $0.inputSourceServiceClient.restorePreviousSource = { }
      $0.nsEventClient.addGlobalMonitor = { _, handler in
        escapeHandler.setValue(handler)
        return EventMonitorID()
      }
      $0.nsEventClient.removeMonitor = { _ in }
      $0.nsWorkspaceClient.frontmostApplication = { frontmostApp.value }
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

    await clock.advance(by: AppFeature.BUTTON_POSITION_COALESCE_INTERVAL)
    await store.receive(\.floatingButtonPositionCoalesced) {
      $0.floatingButtonDialogFrame = finalFrame
    }

    await store.send(.floatingButtonTapped) {
      $0.palette = FolderPaletteFeature.State(dialog: movedTwice, recentFolders: [], finderWindows: [])
    }

    await store.send(.paletteResignedKey) {
      $0.palette = nil
    }

    frontmostApp.setValue(nil)
    escapeHandler.value?(.key(keyCode: .ESCAPE_KEY_CODE))
    await Task.yield()

    frontmostApp.setValue(NSRunningApplication.current)
    escapeHandler.value?(.key(keyCode: .ESCAPE_KEY_CODE))
    await store.receive(\.escapePressedWhileDialogActive) {
      $0.floatingButtonDialogFrame = nil
    }

    await clock.advance(by: .ESCAPE_DISMISS_RECOVERY_INTERVAL)
    await store.receive(\.escapeDismissRecoveryElapsed) {
      $0.floatingButtonDialogFrame = finalFrame
    }

    await store.send(.coreSnapshotReceived(CoreSnapshot(activeDialog: nil))) {
      $0.activeDialog = nil
      $0.floatingButtonDialogFrame = nil
    }
  }

  @Test
  func `folder palette displays finder windows and recents grouped in one list`() {
    let dialog = ActiveDialog(pid: 12, appName: "TextEdit", kind: .open, frame: nil)
    let finderFolder = FolderSearchResult(path: "/Users/roey/Developer/DialogsPlus", name: "DialogsPlus")
    let recentFolder = FolderSearchResult(path: "/Users/roey/Downloads", name: "Downloads")

    let state = FolderPaletteFeature.State(
      dialog: dialog,
      recentFolders: [recentFolder],
      finderWindows: [finderFolder, recentFolder],
    )

    #expect(state.sections == [
      FolderPaletteFeature.SectionGroup(section: .recents, items: [recentFolder]),
      FolderPaletteFeature.SectionGroup(section: .finderWindows, items: [finderFolder]),
    ])
    #expect(state.results == [recentFolder, finderFolder])
  }

  @Test
  func `selecting no results row clears search query`() async {
    let dialog = ActiveDialog(pid: 15, appName: "TextEdit", kind: .open, frame: nil)
    let recent = FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop")
    let commands = LockIsolated<[CoreCommand]>([])

    let store = TestStore(
      initialState: FolderPaletteFeature.State(
        dialog: dialog,
        isSearching: false,
        query: "zzzzzz",
        recentFolders: [recent],
      )
    ) {
      FolderPaletteFeature()
    } withDependencies: {
      $0.coreServiceClient.performCommand = { command in
        commands.withValue { $0.append(command) }
      }
    }

    #expect(store.state.showsNoResultsRow == true)

    await store.send(.returnKeyPressed) {
      $0.query = ""
      $0.sections = [FolderPaletteFeature.SectionGroup(section: .recents, items: [recent])]
      $0.results = [recent]
    }
    #expect(commands.value == [.cancelSearch])
  }
}
