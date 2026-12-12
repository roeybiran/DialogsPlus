import ComposableArchitecture
import Foundation
import Testing
@testable import DialogsPlus

@MainActor
struct AppFeatureTests {
  @Test
  func `hotkey opens palette when dialog is active and second hotkey dismisses it`() async {
    let dialog = ActiveDialog(pid: 42, appName: "TextEdit", kind: .open, frame: nil)
    let armedStates = LockIsolated<[Bool]>([])
    let reactivatedPIDs = LockIsolated<[pid_t]>([])

    let store = TestStore(initialState: AppFeature.State()) {
      AppFeature()
    } withDependencies: {
      $0.hotkeyClient.setArmed = { armed in
        armedStates.withValue { $0.append(armed) }
      }
      $0.dialogNavigationClient.reactivateApp = { pid in
        reactivatedPIDs.withValue { $0.append(pid) }
      }
    }

    await store.send(.activeDialogChanged(dialog)) {
      $0.activeDialog = dialog
    }
    #expect(armedStates.value == [true])

    await store.send(.hotkeyTriggered) {
      $0.palette = FolderPalette.State(dialog: dialog)
    }

    await store.send(.hotkeyTriggered) {
      $0.palette = nil
    }
    #expect(reactivatedPIDs.value == [42])
  }

  @Test
  func `selecting a folder in palette closes it and navigates dialog`() async {
    let dialog = ActiveDialog(pid: 99, appName: "Preview", kind: .save, frame: nil)
    let folder = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer", lastUsedDate: nil)
    let navigated = LockIsolated<[(ActiveDialog, String)]>([])

    var initialState = AppFeature.State(activeDialog: dialog)
    initialState.palette = FolderPalette.State(
      dialog: dialog,
      results: [folder],
    )

    let store = TestStore(initialState: initialState) {
      AppFeature()
    } withDependencies: {
      $0.hotkeyClient.setArmed = { _ in }
      $0.dialogNavigationClient.navigate = { targetDialog, path in
        navigated.withValue { $0.append((targetDialog, path)) }
      }
    }

    await store.send(.palette(.returnKeyPressed))
    await store.receive(\.palette.delegate.selectedFolder) {
      $0.palette = nil
    }

    #expect(navigated.value.count == 1)
    #expect(navigated.value.first?.0 == dialog)
    #expect(navigated.value.first?.1 == "/Users/roey/Developer")
  }

  @Test
  func `folder palette debounces spotlight search and navigates selection`() async {
    let dialog = ActiveDialog(pid: 7, appName: "TextEdit", kind: .open, frame: nil)
    let clock = TestClock()
    let results = [
      FolderSearchResult(path: "/Users/roey/Developer", name: "Developer", lastUsedDate: nil),
      FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop", lastUsedDate: nil),
    ]

    let store = TestStore(initialState: FolderPalette.State(dialog: dialog)) {
      FolderPalette()
    } withDependencies: {
      $0.continuousClock = clock
      $0.folderSearchClient.search = { _ in
        AsyncStream { continuation in
          continuation.yield(FolderSearchUpdate(results: results, isFinished: true))
          continuation.finish()
        }
      }
    }

    await store.send(.queryChanged("dev")) {
      $0.query = "dev"
      $0.isSearching = true
    }

    await clock.advance(by: .milliseconds(90))
    await store.receive(\.searchResultsUpdated) {
      $0.results = IdentifiedArray(uniqueElements: results)
      $0.isSearching = false
    }

    await store.send(.moveSelection(-1))
    await store.send(.moveSelection(1)) {
      $0.selectedIndex = 1
    }
    await store.send(.moveSelection(1))
  }

  @Test
  func `folder palette shows finder recents when empty and merges with search results when querying`() async {
    let dialog = ActiveDialog(pid: 7, appName: "TextEdit", kind: .open, frame: nil)
    let clock = TestClock()
    let finderRecent = FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop", lastUsedDate: nil)
    let spotlightDuplicate = FolderSearchResult(path: "/Users/roey/Desktop", name: "Desktop", lastUsedDate: Date())
    let spotlightOther = FolderSearchResult(path: "/Users/roey/Documents", name: "Documents", lastUsedDate: Date())

    let store = TestStore(initialState: FolderPalette.State(dialog: dialog)) {
      FolderPalette()
    } withDependencies: {
      $0.continuousClock = clock
      $0.finderRecentFoldersClient.recentFolders = { [finderRecent] }
      $0.folderSearchClient.search = { _ in
        AsyncStream { continuation in
          continuation.yield(
            FolderSearchUpdate(results: [spotlightOther, spotlightDuplicate], isFinished: true)
          )
          continuation.finish()
        }
      }
    }

    await store.send(.onAppear) {
      $0.finderRecentFolders = [finderRecent]
      $0.results = [finderRecent]
    }
    #expect(store.state.sectionHeaderTitle == "Recent Folders")

    await store.send(.queryChanged("d")) {
      $0.query = "d"
      $0.isSearching = true
      $0.results = [finderRecent]
    }
    #expect(store.state.sectionHeaderTitle == "Search Results")

    await clock.advance(by: .milliseconds(90))
    await store.receive(\.searchResultsUpdated) {
      $0.isSearching = false
      $0.results = [finderRecent, spotlightOther]
    }
  }
}
