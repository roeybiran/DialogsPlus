import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import OSLog
import RBKit
import SwiftUI

// MARK: - FolderPaletteController

final class FolderPaletteController: NSObject, NSWindowDelegate {

  // MARK: Lifecycle

  init(onResignKey: @escaping () -> Void) {
    self.onResignKey = onResignKey
    panel = PalettePanel(
      contentRect: NSRect(x: 0, y: 0, width: FolderPaletteView.width, height: 160),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false,
    )
    super.init()

    panel.delegate = self
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.isMovableByWindowBackground = true
    panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
  }

  // MARK: Internal

  func show(store: StoreOf<FolderPalette>) {
    Self.logger
      .info("Showing palette for \(store.dialog.appName, privacy: .public) (\(store.dialog.kind.rawValue, privacy: .public))")
    paletteStore = store
    let rootView = FolderPaletteView(store: store) { [weak self] newHeight in
      self?.updatePanelHeight(newHeight)
    }
    panel.contentView = NSHostingView(rootView: rootView)
    positionPanel(relativeTo: store.dialog.frame)
    installKeyMonitor()

    @Dependency(\.nsRunningApplicationClient) var nsRunningApplicationClient
    _ = nsRunningApplicationClient.activate(nsRunningApplicationClient.current(), .activateIgnoringOtherApps)
    panel.makeKeyAndOrderFront(nil)
  }

  func hide() {
    guard panel.isVisible || paletteStore != nil else { return }
    Self.logger.info("Hiding palette")
    paletteStore = nil
    removeKeyMonitor()
    panel.orderOut(nil)
    panel.contentView = nil
  }

  func windowDidResignKey(_: Notification) {
    guard paletteStore != nil else { return }
    onResignKey()
  }

  // MARK: Private

  private static let logger = Logger(subsystem: "DialogsPlus", category: "Palette")

  private let panel: PalettePanel
  private let onResignKey: () -> Void

  private var paletteStore: StoreOf<FolderPalette>?
  private var keyMonitor: Any?

  private func positionPanel(relativeTo axFrame: CGRect?) {
    let panelSize = panel.frame.size
    let padding: CGFloat = 12

    if let axFrame {
      let dialogRect = AXHelpers.appKitRect(fromAXRect: axFrame)
      let dialogCenter = CGPoint(x: dialogRect.midX, y: dialogRect.midY)
      let screen = NSScreen.screens.first { $0.frame.contains(dialogCenter) } ?? NSScreen.main
      let screenFrame = screen?.frame ?? dialogRect
      let buttonFrame = FloatingButtonPositioner.panelFrame(
        forDialogAppKitRect: dialogRect,
        in: screenFrame,
      )

      let shadowInset = FloatingButtonView.shadowPadding
      let rawMaxX = buttonFrame.maxX - shadowInset
      let rawTopY = buttonFrame.minY + shadowInset - 6

      var originX = rawMaxX - panelSize.width
      var originY = rawTopY - panelSize.height

      if let visible = screen?.visibleFrame {
        originX = min(max(originX, visible.minX + padding), visible.maxX - panelSize.width - padding)
        originY = min(max(originY, visible.minY + padding), visible.maxY - panelSize.height - padding)
      }

      panel.setFrameOrigin(NSPoint(x: round(originX), y: round(originY)))
      return
    }

    let screen = NSScreen.main ?? NSScreen.screens.first
    let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1200, height: 800)
    let originX = visible.midX - panelSize.width / 2
    let originY = visible.midY - panelSize.height / 2 + 40
    panel.setFrameOrigin(NSPoint(x: round(originX), y: round(originY)))
  }

  private func updatePanelHeight(_ newHeight: CGFloat) {
    let roundedHeight = ceil(newHeight)
    let currentFrame = panel.frame
    guard abs(currentFrame.height - roundedHeight) >= 1 else { return }

    // Keep the top edge pinned so the search bar never jumps vertically as results change.
    var newFrame = NSRect(
      x: currentFrame.origin.x,
      y: currentFrame.maxY - roundedHeight,
      width: FolderPaletteView.width,
      height: roundedHeight,
    )

    if let visible = panel.screen?.visibleFrame {
      let padding: CGFloat = 12
      if newFrame.minY < visible.minY + padding {
        newFrame.origin.y = visible.minY + padding
      }
    }

    panel.setFrame(newFrame, display: true)
  }

  private func installKeyMonitor() {
    removeKeyMonitor()
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self, panel.isVisible else { return event }
      return handleLocalKeyDown(event)
    }
  }

  private func removeKeyMonitor() {
    if let keyMonitor {
      NSEvent.removeMonitor(keyMonitor)
      self.keyMonitor = nil
    }
  }

  private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
    guard let store = paletteStore else { return event }

    let keyCode = Int(event.keyCode)
    let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

    if keyCode == kVK_Escape {
      store.send(.escapeKeyPressed)
      return nil
    }

    if keyCode == kVK_UpArrow || (keyCode == kVK_ANSI_P && modifiers == .control) {
      store.send(.moveSelection(-1))
      return nil
    }

    if keyCode == kVK_DownArrow || (keyCode == kVK_ANSI_N && modifiers == .control) {
      store.send(.moveSelection(1))
      return nil
    }

    if keyCode == kVK_Return || keyCode == kVK_ANSI_KeypadEnter {
      store.send(.returnKeyPressed)
      return nil
    }

    return event
  }
}

// MARK: - PalettePanel

private final class PalettePanel: NSPanel {
  override var canBecomeKey: Bool {
    true
  }

  override var canBecomeMain: Bool {
    false
  }
}
