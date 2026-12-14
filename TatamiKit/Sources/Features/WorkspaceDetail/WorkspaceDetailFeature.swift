// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Sharing

/// Edit a single `Workspace`'s apps, display, hotkeys and metadata.
///
/// The detail reducer is scoped to a `workspaceId`; all mutations flow
/// through `state.$config.withLock` and persist to the TOML file.
@Reducer
public struct WorkspaceDetailFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init(workspaceId: Workspace.ID) {
      self.workspaceId = workspaceId
      layout = WorkspaceLayoutFeature.State(workspaceId: workspaceId)
    }

    // MARK: Public

    public struct ScrollRequest: Equatable {
      public var bundleId: String
      public var token: Int
    }

    public struct PendingIdentitySuggestion: Equatable, Sendable {

      // MARK: Lifecycle

      public init(name: String? = nil, symbolIconName: String? = nil) {
        self.name = name
        self.symbolIconName = symbolIconName
      }

      // MARK: Public

      public var name: String?
      public var symbolIconName: String?

      public var isEmpty: Bool {
        name == nil && symbolIconName == nil
      }

    }

    @Shared(.tatamiConfig) public var config
    public var workspaceId: Workspace.ID
    // Follow external/sidebar renames until this editor actually changes a name.
    public var nameDraft: String?
    public var isAppPickerPresented = false
    public var availableRunningApps = [MacApp]()
    public var availableDisplays = [DisplayName]()
    /// The layout-preview concern (resolve/edit/persist), owned by its own
    /// reducer.
    public var layout: WorkspaceLayoutFeature.State
    /// One-shot request to scroll the Apps section to an app row (from the
    /// layout preview's "Configure in Apps"). The token distinguishes repeat
    /// requests for the same app so the view's scroll refires.
    public var appScrollRequest: ScrollRequest?
    public var suppressConfirmation = false
    public var isIdentitySuggestionAvailable = false
    public var pendingSuggestion: PendingIdentitySuggestion?
    public var isSuggestingIdentity = false
    public var suggestionError: LocalizedStringResource?
    public var previousSuggestedNames = [String]()
    @Presents public var stackGroupEditor: StackGroupEditorFeature.State?
    @Presents public var syncReview: SyncReviewFeature.State?
    @Presents public var alert: AlertState<Action.Alert>?

    public var editableName: String {
      nameDraft ?? workspace?.name ?? ""
    }

    public var workspace: Workspace? {
      config.workspace(id: workspaceId)
    }

    public var apps: [AppAssignment] {
      workspace?.apps ?? []
    }

    public func keyEquivalentConflict(_ key: String) -> String? {
      config.workspaceKeyEquivalentConflict(for: key, workspaceId: workspaceId)
    }

    /// Title of another action already bound to `candidate`, or nil if free
    /// — for the activate-shortcut recorder's conflict message. Lives here
    /// (not the view) so the config read stays in the reducer's state.
    public func activateShortcutConflict(for candidate: HotKey) -> String? {
      shortcutConflict(for: candidate, excluding: .activateWorkspace(workspaceId))
    }

    /// Same, for the assign-app-shortcut recorder.
    public func assignShortcutConflict(for candidate: HotKey) -> String? {
      shortcutConflict(
        for: candidate,
        excluding: .assignFocusedAppToWorkspace(workspaceId),
      )
    }

    /// Same, for the borrow-shortcut recorder.
    public func borrowShortcutConflict(for candidate: HotKey) -> String? {
      shortcutConflict(for: candidate, excluding: .borrowWorkspace(workspaceId))
    }

    // MARK: Internal

    var persistenceRequestID: UUID?
    var suggestionGeneration = 0
    var suggestionRequestID: Int?
    var suggestionAppSignature: [String]?
    var lastSuggestedName: String?

    /// Commit before the sidebar replaces this child. A later blur from the
    /// outgoing text field cannot rename the new selection.
    @discardableResult
    mutating func commitNameDraft() -> Bool {
      guard let draft = nameDraft else { return false }
      nameDraft = nil
      let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty, let workspace, workspace.name != name else { return false }
      $config.withLock { $0.mutateWorkspace(workspace.id) { $0.name = name } }
      return true
    }

    // MARK: Private

    private func shortcutConflict(
      for candidate: HotKey,
      excluding action: HotKeyAction,
    ) -> String? {
      guard let profileId = config.profileId(owning: workspaceId) else { return nil }
      return config.shortcutConflict(for: candidate, excluding: action, in: profileId)
    }

  }

  public enum Action: BindableAction {
    case persistenceFinished(UUID, Workspace.ID, Result<Void, any Error>)
    case binding(BindingAction<State>)
    case onAppear
    case addAppButtonTapped
    case appPickerDismissed
    case appPickerAppSelected(MacApp)
    case chooseAppFileTapped
    case appRemoveRequested(bundleIdentifier: String)
    case autoOpenToggled(bundleIdentifier: String, isOn: Bool)
    case layoutChanged(bundleIdentifier: String, layout: LayoutMode)
    case stackGroupTapped(StackGroup.ID?)
    case stackGroupEditor(PresentationAction<StackGroupEditorFeature.Action>)
    case stackGroupsApplied(Set<String>)
    case layoutApplied
    case stackAllAssignedAppsChanged(Bool)
    case nameDraftChanged(Workspace.ID, String)
    case nameEditingEnded(Workspace.ID)
    case symbolIconChanged(String?)
    case refreshSuggestionAvailability(Locale)
    case assignedAppsChanged
    case suggestIdentityTapped(Locale)
    case retrySuggestedIdentity(Locale)
    case suggestIdentityResponse(
      requestID: Int,
      Result<WorkspaceIdentitySuggestion.Result, WorkspaceIdentitySuggestionError>,
    )
    case applySuggestedIdentity
    case applySuggestedName
    case dismissSuggestedName
    case applySuggestedIcon
    case dismissSuggestedIcon
    case dismissSuggestedIdentity
    case activateShortcutChanged(HotKey?)
    case assignAppShortcutChanged(HotKey?)
    case appToFocusChanged(String?)
    case displayHintChanged(DisplayName?)
    case kindChanged(WorkspaceKind)
    case excludeFromCycleChanged(Bool)
    case keyEquivalentChanged(String?)
    case borrowShortcutChanged(HotKey?)
    case borrowEdgeChanged(BorrowEdge?)
    case borrowFractionChanged(Double?)
    /// A shortcut recorder started (`true`) / stopped (`false`) capturing.
    case shortcutRecordingChanged(Bool)
    /// Scroll the Apps section to (and briefly highlight) this app's row.
    case scrollToApp(bundleId: String)
    /// Deep-link to Settings → Workspace Keys — the modifier scheme these
    /// derived shortcuts combine with. A pure signal AppFeature intercepts.
    case openWorkspaceKeysTapped
    /// The toolbar Activate button. A pure signal AppFeature intercepts: it
    /// switches to the workspace's profile first when that profile isn't the
    /// active one (activation only runs on the active profile).
    case activateTapped
    case syncReview(PresentationAction<SyncReviewFeature.Action>)
    case copyFromTapped(profile: Profile.ID, workspace: Workspace.ID)
    /// Pull a reviewed set of apps / settings from another profile's workspace
    /// into this one; the excluded sets carry what the user unchecked.
    case importWorkspace(
      targetWorkspace: Workspace.ID,
      sourceProfile: Profile.ID,
      sourceWorkspace: Workspace.ID,
      baseline: AppConfig,
      excludingApps: Set<String>,
      excludingFields: Set<String>,
      suppressFuture: Bool = false,
    )
    case layout(WorkspaceLayoutFeature.Action)
    case confirmationSuppressionChanged(Bool)
    case alert(PresentationAction<Alert>)
    case delegate(Delegate)

    // MARK: Public

    public enum Alert: Equatable {
      case confirmAppRemoval(bundleIdentifier: String)
      case confirmLayoutChange(bundleIdentifier: String, previous: LayoutMode, layout: LayoutMode)
      case dismissConfigurationChanged
      case dismissCopyFailure
      case dismissShortcutConflicts
    }

    public enum Delegate: Equatable {
      case importApplied(Workspace.ID)
    }
  }

  public var body: some ReducerOf<Self> {
    BindingReducer()
    Scope(state: \.layout, action: \.layout) { WorkspaceLayoutFeature() }
    Reduce { state, action in
      switch action {
      case .confirmationSuppressionChanged(let suppressed):
        state.suppressConfirmation = suppressed
        return .none

      case .persistenceFinished(let requestID, let target, let result):
        guard state.persistenceRequestID == requestID else { return .none }
        state.persistenceRequestID = nil
        switch result {
        case .success:
          clearIdentitySuggestion(&state)
          return .merge(
            .cancel(id: CancelID.identitySuggestion),
            .send(.delegate(.importApplied(target))),
          )

        case .failure(let error):
          guard state.workspaceId == target else { return .none }
          state.alert = isStaleReview(error) ? configurationChangedAlert() : copyFailedAlert(error)
          return .none
        }

      case .binding:
        return .none

      case .delegate:
        return .none

      case .onAppear:
        state.availableDisplays = displays.all()
        return .none

      case .layout:
        // Handled by the layout reducer; AppFeature observes `.layout.delegate`.
        return .none

      case .addAppButtonTapped:
        let alreadyAssigned = Set(state.apps.map(\.bundleIdentifier))
        state.availableRunningApps = runningApps.current()
          .filter { !alreadyAssigned.contains($0.bundleIdentifier) }
        state.isAppPickerPresented = true
        return .none

      case .appPickerDismissed:
        state.isAppPickerPresented = false
        state.availableRunningApps = []
        return .none

      case .appPickerAppSelected(let app):
        state.isAppPickerPresented = false
        state.availableRunningApps = []
        let id = state.workspaceId
        var didAdd = false
        state.$config.withLock { config in
          config.mutateWorkspace(id) { workspace in
            guard !workspace.apps.contains(where: { $0.bundleIdentifier == app.bundleIdentifier })
            else { return }
            workspace.apps.append(AppAssignment(app))
            didAdd = true
          }
        }
        guard didAdd else { return .none }
        clearIdentitySuggestion(&state)
        return .cancel(id: CancelID.identitySuggestion)

      case .chooseAppFileTapped:
        // Pick an app from disk; route through the same add path as the
        // running-app picker. Cancelling leaves the sheet untouched.
        return .run { [appChooser] send in
          if let app = await appChooser.choose() {
            await send(.appPickerAppSelected(app))
          }
        }

      case .appRemoveRequested(let bundleId):
        let name = state.apps.first { $0.bundleIdentifier == bundleId }?.name ?? bundleId
        state.alert = AlertState {
          TextState("Remove \"\(name)\"?")
        } actions: {
          ButtonState(role: .destructive, action: .confirmAppRemoval(bundleIdentifier: bundleId)) {
            TextState("Remove")
          }
          ButtonState(role: .cancel) {
            TextState("Cancel")
          }
        } message: {
          TextState("It will no longer open or tile in this workspace. You can add it back anytime.")
        }
        return .none

      case .alert(.presented(.confirmAppRemoval(let bundleId))):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { workspace in
            workspace.apps.removeAll { $0.bundleIdentifier == bundleId }
          }
        }
        clearIdentitySuggestion(&state)
        return .cancel(id: CancelID.identitySuggestion)

      case .autoOpenToggled(let bundleId, let isOn):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { workspace in
            guard let idx = workspace.apps.firstIndex(where: { $0.bundleIdentifier == bundleId })
            else { return }
            workspace.apps[idx].autoOpen = isOn
          }
        }
        return .none

      case .stackGroupTapped(let groupID):
        state.stackGroupEditor = StackGroupEditorFeature.State(
          scope: .workspace(state.workspaceId),
          groupID: groupID,
          config: state.$config,
          uuid: { uuid() },
        )
        return .none

      case .stackGroupEditor(.presented(.delegate(.committed(let affected)))):
        state.stackGroupEditor = nil
        return affected.isEmpty ? .none : .send(.stackGroupsApplied(affected))

      case .stackGroupEditor:
        return .none

      case .stackAllAssignedAppsChanged(let enabled):
        let id = state.workspaceId
        guard let workspace = state.workspace, workspace.stackAllAssignedApps != enabled else { return .none }
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.stackAllAssignedApps = enabled }
        }
        return .send(.stackGroupsApplied(Set(workspace.apps.map(\.bundleIdentifier))))

      case .layoutChanged(let bundleId, let layout):
        guard let app = state.apps.first(where: { $0.bundleIdentifier == bundleId }), app.layout != layout else { return .none }
        state.alert = AlertState {
          TextState("Change layout for \(app.name)?")
        } actions: {
          ButtonState(
            role: .destructive,
            action: .confirmLayoutChange(bundleIdentifier: bundleId, previous: app.layout, layout: layout),
          ) { TextState("Change") }
          ButtonState(role: .cancel) { TextState("Cancel") }
        } message: {
          TextState("Save \(String(localized: layout.displayName)) for this app. Its membership is unchanged.")
        }
        return .none

      case .alert(.presented(.confirmLayoutChange(let bundleId, let previous, let layout))):
        guard state.apps.first(where: { $0.bundleIdentifier == bundleId })?.layout == previous else { return .none }
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { workspace in
            guard let idx = workspace.apps.firstIndex(where: { $0.bundleIdentifier == bundleId })
            else { return }
            workspace.apps[idx].layout = layout
          }
        }
        // Re-tile so the window drops out of (or back into) the layout
        // immediately when this workspace is active — handled in AppFeature.
        return .send(.layoutApplied)

      case .layoutApplied,
           .stackGroupsApplied:
        return .none

      case .alert:
        return .none

      case .nameDraftChanged(let id, let draft):
        guard id == state.workspaceId else { return .none }
        state.nameDraft = draft == state.workspace?.name ? nil : draft
        return .none

      case .nameEditingEnded(let id):
        guard id == state.workspaceId, state.commitNameDraft() else { return .none }
        return clearPendingSuggestedName(&state)

      case .symbolIconChanged(let symbol):
        let id = state.workspaceId
        let cancelEffect = clearPendingSuggestedIcon(&state)
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.symbolIconName = symbol }
        }
        return cancelEffect

      case .assignedAppsChanged:
        guard state.pendingSuggestion != nil || state.isSuggestingIdentity || state.suggestionError != nil else { return .none }
        guard state.suggestionAppSignature != state.apps.map(\.bundleIdentifier) else { return .none }
        clearIdentitySuggestion(&state)
        return .cancel(id: CancelID.identitySuggestion)

      case .refreshSuggestionAvailability(let locale):
        state.isIdentitySuggestionAvailable = workspaceSuggestion.isAvailable(locale)
        return .none

      case .suggestIdentityTapped(let locale):
        return startIdentitySuggestion(state: &state, locale: locale, isRetry: false)

      case .retrySuggestedIdentity(let locale):
        return startIdentitySuggestion(state: &state, locale: locale, isRetry: true)

      case .suggestIdentityResponse(let requestID, let result):
        guard state.suggestionRequestID == requestID else { return .none }
        guard state.apps.map(\.bundleIdentifier) == state.suggestionAppSignature else {
          clearIdentitySuggestion(&state)
          return .none
        }
        state.suggestionRequestID = nil
        state.isSuggestingIdentity = false
        switch result {
        case .success(let suggestion):
          state.pendingSuggestion = State.PendingIdentitySuggestion(
            name: suggestion.name,
            symbolIconName: suggestion.symbolIconName,
          )
          state.lastSuggestedName = suggestion.name
          state.suggestionError = nil

        case .failure(let error):
          state.pendingSuggestion = nil
          state.suggestionError = error.errorMessage
        }
        return .none

      case .applySuggestedIdentity:
        guard let pending = state.pendingSuggestion, !pending.isEmpty else { return .none }
        let trimmedName = pending.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validName = trimmedName?.isEmpty == false ? trimmedName : nil
        let validSymbol = pending.symbolIconName
        guard validName != nil || validSymbol != nil else { return .none }
        if validName != nil {
          state.nameDraft = nil
        }
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { workspace in
            if let validName {
              workspace.name = validName
            }
            if let validSymbol {
              workspace.symbolIconName = validSymbol
            }
          }
        }
        clearIdentitySuggestion(&state)
        return .cancel(id: CancelID.identitySuggestion)

      case .applySuggestedName:
        guard let suggestedName = state.pendingSuggestion?.name else { return .none }
        let trimmed = suggestedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .none }
        state.nameDraft = nil
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.name = trimmed }
        }
        return clearPendingSuggestedName(&state)

      case .dismissSuggestedName:
        return clearPendingSuggestedName(&state)

      case .applySuggestedIcon:
        guard let suggestedSymbol = state.pendingSuggestion?.symbolIconName else { return .none }
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.symbolIconName = suggestedSymbol }
        }
        return clearPendingSuggestedIcon(&state)

      case .dismissSuggestedIcon:
        return clearPendingSuggestedIcon(&state)

      case .dismissSuggestedIdentity:
        clearIdentitySuggestion(&state)
        return .cancel(id: CancelID.identitySuggestion)

      case .activateShortcutChanged(let hotKey):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.activateShortcut = hotKey }
        }
        return .none

      case .assignAppShortcutChanged(let hotKey):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.assignAppShortcut = hotKey }
        }
        return .none

      case .appToFocusChanged(let bundleId):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.appToFocusBundleId = bundleId }
        }
        return .none

      case .displayHintChanged(let display):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.displayHint = display }
        }
        return .none

      case .kindChanged(let kind):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.kind = kind }
        }
        return .none

      case .excludeFromCycleChanged(let excluded):
        let id = state.workspaceId
        guard let workspace = state.workspace, workspace.excludeFromCycle != excluded else { return .none }
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.excludeFromCycle = excluded }
        }
        return .none

      case .keyEquivalentChanged(let raw):
        // The recorder hands a single key *name* (e.g. "d", "delete", "left",
        // ","), stored as-is lowercased — don't truncate to a character, or
        // multi-letter names like "delete" collapse to "e".
        let key = (raw?.isEmpty == false) ? raw?.lowercased() : nil
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.keyEquivalent = key }
        }
        return .none

      case .borrowShortcutChanged(let hotKey):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.borrowShortcut = hotKey }
        }
        return .none

      case .borrowEdgeChanged(let edge):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.borrowEdge = edge }
        }
        return .none

      case .borrowFractionChanged(let fraction):
        let id = state.workspaceId
        state.$config.withLock { config in
          config.mutateWorkspace(id) { $0.borrowFraction = fraction }
        }
        return .none

      case .shortcutRecordingChanged(let recording):
        return .run { [hotKeys] _ in await hotKeys.setRecording(recording) }

      case .scrollToApp(let bundleId):
        let token = (state.appScrollRequest?.token ?? 0) + 1
        state.appScrollRequest = State.ScrollRequest(bundleId: bundleId, token: token)
        return .none

      case .openWorkspaceKeysTapped:
        return .none

      case .activateTapped:
        return .none

      case .copyFromTapped(let profileID, let workspaceID):
        let baseline = state.config
        guard
          workspaceID != state.workspaceId,
          let profile = baseline.profiles.first(where: { $0.id == profileID }),
          let source = profile.workspaces[id: workspaceID]
        else { return .none }
        let review = SyncReviewFeature.State(
          operation: .workspace(baseline: baseline, profile: profile, source: source, target: state.workspaceId),
          config: state.$config,
        )
        if !review.groups.isEmpty {
          state.syncReview = review
        }
        return .none

      case .syncReview(.presented(.delegate(.apply(let suppress)))):
        guard
          let review = state.syncReview,
          case .workspace(let baseline, let profile, let source, let target) = review.operation
        else { return .none }
        state.syncReview = nil
        return .send(.importWorkspace(
          targetWorkspace: target,
          sourceProfile: profile.id,
          sourceWorkspace: source.id,
          baseline: baseline,
          excludingApps: review.exclusions.apps[target] ?? [],
          excludingFields: review.exclusions.fields[target] ?? [],
          suppressFuture: suppress,
        ))

      case .syncReview:
        return .none

      case .importWorkspace(
        let targetWorkspace,
        let sourceProfile,
        let sourceWorkspace,
        let baseline,
        let excludingApps,
        let excludingFields,
        let suppressFuture,
      ):
        guard
          state.workspaceId == targetWorkspace,
          let projection = baseline.workspaceImportProjection(
            into: targetWorkspace,
            from: sourceProfile,
            sourceWorkspace: sourceWorkspace,
            excludingApps: excludingApps,
            excludingFields: excludingFields,
          )
        else {
          state.alert = configurationChangedAlert()
          return .none
        }
        guard projection.conflicts.isEmpty else {
          state.alert = shortcutConflictAlert(projection.conflicts)
          return .none
        }

        let requestID = UUID()
        state.persistenceRequestID = requestID
        var candidate = projection.config
        if suppressFuture {
          candidate.settings.confirmations[.copyWorkspace] = false
        }
        let committed = candidate
        let config = state.$config
        return .run { [configPersistence] send in
          do {
            let revision = try await configPersistence.captureRevision(baseline)
            try await configPersistence.commit(config, baseline, revision, committed) { true }
            await send(.persistenceFinished(requestID, targetWorkspace, .success(())))
          } catch {
            await send(.persistenceFinished(requestID, targetWorkspace, .failure(error)))
          }
        }
      }
    }
    .ifLet(\.$stackGroupEditor, action: \.stackGroupEditor) { StackGroupEditorFeature() }
    .ifLet(\.$syncReview, action: \.syncReview) { SyncReviewFeature() }
    .ifLet(\.$alert, action: \.alert)
    .persistentConfirmations(
      config: \.$config,
      alert: \.alert,
      action: \.alert,
      suppress: \.suppressConfirmation,
      kind: { action in
        switch action {
        case .confirmAppRemoval: .removeWorkspaceApp
        case .confirmLayoutChange(_, _, let layout): .layout(layout, shared: false)
        default: nil
        }
      },
    )
  }

  // MARK: Internal

  @Dependency(\.uuid) var uuid
  @Dependency(\.runningApps) var runningApps
  @Dependency(\.displays) var displays
  @Dependency(\.hotKeys) var hotKeys
  @Dependency(\.appChooser) var appChooser
  @Dependency(\.configPersistence) var configPersistence
  @Dependency(\.workspaceSuggestion) var workspaceSuggestion

  // MARK: Private

  private enum CancelID {
    case identitySuggestion
  }

  private func clearIdentitySuggestion(_ state: inout State) {
    state.pendingSuggestion = nil
    state.isSuggestingIdentity = false
    state.suggestionError = nil
    state.previousSuggestedNames = []
    state.suggestionRequestID = nil
    state.suggestionAppSignature = nil
    state.lastSuggestedName = nil
  }

  private func clearPendingSuggestedName(_ state: inout State) -> Effect<Action> {
    guard state.pendingSuggestion?.name != nil else { return .none }
    state.pendingSuggestion?.name = nil
    if state.pendingSuggestion?.isEmpty == true {
      clearIdentitySuggestion(&state)
      return .cancel(id: CancelID.identitySuggestion)
    }
    return .none
  }

  private func clearPendingSuggestedIcon(_ state: inout State) -> Effect<Action> {
    guard state.pendingSuggestion?.symbolIconName != nil else { return .none }
    state.pendingSuggestion?.symbolIconName = nil
    if state.pendingSuggestion?.isEmpty == true {
      clearIdentitySuggestion(&state)
      return .cancel(id: CancelID.identitySuggestion)
    }
    return .none
  }

  private func startIdentitySuggestion(
    state: inout State,
    locale: Locale,
    isRetry: Bool,
  ) -> Effect<Action> {
    guard let workspace = state.workspace else { return .none }
    guard !workspace.apps.isEmpty else {
      state.pendingSuggestion = nil
      state.isSuggestingIdentity = false
      state.suggestionError = WorkspaceIdentitySuggestionError.noApps.errorMessage
      state.suggestionRequestID = nil
      state.suggestionAppSignature = nil
      return .cancel(id: CancelID.identitySuggestion)
    }

    if let previousName = state.pendingSuggestion?.name ?? (isRetry ? state.lastSuggestedName : nil) {
      if !state.previousSuggestedNames.contains(previousName) {
        state.previousSuggestedNames.append(previousName)
      }
    } else if !isRetry {
      state.previousSuggestedNames = []
    }

    let existingWorkspaceNames: [String] = state.config.profileId(owning: state.workspaceId)
      .flatMap { profileId in state.config.profiles.first { $0.id == profileId } }?
      .workspaces
      .filter { $0.id != state.workspaceId }
      .map(\.name) ?? []

    let request = WorkspaceIdentitySuggestion.Request(
      apps: workspace.apps.map(\.app),
      kind: workspace.kind,
      stackGroupNames: workspace.stackGroups.map(\.name),
      existingWorkspaceNames: existingWorkspaceNames,
      currentName: workspace.name,
      currentSymbolIconName: workspace.symbolIconName,
      excludedSuggestions: state.previousSuggestedNames,
      locale: locale,
    )

    state.suggestionGeneration += 1
    let requestID = state.suggestionGeneration
    state.suggestionRequestID = requestID
    state.suggestionAppSignature = workspace.apps.map(\.bundleIdentifier)
    state.isSuggestingIdentity = true
    state.suggestionError = nil

    return .run { [workspaceSuggestion] send in
      do {
        let suggestion = try await workspaceSuggestion.suggest(request)
        await send(.suggestIdentityResponse(requestID: requestID, .success(suggestion.result)))
      } catch is CancellationError {
        return
      } catch let error as WorkspaceIdentitySuggestionError {
        await send(.suggestIdentityResponse(requestID: requestID, .failure(error)))
      } catch {
        await send(.suggestIdentityResponse(requestID: requestID, .failure(.generationFailed)))
      }
    }
    .cancellable(id: CancelID.identitySuggestion, cancelInFlight: true)
  }

  private func configurationChangedAlert() -> AlertState<Action.Alert> {
    AlertState {
      TextState("Configuration changed")
    } actions: {
      ButtonState(role: .cancel, action: .dismissConfigurationChanged) {
        TextState("OK")
      }
    } message: {
      TextState(
        "Nothing was copied because the configuration changed while the review was open. Reopen Copy and review the latest changes."
      )
    }
  }

  private func copyFailedAlert(_ error: any Error) -> AlertState<Action.Alert> {
    AlertState {
      TextState("Copy failed")
    } actions: {
      ButtonState(role: .cancel, action: .dismissCopyFailure) {
        TextState("OK")
      }
    } message: {
      TextState(ErrorReportClient.describe(error))
    }
  }

  private func isStaleReview(_ error: any Error) -> Bool {
    guard let error = error as? ConfigPersistenceError else { return false }
    return switch error {
    case .changedInMemory,
         .changedOnDisk,
         .transactionExpired:
      true
    case .notLoaded,
         .outcomeUnknown:
      false
    }
  }

  private func shortcutConflictAlert(
    _ conflicts: [WorkspaceShortcutConflict]
  ) -> AlertState<Action.Alert> {
    let descriptions = Set(conflicts.map { "\($0.hotKey.symbols): \($0.owner)" })
      .sorted()
      .formatted()
    return AlertState {
      TextState("Shortcut conflicts")
    } actions: {
      ButtonState(role: .cancel, action: .dismissShortcutConflicts) {
        TextState("OK")
      }
    } message: {
      TextState(
        "Nothing was copied. Deselect the conflicting shortcut changes and try again: \(descriptions)"
      )
    }
  }

}
