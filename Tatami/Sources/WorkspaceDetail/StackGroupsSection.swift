// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - StackGroupsSection

struct StackGroupsSection: View {

  let groups: [StackGroup]
  let apps: [MacApp]
  var stackAll: Binding<Bool>?
  let onEdit: (StackGroup.ID?) -> Void

  var body: some View {
    let stacksAllAssignedApps = stackAll?.wrappedValue == true
    let colors = StackGroupColors.colors(for: groups, scope: stackAll.map { _ in .workspace } ?? .shared)
    Section {
      if let stackAll {
        Toggle(isOn: stackAll) {
          Text("Stack All Assigned Apps")
          if stacksAllAssignedApps, !groups.isEmpty {
            Text("Turn off to use the stack groups below again.")
          }
        }
        .accessibilityIdentifier("stack-all-assigned-apps")
      }
      ForEach(groups) { group in
        Button {
          onEdit(group.id)
        } label: {
          StackGroupRow(group: group, apps: apps, colorHex: colors[group.id])
            .opacity(stacksAllAssignedApps ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(stacksAllAssignedApps)
        .accessibilityIdentifier("stack-group-\(group.id)")
      }
    } header: {
      HStack {
        Text("Stack Groups")
        Spacer()
        Button {
          onEdit(nil)
        } label: {
          Label("New Stack Group", systemImage: "plus.circle")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .disabled(stacksAllAssignedApps || apps.isEmpty)
        .accessibilityIdentifier("new-stack-group")
      }
    } footer: {
      if !stacksAllAssignedApps {
        Text("Tiled windows in each group share one tile.")
      }
    }
  }

}

// MARK: - StackGroupRow

private struct StackGroupRow: View {

  // MARK: Internal

  let group: StackGroup
  let apps: [MacApp]
  let colorHex: String?

  var body: some View {
    let ids = Set(group.bundleIdentifiers)
    let members = apps.filter { ids.contains($0.bundleIdentifier) }
    let visibleIds = members.map(\.bundleIdentifier)
    let unresolvedIds = group.bundleIdentifiers.filter { !visibleIds.contains($0) }
    let summary = (members.map(\.name) + unresolvedIds).formatted(.list(type: .and).locale(locale))

    HStack(spacing: 10) {
      if let color = colorHex.flatMap({ Color(hex: $0) }) {
        Circle()
          .fill(color)
          .overlay { Circle().strokeBorder(.secondary.opacity(0.35), lineWidth: 0.5) }
          .frame(width: 8, height: 8)
          .accessibilityHidden(true)
      }
      HStack(spacing: -8) {
        ForEach((visibleIds + unresolvedIds).prefix(3), id: \.self) { id in
          AppIcon(bundleIdentifier: id, iconPath: apps.first { $0.bundleIdentifier == id }?.iconPath)
            .frame(width: 24, height: 24)
        }
      }
      .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text(group.name)
        if summary != group.name {
          Text(summary)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      Spacer()
      Image(systemName: "chevron.right")
        .font(.caption.weight(.semibold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    }
    .contentShape(Rectangle())
  }

  // MARK: Private

  @Environment(\.locale) private var locale

}

// MARK: - StackGroupEditor

struct StackGroupEditor: View {

  // MARK: Internal

  @Bindable var store: StoreOf<StackGroupEditorFeature>

  var body: some View {
    let available = store.available
    let occupied = store.occupied
    let isEditing = store.isEditing

    VStack(alignment: .leading, spacing: 0) {
      StackGroupEditorHeader(isEditing: isEditing)

      Form {
        Section {
          if available.isEmpty {
            Text("Your apps already have groups.")
              .foregroundStyle(.secondary)
          }
          ForEach(available, id: \.bundleIdentifier) { app in
            let isSelected = store.selected.contains(app.bundleIdentifier)
            Button {
              store.send(.appTapped(app.bundleIdentifier))
            } label: {
              HStack {
                StackGroupAppLabel(app: app.app, detail: detail(for: app.layout))
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                  .symbolRenderingMode(.hierarchical)
                  .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                  .accessibilityHidden(true)
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("stack-group-app-\(app.bundleIdentifier)")
          }
        } header: {
          Text("Apps")
        } footer: {
          if store.containsNonTiledApps {
            Text("Included apps with another layout join when you set them to Tiled.")
          }
        }

        if !occupied.isEmpty {
          Section {
            DisclosureGroup {
              ForEach(occupied) { move in
                HStack {
                  StackGroupAppLabel(app: move.app, detail: detail(for: move.layout, group: move.source.name))
                  Spacer()
                  Button("Move…") {
                    store.send(.moveTapped(move))
                  }
                  .accessibilityLabel(Text("Move \(move.app.name)"))
                  .accessibilityIdentifier("move-stack-group-app-\(move.app.bundleIdentifier)")
                }
              }
            } label: {
              Text("Apps in Other Groups")
                .accessibilityIdentifier("apps-in-other-stack-groups")
            }
          }
        }

        Section("Name") {
          HStack {
            TextField("Name", text: $store.name.sending(\.nameChanged), prompt: Text(store.defaultName))
              .labelsHidden()
              .accessibilityIdentifier("stack-group-name")
            if store.isSuggestingName {
              ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Suggesting a group name…")
            } else if store.hasSuggestion {
              Image(systemName: "sparkles")
                .foregroundStyle(.secondary)
                .help("Suggested by Apple Intelligence")
                .accessibilityLabel("Suggested by Apple Intelligence")
            }
          }
        }
      }
      .formStyle(.grouped)

      Divider()
      StackGroupEditorButtons(
        isEditing: isEditing,
        canSave: store.canSave,
        onRemove: { store.send(.removeTapped) },
        onCancel: { dismiss() },
        onSave: { store.send(.saveTapped) },
      )
    }
    .frame(width: 460, height: 515)
    .onChange(of: locale, initial: true) { _, value in store.send(.localeChanged(value)) }
    .onChange(of: store.applications) { store.send(.appsChanged) }
    .confirmationDialog($store.scope(state: \.$removal, action: \.removal))
    .alert($store.scope(state: \.$alert, action: \.alert))
  }

  // MARK: Private

  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  private func detail(for layout: LayoutMode, group: String? = nil) -> String? {
    let mode = layout == .tiled ? nil : String(localized: layout.displayName)
    let parts = [group, mode].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

}

// MARK: - StackGroupEditorHeader

private struct StackGroupEditorHeader: View {
  let isEditing: Bool

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "rectangle.stack.fill")
        .font(.system(size: 24, weight: .medium))
        .symbolRenderingMode(.hierarchical)
        .foregroundStyle(.tint)
        .frame(width: 42, height: 42)
        .background(.tint.opacity(0.12), in: .rect(cornerRadius: 11))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(isEditing ? "Edit Stack Group" : "New Stack Group")
          .font(.title2.weight(.semibold))
        Text("Tiled windows in this group share one tile.")
          .foregroundStyle(.secondary)
      }
    }
    .padding(20)
  }
}

// MARK: - StackGroupAppLabel

private struct StackGroupAppLabel: View {
  let app: MacApp
  var detail: String?

  var body: some View {
    HStack(spacing: 9) {
      AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(app.name)
        if let detail {
          Text(detail)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    }
  }
}

// MARK: - StackGroupEditorButtons

private struct StackGroupEditorButtons: View {
  let isEditing: Bool
  let canSave: Bool
  let onRemove: () -> Void
  let onCancel: () -> Void
  let onSave: () -> Void

  var body: some View {
    HStack {
      if isEditing {
        Button("Remove Stack Group", role: .destructive, action: onRemove)
          .accessibilityIdentifier("remove-stack-group")
      }
      Spacer()
      Button("Cancel", role: .cancel, action: onCancel)
        .keyboardShortcut(.cancelAction)
      Button("Save", action: onSave)
        .keyboardShortcut(.defaultAction)
        .disabled(!canSave)
        .accessibilityIdentifier("save-stack-group")
    }
    .padding(16)
  }
}
