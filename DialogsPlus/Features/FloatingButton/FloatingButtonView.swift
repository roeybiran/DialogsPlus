import SwiftUI

// MARK: - FloatingButtonView

struct FloatingButtonView: View {

  // MARK: Internal

  nonisolated static let buttonSize = CGSize(width: 40, height: 40)
  nonisolated static let shadowPadding: CGFloat = 10
  nonisolated static let panelSize = CGSize(
    width: buttonSize.width + shadowPadding * 2,
    height: buttonSize.height + shadowPadding * 2,
  )

  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      ZStack {
        Image(systemName: "folder.fill")
          .font(.system(size: 18, weight: .semibold))
          .foregroundStyle(
            LinearGradient(
              colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
              startPoint: .top,
              endPoint: .bottom,
            )
          )

        Image(systemName: "plus.circle.fill")
          .font(.system(size: 11, weight: .bold))
          .symbolRenderingMode(.palette)
          .foregroundStyle(.white, Color.accentColor)
          .offset(x: 7, y: 6)
      }
      .frame(width: Self.buttonSize.width, height: Self.buttonSize.height)
      .background(.ultraThinMaterial, in: Circle())
      .overlay(
        Circle()
          .strokeBorder(
            LinearGradient(
              colors: [.white.opacity(isHovered ? 0.55 : 0.38), .white.opacity(0.08)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing,
            ),
            lineWidth: 1,
          )
      )
      .shadow(color: .black.opacity(0.28), radius: 6, y: 2)
    }
    .buttonStyle(.plain)
    .help("Go to Folder (⇧⌘G)")
    .scaleEffect(isHovered ? 1.07 : 1.0)
    .onHover { hovering in
      withAnimation(.easeOut(duration: 0.14)) {
        isHovered = hovering
      }
    }
    .frame(width: Self.panelSize.width, height: Self.panelSize.height)
  }

  // MARK: Private

  @State private var isHovered = false
}

// MARK: - FloatingButtonPositioner

nonisolated enum FloatingButtonPositioner {
  /// Computes the AppKit screen frame for the `60×60` button `NSPanel`, tucked inside
  /// the Open/Save dialog's top-trailing corner border.
  static func panelFrame(
    forDialogAppKitRect dialogRect: CGRect,
    in screenFrame: CGRect,
    buttonSize: CGSize = FloatingButtonView.buttonSize,
    panelSize: CGSize = FloatingButtonView.panelSize,
  ) -> CGRect {
    let inset: CGFloat = 8
    let screenPadding: CGFloat = 8
    let halfW = buttonSize.width / 2
    let halfH = buttonSize.height / 2

    let rawCenterX = dialogRect.maxX - inset - halfW
    let rawCenterY = dialogRect.maxY - inset - halfH

    let clampedCenterX = min(
      max(rawCenterX, screenFrame.minX + halfW + screenPadding),
      screenFrame.maxX - halfW - screenPadding,
    )
    let clampedCenterY = min(
      max(rawCenterY, screenFrame.minY + halfH + screenPadding),
      screenFrame.maxY - halfH - screenPadding,
    )

    return CGRect(
      x: round(clampedCenterX - panelSize.width / 2),
      y: round(clampedCenterY - panelSize.height / 2),
      width: panelSize.width,
      height: panelSize.height,
    )
  }
}
