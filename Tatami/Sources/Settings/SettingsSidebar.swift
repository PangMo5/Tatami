// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

/// Only the sidebar observes the query so typing does not rebuild the form.
struct SettingsSidebar: View {

  // MARK: Internal

  typealias Pane = SettingsFeature.Pane

  @Bindable var store: StoreOf<SettingsFeature>

  let focusRequest: UInt64

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(.secondary)
        TextField("Search Settings", text: $store.searchText)
          .textFieldStyle(.plain)
          .focused($isSearchFocused)
          .accessibilityIdentifier("settings-search")
          .onExitCommand { store.searchText = "" }
        if !store.searchText.isEmpty {
          Button("Clear Search", systemImage: "xmark.circle.fill") {
            store.searchText = ""
            isSearchFocused = true
          }
          .labelStyle(.iconOnly)
          .buttonStyle(.plain)
          .foregroundStyle(.secondary)
        }
      }
      .padding(8)
      .background(.quaternary, in: .rect(cornerRadius: 8))
      .padding(10)

      if !store.isSearching {
        List(selection: $store.pane.sending(\.paneSelected)) {
          ForEach(Pane.allCases.filter { $0 != .hooks }, id: \.self) { pane in
            Label(pane.title, systemImage: pane.icon).tag(pane)
          }
          Section("Advanced") {
            Label(Pane.hooks.title, systemImage: Pane.hooks.icon).tag(Pane.hooks)
          }
        }
        .listStyle(.sidebar)
      } else {
        let results = store.searchResults
        List {
          if results.isEmpty {
            Text("No settings found")
              .foregroundStyle(.secondary)
              .accessibilityIdentifier("settings-search-empty")
          }
          ForEach(results) { item in
            Button {
              store.send(.searchResultSelected(item))
            } label: {
              VStack(alignment: .leading, spacing: 3) {
                Text(item.title).lineLimit(2)
                if let destination = Pane(rawValue: item.pane) {
                  Text(destination.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings-result-\(item.id)")
          }
        }
        .listStyle(.sidebar)
        // A new query must not inherit the previous results' scroll offset.
        .id(store.searchText)
      }
    }
    .navigationSplitViewColumnWidth(min: 180, ideal: 230, max: 320)
    .onChange(of: focusRequest) { isSearchFocused = true }
  }

  // MARK: Private

  @FocusState private var isSearchFocused: Bool

}
