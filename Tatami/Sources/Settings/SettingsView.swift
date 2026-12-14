// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - SettingsView

/// System-Settings-style layout: a sidebar of panes on the left, one
/// grouped form per pane on the right.
struct SettingsView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<SettingsFeature>

  var config: AppConfig {
    store.config
  }

  var body: some View {
    NavigationSplitView {
      SettingsSidebar(store: store, focusRequest: searchFocusRequest)
    } detail: {
      Group {
        Form {
          switch store.pane ?? .general {
          case .general: generalPane

          case .tiling: tilingPane

          case .workspaces: workspacesPane

          case .workspaceKeys: workspaceKeysPane

          case .focusMouse: focusMousePane

          case .gestures: gesturesPane

          case .hooks:
            HooksSettingsPane(
              store: store.scope(state: \.hooks, action: \.hooks)
            )
            .settingsSearchTarget("hooks")

          case .appearance: appearancePane
          }
        }
        .formStyle(.grouped)
        .navigationTitle((store.pane ?? .general).title)
        .environment(\.settingsSearchSelection, store.searchSelection?.id)
        .environment(\.settingsSearchNavigator, searchNavigator)
      }
    }
    .toolbar {
      Button("Search Settings", systemImage: "magnifyingglass") {
        searchFocusRequest &+= 1
      }
      .keyboardShortcut("f", modifiers: .command)
    }
    .persistentChangeAlert(
      $store.scope(state: \.overlayAwareApps.alert, action: \.overlayAwareApps.alert),
      suppressible: store.overlayAwareApps.alert?.buttons
        .contains(where: { $0.role == .destructive }) == true,
      suppress: Binding(
        get: { store.overlayAwareApps.suppressConfirmation },
        set: { store.send(.overlayAwareApps(.confirmationSuppressionChanged($0))) },
      ),
    )
    .persistentChangeAlert(
      $store.scope(state: \.appMinimumSizes.alert, action: \.appMinimumSizes.alert),
      suppressible: store.appMinimumSizes.alert?.buttons
        .contains(where: { $0.role == .destructive }) == true,
      suppress: Binding(
        get: { store.appMinimumSizes.suppressConfirmation },
        set: { store.send(.appMinimumSizes(.confirmationSuppressionChanged($0))) },
      ),
    )
    .persistentChangeAlert(
      $store.scope(state: \.alert, action: \.alert),
      suppressible: store.alert?.buttons.contains(where: { $0.role == .destructive }) == true,
      suppress: Binding(
        get: { store.suppressConfirmation },
        set: { store.send(.confirmationSuppressionChanged($0)) },
      ),
    )
    .sheet(isPresented: $store.isCLIReferencePresented) {
      CLIReferenceView()
    }
    .sheet(
      isPresented: Binding(
        get: { store.overlayAwareApps.isAppPickerPresented },
        set: {
          if !$0 {
            store.send(.overlayAwareApps(.appPickerDismissed))
          }
        },
      )
    ) {
      AppPickerSheet(
        apps: store.overlayAwareApps.availableRunningApps,
        onSelect: {
          store.send(.overlayAwareApps(.appPickerAppSelected($0)))
        },
        onChooseFile: {
          store.send(.overlayAwareApps(.chooseAppFileTapped))
        },
        onCancel: {
          store.send(.overlayAwareApps(.appPickerDismissed))
        },
      )
    }
    .sheet(
      isPresented: Binding(
        get: { store.appMinimumSizes.isAppPickerPresented },
        set: {
          if !$0 {
            store.send(.appMinimumSizes(.appPickerDismissed))
          }
        },
      )
    ) {
      AppPickerSheet(
        apps: store.appMinimumSizes.availableRunningApps,
        onSelect: {
          store.send(.appMinimumSizes(.appPickerAppSelected($0)))
        },
        onChooseFile: {
          store.send(.appMinimumSizes(.chooseAppFileTapped))
        },
        onCancel: {
          store.send(.appMinimumSizes(.appPickerDismissed))
        },
      )
    }
    .frame(minWidth: 680, minHeight: 540)
    .onDisappear { searchNavigator.cancel() }
    // All side effects (status reads, permission/CLI/update streams, the AX
    // change subscription) live in the reducer — the view just starts it.
    .task { await store.send(.task).finish() }
    .onChange(of: store.searchSelection) { _, selection in
      guard let selection else {
        searchNavigator.cancel()
        return
      }
      searchNavigator.select(selection.id, request: selection.request, reduceMotion: reduceMotion)
    }
  }

  func borderColorBinding(
    _ keyPath: WritableKeyPath<AppSettings, String> & Sendable
  ) -> Binding<Color> {
    let hex = setting(keyPath)
    return Binding(
      get: { Color(hex: hex.wrappedValue) ?? .blue },
      set: { color in
        if let value = color.toHex() {
          hex.wrappedValue = value
        }
      },
    )
  }

  func setting<Value: Equatable & Sendable>(
    _ keyPath: WritableKeyPath<AppSettings, Value> & Sendable
  ) -> Binding<Value> {
    Binding(
      get: { store.config.settings[keyPath: keyPath] },
      set: { store.send(.set(\.[setting: keyPath], $0)) },
    )
  }

  // MARK: Private

  @State private var searchFocusRequest: UInt64 = 0
  @State private var searchNavigator = SettingsSearchNavigator()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

extension SettingsFeature.Pane {
  var title: LocalizedStringResource {
    switch self {
    case .general: "General"
    case .tiling: "Tiling"
    case .workspaces: "Workspaces"
    case .workspaceKeys: "Workspace Keys"
    case .focusMouse: "Focus & Mouse"
    case .gestures: "Gestures"
    case .hooks: "Hooks"
    case .appearance: "Appearance"
    }
  }

  var icon: String {
    switch self {
    case .general: "gearshape"
    case .tiling: "rectangle.split.2x2"
    case .workspaces: "square.stack.3d.up"
    case .workspaceKeys: "keyboard"
    case .focusMouse: "cursorarrow.motionlines"
    case .gestures: "hand.draw"
    case .hooks: "bolt.circle"
    case .appearance: "paintbrush"
    }
  }
}
