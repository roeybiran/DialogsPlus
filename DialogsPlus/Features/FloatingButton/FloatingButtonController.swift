import AppKit
import QuartzCore
import SwiftUI

// MARK: - FloatingButtonController

final class FloatingButtonController {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    panel = ButtonPanel(
      contentRect: NSRect(origin: .zero, size: FloatingButtonView.panelSize),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false,
    )

    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.contentView = NSHostingView(rootView: FloatingButtonView(onTap: onTap))
  }

  // MARK: Internal

  func update(dialogAXFrame: CGRect?) {
    guard let dialogAXFrame else {
      hide()
      return
    }

    let dialogRect = AXHelpers.appKitRect(fromAXRect: dialogAXFrame)
    let dialogCenter = CGPoint(x: dialogRect.midX, y: dialogRect.midY)
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(dialogCenter) }) ?? NSScreen.main else {
      hide()
      return
    }

    let targetFrame = FloatingButtonPositioner.panelFrame(
      forDialogAppKitRect: dialogRect,
      in: screen.frame,
    )

    if !panel.isVisible {
      panel.setFrame(targetFrame, display: true)
      panel.orderFrontRegardless()
    } else if panel.frame != targetFrame {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.25
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        panel.animator().setFrame(targetFrame, display: true)
      }
    }
  }

  func hide() {
    guard panel.isVisible else { return }
    panel.orderOut(nil)
  }

  // MARK: Private

  private let panel: ButtonPanel
}

// MARK: - ButtonPanel

private final class ButtonPanel: NSPanel {
  override var canBecomeKey: Bool {
    false
  }

  override var canBecomeMain: Bool {
    false
  }
}
