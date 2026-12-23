import Core
import Dependencies
import DependenciesTestSupport
import Foundation
import Testing

struct CoreServiceClientTests {
  @Test
  func `start streams snapshots and dispatches commands via Dependencies`() async {
    let dialog = ActiveDialog(pid: 7, appName: "TextEdit", kind: .open, frame: nil)
    let recent = FolderSearchResult(path: "/Users/roey/Developer", name: "Developer", lastUsedDate: nil)
    let expected = CoreSnapshot(
      activeDialog: dialog,
      recentFolders: [recent],
      finderWindows: [recent],
    )
    let recordedCommands = LockIsolated<[CoreCommand]>([])

    let received = await withDependencies {
      $0.coreServiceClient.start = {
        AsyncStream { continuation in
          continuation.yield(expected)
          continuation.finish()
        }
      }
      $0.coreServiceClient.performCommand = { command in
        recordedCommands.withValue { $0.append(command) }
      }
    } operation: {
      @Dependency(\.coreServiceClient) var coreServiceClient
      var snapshots = [CoreSnapshot]()
      for await snapshot in await coreServiceClient.start() {
        snapshots.append(snapshot)
      }
      await coreServiceClient.performCommand(command: .navigate(dialog: dialog, path: recent.path))
      return snapshots
    }

    #expect(received == [expected])
    #expect(recordedCommands.value == [.navigate(dialog: dialog, path: recent.path)])
  }
}
