// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Sharing
import SwiftUI
import TatamiKit

/// Edits global `AppSettings` (declarative `@Shared` config bindings) and
/// drives the system-touching bits — CLI install, Accessibility, updates —
/// through `SettingsFeature`.
///
/// System-Settings-style layout: a sidebar of panes on the left, one
/// grouped form per pane on the right.
struct SettingsView: View {

  // MARK: Internal

  enum Pane: String, CaseIterable, Identifiable {
    case general
    case tiling
    case workspaces
    case workspaceKeys
    case focusMouse
    case gestures
    case appearance
    case hooks

    // MARK: Internal

    var id: String {
      rawValue
    }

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

  /// A deep-link from elsewhere in the app (e.g. a workspace's derived
  /// shortcut) requesting a specific pane. Routed into `pane`, then cleared
  /// via `onSectionConsumed`.
  var pendingSection: SettingsSection? = nil
  var onSectionConsumed: () -> Void = { }
  var onStartOnboarding: () -> Void = { }

  @Shared(.tatamiConfig) var config

  /// Not `private`: the pane bodies live in SettingsView+Panes.swift, a
  /// cross-file extension of this view.
  @State var store = Store(initialState: SettingsFeature.State()) {
    SettingsFeature()
  }

  @State var isCLIReferencePresented = false

  var body: some View {
    NavigationSplitView {
      SettingsSidebar(
        config: config,
        pane: Binding(get: { pane }, set: { value in
          guard pane != value else { return }
          pane = value
          selectedSearchItem = nil
          searchNavigator.cancel()
        }),
        focusRequest: searchFocusRequest,
        resetRequest: searchResetRequest,
      ) { item in
        guard let destination = Pane(rawValue: item.pane) else { return }
        pane = destination
        selectedSearchItem = item.id
        searchNavigationID &+= 1
        searchNavigator.select(item.id, request: searchNavigationID, reduceMotion: reduceMotion)
      }
    } detail: {
      Group {
        Form {
          switch pane ?? .general {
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
        .navigationTitle((pane ?? .general).title)
        .environment(\.settingsSearchSelection, selectedSearchItem)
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
    .sheet(isPresented: $isCLIReferencePresented) {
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
    // Consume a deep-link into a specific pane (e.g. from a workspace's
    // derived shortcut). `initial` covers the tab already being open.
    .onChange(of: pendingSection, initial: true) { _, section in
      guard let section, let target = Pane(rawValue: section.rawValue) else { return }
      searchResetRequest &+= 1
      selectedSearchItem = nil
      searchNavigator.cancel()
      pane = target
      onSectionConsumed()
    }
  }

  /// SwiftUI `Color` binding backed by a hex-string field in settings.
  func borderColorBinding(
    _ keyPath: WritableKeyPath<AppSettings, String>
  ) -> Binding<Color> {
    Binding(
      get: { Color(hex: config.settings[keyPath: keyPath]) ?? .blue },
      set: { newColor in
        guard let hex = newColor.toHex() else { return }
        $config.withLock { $0.settings[keyPath: keyPath] = hex }
      },
    )
  }

  /// Two-way binding for a single `AppSettings` field, persisted through
  /// the shared config's lock.
  func setting<Value>(
    _ keyPath: WritableKeyPath<AppSettings, Value>
  ) -> Binding<Value> {
    Binding(
      get: { config.settings[keyPath: keyPath] },
      set: { newValue in
        $config.withLock { $0.settings[keyPath: keyPath] = newValue }
      },
    )
  }

  // MARK: Private

  @State private var pane: Pane? = .general
  @State private var selectedSearchItem: String?
  @State private var searchNavigationID: UInt64 = 0
  @State private var searchFocusRequest: UInt64 = 0
  @State private var searchResetRequest: UInt64 = 0
  @State private var searchNavigator = SettingsSearchNavigator()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}
