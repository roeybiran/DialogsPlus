nonisolated struct AXElementSnapshot: Equatable, Sendable {
  let role: String?
  let subrole: String?
  let identifier: String?
  let title: String?
  let buttonTitles: [String]
  let hasFileListControl: Bool
}
