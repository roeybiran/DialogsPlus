import AppKit
import ComposableArchitecture
import OSLog
import QuartzCore
import RBKit

// MARK: - MorphingPalettePositioner

nonisolated enum MorphingPalettePositioner {
  static let buttonSize = CGSize(width: 34, height: 26)

  /// Places the `34×26` rounded-rect button aligned with the Open/Save dialog's top-trailing toolbar.
  static func buttonFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    size: CGSize = buttonSize,
  ) -> CGRect {
    let rightInset: CGFloat = 12
    let topInset: CGFloat = 12
    let screenPadding: CGFloat = 8

    let rawX = dialogRect.maxX - rightInset - size.width
    let rawY = dialogRect.maxY - topInset - size.height

    let x = min(max(rawX, visibleFrame.minX + screenPadding), visibleFrame.maxX - size.width - screenPadding)
    let y = min(max(rawY, visibleFrame.minY + screenPadding), visibleFrame.maxY - size.height - screenPadding)

    return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)
  }

  /// Expands downward and leftward from the top-trailing button corner, clamped to `visibleFrame`.
  static func expandedFrame(
    from buttonFrame: CGRect,
    height: CGFloat,
    in visibleFrame: CGRect,
    width: CGFloat = FolderPaletteContentView.width,
  ) -> CGRect {
    let screenPadding: CGFloat = 12
    let rawX = buttonFrame.maxX - width
    let rawY = buttonFrame.maxY - height

    let x = min(max(rawX, visibleFrame.minX + screenPadding), visibleFrame.maxX - width - screenPadding)
    let y = min(max(rawY, visibleFrame.minY + screenPadding), visibleFrame.maxY - height - screenPadding)

    return CGRect(x: round(x), y: round(y), width: width, height: ceil(height))
  }
}

// MARK: - MorphingPaletteController

final class MorphingPaletteController: NSObject, NSWindowDelegate {

  // MARK: Lifecycle

  init(store: StoreOf<AppFeature>) {
    self.store = store
    panel = MorphingPanel(
      contentRect: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false,
    )
    backdropView = BorderedVisualEffectView(frame: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize))
    triggerButtonView = TriggerButtonView { [weak store] in
      store?.send(.floatingButtonTapped)
    }
    super.init()

    panel.delegate = self
    panel.level = .statusBar
    panel.isFloatingPanel = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

    backdropView.material = .popover
    backdropView.blendingMode = .behindWindow
    backdropView.state = .active
    backdropView.wantsLayer = true
    backdropView.layer?.masksToBounds = true
    backdropView.layer?.cornerRadius = Self.cornerRadius
    backdropView.layer?.borderWidth = 1
    backdropView.updateBorderColor()
    backdropView.autoresizingMask = [.width, .height]

    triggerButtonView.frame = backdropView.bounds
    triggerButtonView.autoresizingMask = [.width, .height]
    backdropView.addSubview(triggerButtonView)

    panel.contentView = backdropView
  }

  // MARK: Internal

  func sync(dialogAXFrame: CGRect?, paletteStore: StoreOf<FolderPalette>?) {
    let effectiveFrame = dialogAXFrame ?? paletteStore?.dialog.frame

    guard let effectiveFrame else {
      hideAll()
      return
    }

    let dialogRect = AXHelpers.appKitRect(fromAXRect: effectiveFrame)
    let dialogCenter = CGPoint(x: dialogRect.midX, y: dialogRect.midY)
    let screen = NSScreen.screens.first { $0.frame.contains(dialogCenter) } ?? NSScreen.main
    let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)

    let targetButtonFrame = MorphingPalettePositioner.buttonFrame(
      forDialogAppKitRect: dialogRect,
      in: visibleFrame,
    )
    lastButtonFrame = targetButtonFrame
    lastVisibleFrame = visibleFrame

    if let paletteStore {
      if activePaletteStore == nil {
        expand(store: paletteStore, from: targetButtonFrame, in: visibleFrame)
      }
    } else {
      if activePaletteStore != nil {
        collapse(to: targetButtonFrame)
      } else if !panel.isVisible {
        panel.setFrame(targetButtonFrame, display: true)
        panel.orderFrontRegardless()
      } else if panel.frame != targetButtonFrame {
        panel.animateFrame(targetButtonFrame, duration: 0.18)
      }
    }
  }

  func hideAll() {
    animationGeneration &+= 1
    activePaletteStore = nil
    paletteContentView?.removeFromSuperview()
    paletteContentView = nil
    triggerButtonView.isHidden = false
    backdropView.layer?.cornerRadius = Self.cornerRadius
    panel.allowBecomingKey = false
    guard panel.isVisible else { return }
    panel.orderOut(nil)
  }

  func windowDidBecomeKey(_: Notification) {
    paletteContentView?.focusSearchField()
  }

  func windowDidResignKey(_: Notification) {
    guard activePaletteStore != nil else { return }
    store.send(.paletteResignedKey)
  }

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "Palette")
  private static let cornerRadius: CGFloat = 10

  private let store: StoreOf<AppFeature>
  private let panel: MorphingPanel
  private let backdropView: BorderedVisualEffectView
  private let triggerButtonView: TriggerButtonView

  private var paletteContentView: FolderPaletteContentView?
  private var activePaletteStore: StoreOf<FolderPalette>?
  private var animationGeneration: UInt64 = 0
  private var lastButtonFrame = CGRect(origin: .zero, size: MorphingPalettePositioner.buttonSize)
  private var lastVisibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)

  private func expand(
    store paletteStore: StoreOf<FolderPalette>,
    from buttonFrame: CGRect,
    in visibleFrame: CGRect,
  ) {
    Self.logger.info(
      "Expanding palette for \(paletteStore.dialog.appName, privacy: .public) (\(paletteStore.dialog.kind.rawValue, privacy: .public))"
    )

    if !panel.isVisible {
      panel.setFrame(buttonFrame, display: false)
    }

    animationGeneration &+= 1
    let generation = animationGeneration

    paletteContentView?.removeFromSuperview()
    paletteContentView = nil
    let contentView = FolderPaletteContentView(store: paletteStore) { [weak self] newHeight in
      self?.handleExpandedHeightChange(newHeight)
    }
    let targetHeight = contentView.idealHeight
    let targetFrame = MorphingPalettePositioner.expandedFrame(
      from: buttonFrame,
      height: targetHeight,
      in: visibleFrame,
    )

    activePaletteStore = paletteStore
    triggerButtonView.isHidden = true

    panel.allowBecomingKey = true
    panel.makeKeyAndOrderFront(nil)

    panel.animateFrame(targetFrame, duration: 0.15) { [weak self] in
      guard let self, animationGeneration == generation, activePaletteStore != nil else { return }
      contentView.frame = backdropView.bounds
      contentView.autoresizingMask = [.width, .height]
      contentView.alphaValue = 0
      backdropView.addSubview(contentView)
      paletteContentView = contentView
      contentView.focusSearchField()

      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.08
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        contentView.animator().alphaValue = 1
      }
    }
  }

  private func collapse(to buttonFrame: CGRect) {
    Self.logger.info("Collapsing palette back to button")
    animationGeneration &+= 1
    let generation = animationGeneration
    activePaletteStore = nil
    panel.allowBecomingKey = false
    panel.resignKey()

    paletteContentView?.removeFromSuperview()
    paletteContentView = nil

    panel.animateFrame(buttonFrame, duration: 0.13) { [weak self] in
      guard let self, animationGeneration == generation, activePaletteStore == nil else { return }
      triggerButtonView.isHidden = false
    }
  }

  private func handleExpandedHeightChange(_ newHeight: CGFloat) {
    guard activePaletteStore != nil, paletteContentView != nil else { return }
    let roundedHeight = ceil(newHeight)
    let currentFrame = panel.frame
    guard abs(currentFrame.height - roundedHeight) >= 1 else { return }

    // Keep the top edge pinned while typing so the search field never jumps vertically.
    let padding: CGFloat = 12
    var newFrame = NSRect(
      x: currentFrame.origin.x,
      y: currentFrame.maxY - roundedHeight,
      width: FolderPaletteContentView.width,
      height: roundedHeight,
    )
    if newFrame.minY < lastVisibleFrame.minY + padding {
      newFrame.origin.y = lastVisibleFrame.minY + padding
    }
    panel.setFrame(newFrame, display: true, animate: false)
  }
}

// MARK: - TriggerButtonView

private final class TriggerButtonView: NSView {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    self.onTap = onTap
    super.init(frame: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize))
    wantsLayer = true
    toolTip = "Go to Folder (⇧⌘G)"

    folderIconView.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Go to Folder")
    folderIconView.symbolConfiguration = .init(pointSize: 13.5, weight: .semibold)
    folderIconView.contentTintColor = .controlAccentColor
    folderIconView.translatesAutoresizingMaskIntoConstraints = false

    badgeIconView.image = NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: nil)
    badgeIconView.symbolConfiguration = .init(pointSize: 8.5, weight: .bold)
      .applying(.init(paletteColors: [.white, .controlAccentColor]))
    badgeIconView.translatesAutoresizingMaskIntoConstraints = false

    addSubview(folderIconView)
    addSubview(badgeIconView)

    NSLayoutConstraint.activate([
      folderIconView.centerXAnchor.constraint(equalTo: centerXAnchor, constant: -1),
      folderIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      badgeIconView.centerXAnchor.constraint(equalTo: centerXAnchor, constant: 5.5),
      badgeIconView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 4),
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil,
    )
    addTrackingArea(area)
    trackingArea = area
  }

  override func mouseEntered(with _: NSEvent) {
    layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
  }

  override func mouseExited(with _: NSEvent) {
    layer?.backgroundColor = NSColor.clear.cgColor
  }

  override func mouseDown(with _: NSEvent) {
    onTap()
  }

  // MARK: Private

  private let onTap: () -> Void
  private let folderIconView = NSImageView()
  private let badgeIconView = NSImageView()
  private var trackingArea: NSTrackingArea?
}

// MARK: - BorderedVisualEffectView

private final class BorderedVisualEffectView: NSVisualEffectView {
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBorderColor()
  }

  func updateBorderColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.15).cgColor
    }
  }
}

// MARK: - MorphingPanel

private final class MorphingPanel: NSPanel {
  static let easeOutTiming = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

  var allowBecomingKey = false

  override var canBecomeKey: Bool {
    allowBecomingKey
  }

  override var canBecomeMain: Bool {
    false
  }

  override func animationResizeTime(_: NSRect) -> TimeInterval {
    0.15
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
    duration: TimeInterval = 0.15,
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
