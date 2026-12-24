import AppKit
import Clocks
import Dependencies
import DependenciesTestSupport
import RBKit
import RBKitTestSupport
import Testing
@testable import Core

struct DialogDetectionServiceTests {

  // MARK: Internal

  @Test
  func `detects native open-panel identifier`() async {
    let dialog = await detectDialog(
      role: Role.window.rawValue,
      subrole: SubRole.dialog.rawValue,
      identifier: "open-panel",
    )
    #expect(dialog?.kind == .open)
  }

  @Test
  func `detects native save-panel identifier`() async {
    let dialog = await detectDialog(
      role: Role.sheet.rawValue,
      subrole: nil,
      identifier: "save-panel",
    )
    #expect(dialog?.kind == .save)
  }

  @Test
  func `detects sheet without identifier using file list and buttons`() async {
    let dialog = await detectDialog(
      role: Role.sheet.rawValue,
      subrole: nil,
      identifier: nil,
      childSpecs: [
        (role: Role.outline.rawValue, title: nil),
        (role: Role.button.rawValue, title: "Cancel"),
        (role: Role.button.rawValue, title: "Export"),
      ],
    )
    #expect(dialog?.kind == .save)
  }

  @Test
  func `ignores regular application window`() async {
    let dialog = await detectDialog(
      role: Role.window.rawValue,
      subrole: SubRole.standardWindow.rawValue,
      identifier: "main-window",
      childSpecs: [
        (role: Role.button.rawValue, title: "Save"),
        (role: Role.button.rawValue, title: "Cancel"),
      ],
    )
    #expect(dialog == nil)
  }

  @Test
  func `ignores alert sheet without file list`() async {
    let dialog = await detectDialog(
      role: Role.sheet.rawValue,
      subrole: SubRole.dialog.rawValue,
      identifier: nil,
      childSpecs: [
        (role: Role.button.rawValue, title: "Save"),
        (role: Role.button.rawValue, title: "Cancel"),
        (role: Role.button.rawValue, title: "Don't Save"),
      ],
    )
    #expect(dialog == nil)
  }

  // MARK: Private

  private func detectDialog(
    role: String?,
    subrole: String?,
    identifier: String?,
    childSpecs: [(role: String, title: String?)] = [],
  ) async -> ActiveDialog? {
    let axClient = AXClientMock()
    let runLoopClient = CFRunLoopClientMock()
    let appElement = UIElementMock(id: "app")
    let windowElement = UIElementMock(id: "window")
    let childElements = childSpecs.enumerated().map { UIElementMock(id: "child-\($0.offset)") }
    let childSpecByElement = Dictionary(uniqueKeysWithValues: zip(childElements, childSpecs))

    axClient._application = { _ in appElement }
    axClient._getAXValueTypeID = { AXValueGetTypeID() }
    axClient._observerCreate = { _, _, _ in .apiDisabled }
    axClient._attributeValue = { element, attribute, outValue in
      switch (element, attribute as String) {
      case (appElement, AttributeName.focusedWindow.rawValue):
        outValue.pointee = windowElement
        return .success

      case (windowElement, AttributeName.children.rawValue):
        outValue.pointee = childElements as CFArray
        return .success

      case (_, AttributeName.children.rawValue):
        outValue.pointee = [] as CFArray
        return .success

      case (_, AttributeName.role.rawValue):
        if let spec = childSpecByElement[element] {
          outValue.pointee = spec.role as CFString
          return .success
        }
        return .attributeUnsupported

      default:
        return .attributeUnsupported
      }
    }
    axClient._attributeValueMultiple = { element, attributes, _, outValues in
      let names = (attributes as? [String]) ?? []
      let values: [AnyObject] = names.map { name in
        if element == windowElement {
          switch name {
          case AttributeName.role.rawValue:
            return (role as CFString?) ?? NSNull()
          case AttributeName.subrole.rawValue:
            return (subrole as CFString?) ?? NSNull()
          case AttributeName.identifier.rawValue:
            return (identifier as CFString?) ?? NSNull()
          default:
            return NSNull()
          }
        }
        if let spec = childSpecByElement[element] {
          switch name {
          case AttributeName.role.rawValue:
            return spec.role as CFString
          case AttributeName.title.rawValue:
            return (spec.title as CFString?) ?? NSNull()
          default:
            return NSNull()
          }
        }
        return NSNull()
      }
      outValues.pointee = values as CFArray
      return .success
    }

    let (readyStream, readyContinuation) = AsyncStream.makeStream(of: Void.self)
    let frontmost = NSRunningApplication.Mock(_localizedName: "TestApp", _processIdentifier: 4242)
    return await withDependencies {
      $0.continuousClock = ImmediateClock()
      $0.appWatcherClient.events = {
        readyContinuation.yield()
        readyContinuation.finish()
        return AsyncStream { $0.finish() }
      }
      $0.nsWorkspaceClient.frontmostApplication = { frontmost }
      $0.nsRunningApplicationClient.current = { NSRunningApplication.current }
      $0.screenClient.screens = { [] }
    } operation: {
      let service = DialogDetectionService(axClient: axClient, runLoopClient: runLoopClient)
      _ = await service.start()
      for await _ in readyStream { }
      return await service.refresh()
    }
  }
}
