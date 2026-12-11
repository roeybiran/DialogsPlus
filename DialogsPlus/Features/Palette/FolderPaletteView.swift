import AppKit
import ComposableArchitecture
import RBKit
import SwiftUI

// MARK: - FolderPaletteView

struct FolderPaletteView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<FolderPalette>

  var body: some View {
    VStack(spacing: 0) {
      searchHeader
      Divider()
      resultsList
      Divider()
      footerBar
    }
    .frame(width: 560, height: 380)
    .background(.ultraThickMaterial)
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
    )
    .onAppear {
      isSearchFocused = true
      store.send(.onAppear)
    }
  }

  // MARK: Private

  @FocusState private var isSearchFocused: Bool

  private var searchHeader: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.secondary)

      TextField("Search folders or type a path (~/ or /)…", text: $store.query.sending(\.queryChanged))
        .textFieldStyle(.plain)
        .font(.system(size: 16))
        .focused($isSearchFocused)
        .onSubmit {
          store.send(.returnKeyPressed)
        }

      if store.isSearching {
        ProgressView()
          .controlSize(.small)
      } else if !store.query.isEmpty {
        Button {
          store.send(.clearQueryButtonTapped)
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
  }

  private var resultsList: some View {
    ScrollViewReader { proxy in
      ScrollView {
        if store.results.isEmpty {
          emptyState
        } else {
          LazyVStack(spacing: 2) {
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
          .padding(6)
        }
      }
      .onChange(of: store.selectedIndex) { _, newIndex in
        if store.results.indices.contains(newIndex) {
          proxy.scrollTo(store.results[newIndex].id, anchor: .center)
        }
      }
    }
  }

  private var emptyState: some View {
    VStack(spacing: 6) {
      Spacer()
      Text(store.isSearching ? "Searching…" : "No matching folders")
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
      Spacer()
    }
    .frame(maxWidth: .infinity, minHeight: 260)
  }

  private var footerBar: some View {
    HStack(spacing: 14) {
      Label("Navigate", systemImage: "arrow.up.arrow.down")
      Label("Go to Folder", systemImage: "return")
      Spacer()
      Text("esc to dismiss")
    }
    .font(.system(size: 11))
    .foregroundStyle(.secondary)
    .padding(.horizontal, 14)
    .padding(.vertical, 7)
  }
}

// MARK: - FolderResultRow

private struct FolderResultRow: View {

  // MARK: Internal

  let result: FolderSearchResult
  let isSelected: Bool

  var body: some View {
    HStack(spacing: 10) {
      Image(nsImage: nsWorkspaceClient.icon(forFile: result.path))
        .resizable()
        .frame(width: 24, height: 24)

      VStack(alignment: .leading, spacing: 1) {
        Text(result.name)
          .font(.system(size: 13, weight: .medium))
          .lineLimit(1)
          .foregroundStyle(isSelected ? .white : .primary)

        Text(result.abbreviatedParentPath())
          .font(.system(size: 11))
          .lineLimit(1)
          .truncationMode(.middle)
          .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
      }

      Spacer(minLength: 0)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .fill(isSelected ? Color.accentColor : Color.clear)
    )
  }

  // MARK: Private

  @Dependency(\.nsWorkspaceClient) private var nsWorkspaceClient

}
