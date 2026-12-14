// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

private typealias CountMode = ProfileActivationEdit.CountMode
private typealias DisplayReq = ProfileActivationEdit.DisplayRequirement

// MARK: - ProfileDetailView

/// Settings for the selected profile — name, switch shortcut, auto-activation
/// rule, activate + delete. Shown in the detail pane like a workspace's detail.
struct ProfileDetailView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<ProfileDetailFeature>

  var body: some View {
    if let profile = store.profile {
      Form {
        Section {
          // Icon — opens the SF Symbol grid on tap. Centered HStack (not
          // LabeledContent) so the label aligns to the taller icon button.
          HStack {
            Text("Icon")
            Spacer()
            Button {
              symbolPickerPresented = true
            } label: {
              Image(systemName: profile.symbolIconName ?? "rectangle.stack")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Choose an icon for this profile.")
            .sheet(isPresented: $symbolPickerPresented) {
              SymbolPicker(
                selected: profile.symbolIconName,
                onSelect: { store.send(.symbolIconChanged($0)) },
              )
            }
          }

          HStack {
            Text("Name")
            Spacer(minLength: 16)
            TextField("", text: Binding(
              get: { profile.name },
              set: { store.send(.nameChanged($0)) },
            ))
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 360)
            .accessibilityLabel("Name")
          }
        }

        Section {
          ShortcutRecorder(
            hotKey: profile.shortcut,
            accessibilityLabel: "Switch Shortcut",
            conflict: { store.state.shortcutConflict(for: $0) },
            onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
            onChange: { store.send(.shortcutChanged($0)) },
          )
        } header: {
          Text("Switch Shortcut")
        } footer: {
          Text("Press to switch to this profile from anywhere.")
            .font(.caption).foregroundStyle(.secondary)
        }

        autoActivationSection(profile)
        ProfileWorkspaceChainsSection(store: store)
        syncSection
      }
      .formStyle(.grouped)
      .navigationTitle(profile.name)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button {
            store.send(.activateTapped)
          } label: {
            Label(
              store.isActive ? "Active" : "Activate",
              systemImage: store.isActive ? "checkmark.circle.fill" : "play.fill",
            )
          }
          .disabled(store.isActive)
          .help(store.isActive ? "This profile is already active." : "Activate this profile.")
        }
      }
      // Keyed on the profile so it re-fetches the display list on every
      // selection — a plain `.task` fires only on first appearance, so
      // switching to another profile and back left the list empty (the detail
      // pane view is reused, just re-scoped to a fresh state). Mirrors
      // WorkspaceDetailView.
      .task(id: store.profileId) { store.send(.onAppear) }
      .sheet(item: $store.scope(state: \.$chainEditor, action: \.chainEditor)) {
        WorkspaceChainEditorView(store: $0)
      }
      .sheet(item: $store.scope(state: \.$syncReview, action: \.syncReview)) { review in
        SyncPreviewSheet(store: review)
      }
      .persistentChangeAlert(
        $store.scope(state: \.alert, action: \.alert),
        suppressible: store.alert?.buttons.contains(where: { $0.role == .destructive }) == true,
        suppress: Binding(
          get: { store.suppressConfirmation },
          set: { store.send(.confirmationSuppressionChanged($0)) },
        ),
      )
    } else {
      ContentUnavailableView(
        "Profile Unavailable",
        systemImage: "rectangle.stack",
        description: Text("This profile no longer exists."),
      )
    }
  }

  // MARK: Private

  @State private var symbolPickerPresented = false

  /// Profiles keep independent workspaces, so assignments and settings can
  /// drift. This previews another profile's apps and workspace settings for
  /// same-named workspaces, then copies only the changes the user selects.
  @ContentBuilder
  private var syncSection: some View {
    let others = store.config.profiles.filter { $0.id != store.profileId }
    if !others.isEmpty {
      Section {
        ForEach(others, id: \.id) { source in
          syncRow(source)
        }
      } header: {
        Text("Copy")
      } footer: {
        Text("Review another profile's differences and copy the ones you pick into this profile's matching workspaces (by name).")
          .font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  @ContentBuilder
  private func syncRow(_ source: Profile) -> some View {
    let diverged = store.config.workspacesDiffering(in: store.profileId, comparedTo: source.id)
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        Text(source.name)
        Text(diverged.isEmpty
          ? "No differences"
          : diverged.count == 1
            ? "\(diverged.count) workspace differs"
            : "\(diverged.count) workspaces differ")
          .font(.caption)
          .foregroundStyle(diverged.isEmpty ? Color.secondary : Color.orange)
      }
      Spacer()
      Button("Copy from…") {
        store.send(.copyFromTapped(source.id))
      }
      .disabled(diverged.isEmpty)
    }
  }

  @ContentBuilder
  private func autoActivationSection(_ profile: Profile) -> some View {
    let enabled = profile.autoActivation != nil
    let cur = profile.autoActivation ?? ProfileActivation()
    Section {
      Toggle("Auto-activate this profile", isOn: Binding(
        get: { enabled },
        set: { store.send(.autoActivationEdited(.enabled($0))) },
      ))

      if enabled {
        if !cur.hasConditions {
          Label {
            Text("No conditions — activates on any configuration. Add a monitor condition below to narrow it.")
          } icon: {
            Image(systemName: "info.circle")
          }
          .font(.caption).foregroundStyle(.secondary)
        }

        Picker("Monitor count", selection: Binding<CountMode>(
          get: { cur.countMode },
          set: { store.send(.autoActivationEdited(.countMode($0))) },
        )) {
          Text("Any").tag(CountMode.any)
          Text("Exactly").tag(CountMode.exactly)
          Text("At least").tag(CountMode.atLeast)
          Text("At most").tag(CountMode.atMost)
        }
        if let dc = cur.displayCount {
          Stepper(
            dc.value == 1
              ? "\(dc.value) monitor"
              : "\(dc.value) monitors",
            value: Binding<Int>(
              get: { dc.value },
              set: { store.send(.autoActivationEdited(.count($0))) },
            ),
            in: 1 ... 8,
          )
          .padding(.leading, 12)
        }

        // Per-monitor requirement: Required (must be connected) / Excluded
        // (must be unplugged) / Any. Clearer than separate lists.
        if store.availableDisplays.isEmpty {
          Text("No monitors detected yet.")
            .font(.caption).foregroundStyle(.secondary)
        } else {
          ForEach(store.availableDisplays, id: \.self) { display in
            Picker(display.name, selection: Binding<DisplayReq>(
              get: { cur.requirement(for: display) },
              set: { store.send(.autoActivationEdited(.requirement(display, $0))) },
            )) {
              Text("Any").tag(DisplayReq.any)
              Text("Required").tag(DisplayReq.required)
              Text("Excluded").tag(DisplayReq.excluded)
            }
          }
        }

        let diagnostic = store.autoActivationDiagnostic
        if !diagnostic.isEmpty {
          diagnosticRows(diagnostic)
        }
      }
    } header: {
      Text("Auto-Activation")
    } footer: {
      Text(
        "When on, auto-switch to this profile as the monitors match — all conditions apply together. Per monitor: Required = must be connected, Excluded = must be unplugged."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }

  /// Inline warning (equal-specificity conflict) + info (intended shadowing)
  /// about how this profile's rule overlaps the others'.
  @ContentBuilder
  private func diagnosticRows(_ d: ProfileActivationDiagnostic) -> some View {
    if !d.ambiguousWith.isEmpty {
      Label {
        Text(
          "Also matches \(quoted(d.ambiguousWith)) at the same priority — profile order decides which one activates. Make one more specific, or reorder them in the sidebar."
        )
      } icon: {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
      }
      .font(.caption)
    }
    if !d.shadowedBy.isEmpty {
      Label {
        Text("Overlaps \(quoted(d.shadowedBy)) — more specific, so it wins where both match.")
      } icon: {
        Image(systemName: "info.circle")
      }
      .font(.caption).foregroundStyle(.secondary)
    }
    if !d.shadows.isEmpty {
      Label {
        Text("Wins over \(quoted(d.shadows)) where both match.")
      } icon: {
        Image(systemName: "info.circle")
      }
      .font(.caption).foregroundStyle(.secondary)
    }
  }

  private func quoted(_ names: [String]) -> String {
    names.lazy.map { "“\($0)”" }.joined(separator: ", ")
  }

}
