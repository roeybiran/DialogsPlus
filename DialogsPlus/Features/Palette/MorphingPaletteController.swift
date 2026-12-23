import AppKit
import ComposableArchitecture
import Core
import OSLog
import QuartzCore
import RBKit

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

  // MARK: Internal

  func sync(dialogFrame: CGRect?, paletteStore: StoreOf<FolderPalette>?) {
    let effectiveFrame = dialogFrame ?? paletteStore?.dialog.frame

    guard let dialogRect = effectiveFrame else {
      hideAll()
      return
    }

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
  private static let collapsedCornerRadius: CGFloat =
    if #available(macOS 26, *) {
      MorphingPalettePositioner.buttonSize.height / 2
    } else {
      7
    }

  private static let expandedCornerRadius: CGFloat = 12

  @Dependency(\.nsEventClient) private var nsEventClient

  private let store: StoreOf<AppFeature>
  private let generalMenuButton: NSPopUpButton?
  private let panel: MorphingPanel
  private let dimmerPanel: DimmerPanel
  private let backdropView: BorderedVisualEffectView
  private let triggerButtonView: TriggerButtonView

  private var paletteContentView: FolderPaletteContentView?
  private var activePaletteStore: StoreOf<FolderPalette>?
  private var outsideClickTask: Task<Void, Never>?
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
    outsideClickTask = Task { [weak self, nsEventClient] in
      for await _ in nsEventClient.globalEvents(mask: [.leftMouseDown, .rightMouseDown]) {
        guard let self, !Task.isCancelled else { break }
        guard activePaletteStore != nil else { continue }
        store.send(.paletteResignedKey)
      }
    }
  }

  private func removeOutsideClickMonitor() {
    outsideClickTask?.cancel()
    outsideClickTask = nil
  }
}
