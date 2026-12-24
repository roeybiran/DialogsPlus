import AppKit
import QuartzCore

final class MorphingPanel: NSPanel {
  static let easeOutTiming = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

  weak var generalMenu: NSMenu?
  var allowBecomingKey = false

  override var canBecomeKey: Bool {
    allowBecomingKey
  }

  override var canBecomeMain: Bool {
    false
  }

  override func sendEvent(_ event: NSEvent) {
    if
      event.type == .keyDown,
      event.keyCode == .tabKeyCode,
      event.modifierFlags.contains(.control),
      generalMenu?.performKeyEquivalent(with: event) == true
    {
      return
    }
    super.sendEvent(event)
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if generalMenu?.performKeyEquivalent(with: event) == true {
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  override func animationResizeTime(_: NSRect) -> TimeInterval {
    .panelDefaultAnimationDuration
  }

  override func animation(forKey key: NSAnimatablePropertyKey) -> Any? {
    let animation = super.animation(forKey: key)
    if key == "frame", let caAnimation = animation as? CAAnimation {
      caAnimation.timingFunction = Self.easeOutTiming
    }
    return animation
  }

  func animateFrame(
    _ targetFrame: NSRect,
    duration: TimeInterval = .panelDefaultAnimationDuration,
    completion: (@MainActor () -> Void)? = nil,
  ) {
    NSAnimationContext.runAnimationGroup { context in
      context.duration = duration
      context.timingFunction = Self.easeOutTiming
      animator().setFrame(targetFrame, display: true)
    } completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        self?.invalidateShadow()
        completion?()
      }
    }
  }
}
