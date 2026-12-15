import AppKit
@preconcurrency import ApplicationServices
import RBKit

enum AXHelpers {
  static func stringAttribute(
    _ element: AXUIElement,
    _ attribute: String,
    client: AXClientLive = AXClientLive(),
  ) -> String? {
    var value: CFTypeRef?
    guard client.attributeValue(element: element, attribute: attribute as CFString, value: &value) == .success else {
      return nil
    }
    return value as? String
  }

  static func elementAttribute(
    _ element: AXUIElement,
    _ attribute: String,
    client: AXClientLive = AXClientLive(),
  ) -> AXUIElement? {
    var value: CFTypeRef?
    guard
      client.attributeValue(element: element, attribute: attribute as CFString, value: &value) == .success,
      let value,
      CFGetTypeID(value) == client.getTypeID()
    else {
      return nil
    }
    // swiftlint:disable:next force_cast
    return (value as! AXUIElement)
  }

  static func elementArrayAttribute(
    _ element: AXUIElement,
    _ attribute: String,
    client: AXClientLive = AXClientLive(),
  ) -> [AXUIElement] {
    var value: CFTypeRef?
    guard
      client.attributeValue(element: element, attribute: attribute as CFString, value: &value) == .success,
      let array = value as? [AXUIElement]
    else {
      return []
    }
    return array
  }

  static func frameAttribute(
    _ element: AXUIElement,
    client: AXClientLive = AXClientLive(),
  ) -> CGRect? {
    var posRef: CFTypeRef?
    var sizeRef: CFTypeRef?
    guard
      client.attributeValue(element: element, attribute: kAXPositionAttribute as CFString, value: &posRef) == .success,
      client.attributeValue(element: element, attribute: kAXSizeAttribute as CFString, value: &sizeRef) == .success,
      let posRef,
      let sizeRef,
      CFGetTypeID(posRef) == client.getAXValueTypeID(),
      CFGetTypeID(sizeRef) == client.getAXValueTypeID()
    else {
      return nil
    }

    var origin = CGPoint.zero
    var size = CGSize.zero
    // swiftlint:disable:next force_cast
    let posValue = posRef as! AXValue
    // swiftlint:disable:next force_cast
    let sizeValue = sizeRef as! AXValue
    guard client.getAXValueValue(posValue, .cgPoint, &origin), client.getAXValueValue(sizeValue, .cgSize, &size) else {
      return nil
    }
    return CGRect(origin: origin, size: size)
  }

  @discardableResult
  static func setStringAttribute(
    _ element: AXUIElement,
    _ attribute: String,
    value: String,
    client: AXClientLive = AXClientLive(),
  ) -> Bool {
    client.setAttributeValue(element: element, attribute: attribute as CFString, value: value as CFTypeRef) == .success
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
