// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - MenuBarLabel

/// Menu bar status item label: shows the active workspace's name + icon
/// so the bar reflects where you are, not just a static app glyph.
struct MenuBarLabel: View {

  // MARK: Internal

  @Bindable var store: StoreOf<AppFeature>

  var body: some View {
    // MenuBarExtra only reliably renders a single icon + title from a SwiftUI
    // label (extra `Image`s are dropped, and images inlined into a `Text`
    // don't render at all). Rasterize the composed row to a *template*
    // NSImage instead, which the menu bar then tints and highlights like any
    // status item — so we can show any mix of profile / workspace icons+names.
    MenuBarTemplate(content: store.menuBarLabel, scale: scale, direction: direction)
      .equatable()
      .task { store.send(.task(store.externalEvents)) }
      .onChange(of: store.onboarding.presentationRequest) { _, request in
        if request > 0 {
          openWindow(id: "onboarding")
          NSApp.activate(ignoringOtherApps: true)
        }
      }
  }

  // MARK: Private

  @Environment(\.openWindow) private var openWindow

  @Environment(\.displayScale) private var scale
  @Environment(\.layoutDirection) private var direction

}

// MARK: - MenuBarTemplate

/// Templates carry no store reference. Keep a small, bounded working set for
/// repeated workspace switches and render again when scale or direction changes.
private struct MenuBarTemplate: View, Equatable {

  // MARK: Internal

  let content: MenuBarLabelContent
  let scale: CGFloat
  let direction: LayoutDirection

  var body: some View {
    Image(nsImage: image)
  }

  // MARK: Private

  @MainActor private static var templates = [(key: Self, image: NSImage)]()

  private var image: NSImage {
    if let cached = Self.templates.first(where: { $0.key == self }) {
      return cached.image
    }
    let renderer = ImageRenderer(content: labelContent.environment(\.layoutDirection, direction))
    renderer.scale = scale
    guard let image = renderer.nsImage else { return NSImage() }
    image.isTemplate = true
    if Self.templates.count >= 32 {
      Self.templates.removeFirst()
    }
    Self.templates.append((self, image))
    return image
  }

  @ContentBuilder
  private var labelContent: some View {
    let profileShown = content.profileSymbol != nil || content.profileName != nil
    let workspaceShown = content.workspaceSymbol != nil || content.workspaceName != nil
    HStack(spacing: 4) {
      // Persistent problem indicator — clears when the failure resolves or is
      // dismissed.
      if content.hasErrors {
        Image(systemName: "exclamationmark.triangle.fill")
      }
      if let symbol = content.profileSymbol {
        Image(systemName: symbol)
      }
      if let name = content.profileName {
        Text(name)
      }
      // Separate the profile group from the workspace group when both show.
      if profileShown, workspaceShown {
        RoundedRectangle(cornerRadius: 0.5)
          .frame(width: 1, height: 11)
          .opacity(0.35)
          .padding(.horizontal, 1)
      }
      if let symbol = content.workspaceSymbol {
        Image(systemName: symbol)
      }
      if let name = content.workspaceName {
        Text(name)
      }
    }
    .font(.system(size: 13))
    .foregroundStyle(.black)
  }

}

// MARK: - MenuBarContentView

struct MenuBarContentView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<AppFeature>

  var body: some View {
    let items = store.menuItems

    if !store.errorReports.isEmpty {
      Section("Problems") {
        ForEach(store.errorReports) { report in
          // Clicking a problem opens config.toml's folder — every report
          // domain so far is fixed by editing files that live there.
          Button {
            store.send(.revealConfigurationTapped)
          } label: {
            Label(report.message, systemImage: "exclamationmark.triangle.fill")
          }
        }
        Button("Dismiss") {
          store.send(.errorReportsDismissed)
        }
      }
      Divider()
    }

    if !store.isConfigurationReady {
      Text(store.configurationLoadError == nil ? "Loading configuration…" : "Configuration could not be loaded")
    }
    Group {
      if !items.workspaces.isEmpty || !items.scratchpads.isEmpty {
        let regular = items.workspaces
        let scratchpads = items.scratchpads
        // Switchable workspaces: a Toggle renders the native trailing checkmark
        // on the active one. Clicking any item — including the already-active
        // workspace — activates it (matching the toolbar Activate button).
        if !regular.isEmpty {
          Section("Workspaces") {
            ForEach(regular) { workspace in
              Toggle(isOn: Binding(
                get: { workspace.id == items.activeWorkspaceID },
                set: { _ in
                  store.send(.activation(.activate(workspaceId: workspace.id, setFocus: true)))
                },
              )) {
                Label(workspace.name, systemImage: workspace.symbolIconName ?? "square.dashed")
              }
            }
          }
        }
        // Scratchpads are borrow-only — they never become "active", so a plain
        // button (clicking borrows onto the pointer display) reads truer than a
        // Toggle, and the dedicated section header is what marks them.
        if !scratchpads.isEmpty {
          Section("Scratchpads") {
            ForEach(scratchpads) { workspace in
              Button {
                store.send(.activation(.activate(workspaceId: workspace.id, setFocus: true)))
              } label: {
                Label(workspace.name, systemImage: workspace.symbolIconName ?? "tray.full")
              }
            }
          }
        }
        Divider()
      }

      // Quick profile switcher (management — add / duplicate / rename — lives in
      // the main window). Only shown when there's more than one to pick from; the
      // active one carries the native checkmark.
      if !items.profiles.isEmpty {
        Section("Profiles") {
          ForEach(items.profiles) { profile in
            Toggle(isOn: Binding(
              get: { profile.id == items.activeProfileID },
              set: { on in
                guard on else { return }
                store.send(.activateProfile(profile.id, focus: nil))
              },
            )) {
              Label(profile.name, systemImage: profile.symbolIconName ?? "rectangle.stack")
            }
          }
        }
        Divider()
      }
    }
    .disabled(!store.isConfigurationReady)

    // Opens the main window (the Workspaces / Settings / About tab view).
    // ⌘, is also wired globally via the app's commands.
    Button("Settings") {
      openWindow(id: "main")
      NSApp.activate(ignoringOtherApps: true)
    }
    .keyboardShortcut(",", modifiers: .command)

    Button("Check for Updates…") {
      store.send(.checkForUpdatesTapped)
    }

    Divider()

    Button("Quit") {
      store.send(.quitTapped)
    }
    .keyboardShortcut("q")
  }

  // MARK: Private

  @Environment(\.openWindow) private var openWindow

}
