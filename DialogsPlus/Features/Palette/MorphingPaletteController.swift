import AppKit
import ComposableArchitecture
import OSLog
import QuartzCore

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

  /// Centers the expanded palette over the Open/Save dialog just below its toolbar, matching macOS Go to Folder.
  static func expandedFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in visibleFrame: CGRect,
    preferredSize: CGSize = FolderPaletteContentView.preferredSize,
  ) -> CGRect {
    let screenPadding: CGFloat = 12
    let toolbarOffset: CGFloat = 48

    let maxDialogWidth = max(280, dialogRect.width - 40)
    let maxDialogHeight = max(220, dialogRect.height - 64)
    let width = min(preferredSize.width, maxDialogWidth, visibleFrame.width - screenPadding * 2)
    let height = min(preferredSize.height, maxDialogHeight, visibleFrame.height - screenPadding * 2)

    let rawX = dialogRect.midX - width / 2
    let rawY = dialogRect.maxY - toolbarOffset - height

    let x = min(max(rawX, visibleFrame.minX + screenPadding), visibleFrame.maxX - width - screenPadding)
    let y = min(max(rawY, visibleFrame.minY + screenPadding), visibleFrame.maxY - height - screenPadding)

    return CGRect(x: round(x), y: round(y), width: round(width), height: round(height))
  }
}

// MARK: - MorphingPaletteController

final class MorphingPaletteController: NSObject, NSWindowDelegate {

  // MARK: Lifecycle

  init(store: StoreOf<AppFeature>, generalMenuButton: NSPopUpButton? = nil) {
    self.store = store
    self.generalMenuButton = generalMenuButton
    panel = MorphingPanel(
      contentRect: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false,
    )
    panel.generalMenu = generalMenuButton?.menu
    dimmerPanel = DimmerPanel(
      contentRect: .zero,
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

    dimmerPanel.level = .statusBar
    dimmerPanel.isFloatingPanel = true
    dimmerPanel.isOpaque = false
    dimmerPanel.backgroundColor = .clear
    dimmerPanel.hasShadow = false
    dimmerPanel.hidesOnDeactivate = false
    dimmerPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    dimmerPanel.contentView = DimmerView { [weak store] in
      store?.send(.paletteResignedKey)
    }

    backdropView.material = .popover
    backdropView.blendingMode = .behindWindow
    backdropView.state = .active
    backdropView.wantsLayer = true
    backdropView.layer?.masksToBounds = true
    backdropView.layer?.cornerRadius = Self.collapsedCornerRadius
    backdropView.layer?.borderWidth = 1
    backdropView.updateBorderColor()
    backdropView.autoresizingMask = [.width, .height]

    triggerButtonView.frame = backdropView.bounds
    triggerButtonView.autoresizingMask = [.width, .height]
    backdropView.addSubview(triggerButtonView)

    panel.contentView = backdropView
  }

  deinit {
    if let outsideClickMonitor {
      NSEvent.removeMonitor(outsideClickMonitor)
    }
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
        expand(store: paletteStore, from: targetButtonFrame, over: dialogRect, in: visibleFrame)
      } else if dimmerPanel.isVisible, dimmerPanel.frame != dialogRect {
        dimmerPanel.setFrame(dialogRect, display: true)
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
    removeOutsideClickMonitor()
    activePaletteStore = nil
    paletteContentView?.removeFromSuperview()
    paletteContentView = nil
    triggerButtonView.isHidden = false
    backdropView.layer?.cornerRadius = Self.collapsedCornerRadius
    panel.allowBecomingKey = false
    if dimmerPanel.isVisible {
      dimmerPanel.orderOut(nil)
      dimmerPanel.alphaValue = 0
    }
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
  private static let collapsedCornerRadius: CGFloat = 10
  private static let expandedCornerRadius: CGFloat = 12

  private let store: StoreOf<AppFeature>
  private let generalMenuButton: NSPopUpButton?
  private let panel: MorphingPanel
  private let dimmerPanel: DimmerPanel
  private let backdropView: BorderedVisualEffectView
  private let triggerButtonView: TriggerButtonView

  private var paletteContentView: FolderPaletteContentView?
  private var activePaletteStore: StoreOf<FolderPalette>?
  private nonisolated(unsafe) var outsideClickMonitor: Any?
  private var animationGeneration: UInt64 = 0
  private var lastButtonFrame = CGRect(origin: .zero, size: MorphingPalettePositioner.buttonSize)
  private var lastVisibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)

  private func expand(
    store paletteStore: StoreOf<FolderPalette>,
    from buttonFrame: CGRect,
    over dialogRect: CGRect,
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
    let contentView = FolderPaletteContentView(store: paletteStore, popUpButton: generalMenuButton)
    let targetFrame = MorphingPalettePositioner.expandedFrame(
      forDialogAppKitRect: dialogRect,
      in: visibleFrame,
    )

    activePaletteStore = paletteStore
    triggerButtonView.isHidden = true
    backdropView.layer?.cornerRadius = Self.expandedCornerRadius

    panel.allowBecomingKey = true
    panel.makeKeyAndOrderFront(nil)
    installOutsideClickMonitor()

    // Mount content at its final size anchored to the top-right inside the clipping backdrop
    // so it fades in smoothly *during* the morph and is immediately interactive when the frame lands.
    let initialBounds = backdropView.bounds
    contentView.frame = NSRect(
      x: initialBounds.maxX - targetFrame.width,
      y: initialBounds.maxY - targetFrame.height,
      width: targetFrame.width,
      height: targetFrame.height,
    )
    contentView.autoresizingMask = [.minXMargin, .minYMargin]
    contentView.alphaValue = 0
    backdropView.addSubview(contentView)
    paletteContentView = contentView
    contentView.focusSearchField()

    dimmerPanel.setFrame(dialogRect, display: true)
    dimmerPanel.alphaValue = 0
    dimmerPanel.order(.below, relativeTo: panel.windowNumber)

    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.14
      context.timingFunction = MorphingPanel.easeOutTiming
      dimmerPanel.animator().alphaValue = 1
      contentView.animator().alphaValue = 1
    }

    panel.animateFrame(targetFrame, duration: 0.14) { [weak self] in
      guard let self, animationGeneration == generation, activePaletteStore != nil else { return }
      contentView.frame = backdropView.bounds
      contentView.autoresizingMask = [.width, .height]
      contentView.alphaValue = 1
    }
  }

  private func collapse(to buttonFrame: CGRect) {
    Self.logger.info("Collapsing palette back to button")
    animationGeneration &+= 1
    let generation = animationGeneration
    removeOutsideClickMonitor()
    activePaletteStore = nil
    panel.allowBecomingKey = false
    panel.resignKey()

    paletteContentView?.removeFromSuperview()
    paletteContentView = nil
    backdropView.layer?.cornerRadius = Self.collapsedCornerRadius

    if dimmerPanel.isVisible {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.13
        context.timingFunction = MorphingPanel.easeOutTiming
        dimmerPanel.animator().alphaValue = 0
      } completionHandler: { [weak self] in
        MainActor.assumeIsolated {
          guard let self, self.animationGeneration == generation, self.activePaletteStore == nil else { return }
          self.dimmerPanel.orderOut(nil)
        }
      }
    }

    panel.animateFrame(buttonFrame, duration: 0.13) { [weak self] in
      guard let self, animationGeneration == generation, activePaletteStore == nil else { return }
      triggerButtonView.isHidden = false
    }
  }

  private func installOutsideClickMonitor() {
    removeOutsideClickMonitor()
    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, self.activePaletteStore != nil else { return }
        self.store.send(.paletteResignedKey)
      }
    }
  }

  private func removeOutsideClickMonitor() {
    if let outsideClickMonitor {
      NSEvent.removeMonitor(outsideClickMonitor)
      self.outsideClickMonitor = nil
    }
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
    folderIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold)
    folderIconView.contentTintColor = .controlAccentColor
    folderIconView.translatesAutoresizingMaskIntoConstraints = false

    badgeIconView.image = NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: nil)
    badgeIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .bold)
      .applying(NSImage.SymbolConfiguration(paletteColors: [.white, .controlAccentColor]))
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

// MARK: - DimmerPanel

private final class DimmerPanel: NSPanel {
  override var canBecomeKey: Bool {
    false
  }

  override var canBecomeMain: Bool {
    false
  }
}

// MARK: - DimmerView

private final class DimmerView: NSView {

  // MARK: Lifecycle

  init(onTap: @escaping () -> Void) {
    self.onTap = onTap
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
    layer?.cornerRadius = 16
    layer?.masksToBounds = true
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: Internal

  override func mouseDown(with _: NSEvent) {
    onTap()
  }

  // MARK: Private

  private let onTap: () -> Void
}

// MARK: - MorphingPanel

private final class MorphingPanel: NSPanel {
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
      event.keyCode == 48,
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
