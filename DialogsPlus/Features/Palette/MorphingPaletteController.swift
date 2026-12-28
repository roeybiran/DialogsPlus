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

    let rootView = NSView(frame: NSRect(origin: .zero, size: MorphingPalettePositioner.buttonSize))
    rootView.wantsLayer = true
    rootView.autoresizingMask = [.width, .height]

    backdropView.material = .popover
    backdropView.blendingMode = .behindWindow
    backdropView.state = .active
    backdropView.wantsLayer = true
    backdropView.layer?.masksToBounds = true
    backdropView.layer?.cornerRadius = Self.collapsedCornerRadius
    backdropView.layer?.borderWidth = .PALETTE_BACKDROP_BORDER_WIDTH
    backdropView.updateBorderColor()
    backdropView.autoresizingMask = [.width, .height]
    backdropView.frame = rootView.bounds
    backdropView.isHidden = true

    triggerButtonView.translatesAutoresizingMaskIntoConstraints = false

    rootView.addSubview(backdropView)
    rootView.addSubview(triggerButtonView)

    NSLayoutConstraint.activate([
      triggerButtonView.topAnchor.constraint(equalTo: rootView.topAnchor),
      triggerButtonView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
      triggerButtonView.widthAnchor.constraint(equalToConstant: MorphingPalettePositioner.buttonSize.width),
      triggerButtonView.heightAnchor.constraint(equalToConstant: MorphingPalettePositioner.buttonSize.height),
    ])

    panel.contentView = rootView
  }

  // MARK: Internal

  func sync(
    dialogFrame: CGRect?,
    paletteStore: StoreOf<FolderPaletteFeature>?,
    animateDismissal: Bool = true,
  ) {
    let effectiveFrame = dialogFrame ?? paletteStore?.dialog.frame

    guard let dialogRect = effectiveFrame else {
      hideAll()
      return
    }

    let dialogCenter = CGPoint(x: dialogRect.midX, y: dialogRect.midY)
    let screen = screenClient.screens().first { $0.frame.contains(dialogCenter) } ?? screenClient.main()
    let visibleFrame = screen?.visibleFrame ?? .FALLBACK_SCREEN_VISIBLE_FRAME

    let targetButtonFrame = MorphingPalettePositioner.buttonFrame(
      forDialogAppKitRect: dialogRect,
      in: visibleFrame,
    )
    lastButtonFrame = targetButtonFrame
    lastVisibleFrame = visibleFrame

    if let paletteStore {
      if activePaletteStore == nil {
        expand(store: paletteStore, from: targetButtonFrame, over: dialogRect, in: visibleFrame)
      } else {
        if dimmerPanel.isVisible, dimmerPanel.frame != dialogRect {
          dimmerPanel.setFrame(dialogRect, display: true)
        }
        let targetFrame = MorphingPalettePositioner.expandedFrame(
          forDialogAppKitRect: dialogRect,
          in: visibleFrame,
          preferredSize: CGSize(
            width: FolderPaletteContentView.preferredSize.width,
            height: paletteStore.preferredPaletteHeight,
          ),
        )
        if !isExpanding, panel.frame != targetFrame {
          panel.setFrame(targetFrame, display: true)
        }
      }
    } else {
      if activePaletteStore != nil {
        if animateDismissal {
          collapse(to: targetButtonFrame)
        } else {
          collapseImmediately(to: targetButtonFrame)
        }
      } else if !panel.isVisible {
        showTriggerButton(at: targetButtonFrame)
      } else if panel.frame != targetButtonFrame {
        panel.animateFrame(targetButtonFrame, duration: .BUTTON_REPOSITION_ANIMATION_DURATION)
      }
    }
  }

  func hideAll() {
    animationGeneration &+= 1
    removeOutsideClickMonitor()
    activePaletteStore = nil
    isExpanding = false
    paletteContentView?.removeFromSuperview()
    paletteContentView = nil
    backdropView.isHidden = true
    backdropView.alphaValue = 1
    backdropView.layer?.removeAnimation(forKey: "cornerRadius")
    backdropView.layer?.cornerRadius = Self.collapsedCornerRadius
    triggerButtonView.isHidden = false
    triggerButtonView.alphaValue = 1
    triggerButtonView.layer?.removeAnimation(forKey: "appearScale")
    panel.alphaValue = 1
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
      .PALETTE_COLLAPSED_LEGACY_CORNER_RADIUS
    }

  private static let expandedCornerRadius = CGFloat.PALETTE_EXPANDED_CORNER_RADIUS

  @Dependency(\.nsEventClient) private var nsEventClient
  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient
  @Dependency(\.screenClient) private var screenClient

  private let store: StoreOf<AppFeature>
  private let generalMenuButton: NSPopUpButton?
  private let panel: MorphingPanel
  private let dimmerPanel: DimmerPanel
  private let backdropView: BorderedVisualEffectView
  private let triggerButtonView: TriggerButtonView

  private var paletteContentView: FolderPaletteContentView?
  private var activePaletteStore: StoreOf<FolderPaletteFeature>?
  private var isExpanding = false
  private var outsideClickTask: Task<Void, Never>?
  private var animationGeneration: UInt64 = 0
  private var lastButtonFrame = CGRect(origin: .zero, size: MorphingPalettePositioner.buttonSize)
  private var lastVisibleFrame = CGRect.FALLBACK_SCREEN_VISIBLE_FRAME

  private static func centeredScaleTransform(_ scale: CGFloat, size: CGSize) -> CATransform3D {
    let centerX = size.width / 2
    let centerY = size.height / 2
    var transform = CATransform3DIdentity
    transform = CATransform3DTranslate(transform, centerX, centerY, 0)
    transform = CATransform3DScale(transform, scale, scale, 1)
    transform = CATransform3DTranslate(transform, -centerX, -centerY, 0)
    return transform
  }

  private func expand(
    store paletteStore: StoreOf<FolderPaletteFeature>,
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
    triggerButtonView.layer?.removeAnimation(forKey: "appearScale")
    panel.alphaValue = 1

    animationGeneration &+= 1
    let generation = animationGeneration

    paletteContentView?.removeFromSuperview()
    paletteContentView = nil
    let contentView = FolderPaletteContentView(store: paletteStore, popUpButton: generalMenuButton)
    let targetFrame = MorphingPalettePositioner.expandedFrame(
      forDialogAppKitRect: dialogRect,
      in: visibleFrame,
      preferredSize: CGSize(
        width: FolderPaletteContentView.preferredSize.width,
        height: paletteStore.preferredPaletteHeight,
      ),
    )

    activePaletteStore = paletteStore
    isExpanding = true
    backdropView.isHidden = false
    backdropView.alphaValue = 0
    animateCornerRadius(
      from: Self.collapsedCornerRadius,
      to: Self.expandedCornerRadius,
      duration: .PALETTE_EXPAND_ANIMATION_DURATION,
    )

    panel.allowBecomingKey = true
    panel.makeKeyAndOrderFront(nil)
    installOutsideClickMonitor()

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
      context.duration = .PALETTE_EXPAND_ANIMATION_DURATION
      context.timingFunction = MorphingPanel.easeOutTiming
      dimmerPanel.animator().alphaValue = 1
      backdropView.animator().alphaValue = 1
      triggerButtonView.animator().alphaValue = 0
      contentView.animator().alphaValue = 1
    }

    panel.animateFrame(targetFrame, duration: .PALETTE_EXPAND_ANIMATION_DURATION) { [weak self] in
      guard let self, animationGeneration == generation, activePaletteStore != nil else { return }
      isExpanding = false
      triggerButtonView.isHidden = true
      triggerButtonView.alphaValue = 1
      backdropView.alphaValue = 1
      contentView.frame = backdropView.bounds
      contentView.autoresizingMask = [.width, .height]
      contentView.alphaValue = 1

      let latestFrame = MorphingPalettePositioner.expandedFrame(
        forDialogAppKitRect: dialogRect,
        in: visibleFrame,
        preferredSize: CGSize(
          width: FolderPaletteContentView.preferredSize.width,
          height: paletteStore.preferredPaletteHeight,
        ),
      )
      if panel.frame != latestFrame {
        panel.setFrame(latestFrame, display: true)
      }
    }
  }

  private func collapseImmediately(to buttonFrame: CGRect) {
    Self.logger.info("Dismissing palette immediately")
    animationGeneration &+= 1
    removeOutsideClickMonitor()
    activePaletteStore = nil
    isExpanding = false
    panel.allowBecomingKey = false
    panel.resignKey()

    paletteContentView?.removeFromSuperview()
    paletteContentView = nil

    if dimmerPanel.isVisible {
      dimmerPanel.orderOut(nil)
      dimmerPanel.alphaValue = 0
    }

    backdropView.layer?.removeAnimation(forKey: "cornerRadius")
    backdropView.layer?.cornerRadius = Self.collapsedCornerRadius
    backdropView.isHidden = true
    backdropView.alphaValue = 1

    triggerButtonView.isHidden = false
    triggerButtonView.alphaValue = 1

    panel.setFrame(buttonFrame, display: true)
    panel.invalidateShadow()
  }

  private func collapse(to buttonFrame: CGRect) {
    Self.logger.info("Collapsing palette back to button")
    animationGeneration &+= 1
    let generation = animationGeneration
    removeOutsideClickMonitor()
    activePaletteStore = nil
    isExpanding = false
    panel.allowBecomingKey = false
    panel.resignKey()

    let collapsingContent = paletteContentView
    collapsingContent?.autoresizingMask = [.minXMargin, .minYMargin]

    triggerButtonView.isHidden = false
    triggerButtonView.alphaValue = 0

    animateCornerRadius(
      from: Self.expandedCornerRadius,
      to: Self.collapsedCornerRadius,
      duration: .PALETTE_COLLAPSE_ANIMATION_DURATION,
    )

    NSAnimationContext.runAnimationGroup { context in
      context.duration = .PALETTE_COLLAPSE_ANIMATION_DURATION
      context.timingFunction = MorphingPanel.easeOutTiming
      collapsingContent?.animator().alphaValue = 0
      backdropView.animator().alphaValue = 0
      triggerButtonView.animator().alphaValue = 1
      if dimmerPanel.isVisible {
        dimmerPanel.animator().alphaValue = 0
      }
    } completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.animationGeneration == generation, self.activePaletteStore == nil else { return }
        self.dimmerPanel.orderOut(nil)
      }
    }

    panel.animateFrame(buttonFrame, duration: .PALETTE_COLLAPSE_ANIMATION_DURATION) { [weak self] in
      guard let self, animationGeneration == generation, activePaletteStore == nil else { return }
      collapsingContent?.removeFromSuperview()
      if paletteContentView === collapsingContent {
        paletteContentView = nil
      }
      backdropView.isHidden = true
      backdropView.alphaValue = 1
      triggerButtonView.isHidden = false
      triggerButtonView.alphaValue = 1
    }
  }

  private func showTriggerButton(at targetButtonFrame: CGRect) {
    backdropView.isHidden = true
    triggerButtonView.isHidden = false
    triggerButtonView.alphaValue = 1
    triggerButtonView.layer?.removeAnimation(forKey: "appearScale")

    panel.alphaValue = 0
    panel.setFrame(targetButtonFrame, display: true)
    panel.orderFrontRegardless()

    if !nsWorkspaceClient.accessibilityDisplayShouldReduceMotion(), let layer = triggerButtonView.layer {
      let spring = CASpringAnimation(keyPath: "transform")
      spring.fromValue = Self.centeredScaleTransform(
        .TRIGGER_BUTTON_APPEAR_INITIAL_SCALE,
        size: MorphingPalettePositioner.buttonSize,
      )
      spring.toValue = CATransform3DIdentity
      spring.stiffness = .TRIGGER_BUTTON_APPEAR_SPRING_STIFFNESS
      spring.damping = .TRIGGER_BUTTON_APPEAR_SPRING_DAMPING
      spring.duration = spring.settlingDuration
      layer.transform = CATransform3DIdentity
      layer.add(spring, forKey: "appearScale")
    }

    NSAnimationContext.runAnimationGroup { context in
      context.duration = .BUTTON_APPEAR_ANIMATION_DURATION
      context.timingFunction = MorphingPanel.easeOutTiming
      panel.animator().alphaValue = 1
    }
  }

  private func animateCornerRadius(from startRadius: CGFloat, to endRadius: CGFloat, duration: TimeInterval) {
    guard let layer = backdropView.layer else { return }
    let animation = CABasicAnimation(keyPath: "cornerRadius")
    animation.fromValue = startRadius
    animation.toValue = endRadius
    animation.duration = duration
    animation.timingFunction = MorphingPanel.easeOutTiming
    layer.cornerRadius = endRadius
    layer.add(animation, forKey: "cornerRadius")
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
