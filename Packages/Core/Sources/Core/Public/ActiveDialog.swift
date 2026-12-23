import CoreGraphics
import Foundation

public nonisolated struct ActiveDialog: Equatable, Sendable {
  public init(pid: pid_t, appName: String, kind: DialogKind, frame: CGRect?) {
    self.pid = pid
    self.appName = appName
    self.kind = kind
    self.frame = frame
  }

  public let pid: pid_t
  public let appName: String
  public let kind: DialogKind
  public let frame: CGRect?
}
