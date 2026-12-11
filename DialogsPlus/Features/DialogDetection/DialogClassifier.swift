import ApplicationServices

// MARK: - DialogKind

enum DialogKind: String, Equatable, Sendable {
  case open
  case save
}

// MARK: - AXElementSnapshot

struct AXElementSnapshot: Equatable, Sendable {
  let role: String?
  let subrole: String?
  let identifier: String?
  let title: String?
  let buttonTitles: [String]
  let hasFileListControl: Bool
}

// MARK: - DialogClassifier

enum DialogClassifier {

  // MARK: Internal

  static func classify(_ snapshot: AXElementSnapshot) -> DialogKind? {
    if let identifier = snapshot.identifier {
      if openPanelIdentifiers.contains(identifier) {
        return .open
      }
      if savePanelIdentifiers.contains(identifier) {
        return .save
      }
    }

    let isDialogContainer =
      snapshot.role == kAXSheetRole
        || (snapshot.role == kAXWindowRole
          && (snapshot.subrole == kAXDialogSubrole || snapshot.subrole == kAXStandardWindowSubrole))

    guard isDialogContainer, snapshot.hasFileListControl else {
      return nil
    }

    let normalizedButtons = Set(
      snapshot.buttonTitles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    )

    guard !normalizedButtons.isDisjoint(with: cancelTitles) else {
      return nil
    }

    if !normalizedButtons.isDisjoint(with: saveActionTitles) {
      return .save
    }
    if !normalizedButtons.isDisjoint(with: openActionTitles) {
      return .open
    }

    return nil
  }

  /// Builds a shallow snapshot of an `AXUIElement` with a bounded breadth-first traversal
  /// so we never stall on deep view hierarchies.
  static func snapshot(of element: AXUIElement, maxNodes: Int = 120) -> AXElementSnapshot {
    let role = AXHelpers.stringAttribute(element, kAXRoleAttribute)
    let subrole = AXHelpers.stringAttribute(element, kAXSubroleAttribute)
    let identifier = AXHelpers.stringAttribute(element, kAXIdentifierAttribute)
    let title = AXHelpers.stringAttribute(element, kAXTitleAttribute)

    // Fast path: if the identifier already tells us it's an Open/Save panel, skip walking children.
    if let identifier, openPanelIdentifiers.contains(identifier) || savePanelIdentifiers.contains(identifier) {
      return AXElementSnapshot(
        role: role,
        subrole: subrole,
        identifier: identifier,
        title: title,
        buttonTitles: [],
        hasFileListControl: true,
      )
    }

    var buttonTitles = [String]()
    var hasFileListControl = false
    var queue = AXHelpers.elementArrayAttribute(element, kAXChildrenAttribute)
    var visited = 0
    var index = 0

    while index < queue.count, visited < maxNodes {
      let node = queue[index]
      index += 1
      visited += 1

      let nodeRole = AXHelpers.stringAttribute(node, kAXRoleAttribute)
      if nodeRole == kAXButtonRole {
        if let buttonTitle = AXHelpers.stringAttribute(node, kAXTitleAttribute), !buttonTitle.isEmpty {
          buttonTitles.append(buttonTitle)
        }
      } else if nodeRole == kAXOutlineRole || nodeRole == kAXBrowserRole {
        hasFileListControl = true
      }

      if visited < maxNodes {
        let children = AXHelpers.elementArrayAttribute(node, kAXChildrenAttribute)
        if !children.isEmpty {
          queue.append(contentsOf: children)
        }
      }
    }

    return AXElementSnapshot(
      role: role,
      subrole: subrole,
      identifier: identifier,
      title: title,
      buttonTitles: buttonTitles,
      hasFileListControl: hasFileListControl,
    )
  }

  // MARK: Private

  private static let openPanelIdentifiers: Set = ["open-panel"]
  private static let savePanelIdentifiers: Set = ["save-panel"]

  private static let cancelTitles: Set = ["cancel"]
  private static let saveActionTitles: Set = ["save", "export", "replace"]
  private static let openActionTitles: Set = ["open", "choose", "select", "import"]

}
