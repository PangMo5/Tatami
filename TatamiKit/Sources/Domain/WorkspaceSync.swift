// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

// MARK: - AppChange

/// One app-assignment change between two workspaces' app lists — the unit the
/// sync preview shows and lets the user include / exclude.
public struct AppChange: Equatable, Identifiable, Sendable {

  // MARK: Lifecycle

  public init(kind: Kind, bundleId: String) {
    self.kind = kind
    self.bundleId = bundleId
  }

  // MARK: Public

  public enum Kind: Equatable, Sendable {
    /// In the source, absent from the target — will be added.
    case add(AppAssignment)
    /// In the target, absent from the source — will be removed.
    case remove(AppAssignment)
    /// In both, but `layout` / `autoOpen` differ — will be updated.
    case modify(before: AppAssignment, after: AppAssignment)
  }

  public var kind: Kind
  /// The app's bundle id — unique within a workspace, so it keys the change.
  public var bundleId: String

  public var id: String {
    bundleId
  }

  public var appName: String {
    switch kind {
    case .add(let a),
         .remove(let a),
         .modify(_, let a): a.name
    }
  }

}

// MARK: - WorkspaceFieldChange

/// A change to one of a workspace's non-app fields — includes the display pin
/// (`displayHint`); the sync preview shows it like any other change and the
/// user unchecks what they want to keep.
public enum WorkspaceFieldChange: Equatable, Identifiable, Sendable {
  case icon(before: String?, after: String?)
  case keyEquivalent(before: String?, after: String?)
  case kind(before: WorkspaceKind, after: WorkspaceKind)
  case excludeFromCycle(before: Bool, after: Bool)
  case appToFocus(before: String?, after: String?)
  case displayHint(before: DisplayName?, after: DisplayName?)
  case borrowEdge(before: BorrowEdge?, after: BorrowEdge?)
  case borrowFraction(before: Double?, after: Double?)
  case activateShortcut(before: HotKey?, after: HotKey?)
  case assignAppShortcut(before: HotKey?, after: HotKey?)
  case borrowShortcut(before: HotKey?, after: HotKey?)
  case stackGroups(before: [StackGroup], after: [StackGroup], beforeApps: [AppAssignment], afterApps: [AppAssignment])
  case stackAllAssignedApps(before: Bool, after: Bool)
  case appOrder(before: [String], after: [String], appNames: [String: String])

  // MARK: Public

  public var id: String {
    switch self {
    case .icon: "icon"
    case .keyEquivalent: "keyEquivalent"
    case .kind: "kind"
    case .excludeFromCycle: "excludeFromCycle"
    case .appToFocus: "appToFocus"
    case .displayHint: "displayHint"
    case .borrowEdge: "borrowEdge"
    case .borrowFraction: "borrowFraction"
    case .activateShortcut: "activateShortcut"
    case .assignAppShortcut: "assignAppShortcut"
    case .borrowShortcut: "borrowShortcut"
    case .stackGroups: "stackGroups"
    case .stackAllAssignedApps: "stackAllAssignedApps"
    case .appOrder: "appOrder"
    }
  }

  public var label: LocalizedStringResource {
    switch self {
    case .icon: "Icon"
    case .keyEquivalent: "Key equivalent"
    case .kind: "Kind"
    case .excludeFromCycle: "Skip in Next/Previous Switching"
    case .appToFocus: "Focus app"
    case .displayHint: "Display"
    case .borrowEdge: "Borrow direction"
    case .borrowFraction: "Borrow size"
    case .activateShortcut: "Activate shortcut"
    case .assignAppShortcut: "Assign shortcut"
    case .borrowShortcut: "Borrow shortcut"
    case .stackGroups: "Stack Groups"
    case .stackAllAssignedApps: "Stack All Assigned Apps"
    case .appOrder: "App order"
    }
  }

  public var beforeText: String {
    Self.text(before: true, self)
  }

  public var afterText: String {
    Self.text(before: false, self)
  }

  /// The hotkey-producing workspace field this change controls, if any.
  /// Keeping this semantic identity beside the diff prevents Copy/Duplicate
  /// callers from maintaining a second, drifting list of shortcut fields.
  public var shortcutField: WorkspaceShortcutField? {
    switch self {
    case .keyEquivalent: .keyEquivalent
    case .activateShortcut: .activateShortcut
    case .assignAppShortcut: .assignAppShortcut
    case .borrowShortcut: .borrowShortcut
    case .icon,
         .kind,
         .excludeFromCycle,
         .appToFocus,
         .displayHint,
         .borrowEdge,
         .borrowFraction,
         .stackGroups,
         .stackAllAssignedApps,
         .appOrder:
      nil
    }
  }

  // MARK: Private

  private static func text(before: Bool, _ change: WorkspaceFieldChange) -> String {
    func pick<T>(_ b: T, _ a: T) -> T {
      before ? b : a
    }
    switch change {
    case .icon(let b, let a): return pick(b, a) ?? String(localized: "Default")

    case .keyEquivalent(let b, let a): return pick(b, a).map { "“\($0)”" } ?? String(localized: "None")

    case .kind(let b, let a): return String(localized: pick(b, a).displayName)

    case .excludeFromCycle(let b, let a):
      return pick(b, a) ? String(localized: "On") : String(localized: "Off")

    case .appToFocus(let b, let a): return pick(b, a) ?? String(localized: "Most recent")

    case .displayHint(let b, let a): return pick(b, a)?.name ?? String(localized: "Dynamic")

    case .borrowEdge(let b, let a):
      return pick(b, a).map { String(localized: $0.displayName) } ?? String(localized: "Global")

    case .borrowFraction(let b, let a):
      guard let v = pick(b, a) else { return String(localized: "Global") }
      return "\(Int((v * 100).rounded()))%"

    case .stackGroups(let b, let a, let beforeApps, let afterApps):
      let groups = pick(b, a)
      if groups.isEmpty {
        return String(localized: "None")
      }
      let assigned = pick(beforeApps, afterApps)
      return groups.lazy.map { group in
        let ids = Set(group.bundleIdentifiers)
        let apps = assigned.filter { ids.contains($0.bundleIdentifier) }
        let assignedIds = Set(apps.map(\.bundleIdentifier))
        let unknown = group.bundleIdentifiers.filter { !assignedIds.contains($0) }
        let members = (apps.map(\.name) + unknown).formatted(.list(type: .and))
        if members.isEmpty || group.name == members {
          return group.name
        }
        return String(localized: "\(group.name) (\(members))")
      }.joined(separator: " · ")

    case .stackAllAssignedApps(let b, let a):
      return pick(b, a) ? String(localized: "On") : String(localized: "Off")

    case .appOrder(let b, let a, let appNames):
      return pick(b, a).lazy.map { appNames[$0] ?? $0 }.joined(separator: " · ")

    case .activateShortcut(let b, let a),
         .assignAppShortcut(let b, let a),
         .borrowShortcut(let b, let a):
      return pick(b, a)?.symbols ?? String(localized: "None")
    }
  }
}

// MARK: - WorkspaceShortcutField

/// A workspace field that can change one or more registered hotkeys.
public enum WorkspaceShortcutField: String, Hashable, Sendable {
  case keyEquivalent
  case activateShortcut
  case assignAppShortcut
  case borrowShortcut
}

// MARK: - WorkspaceShortcutSelection

/// One selected Copy/Duplicate field in the destination configuration.
/// `workspaceId` always identifies the destination workspace, even when the
/// chooser row is namespaced by a source workspace id.
public struct WorkspaceShortcutSelection: Hashable, Sendable {
  public init(workspaceId: Workspace.ID, field: WorkspaceShortcutField) {
    self.workspaceId = workspaceId
    self.field = field
  }

  public var field: WorkspaceShortcutField
  public var workspaceId: Workspace.ID
}

// MARK: - WorkspaceShortcutConflict

/// A concrete collision caused by a selected Copy/Duplicate field after all
/// selected changes have been projected together.
public struct WorkspaceShortcutConflict: Hashable, Sendable {
  public init(
    selection: WorkspaceShortcutSelection,
    hotKey: HotKey,
    owner: String,
  ) {
    self.selection = selection
    self.hotKey = hotKey
    self.owner = owner
  }

  public var hotKey: HotKey
  public var owner: String
  public var selection: WorkspaceShortcutSelection
}

// MARK: - WorkspaceSyncProjection

/// The all-or-nothing result of projecting a reviewed Copy operation.
public struct WorkspaceSyncProjection: Equatable, Sendable {
  public init(config: AppConfig, conflicts: [WorkspaceShortcutConflict]) {
    self.config = config
    self.conflicts = conflicts
  }

  public var conflicts: [WorkspaceShortcutConflict]
  public var config: AppConfig
}

// MARK: - WorkspaceSync

/// Pure diff + apply for copying one workspace's apps / settings onto another.
/// The direction is always "make the target look like the source" — changes
/// transform the target toward the source, and the caller applies only the
/// ones the user kept selected (by excluding the rest).
public enum WorkspaceSync {
  /// Resolve the current chooser selection against the rows that still exist.
  /// A stale id must never keep Apply enabled after a live group disappears;
  /// child rows also become ineffective while their parent is unselected.
  public static func effectiveSelection(
    selected: Set<String>,
    validIDs: Set<String>,
    parentByItemID: [String: String],
  ) -> Set<String> {
    selected.intersection(validIDs).filter { id in
      guard let parentID = parentByItemID[id] else { return true }
      return selected.contains(parentID) && validIDs.contains(parentID)
    }
  }

  /// Whether the copy review has at least one selectable change. Identity,
  /// workspace names, and app display metadata are not copied by this flow.
  public static func hasChanges(from source: Workspace, to target: Workspace) -> Bool {
    !appChanges(from: source.apps, to: target.apps).isEmpty
      || !fieldChanges(from: source, to: target).isEmpty
  }

  /// App changes that would transform `target`'s apps toward `source`'s. Adds
  /// and modifies follow the source's order (stable); removes trail. `modify`
  /// fires only on a `layout` / `autoOpen` difference (name / iconPath ignored).
  public static func appChanges(from source: [AppAssignment], to target: [AppAssignment]) -> [AppChange] {
    let targetById = Dictionary(target.map { ($0.bundleIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
    let sourceIds = Set(source.map(\.bundleIdentifier))
    // One identity per row, even for hand-edited input containing a
    // repeated assignment. Preserve apply's first add and last effective
    // modification for each bundle, in original display order.
    var changes = [AppChange]()
    var index = [String: Int]()
    for app in source {
      let id = app.bundleIdentifier
      if let previous = targetById[id] {
        guard previous.layout != app.layout || previous.autoOpen != app.autoOpen else { continue }
        let change = AppChange(kind: .modify(before: previous, after: app), bundleId: id)
        if let position = index[id] {
          changes[position] = change
        } else {
          index[id] = changes.count
          changes.append(change)
        }
      } else if index[id] == nil {
        index[id] = changes.count
        changes.append(AppChange(kind: .add(app), bundleId: id))
      }
    }
    for app in target where !sourceIds.contains(app.bundleIdentifier) && index[app.bundleIdentifier] == nil {
      index[app.bundleIdentifier] = changes.count
      changes.append(AppChange(kind: .remove(app), bundleId: app.bundleIdentifier))
    }
    return changes
  }

  /// Apply the app changes whose bundle id isn't in `excluded` onto `target`.
  public static func apply(
    _ changes: [AppChange],
    to target: [AppAssignment],
    excluding excluded: Set<String>,
  ) -> [AppAssignment] {
    var result = target
    for change in changes where !excluded.contains(change.bundleId) {
      switch change.kind {
      case .add(let app):
        if !result.contains(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
          result.append(app)
        }

      case .remove(let app):
        result.removeAll { $0.bundleIdentifier == app.bundleIdentifier }

      case .modify(_, let after):
        if let i = result.firstIndex(where: { $0.bundleIdentifier == after.bundleIdentifier }) {
          result[i].layout = after.layout
          result[i].autoOpen = after.autoOpen
        }
      }
    }
    return result
  }

  /// Field changes that would transform `target` toward `source`, including the
  /// display pin (the caller / user decides whether to apply it).
  public static func fieldChanges(from source: Workspace, to target: Workspace) -> [WorkspaceFieldChange] {
    var out = [WorkspaceFieldChange]()
    if target.symbolIconName != source.symbolIconName {
      out.append(.icon(before: target.symbolIconName, after: source.symbolIconName))
    }
    if target.keyEquivalent != source.keyEquivalent {
      out.append(.keyEquivalent(before: target.keyEquivalent, after: source.keyEquivalent))
    }
    if target.kind != source.kind {
      out.append(.kind(before: target.kind, after: source.kind))
    }
    if target.excludeFromCycle != source.excludeFromCycle {
      out.append(.excludeFromCycle(before: target.excludeFromCycle, after: source.excludeFromCycle))
    }
    if target.appToFocusBundleId != source.appToFocusBundleId {
      out.append(.appToFocus(before: target.appToFocusBundleId, after: source.appToFocusBundleId))
    }
    if target.displayHint != source.displayHint {
      out.append(.displayHint(before: target.displayHint, after: source.displayHint))
    }
    if target.borrowEdge != source.borrowEdge {
      out.append(.borrowEdge(before: target.borrowEdge, after: source.borrowEdge))
    }
    if target.borrowFraction != source.borrowFraction {
      out.append(.borrowFraction(before: target.borrowFraction, after: source.borrowFraction))
    }
    if target.activateShortcut != source.activateShortcut {
      out.append(.activateShortcut(before: target.activateShortcut, after: source.activateShortcut))
    }
    if target.assignAppShortcut != source.assignAppShortcut {
      out.append(.assignAppShortcut(before: target.assignAppShortcut, after: source.assignAppShortcut))
    }
    if target.borrowShortcut != source.borrowShortcut {
      out.append(.borrowShortcut(before: target.borrowShortcut, after: source.borrowShortcut))
    }
    let appNames = Dictionary(
      (source.apps + target.apps).map { ($0.bundleIdentifier, $0.name) },
      uniquingKeysWith: { first, _ in first },
    )
    let groupsMatch = source.stackGroups.count == target.stackGroups.count
      && zip(source.stackGroups, target.stackGroups).allSatisfy { source, target in
        source.name == target.name && Set(source.bundleIdentifiers) == Set(target.bundleIdentifiers)
      }
    if !groupsMatch {
      out.append(.stackGroups(
        before: target.stackGroups,
        after: source.stackGroups,
        beforeApps: target.apps,
        afterApps: source.apps,
      ))
    }
    if target.stackAllAssignedApps != source.stackAllAssignedApps {
      out.append(.stackAllAssignedApps(before: target.stackAllAssignedApps, after: source.stackAllAssignedApps))
    }
    let sourceOrder = source.apps.map(\.bundleIdentifier)
    let targetOrder = target.apps.map(\.bundleIdentifier)
    let sourceIds = Set(sourceOrder)
    let targetIds = Set(targetOrder)
    let orderAfterAppChanges = targetOrder.filter(sourceIds.contains) + sourceOrder.filter { !targetIds.contains($0) }
    if sourceOrder != orderAfterAppChanges {
      out.append(.appOrder(before: targetOrder, after: sourceOrder, appNames: appNames))
    }
    return out
  }

  /// Apply the field changes whose id isn't in `excluded` onto `workspace`.
  public static func apply(
    _ changes: [WorkspaceFieldChange],
    to workspace: inout Workspace,
    excluding excluded: Set<String>,
  ) {
    for change in changes where !excluded.contains(change.id) {
      switch change {
      case .icon(_, let after): workspace.symbolIconName = after

      case .keyEquivalent(_, let after): workspace.keyEquivalent = after

      case .kind(_, let after): workspace.kind = after

      case .excludeFromCycle(_, let after): workspace.excludeFromCycle = after

      case .appToFocus(_, let after): workspace.appToFocusBundleId = after

      case .displayHint(_, let after): workspace.displayHint = after

      case .borrowEdge(_, let after): workspace.borrowEdge = after

      case .borrowFraction(_, let after): workspace.borrowFraction = after

      case .activateShortcut(_, let after): workspace.activateShortcut = after

      case .assignAppShortcut(_, let after): workspace.assignAppShortcut = after

      case .borrowShortcut(_, let after): workspace.borrowShortcut = after

      case .stackGroups(_, let after, _, _):
        let available = Set(workspace.apps.map(\.bundleIdentifier))
        workspace.stackGroups = after.compactMap { original in
          var group = original
          group.bundleIdentifiers = group.bundleIdentifiers.filter(available.contains)
          return group.bundleIdentifiers.isEmpty ? nil : group
        }

      case .stackAllAssignedApps(_, let after):
        workspace.stackAllAssignedApps = after

      case .appOrder(_, let after, _):
        let rank = Dictionary(after.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let slots = workspace.apps.indices.filter { rank[workspace.apps[$0].bundleIdentifier] != nil }
        let reordered = slots.map { workspace.apps[$0] }.sorted {
          rank[$0.bundleIdentifier, default: .max] < rank[$1.bundleIdentifier, default: .max]
        }
        for (index, app) in zip(slots, reordered) { workspace.apps[index] = app }
      }
    }
  }
}
