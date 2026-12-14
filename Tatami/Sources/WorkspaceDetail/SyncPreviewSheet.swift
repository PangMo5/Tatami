// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - SyncChangeItem

/// One reviewable change row in the sync preview. `id` is namespaced by the
/// caller so it can map an excluded id back to a workspace + app/field.
struct SyncChangeItem: Identifiable {

  // MARK: Internal

  let id: String
  let title: String
  let detail: String
  /// Colors the detail line — conveys add (green) / remove (red) / change.
  let detailTint: Color
  /// Leading SF Symbol (nil when a real app icon is shown instead).
  let symbol: String?
  let symbolTint: Color
  /// When set, the leading glyph is the app's real icon instead of a symbol.
  let appBundleId: String?
  let appIconPath: String?

}

extension SyncChangeItem {

  init(_ change: AppChange, id: String) {
    let title: String
    let detail: String
    let tint: Color
    let app: AppAssignment
    switch change.kind {
    case .add(let a):
      let layoutDetail = String(localized: "Add · \(String(localized: a.layout.displayName))")
      (title, detail, tint, app) = (
        a.name,
        a.autoOpen ? [layoutDetail, String(localized: "Auto-open on")].joined(separator: " · ") : layoutDetail,
        .green,
        a,
      )

    case .remove(let a):
      (title, detail, tint, app) = (a.name, String(localized: "Remove"), .red, a)

    case .modify(let before, let after):
      var parts = [String]()
      if before.layout != after.layout {
        parts.append(
          String(
            localized:
            "\(String(localized: before.layout.displayName)) → \(String(localized: after.layout.displayName))"
          )
        )
      }
      if before.autoOpen != after.autoOpen {
        parts.append(
          after.autoOpen
            ? String(localized: "Auto-open on")
            : String(localized: "Auto-open off")
        )
      }
      (title, detail, tint, app) = (after.name, parts.joined(separator: " · "), .orange, after)
    }
    self.init(
      id: id,
      title: title,
      detail: detail,
      detailTint: tint,
      symbol: nil,
      symbolTint: .secondary,
      appBundleId: app.bundleIdentifier,
      appIconPath: app.iconPath,
    )
  }

  init(_ change: WorkspaceFieldChange, id: String) {
    var symbol = "pencil"
    var symbolTint = Color.secondary
    var appBundleId: String?
    switch change {
    case .icon(_, let after):
      // Show the resulting icon itself.
      symbol = after ?? "rectangle.stack"
      symbolTint = .accentColor

    case .keyEquivalent: symbol = "keyboard"

    case .kind: symbol = "rectangle.3.group"

    case .excludeFromCycle: symbol = "target"

    case .appToFocus(_, let after):
      if let after {
        appBundleId = after
      } else {
        symbol = "cursorarrow.rays"
      }

    case .displayHint: symbol = "display"

    case .borrowEdge: symbol = "rectangle.righthalf.inset.filled"

    case .borrowFraction: symbol = "rectangle.split.2x1"

    case .stackGroups,
         .stackAllAssignedApps: symbol = "rectangle.stack.fill"

    case .appOrder: symbol = "list.number"

    case .activateShortcut,
         .assignAppShortcut,
         .borrowShortcut: symbol = "command"
    }
    self.init(
      id: id,
      title: String(localized: change.label),
      detail: "\(change.beforeText) → \(change.afterText)",
      detailTint: .secondary,
      symbol: appBundleId == nil ? symbol : nil,
      symbolTint: symbolTint,
      appBundleId: appBundleId,
      appIconPath: nil,
    )
  }

  init(_ item: SyncReviewFeature.Item) {
    switch item.content {
    case .app(let change): self.init(change, id: item.id)

    case .field(let change): self.init(change, id: item.id)

    case .includeWorkspace(let hasApps):
      self.init(
        id: item.id,
        title: String(localized: "Include workspace"),
        detail: hasApps
          ? String(localized: "Copy its apps, settings, and saved layout.")
          : String(localized: "Copy its settings and saved layout."),
        detailTint: .secondary,
        symbol: "checkmark.circle",
        symbolTint: .accentColor,
        appBundleId: nil,
        appIconPath: nil,
      )

    case .profileIcon(let icon):
      self.init(
        id: item.id,
        title: String(localized: "Profile icon"),
        detail: String(localized: "Copy the profile's appearance."),
        detailTint: .secondary,
        symbol: icon,
        symbolTint: .accentColor,
        appBundleId: nil,
        appIconPath: nil,
      )

    case .savedLayout:
      self.init(
        id: item.id,
        title: String(localized: "Saved layout"),
        detail: String(localized: "Copy the saved tiling tree, if one exists."),
        detailTint: .secondary,
        symbol: "rectangle.split.2x1",
        symbolTint: .accentColor,
        appBundleId: nil,
        appIconPath: nil,
      )
    }
  }

}

// MARK: - SyncPreviewSheet

struct SyncPreviewSheet: View {

  // MARK: Internal

  @Bindable var store: StoreOf<SyncReviewFeature>

  var body: some View {
    let hasShortcutConflicts = !store.conflicts.isEmpty
    NavigationStack {
      Form {
        Section {
          Text(message).font(.callout).foregroundStyle(.secondary)
          if hasShortcutConflicts {
            Label {
              Text("Deselect the highlighted shortcut changes to continue.")
            } icon: {
              Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.callout)
            .foregroundStyle(.orange)
          }
        }
        ForEach(store.groups) { group in
          Section {
            ForEach(group.items) { item in
              SyncChangeRow(
                item: SyncChangeItem(item),
                conflicts: store.conflicts[item.id] ?? [],
                isSelected: Binding(
                  get: { store.selected.contains(item.id) },
                  set: { store.send(.itemToggled(item.id, $0)) },
                ),
                isParentSelected: item.parentID.map(store.selected.contains) ?? true,
              )
            }
          } header: {
            switch group.heading {
            case .profile(let icon): Label("Profile", systemImage: icon)
            case .workspace(let name, let symbol): Label(name, systemImage: symbol ?? "square.stack.3d.up")
            case .apps: Text("Apps")
            case .settings: Text("Settings")
            case .layout: Text("Layout")
            }
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(title)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(applyTitle) { store.send(.applyTapped) }
            .disabled(!store.canApply)
            .help(
              hasShortcutConflicts
                ? "Deselect the conflicting shortcut changes before applying."
                : ""
            )
        }
      }
    }
    .frame(width: 480, height: 560)
    .persistentChangeAlert(
      $store.scope(state: \.$alert, action: \.alert),
      suppressible: true,
      suppress: Binding(get: { store.suppressFuture }, set: { store.send(.suppressionChanged($0)) }),
    )
  }

  // MARK: Private

  @Environment(\.dismiss) private var dismiss

  private var title: LocalizedStringResource {
    switch store.operation {
    case .duplicate(let review):
      switch review.source {
      case .profile(let profile): "Duplicate “\(profile.name)”"
      case .workspace(let workspace): "Duplicate “\(workspace.name)”"
      }

    case .profile(_, let source, _): "Copy from “\(source.name)”"

    case .workspace(_, _, let source, _): "Copy from “\(source.name)”"
    }
  }

  private var message: LocalizedStringResource {
    switch store.operation {
    case .duplicate(let review):
      switch review.source {
      case .profile:
        "Choose which workspaces and content to include. The profile switch shortcut and auto-activation are left off; workspace shortcuts can be copied because the new profile is independently scoped."
      case .workspace:
        "Choose the apps, settings, and saved layout to include. Workspace keys and explicit shortcuts are always left blank to avoid conflicts."
      }

    case .profile(_, let source, _):
      "Copy each change from “\(source.name)” into this profile's matching workspaces (by name). Uncheck anything you'd rather keep."

    case .workspace(_, let profile, let source, _):
      "Copy each change from “\(source.name)” (\(profile.name)) into this workspace. Uncheck anything you'd rather keep."
    }
  }

  private var applyTitle: LocalizedStringResource {
    if case .duplicate = store.operation {
      "Duplicate"
    } else {
      "Copy"
    }
  }

}

// MARK: - SyncChangeRow

private struct SyncChangeRow: View {

  // MARK: Internal

  let item: SyncChangeItem
  let conflicts: [WorkspaceShortcutConflict]
  @Binding var isSelected: Bool

  let isParentSelected: Bool

  var body: some View {
    Toggle(isOn: $isSelected) {
      HStack(spacing: 8) {
        leading.frame(width: 20, height: 20)
        VStack(alignment: .leading, spacing: 2) {
          Text(item.title)
          if !item.detail.isEmpty {
            Text(item.detail)
              .font(.caption)
              .foregroundStyle(item.detailTint)
          }
          if !conflicts.isEmpty {
            Label {
              Text("Conflicts with \(conflictDescriptions)")
            } icon: {
              Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.caption)
            .foregroundStyle(.orange)
          }
        }
      }
    }
    .disabled(!isParentSelected)
    .accessibilityHint(
      conflicts.isEmpty
        ? ""
        : "Deselect this change to resolve the shortcut conflict."
    )
  }

  // MARK: Private

  private var conflictDescriptions: String {
    Set(conflicts.map { "\($0.hotKey.symbols): \($0.owner)" })
      .sorted()
      .formatted()
  }

  @ContentBuilder
  private var leading: some View {
    if let bundleId = item.appBundleId {
      AppIcon(bundleIdentifier: bundleId, iconPath: item.appIconPath)
    } else if let symbol = item.symbol {
      Image(systemName: symbol)
        .foregroundStyle(item.symbolTint)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

}
