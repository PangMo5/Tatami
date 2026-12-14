// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Sharing

/// Both kinds of stack group use the same edit transaction. Only the
/// destination collection and the apps eligible for membership differ.
@Reducer
public struct StackGroupEditorFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  public enum Scope: Hashable, Sendable {
    case workspace(Workspace.ID)
    case shared
  }

  public struct Move: Identifiable, Equatable, Sendable {
    public let app: MacApp
    public let layout: LayoutMode
    public let source: StackGroup

    public var id: String {
      app.bundleIdentifier
    }
  }

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    init?(
      scope: Scope,
      groupID: StackGroup.ID?,
      config: Shared<AppConfig>,
      uuid: () -> UUID,
    ) {
      self.scope = scope
      _config = config
      let snapshot = config.wrappedValue
      let groups: [StackGroup]
      let bundleIDs: Set<String>
      switch scope {
      case .shared:
        groups = snapshot.sharedStackGroups
        bundleIDs = Set(snapshot.sharedApps.map(\.bundleIdentifier))

      case .workspace(let id):
        guard let workspace = snapshot.workspace(id: id), !workspace.stackAllAssignedApps else { return nil }
        groups = workspace.stackGroups
        bundleIDs = Set(workspace.apps.map(\.bundleIdentifier))
      }
      let group = groups.first { $0.id == groupID }
      guard groupID == nil ? !bundleIDs.isEmpty : group != nil else { return nil }
      original = group
      id = groupID ?? uuid()
      name = group?.name ?? ""
      selected = Set(group?.bundleIdentifiers ?? []).intersection(bundleIDs)
    }

    // MARK: Public

    public var name: String
    public var selected: Set<String>
    @Presents public var alert: AlertState<Action.Alert>?
    @Presents public var removal: ConfirmationDialogState<Action.Removal>?

    public var isEditing: Bool {
      original != nil
    }

    public var isSuggestingName: Bool {
      namingRequest.map { $0 != resolvedRequest } ?? false
    }

    public var hasSuggestion: Bool {
      suggestion != nil && suggestion?.request == namingRequest
    }

    public var canSave: Bool {
      !selected.isEmpty && !isSuggestingName
    }

    public var applications: [AppAssignment] {
      switch scope {
      case .workspace(let id): config.workspace(id: id)?.apps ?? []
      case .shared: config.sharedApps.map { AppAssignment($0.app, layout: $0.layout) }
      }
    }

    public var available: [AppAssignment] {
      let owners = owners
      return applications.filter { app in
        owners[app.bundleIdentifier].map { moves[app.bundleIdentifier] == $0.id } ?? true
      }
    }

    public var occupied: [Move] {
      let owners = owners
      return applications.compactMap { app in
        guard let owner = owners[app.bundleIdentifier], moves[app.bundleIdentifier] != owner.id else { return nil }
        return Move(app: app.app, layout: app.layout, source: owner)
      }
    }

    public var containsNonTiledApps: Bool {
      applications.contains { selected.contains($0.bundleIdentifier) && $0.layout != .tiled }
    }

    public var defaultName: String {
      if let suggestion, suggestion.request == namingRequest {
        return suggestion.name
      }
      let apps = selectedApps
      guard let first = apps.first else { return "" }
      guard apps.count > 1 else { return first.name }
      let locale = locale ?? .current
      let base = String(localized: "App Stack", locale: locale)
      let existing = Set(otherGroups.map(\.name))
      guard existing.contains(base) else { return base }
      for index in 2 ... (existing.count + 1) {
        let name = "\(base) \(index.formatted(.number.locale(locale)))"
        if !existing.contains(name) {
          return name
        }
      }
      return base
    }

    // MARK: Internal

    @Shared var config: AppConfig
    let scope: Scope
    let id: StackGroup.ID
    var original: StackGroup?
    var moves = [String: StackGroup.ID]()
    var locale: Locale?
    var resolvedRequest: StackGroupNameSuggestion.Request?
    var inFlight: StackGroupNameSuggestion.Request?
    var suggestion: StackGroupNameSuggestion?

    var otherGroups: [StackGroup] {
      let groups =
        switch scope {
        case .workspace(let workspaceID): config.workspace(id: workspaceID)?.stackGroups ?? []
        case .shared: config.sharedStackGroups
        }
      return groups.filter { $0.id != id }
    }

    var owners: [String: StackGroup] {
      var result = [String: StackGroup]()
      for group in otherGroups {
        for bundleID in group.bundleIdentifiers { result[bundleID] = group }
      }
      return result
    }

    var selectedApps: [MacApp] {
      applications.filter { selected.contains($0.bundleIdentifier) }.map(\.app)
    }

    var customName: String {
      name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var namingRequest: StackGroupNameSuggestion.Request? {
      guard customName.isEmpty, let locale else { return nil }
      let apps = selectedApps
      return apps.isEmpty ? nil : .init(apps: apps, locale: locale)
    }

  }

  public enum Action {
    case localeChanged(Locale)
    case appsChanged
    case nameChanged(String)
    case appTapped(String)
    case moveTapped(Move)
    case alert(PresentationAction<Alert>)
    case nameResolved(StackGroupNameSuggestion.Request, StackGroupNameSuggestion?)
    case removeTapped
    case removal(PresentationAction<Removal>)
    case saveTapped
    case delegate(Delegate)

    // MARK: Public

    public enum Alert: Equatable {
      case confirmMove(Move)
      case reviewChanges
    }

    public enum Removal: Equatable {
      case confirm
    }

    public enum Delegate {
      case committed(Set<String>)
    }
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .localeChanged(let locale):
        state.locale = locale
        return refreshSuggestion(&state)

      case .appsChanged:
        return refreshSuggestion(&state)

      case .nameChanged(let name):
        state.name = name
        return refreshSuggestion(&state)

      case .appTapped(let id):
        guard state.available.contains(where: { $0.bundleIdentifier == id }) else { return .none }
        if !state.selected.insert(id).inserted {
          state.selected.remove(id)
          state.moves[id] = nil
        }
        return refreshSuggestion(&state)

      case .moveTapped(let move):
        guard state.occupied.contains(move) else { return .none }
        let emptiesSource = move.source.bundleIdentifiers.allSatisfy {
          $0 == move.id || state.moves[$0] == move.source.id
        }
        state.alert = AlertState {
          TextState("Move App to This Group?")
        } actions: {
          ButtonState(action: .confirmMove(move)) { TextState("Move App") }
          ButtonState(role: .cancel) { TextState("Cancel") }
        } message: {
          if emptiesSource {
            TextState(
              "“\(move.app.name)” will move when you save. “\(move.source.name)” will be removed because it will be empty."
            )
          } else {
            TextState("“\(move.app.name)” will move from “\(move.source.name)” when you save.")
          }
        }
        return .none

      case .alert(.presented(.confirmMove(let move))):
        guard state.occupied.contains(move) else { return reviewChanges(&state) }
        state.moves[move.id] = move.source.id
        state.selected.insert(move.id)
        return refreshSuggestion(&state)

      case .alert(.presented(.reviewChanges)):
        // Re-open the draft against the current assignments. A changed
        // source must be confirmed again before it can lose an app.
        let id = state.id
        guard let fresh = State(
          scope: state.scope,
          groupID: state.original?.id,
          config: state.$config,
          uuid: { id },
        ) else { return .send(.delegate(.committed([]))) }
        if state.original != fresh.original {
          state.original = fresh.original
          state.name = fresh.name
          state.selected = fresh.selected
          state.moves = [:]
        } else {
          let availableIDs = Set(fresh.applications.map(\.bundleIdentifier))
          let owners = fresh.owners
          state.moves = state.moves.filter { availableIDs.contains($0.key) && owners[$0.key]?.id == $0.value }
          let moves = state.moves
          state.selected = state.selected.filter { availableIDs.contains($0) && owners[$0]?.id == moves[$0] }
        }
        return refreshSuggestion(&state)

      case .nameResolved(let request, let result):
        guard state.inFlight == request, state.namingRequest == request else { return .none }
        state.inFlight = nil
        state.resolvedRequest = request
        state.suggestion = result
        return .none

      case .saveTapped:
        guard state.canSave else { return .none }
        return commit(&state, removing: false)

      case .removeTapped:
        guard state.isEditing else { return .none }
        state.removal = ConfirmationDialogState {
          TextState("Remove Stack Group?")
        } actions: {
          ButtonState(role: .destructive, action: .confirm) { TextState("Remove") }
        }
        return .none

      case .removal(.presented(.confirm)):
        guard state.isEditing else { return .none }
        return commit(&state, removing: true)

      case .alert,
           .removal,
           .delegate:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
    .ifLet(\.$removal, action: \.removal)
  }

  // MARK: Internal

  @Dependency(\.workspaceSuggestion) var suggestions

  // MARK: Private

  private enum CancelID { case name }

  private func refreshSuggestion(_ state: inout State) -> Effect<Action> {
    guard let request = state.namingRequest, request != state.resolvedRequest else {
      guard state.inFlight != nil else { return .none }
      state.inFlight = nil
      return .cancel(id: CancelID.name)
    }
    guard state.inFlight != request else { return .none }
    state.inFlight = request
    return .run { [suggestions] send in
      await send(.nameResolved(request, suggestions.suggestStackName(request)))
    }
    .cancellable(id: CancelID.name, cancelInFlight: true)
  }

  private func commit(_ state: inout State, removing: Bool) -> Effect<Action> {
    let scope = state.scope
    let original = state.original
    let moves = state.moves
    let draft = StackGroup(
      id: state.id,
      name: state.customName.isEmpty ? state.defaultName : state.customName,
      bundleIdentifiers: state.selected.sorted(),
    )
    func apply(_ groups: inout [StackGroup], available: Set<String>) -> Set<String>? {
      guard groups.first(where: { $0.id == draft.id }) == original else { return nil }
      if removing {
        return groups.remove(id: draft.id)
      }
      let affected = groups.save(draft, movingFrom: moves, availableBundleIds: available)
      guard groups.contains(where: {
        $0.id == draft.id && $0.name == draft.name && $0.bundleIdentifiers == draft.bundleIdentifiers
      }) else { return nil }
      return affected
    }
    let affected = state.$config.withLock { config -> Set<String>? in
      switch scope {
      case .shared:
        return apply(&config.sharedStackGroups, available: Set(config.sharedApps.map(\.bundleIdentifier)))
      case .workspace(let id):
        var affected: Set<String>?
        config.mutateWorkspace(id) { workspace in
          guard !workspace.stackAllAssignedApps else { return }
          affected = apply(&workspace.stackGroups, available: Set(workspace.apps.map(\.bundleIdentifier)))
        }
        return affected
      }
    }
    guard let affected else { return reviewChanges(&state) }
    return .send(.delegate(.committed(affected)))
  }

  private func reviewChanges(_ state: inout State) -> Effect<Action> {
    state.alert = AlertState {
      TextState("Stack Groups Changed")
    } actions: {
      ButtonState(role: .cancel, action: .reviewChanges) { TextState("OK") }
    } message: {
      TextState("Review the apps and their groups, then save again.")
    }
    return .none
  }

}
