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

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if generalMenu?.performKeyEquivalent(with: event) == true {
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  override func animationResizeTime(_: NSRect) -> TimeInterval {
    .PANEL_DEFAULT_ANIMATION_DURATION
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
    duration: TimeInterval = .PANEL_DEFAULT_ANIMATION_DURATION,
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
