// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation

/// Settings for one profile, shown in the detail pane when a profile row is
/// selected in the sidebar (mirrors `WorkspaceDetailFeature`). Selecting a
/// profile *edits* it here; switching to it is the explicit "Activate" button.
@Reducer
public struct ProfileDetailFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init(profileId: Profile.ID) {
      self.profileId = profileId
    }

    // MARK: Public

    @Shared(.tatamiConfig) public var config
    public var profileId: Profile.ID
    /// Displays offered in the auto-activation editor: currently connected plus
    /// any referenced by a workspace's `displayHint`. Loaded on appear.
    public var availableDisplays = [DisplayName]()
    public var suppressConfirmation = false
    @Presents public var syncReview: SyncReviewFeature.State?
    @Presents public var chainEditor: WorkspaceChainEditorFeature.State?
    @Presents public var alert: AlertState<Action.Alert>?

    public var profile: Profile? {
      config.profiles.first { $0.id == profileId }
    }

    /// The active (running) profile — distinct from the selected/edited one.
    public var isActive: Bool {
      (config.activeProfileId ?? config.profiles.first?.id) == profileId
    }

    public var invalidChainIDs: Set<WorkspaceChain.ID> {
      guard let profile else { return [] }
      return Set(profile.validateWorkspaceChains().issues.flatMap(\.affectedChainIDs))
    }

    /// How this profile's auto-activation rule overlaps the other profiles'.
    public var autoActivationDiagnostic: ProfileActivationDiagnostic {
      config.autoActivationDiagnostic(for: profileId)
    }

    /// Conflict title for the profile switch shortcut (this profile excluded).
    public func shortcutConflict(for candidate: HotKey) -> String? {
      config.shortcutConflictAcrossProfiles(
        for: candidate,
        excluding: .activateProfile(profileId),
      )
    }

    // MARK: Internal

    var persistenceRequestID: UUID?

  }

  public enum Action: BindableAction {
    case persistenceFinished(UUID, Profile.ID, Result<Void, any Error>)
    case onAppear
    case nameChanged(String)
    case symbolIconChanged(String?)
    case shortcutChanged(HotKey?)
    case shortcutRecordingChanged(Bool)
    case autoActivationEdited(ProfileActivationEdit)
    case workspaceChainTapped(WorkspaceChain?)
    case chainEditor(PresentationAction<WorkspaceChainEditorFeature.Action>)
    case saveWorkspaceChain(
      original: WorkspaceChain?,
      updated: WorkspaceChain,
    )
    case deleteWorkspaceChainRequested(WorkspaceChain)
    case activateTapped
    case syncReview(PresentationAction<SyncReviewFeature.Action>)
    case copyFromTapped(Profile.ID)
    /// Apply a reviewed sync from `source` into this profile — the excluded
    /// maps carry the app bundle ids / field ids the user unchecked, per
    /// target workspace.
    case applyProfileSync(
      target: Profile.ID,
      source: Profile.ID,
      baseline: AppConfig,
      excludedApps: [Workspace.ID: Set<String>],
      excludedFields: [Workspace.ID: Set<String>],
      suppressFuture: Bool = false,
    )
    case binding(BindingAction<State>)
    case delegate(Delegate)
    case confirmationSuppressionChanged(Bool)
    case alert(PresentationAction<Alert>)

    // MARK: Public

    public enum Alert: Equatable {
      case dismissConfigurationChanged
      case dismissCopyFailure
      case dismissShortcutConflicts
      case dismissWorkspaceChainConflict
      case confirmWorkspaceChainDeletion(WorkspaceChain)
    }

    public enum Delegate: Equatable {
      case activateProfile(Profile.ID)
      /// A structural edit (name / shortcut / rule / app sync) — parent rebinds.
      case profilesChanged
    }
  }

  public var body: some ReducerOf<Self> {
    CombineReducers {
      BindingReducer()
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
            return .send(.delegate(.profilesChanged))
          case .failure(let error):
            guard state.profileId == target else { return .none }
            state.alert = isStaleReview(error) ? configurationChangedAlert() : copyFailedAlert(error)
            return .none
          }

        case .onAppear:
          // Connected displays + any pinned-to by a workspace, de-duplicated.
          let liveDisplays = displays.all()
          var seen = Set<DisplayName>()
          var out = [DisplayName]()
          func add(_ d: DisplayName) {
            if seen.insert(d).inserted {
              out.append(d)
            }
          }
          liveDisplays.forEach(add)
          for profile in state.config.profiles {
            for ws in profile.workspaces {
              if let hint = ws.displayHint {
                add(hint)
              }
            }
          }
          state.availableDisplays = out
          return .none

        case .nameChanged(let name):
          let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !trimmed.isEmpty else { return .none }
          mutate(state) { $0.name = trimmed }
          return .send(.delegate(.profilesChanged))

        case .symbolIconChanged(let symbol):
          // Cosmetic: the @Shared write re-renders the sidebar / menu bar; no
          // hotkey rebind needed.
          mutate(state) { $0.symbolIconName = symbol }
          return .none

        case .shortcutChanged(let hotKey):
          mutate(state) { $0.shortcut = hotKey }
          return .send(.delegate(.profilesChanged))

        case .shortcutRecordingChanged(let recording):
          return .run { [hotKeys] _ in await hotKeys.setRecording(recording) }

        case .autoActivationEdited(let edit):
          let count = state.availableDisplays.count
          mutate(state) { edit.apply(to: &$0.autoActivation, availableDisplays: count) }
          return .send(.delegate(.profilesChanged))

        case .workspaceChainTapped(let original):
          guard let profile = state.profile else { return .none }
          state.chainEditor = WorkspaceChainEditorFeature.State(
            profile: profile,
            original: original,
            config: state.$config,
            uuid: { uuid() },
          )
          return .none

        case .chainEditor(.presented(.saveTapped)):
          guard let editor = state.chainEditor, editor.profileID == state.profileId, editor.isCommitting else { return .none }
          state.chainEditor = nil
          return .send(.saveWorkspaceChain(original: editor.original, updated: editor.draft))

        case .chainEditor:
          return .none

        case .saveWorkspaceChain(let original, var chain):
          guard var profile = state.profile else { return .none }
          let trimmedName = chain.name?.trimmingCharacters(in: .whitespacesAndNewlines)
          chain.name = trimmedName?.isEmpty == false ? trimmedName : nil
          chain.normalizeDynamicWorkspaceIDs()

          if let original {
            guard let index = profile.workspaceChains.firstIndex(of: original) else {
              state.alert = workspaceChainConflictAlert()
              return .none
            }
            let otherIDs = Set(profile.workspaceChains.enumerated().compactMap { offset, existing in
              offset == index ? nil : existing.id
            })
            while otherIDs.contains(chain.id) { chain.id = uuid() }
            profile.workspaceChains[index] = chain
          } else {
            let existingIDs = Set(profile.workspaceChains.map(\.id))
            while existingIDs.contains(chain.id) { chain.id = uuid() }
            profile.workspaceChains.append(chain)
          }

          let invalid = profile.validateWorkspaceChains().issues.contains {
            $0.affectedChainIDs.contains(chain.id)
          }
          guard !invalid else {
            state.alert = workspaceChainConflictAlert()
            return .none
          }
          mutate(state) { $0 = profile }
          return .send(.delegate(.profilesChanged))

        case .deleteWorkspaceChainRequested(let chain):
          guard state.profile?.workspaceChains.contains(chain) == true else { return .none }
          let name = workspaceChainName(chain)
          state.alert = AlertState {
            TextState("Delete workspace chain?")
          } actions: {
            ButtonState(role: .destructive, action: .confirmWorkspaceChainDeletion(chain)) {
              TextState("Delete")
            }
            ButtonState(role: .cancel) {
              TextState("Cancel")
            }
          } message: {
            TextState(
              "“\(name)” will stop switching its linked workspaces together. This can't be undone."
            )
          }
          return .none

        case .alert(.presented(.confirmWorkspaceChainDeletion(let chain))):
          guard state.profile?.workspaceChains.contains(chain) == true else { return .none }
          mutate(state) { profile in
            guard let index = profile.workspaceChains.firstIndex(of: chain) else { return }
            profile.workspaceChains.remove(at: index)
          }
          return .send(.delegate(.profilesChanged))

        case .activateTapped:
          return .send(.delegate(.activateProfile(state.profileId)))

        case .copyFromTapped(let sourceID):
          let baseline = state.config
          guard
            sourceID != state.profileId,
            let source = baseline.profiles.first(where: { $0.id == sourceID })
          else { return .none }
          let review = SyncReviewFeature.State(
            operation: .profile(baseline: baseline, source: source, target: state.profileId),
            config: state.$config,
          )
          if !review.groups.isEmpty {
            state.syncReview = review
          }
          return .none

        case .syncReview(.presented(.delegate(.apply(let suppress)))):
          guard
            let review = state.syncReview,
            case .profile(let baseline, let source, let target) = review.operation
          else { return .none }
          state.syncReview = nil
          return .send(.applyProfileSync(
            target: target,
            source: source.id,
            baseline: baseline,
            excludedApps: review.exclusions.apps,
            excludedFields: review.exclusions.fields,
            suppressFuture: suppress,
          ))

        case .syncReview:
          return .none

        case .applyProfileSync(let target, let source, let baseline, let excludedApps, let excludedFields, let suppressFuture):
          guard
            state.profileId == target,
            let projection = baseline.profileSyncProjection(
              into: target,
              from: source,
              excludedAppsByWorkspace: excludedApps,
              excludedFieldsByWorkspace: excludedFields,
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
            candidate.settings.confirmations[.copyProfile] = false
          }
          let committed = candidate
          let config = state.$config
          return .run { [configPersistence] send in
            do {
              let revision = try await configPersistence.captureRevision(baseline)
              try await configPersistence.commit(config, baseline, revision, committed) { true }
              await send(.persistenceFinished(requestID, target, .success(())))
            } catch {
              await send(.persistenceFinished(requestID, target, .failure(error)))
            }
          }

        case .alert,
             .binding,
             .delegate:
          return .none
        }
      }
    }
    .ifLet(\.$syncReview, action: \.syncReview) { SyncReviewFeature() }
    .ifLet(\.$chainEditor, action: \.chainEditor) { WorkspaceChainEditorFeature() }
    .ifLet(\.$alert, action: \.alert)
    .persistentConfirmations(
      config: \.$config,
      alert: \.alert,
      action: \.alert,
      suppress: \.suppressConfirmation,
      kind: { action in
        if case .confirmWorkspaceChainDeletion = action {
          .deleteWorkspaceChain
        } else {
          nil
        }
      },
    )
  }

  // MARK: Internal

  @Dependency(\.hotKeys) var hotKeys
  @Dependency(\.displays) var displays
  @Dependency(\.configPersistence) var configPersistence
  @Dependency(\.uuid) var uuid

  // MARK: Private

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

  private func workspaceChainConflictAlert() -> AlertState<Action.Alert> {
    AlertState {
      TextState("Workspace chain conflict")
    } actions: {
      ButtonState(role: .cancel, action: .dismissWorkspaceChainConflict) {
        TextState("OK")
      }
    } message: {
      TextState(
        "The chain was not saved because one of its workspaces conflicts with another chain or is unavailable. Review the latest profile settings and try again."
      )
    }
  }

  private func workspaceChainName(_ chain: WorkspaceChain) -> String {
    let name = chain.name?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let name, !name.isEmpty {
      return name
    }
    return String(localized: "Untitled Workspace Chain")
  }

  private func mutate(_ state: State, _ body: (inout Profile) -> Void) {
    state.$config.withLock { config in
      guard let idx = config.profiles.firstIndex(where: { $0.id == state.profileId }) else { return }
      body(&config.profiles[idx])
    }
  }

}
