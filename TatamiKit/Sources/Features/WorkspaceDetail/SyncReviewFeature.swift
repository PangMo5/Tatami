// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Sharing

// MARK: - SyncReviewFeature

/// The selectable diff and commit refer to the same immutable snapshot.
/// The parent owns persistence, including any confirmation preference change.
@Reducer
public struct SyncReviewFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  public enum Operation: Equatable, Sendable {
    case duplicate(WorkspaceListFeature.DuplicationReview)
    case profile(baseline: AppConfig, source: Profile, target: Profile.ID)
    case workspace(baseline: AppConfig, profile: Profile, source: Workspace, target: Workspace.ID)
  }

  public struct Group: Equatable, Identifiable, Sendable {
    public enum Heading: Equatable, Sendable {
      case profile(String)
      case workspace(name: String, symbol: String?)
      case apps
      case settings
      case layout
    }

    public let id: String
    public let heading: Heading
    public let items: [Item]
  }

  public struct Item: Equatable, Identifiable, Sendable {

    // MARK: Public

    public enum Content: Equatable, Sendable {
      case app(AppChange)
      case field(WorkspaceFieldChange)
      case includeWorkspace(hasApps: Bool)
      case profileIcon(String)
      case savedLayout
    }

    public let id: String
    public let parentID: String?
    public let content: Content

    // MARK: Internal

    let workspaceID: Workspace.ID?

    var replacesExistingValue: Bool {
      switch content {
      case .field: true

      case .app(let change):
        if case .add = change.kind {
          false
        } else {
          true
        }

      case .includeWorkspace,
           .profileIcon,
           .savedLayout: false
      }
    }

  }

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    init(operation: Operation, config: Shared<AppConfig>) {
      self.operation = operation
      _config = config
      groups = operation.groups
      let items = groups.flatMap(\.items)
      allIDs = Set(items.map(\.id))
      selected = allIDs
      parentIDs = Dictionary(uniqueKeysWithValues: items.compactMap { item in
        item.parentID.map { (item.id, $0) }
      })
      updateSelection()
    }

    // MARK: Public

    public let operation: Operation
    public let groups: [Group]
    public private(set) var selected: Set<String>
    public private(set) var conflicts = [String: [WorkspaceShortcutConflict]]()
    public var suppressFuture = false
    @Presents public var alert: AlertState<Action.Alert>?

    public var canApply: Bool {
      conflicts.isEmpty && (operation.confirmation == nil || excluded != allIDs)
    }

    // MARK: Internal

    var excluded = Set<String>()
    var exclusions = Exclusions()
    @Shared var config: AppConfig
    let parentIDs: [String: String]
    let allIDs: Set<String>

    var duplication: WorkspaceListFeature.DuplicationReview? {
      guard case .duplicate(let review) = operation else { return nil }
      return review
    }

    mutating func setSelected(_ id: String, _ enabled: Bool) {
      guard
        alert == nil,
        allIDs.contains(id),
        selected.contains(id) != enabled,
        parentIDs[id].map(selected.contains) ?? true
      else { return }
      if enabled {
        selected.insert(id)
      } else {
        selected.remove(id)
      }
      updateSelection()
    }

    // MARK: Private

    private mutating func updateSelection() {
      let effective = WorkspaceSync.effectiveSelection(selected: selected, validIDs: allIDs, parentByItemID: parentIDs)
      excluded = allIDs.subtracting(effective)
      // Keep the typed identities used to build the rows. No parsing strings
      // back into workspace IDs or maintaining a separate apply-time diff.
      exclusions = Exclusions()
      for group in groups {
        for item in group.items where excluded.contains(item.id) {
          guard let id = item.workspaceID else { continue }
          switch item.content {
          case .app(let change): exclusions.apps[id, default: []].insert(change.bundleId)
          case .field(let change): exclusions.fields[id, default: []].insert(change.id)
          default: break
          }
        }
      }
      conflicts = operation.conflicts(excluded: excluded, exclusions: exclusions)
    }

  }

  public enum Action {
    case itemToggled(String, Bool)
    case applyTapped
    case suppressionChanged(Bool)
    case alert(PresentationAction<Alert>)
    case delegate(Delegate)

    public enum Alert: Equatable { case confirm }
    public enum Delegate { case apply(suppressFuture: Bool) }
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .itemToggled(let id, let enabled):
        state.setSelected(id, enabled)
        return .none

      case .applyTapped:
        guard state.canApply, state.alert == nil else { return .none }
        guard
          let kind = state.operation.confirmation,
          state.config.settings.confirmations[kind],
          state.groups.contains(where: { group in
            group.items.contains { !state.excluded.contains($0.id) && $0.replacesExistingValue }
          })
        else {
          return .send(.delegate(.apply(suppressFuture: false)))
        }
        state.suppressFuture = false
        state.alert = AlertState {
          TextState("Apply these changes?")
        } actions: {
          ButtonState(role: .destructive, action: .confirm) { TextState("Apply") }
          ButtonState(role: .cancel) { TextState("Cancel") }
        } message: {
          TextState("Selected changes will replace or remove saved assignments and settings. This can't be undone.")
        }
        return .none

      case .suppressionChanged(let value):
        if state.alert != nil {
          state.suppressFuture = value
        }
        return .none

      case .alert(.presented(.confirm)):
        guard state.canApply else { return .none }
        return .send(.delegate(.apply(suppressFuture: state.suppressFuture)))

      case .alert(.dismiss):
        state.suppressFuture = false
        return .none

      case .delegate:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
  }

  // MARK: Internal

  struct Exclusions: Equatable {
    var apps = [Workspace.ID: Set<String>]()
    var fields = [Workspace.ID: Set<String>]()
  }

}

extension SyncReviewFeature.Operation {

  // MARK: Internal

  var confirmation: ConfirmationKind? {
    switch self {
    case .duplicate: nil
    case .profile: .copyProfile
    case .workspace: .copyWorkspace
    }
  }

  var groups: [SyncReviewFeature.Group] {
    switch self {
    case .duplicate(let review):
      switch review.source {
      case .profile(let profile):
        var groups = [Group]()
        if let icon = profile.symbolIconName {
          groups.append(Group(id: "profile", heading: .profile(icon), items: [
            Item(id: Option.profileIcon, parentID: nil, content: .profileIcon(icon), workspaceID: nil)
          ]))
        }
        for workspace in profile.workspaces {
          let parent = Option.includeWorkspace(workspace.id)
          let items = Self.changes(from: workspace, to: Workspace(id: workspace.id, name: workspace.name), parent: parent)
          groups.append(Self.group(workspace, [
            Item(
              id: parent,
              parentID: nil,
              content: .includeWorkspace(hasApps: !workspace.apps.isEmpty),
              workspaceID: workspace.id,
            )
          ] + items.apps + items.fields + [Self.layout(workspace.id, parent: parent)]))
        }
        return groups

      case .workspace(let workspace):
        let changes = Self.changes(
          from: workspace,
          to: Workspace(id: workspace.id, name: workspace.name),
          includeShortcuts: false,
        )
        return Self.sections(changes) + [Group(id: "layout", heading: .layout, items: [Self.layout(workspace.id, parent: nil)])]
      }

    case .profile(let baseline, let source, let target):
      guard let profile = baseline.profiles.first(where: { $0.id == target }) else { return [] }
      return profile.workspaces.compactMap { workspace in
        guard let match = source.workspaces.first(where: { $0.name == workspace.name }) else { return nil }
        let changes = Self.changes(from: match, to: workspace)
        let items = changes.apps + changes.fields
        return items.isEmpty ? nil : Self.group(workspace, items)
      }

    case .workspace(let baseline, _, let source, let target):
      guard let workspace = baseline.workspace(id: target) else { return [] }
      return Self.sections(Self.changes(from: source, to: workspace))
    }
  }

  func conflicts(excluded: Set<String>, exclusions: SyncReviewFeature.Exclusions) -> [String: [WorkspaceShortcutConflict]] {
    let projection: WorkspaceSyncProjection?
    switch self {
    case .duplicate(let review):
      return WorkspaceListFeature.duplicationShortcutConflicts(review: review, excluding: excluded)

    case .profile(let baseline, let source, let target):
      projection = baseline.profileSyncProjection(
        into: target,
        from: source.id,
        excludedAppsByWorkspace: exclusions.apps,
        excludedFieldsByWorkspace: exclusions.fields,
      )

    case .workspace(let baseline, let profile, let source, let target):
      projection = baseline.workspaceImportProjection(
        into: target,
        from: profile.id,
        sourceWorkspace: source.id,
        excludingApps: exclusions.apps[target] ?? [],
        excludingFields: exclusions.fields[target] ?? [],
      )
    }
    return Dictionary(grouping: projection?.conflicts ?? []) {
      Option.field($0.selection.field.rawValue, in: $0.selection.workspaceId)
    }
  }

  // MARK: Private

  private typealias Group = SyncReviewFeature.Group
  private typealias Item = SyncReviewFeature.Item
  private typealias Option = WorkspaceListFeature.DuplicationOptionID

  private static func group(_ workspace: Workspace, _ items: [Item]) -> Group {
    Group(id: workspace.id.uuidString, heading: .workspace(name: workspace.name, symbol: workspace.symbolIconName), items: items)
  }

  private static func layout(_ id: Workspace.ID, parent: String?) -> Item {
    Item(id: Option.layout(id), parentID: parent, content: .savedLayout, workspaceID: id)
  }

  private static func changes(
    from source: Workspace,
    to target: Workspace,
    parent: String? = nil,
    includeShortcuts: Bool = true,
  ) -> (apps: [Item], fields: [Item]) {
    let apps = WorkspaceSync.appChanges(from: source.apps, to: target.apps).map { change in
      Item(id: Option.app(change.bundleId, in: target.id), parentID: parent, content: .app(change), workspaceID: target.id)
    }
    let fields = WorkspaceSync.fieldChanges(from: source, to: target)
      .filter { includeShortcuts || $0.shortcutField == nil }
      .map { Item(id: Option.field($0.id, in: target.id), parentID: parent, content: .field($0), workspaceID: target.id) }
    return (apps, fields)
  }

  private static func sections(_ items: (apps: [Item], fields: [Item])) -> [Group] {
    [
      Group(id: "apps", heading: .apps, items: items.apps),
      Group(id: "settings", heading: .settings, items: items.fields),
    ].filter { !$0.items.isEmpty }
  }

}
