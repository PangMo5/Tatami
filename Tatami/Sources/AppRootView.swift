// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - AppRootView

struct AppRootView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<AppFeature>

  var body: some View {
    Group {
      if !store.isEditorOpen {
        Color.clear
      } else if store.isConfigurationReady {
        content
      } else {
        VStack(spacing: 12) {
          if let error = store.configurationLoadError {
            Text("Configuration could not be loaded")
            Text(error).font(.caption).textSelection(.enabled)
            Button("Retry") { store.send(.task(store.externalEvents)) }
          } else {
            ProgressView("Loading configuration…")
          }
        }
        .padding()
      }
    }
    .frame(minWidth: 800, minHeight: 600)
    .background(EditorWindowLifecycle { open in
      if open != store.isEditorOpen {
        store.send(.editorWindowOpenChanged(open))
      }
    })
    .onAppear { store.send(.editorWindowOpenChanged(true)) }
  }

  // MARK: Private

  private var content: some View {
    TabView(selection: Binding(
      get: { store.selectedTab },
      set: { store.send(.tabSelected($0)) },
    )) {
      WorkspaceListView(
        store: store.scope(state: \.workspaceList, action: \.workspaceList),
        activationStore: store.scope(state: \.activation, action: \.activation),
      )
      .tabItem { Label("Workspaces", systemImage: "rectangle.3.group") }
      .tag(AppTab.workspaces)

      SettingsView(store: store.scope(state: \.settings, action: \.settings))
        .tabItem { Label("Settings", systemImage: "gearshape") }
        .tag(AppTab.settings)

      AboutView()
        .tabItem { Label("About", systemImage: "info.circle") }
        .tag(AppTab.about)
    }
  }

}

// MARK: - EditorWindowLifecycle

/// A macOS Window scene can retain its hosting view after Cmd-W. Observe
/// only this window's close/reopen, never a Space switch or minimization.
private struct EditorWindowLifecycle: NSViewRepresentable {
  final class Probe: NSView {

    // MARK: Internal

    var changed: ((Bool) -> Void)?

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      let center = NotificationCenter.default
      center.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
      center.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
      guard let window else { return }
      center.addObserver(self, selector: #selector(closing), name: NSWindow.willCloseNotification, object: window)
      center.addObserver(self, selector: #selector(opened), name: NSWindow.didBecomeKeyNotification, object: window)
    }

    // MARK: Private

    @objc
    private func closing(_: Notification) {
      changed?(false)
    }

    @objc
    private func opened(_: Notification) {
      changed?(true)
    }

  }

  var changed: (Bool) -> Void

  func makeNSView(context _: Context) -> Probe {
    let probe = Probe()
    probe.changed = changed
    return probe
  }

  func updateNSView(_ view: Probe, context _: Context) {
    view.changed = changed
  }
}
