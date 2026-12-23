import Foundation

public nonisolated enum CoreCommand: Equatable, Sendable {
  case cancelSearch
  case navigate(dialog: ActiveDialog, path: String)
  case reactivateApp(pid: pid_t)
  case refresh
  case searchFolders(query: String)
}
