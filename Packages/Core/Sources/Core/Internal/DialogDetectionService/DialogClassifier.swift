import RBKit

nonisolated enum DialogClassifier {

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
      snapshot.role == Role.sheet.rawValue
        || (snapshot.role == Role.window.rawValue
          && (snapshot.subrole == SubRole.dialog.rawValue || snapshot.subrole == SubRole.standardWindow.rawValue))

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

  static func snapshot<AXClient: AXClientProtocol>(
    of element: AXClient.UIElement,
    client: AXClient,
    maxNodes: Int = 120,
  ) -> AXElementSnapshot {
    let (role, subrole, identifier, title) =
      (try? client.attributeValue(element: element, for: .role, .subrole, .identifier, .title))
        ?? (nil, nil, nil, nil)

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
    var queue = (try? client.attributeValue(element: element, for: client.children)) ?? []
    var visited = 0
    var index = 0

    while index < queue.count, visited < maxNodes {
      let node = queue[index]
      index += 1
      visited += 1

      let (nodeRole, nodeTitle) =
        (try? client.attributeValue(element: node, for: .role, .title)) ?? (nil, nil)

      if nodeRole == Role.button.rawValue {
        if let nodeTitle, !nodeTitle.isEmpty {
          buttonTitles.append(nodeTitle)
        }
      } else if nodeRole == Role.outline.rawValue || nodeRole == Role.browser.rawValue {
        hasFileListControl = true
      }

      if visited < maxNodes {
        if let children = try? client.attributeValue(element: node, for: client.children), !children.isEmpty {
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
