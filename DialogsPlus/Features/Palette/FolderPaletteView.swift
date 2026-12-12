import AppKit
import ComposableArchitecture
import RBKit
import SwiftUI

// MARK: - FolderPaletteView

struct FolderPaletteView: View {

  // MARK: Internal

  static let width: CGFloat = 320
  static let maxListHeight: CGFloat = 240

  @Bindable var store: StoreOf<FolderPalette>

  var onHeightChange: (CGFloat) -> Void = { _ in }

  var body: some View {
    VStack(spacing: 0) {
      searchHeader
      Divider()
      resultsList
    }
    .frame(width: Self.width)
    .background(.ultraThickMaterial)
    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
    )
    .fixedSize(horizontal: false, vertical: true)
    .onGeometryChange(for: CGFloat.self) { proxy in
      ceil(proxy.size.height)
    } action: { newHeight in
      guard newHeight > 0 else { return }
      onHeightChange(newHeight)
    }
    .onAppear {
      isSearchFocused = true
      store.send(.onAppear)
    }
  }

  // MARK: Private

  @FocusState private var isSearchFocused: Bool
  @State private var measuredListHeight: CGFloat = 44

  private var searchHeader: some View {
    HStack(spacing: 7) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(.secondary)

      TextField("Go to folder…", text: $store.query.sending(\.queryChanged))
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .focused($isSearchFocused)
        .onSubmit {
          store.send(.returnKeyPressed)
        }

      if store.isSearching {
        ProgressView()
          .controlSize(.mini)
      } else if !store.query.isEmpty {
        Button {
          store.send(.clearQueryButtonTapped)
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
  }

  @ViewBuilder
  private var resultsList: some View {
    if store.results.isEmpty {
      emptyState
    } else {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 1) {
            Text(store.sectionHeaderTitle)
              .font(.system(size: 10.5, weight: .semibold))
              .foregroundStyle(.secondary)
              .padding(.horizontal, 7)
              .padding(.top, 3)
              .padding(.bottom, 2)

            ForEach(Array(store.results.enumerated()), id: \.element.id) { index, result in
              FolderResultRow(
                result: result,
                isSelected: index == store.selectedIndex,
              )
              .id(result.id)
              .contentShape(Rectangle())
              .onTapGesture {
                store.send(.resultRowTapped(result))
              }
            }
          }
          .padding(4)
          .onGeometryChange(for: CGFloat.self) { proxy in
            ceil(proxy.size.height)
          } action: { newHeight in
            if newHeight > 0 {
              measuredListHeight = newHeight
            }
          }
        }
        .frame(height: min(measuredListHeight, Self.maxListHeight))
        .onChange(of: store.selectedIndex) { _, newIndex in
          if store.results.indices.contains(newIndex) {
            proxy.scrollTo(store.results[newIndex].id, anchor: .center)
          }
        }
      }
    }
  }

  private var emptyState: some View {
    Text(emptyStateMessage)
      .font(.system(size: 12))
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 14)
  }

  private var emptyStateMessage: String {
    if store.isSearching {
      return "Searching…"
    }
    return store.isSearchActive ? "No matching folders" : "No recent folders"
  }
}

// MARK: - FolderResultRow

private struct FolderResultRow: View {

  // MARK: Internal

  let result: FolderSearchResult
  let isSelected: Bool

  var body: some View {
    HStack(spacing: 6) {
      Image(nsImage: nsWorkspaceClient.icon(forFile: result.path))
        .resizable()
        .frame(width: 16, height: 16)

      Text(result.name)
        .font(.system(size: 12.5, weight: .medium))
        .lineLimit(1)
        .foregroundStyle(isSelected ? .white : .primary)

      Spacer(minLength: 8)

      Text(result.abbreviatedParentPath())
        .font(.system(size: 10.5))
        .lineLimit(1)
        .truncationMode(.head)
        .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
        .layoutPriority(-1)
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 3.5)
    .background(
      RoundedRectangle(cornerRadius: 5, style: .continuous)
        .fill(isSelected ? Color.accentColor : Color.clear)
    )
  }

  // MARK: Private

  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

}
