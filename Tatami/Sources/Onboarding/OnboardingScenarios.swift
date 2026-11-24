// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - OnboardingScenarioGrid

struct OnboardingScenarioGrid: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingSection(title: "Explore More") {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 218), spacing: 8)], spacing: 8) {
        ForEach(scenarios, id: \.step) { scenario in
          Button {
            store.send(.stepSelected(scenario.step))
          } label: {
            HStack(spacing: 9) {
              Image(systemName: scenario.step.icon)
                .font(.callout.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: 22)
                .accessibilityHidden(true)
              VStack(alignment: .leading, spacing: 3) {
                Text(scenario.title).font(.callout.weight(.semibold))
                Text(scenario.detail)
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer(minLength: 5)
              Image(systemName: "chevron.forward")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 43, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.035), in: .rect(cornerRadius: 8))
            .contentShape(.rect(cornerRadius: 8))
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  // MARK: Private

  private var scenarios: [(step: OnboardingStep, title: LocalizedStringResource, detail: LocalizedStringResource)] {
    [
      (.tiling, "Tiling", "Stack, swap, resize, and zoom"),
      (.focusAndCycling, "Focus & Mouse", "Pointer movement and keyboard focus"),
      (.borrow, "Borrow", "Work side by side with a scratchpad"),
      (.floating, "Window Rules", "Shared apps, always on top, and leave as is"),
      (.environment, "Displays & Profiles", "Link workspaces across displays"),
      (.controlsAndAutomation, "Controls & Automation", "Shortcuts, gestures, CLI, and hooks"),
    ]
  }

}

// MARK: - OnboardingDisplayScenarios

struct OnboardingDisplayScenarios: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingSection(title: "Display Preview") {
      Picker("Display Preview", selection: $hasSecondDisplay) {
        Text("One Display").tag(false)
        Text("Two Displays").tag(true)
      }
      .pickerStyle(.segmented)
      .labelsHidden()

      if let current {
        HStack(alignment: .top, spacing: 9) {
          OnboardingScenarioScreen(workspace: current, symbol: "display")
          if hasSecondDisplay {
            OnboardingScenarioScreen(workspace: linksWorkspaces ? companion : nil, symbol: "display")
          }
        }

        HStack {
          ForEach(workspaces) { workspace in
            OnboardingWorkspaceTab(
              title: workspace.name,
              icon: workspace.symbolIconName ?? "square.stack.3d.up",
              isSelected: workspace.id == current.id,
            ) { selectedWorkspace = workspace.id }
          }
          Spacer()
          Toggle("Open Together", isOn: $linksWorkspaces)
            .disabled(!hasSecondDisplay || companion == nil)
        }

        Label(OnboardingLiveExercise.workspaceChain.explanation, systemImage: "link")
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Label(
        "A profile can switch automatically when the number of connected displays changes.",
        systemImage: "display.2",
      )
      .font(.caption)
      .foregroundStyle(.secondary)
      if store.draft.profiles.count == 1, store.activeProfile?.autoActivation == nil {
        Button("Add Laptop / Desk Profile") { store.send(.addProfileButtonTapped) }
      } else {
        FlowLayout(spacing: 8) {
          ForEach(store.draft.profiles) { profile in
            Label(profile.name, systemImage: profile.symbolIconName ?? "rectangle.stack")
              .font(.caption.weight(.medium))
          }
        }
      }
    }
  }

  // MARK: Private

  @State private var hasSecondDisplay = false
  @State private var linksWorkspaces = true
  @State private var selectedWorkspace: Workspace.ID?

  private var workspaces: [Workspace] {
    Array(store.normalWorkspaces.filter { !$0.apps.isEmpty }.prefix(2))
  }

  private var current: Workspace? {
    workspaces.first { $0.id == selectedWorkspace } ?? workspaces.first
  }

  private var companion: Workspace? {
    workspaces.first { $0.id != current?.id }
  }

}

// MARK: - OnboardingSharedAppsScenario

struct OnboardingSharedAppsScenario: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    if let current {
      OnboardingSection(title: "Shared Apps", subtitle: "Preview") {
        OnboardingScenarioScreen(workspace: current, symbol: "macwindow", showsSharedApps: true, sharedApps: sharedApps)
        HStack {
          ForEach(workspaces) { workspace in
            OnboardingWorkspaceTab(
              title: workspace.name,
              icon: workspace.symbolIconName ?? "square.stack.3d.up",
              isSelected: workspace.id == current.id,
            ) { selectedWorkspace = workspace.id }
          }
          Spacer()
          Button("Edit Workspaces") { store.send(.stepSelected(.workspaces)) }
        }
      }
    }
  }

  // MARK: Private

  @State private var selectedWorkspace: Workspace.ID?

  private var workspaces: [Workspace] {
    Array(store.normalWorkspaces.filter { !$0.apps.isEmpty }.prefix(2))
  }

  private var current: Workspace? {
    workspaces.first { $0.id == selectedWorkspace } ?? workspaces.first
  }

  private var sharedApps: [MacApp] {
    let assigned = Array(store.draft.sharedApps.prefix(3).map(\.app))
    if assigned.isEmpty, let example = workspaces.first?.apps.first?.app {
      return [example]
    }
    return assigned
  }

}

// MARK: - OnboardingScenarioScreen

private struct OnboardingScenarioScreen: View {
  let workspace: Workspace?
  let symbol: String
  var showsSharedApps = false
  var sharedApps = [MacApp]()

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 6) {
        Image(systemName: symbol)
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        if let workspace {
          Text(workspace.name)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
        } else {
          Text("No Workspace")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer(minLength: 0)
      }

      HStack(spacing: 6) {
        if let workspace {
          let sharedIDs = Set(sharedApps.map(\.bundleIdentifier))
          ForEach(
            Array(workspace.apps.filter { !sharedIDs.contains($0.bundleIdentifier) }.prefix(3)),
            id: \.bundleIdentifier,
          ) { assignment in
            OnboardingScenarioApp(app: assignment.app)
          }
        }
      }
      .frame(maxWidth: .infinity, minHeight: 43, alignment: .leading)

      if showsSharedApps {
        HStack(spacing: 6) {
          Label("Shared Apps", systemImage: "square.stack.3d.up")
          ForEach(sharedApps, id: \.bundleIdentifier) { app in
            OnboardingScenarioApp(app: app)
          }
        }
        .font(.caption.weight(.medium))
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.teal.opacity(0.12), in: .rect(cornerRadius: 7))
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 10))
  }
}

// MARK: - OnboardingScenarioApp

private struct OnboardingScenarioApp: View {
  let app: MacApp

  var body: some View {
    HStack(spacing: 5) {
      AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
      Text(app.name)
        .font(.caption)
        .lineLimit(1)
    }
    .padding(6)
    .background(.background, in: .rect(cornerRadius: 6))
  }
}

// MARK: - OnboardingAutomationScenario

struct OnboardingAutomationScenario: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingSection(title: "Controls & Automation") {
      HStack(spacing: 8) {
        if let shortcut = store.state.shortcut(for: .switchToNextWorkspace) {
          Label(shortcut.symbols, systemImage: "keyboard").monospaced()
        }
        if let gesture {
          Label {
            Text("\(gesture.fingerCount) fingers") + Text(verbatim: " · ") + Text(gesture.direction.title)
          } icon: {
            Image(systemName: "hand.draw")
          }
        }
        Text(verbatim: "tatami workspace next").font(.caption.monospaced())
        Image(systemName: "arrow.forward").foregroundStyle(.tertiary)
        Text("Next workspace").fontWeight(.semibold)
      }
      .font(.callout)

      HStack(spacing: 8) {
        Label("Workspace Activated", systemImage: "rectangle.on.rectangle")
        Image(systemName: "arrow.forward").foregroundStyle(.tertiary)
        Label("Hooks", systemImage: "bolt.circle")
        Spacer()
        Button("CLI Reference") { showsReference = true }
      }
      .font(.callout)
    }
    .sheet(isPresented: $showsReference) {
      CLIReferenceView()
    }
  }

  // MARK: Private

  @State private var showsReference = false

  private var gesture: TrackpadGesture? {
    let gestures = store.draft.settings.gestures
    return gestures.enabled ? gestures.binding(for: .nextWorkspace) : nil
  }

}

// MARK: - OnboardingFeedbackScenario

struct OnboardingFeedbackScenario: View {
  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingSection(title: "Overlay") {
      HStack(spacing: 12) {
        Button("Next workspace") { store.send(.demoShortcutPerformed(.switchToNextWorkspace)) }
          .disabled(store.normalWorkspaces.count < 2)
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 5) {
            Text("Menu Bar").foregroundStyle(.secondary)
            if let workspace = store.activeDemoWorkspace {
              if store.draft.settings.menuBar.showWorkspaceIcon {
                Image(systemName: workspace.symbolIconName ?? "square.stack.3d.up")
                  .foregroundStyle(.tint)
              }
              if store.draft.settings.menuBar.showWorkspaceName {
                Text(workspace.name).fontWeight(.semibold)
              }
            }
          }
          if store.draft.settings.hud.enabled, let result = store.demoActionResult {
            Label(result, systemImage: "rectangle.bottomthird.inset.filled")
              .fontWeight(.medium)
          }
        }
        .font(.caption)
      }

      HStack(spacing: 14) {
        Toggle("Show workspace icon", isOn: $store.draft.settings.menuBar.showWorkspaceIcon)
        Toggle("Show workspace name", isOn: $store.draft.settings.menuBar.showWorkspaceName)
        Toggle("Show action HUDs", isOn: $store.draft.settings.hud.enabled)
      }
      .font(.caption)
    }
  }
}
