import AppKit
import ApplicationServices

enum AXHelpers {
  static func stringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
      return nil
    }
    return value as? String
  }

  static func elementAttribute(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
    var value: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
      let value,
      CFGetTypeID(value) == AXUIElementGetTypeID()
    else {
      return nil
    }
    // swiftlint:disable:next force_cast
    return (value as! AXUIElement)
  }

  static func elementArrayAttribute(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
    var value: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
      let array = value as? [AXUIElement]
    else {
      return []
    }
    return array
  }

  static func frameAttribute(_ element: AXUIElement) -> CGRect? {
    var posRef: CFTypeRef?
    var sizeRef: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
      AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
      let posRef,
      let sizeRef,
      CFGetTypeID(posRef) == AXValueGetTypeID(),
      CFGetTypeID(sizeRef) == AXValueGetTypeID()
    else {
      return nil
    }

    var origin = CGPoint.zero
    var size = CGSize.zero
    // swiftlint:disable:next force_cast
    let posValue = posRef as! AXValue
    // swiftlint:disable:next force_cast
    let sizeValue = sizeRef as! AXValue
    guard AXValueGetValue(posValue, .cgPoint, &origin), AXValueGetValue(sizeValue, .cgSize, &size) else {
      return nil
    }
    return CGRect(origin: origin, size: size)
  }

  @discardableResult
  static func setStringAttribute(_ element: AXUIElement, _ attribute: String, value: String) -> Bool {
    AXUIElementSetAttributeValue(element, attribute as CFString, value as CFTypeRef) == .success
  }

  /// Converts a top-left-origin Accessibility rect into AppKit's bottom-left-origin screen coordinates.
  static func appKitRect(fromAXRect axRect: CGRect) -> CGRect {
    let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
    return CGRect(
      x: axRect.origin.x,
      y: primaryHeight - axRect.origin.y - axRect.height,
      width: axRect.width,
      height: axRect.height,
    )
  }
}
