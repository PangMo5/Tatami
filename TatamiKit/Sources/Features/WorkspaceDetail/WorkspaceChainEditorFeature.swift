// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Sharing

// MARK: - WorkspaceChainReferenceEntry

/// A damaged config may list the same workspace more than once. Commands
/// must address a particular occurrence, even after another row moves.
public struct WorkspaceChainReferenceEntry: Identifiable {
  public struct ID: Hashable, Sendable {
    public init(workspaceID: Workspace.ID, occurrence: Int) {
      self.workspaceID = workspaceID
      self.occurrence = occurrence
    }

    public let workspaceID: Workspace.ID
    public let occurrence: Int
  }

  public let id: ID
  public let index: Int

  public var workspaceID: Workspace.ID {
    id.workspaceID
  }
}

// MARK: - WorkspaceChainEditorFeature

@Reducer
public struct WorkspaceChainEditorFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    init(profile: Profile, original: WorkspaceChain?, config: Shared<AppConfig>, uuid: () -> UUID) {
      profileID = profile.id
      self.original = original
      _config = config
      if let original {
        draft = original
      } else {
        let base = String(localized: "Workspace Chain")
        let names = Set(profile.workspaceChains.compactMap(\.name))
        var number = profile.workspaceChains.count + 1
        while names.contains("\(base) \(number)") { number += 1 }
        draft = WorkspaceChain(id: uuid(), name: "\(base) \(number)")
      }
    }

    // MARK: Public

    public enum Validation: Equatable {
      case valid
      case invalid(String)
      case repair(String)

      public var blockingMessage: String? {
        if case .invalid(let message) = self {
          return message
        }
        return nil
      }
    }

    public let original: WorkspaceChain?
    public var draft: WorkspaceChain
    public var isCommitting = false

    public var profile: Profile? {
      config.profiles.first { $0.id == profileID }
    }

    public var candidateWorkspaces: [Workspace] {
      guard let profile else { return [] }
      let excluded = Set(draft.workspaceIDs).union(workspacesUsedByOtherChains(in: profile))
      return profile.workspaces.filter { $0.kind == .normal && !excluded.contains($0.id) }
    }

    public var selectedEntries: [WorkspaceChainReferenceEntry] {
      var occurrences = [Workspace.ID: Int]()
      return draft.workspaceIDs.enumerated().map { index, workspaceID in
        let occurrence = occurrences[workspaceID, default: 0]
        occurrences[workspaceID] = occurrence + 1
        return WorkspaceChainReferenceEntry(
          id: .init(workspaceID: workspaceID, occurrence: occurrence),
          index: index,
        )
      }
    }

    /// All decisions in one render share the same profile and single
    /// structural validation pass. Broken supplemental references and
    /// duplicate internal IDs are repaired on Save, not blocking errors.
    public var validation: Validation {
      guard !isCommitting else { return .valid }
      guard var profile else { return .invalid(String(localized: "This profile no longer exists.")) }
      if let original {
        guard let index = profile.workspaceChains.firstIndex(of: original) else {
          return .invalid(String(localized: "This workspace chain changed. Close the editor and open it again."))
        }
        profile.workspaceChains[index] = draft
      } else {
        profile.workspaceChains.append(draft)
      }

      var repairsReferences = false
      var repairsID = false
      for issue in profile.validateWorkspaceChains().issues where isIssueRelevantToDraft(issue) {
        switch issue {
        case .duplicateChainID: repairsID = true
        case .duplicateDynamicWorkspace,
             .dynamicWorkspaceOutsideChain: repairsReferences = true
        case .tooFewWorkspaces: return .invalid(String(localized: "Add at least two workspaces."))
        case .duplicateWorkspace:
          return .invalid(String(localized: "A workspace appears more than once in this chain."))
        case .workspaceInMultipleChains:
          return .invalid(String(localized: "One of these workspaces already belongs to another workspace chain."))
        case .unknownWorkspace:
          return .invalid(String(localized: "One of these workspaces no longer exists."))
        case .scratchpadWorkspace:
          return .invalid(String(localized: "Scratchpads cannot join workspace chains."))
        }
      }
      if repairsReferences {
        return .repair(String(localized: "Saving will repair the Chain Dynamic references."))
      }
      if repairsID {
        return .repair(String(localized: "This workspace chain shares an internal identifier. Saving will repair it."))
      }
      return .valid
    }

    public func referenceIssue(
      for entry: WorkspaceChainReferenceEntry
    ) -> String? {
      guard let profile, let workspace = profile.workspaces[id: entry.workspaceID] else {
        return String(localized: "This workspace no longer exists. Remove it to repair the chain.")
      }
      if workspace.kind == .scratchpad {
        return String(localized: "Scratchpads cannot join workspace chains. Remove it to repair the chain.")
      }
      if entry.id.occurrence > 0 {
        return String(localized: "This workspace appears more than once. Remove the duplicate.")
      }
      if workspacesUsedByOtherChains(in: profile).contains(entry.workspaceID) {
        return String(
          localized: "Already used by another workspace chain. Remove it here or edit the other chain."
        )
      }
      return nil
    }

    // MARK: Internal

    @Shared var config: AppConfig
    let profileID: Profile.ID

    // MARK: Private

    /// Duplicate chain IDs make `affectedChainIDs` alone ambiguous: an issue in
    /// the other hand-edited chain must not block repairing this draft. Attribute
    /// reference problems by the draft's actual contents instead.
    private func isIssueRelevantToDraft(_ issue: WorkspaceChainValidationIssue) -> Bool {
      switch issue {
      case .duplicateChainID(let chainID):
        chainID == draft.id

      case .tooFewWorkspaces(let chainID):
        chainID == draft.id && draft.workspaceIDs.count < 2

      case .duplicateWorkspace(let chainID, let workspaceID):
        chainID == draft.id
          && draft.workspaceIDs.count(where: { $0 == workspaceID }) > 1

      case .duplicateDynamicWorkspace(let chainID, let workspaceID):
        chainID == draft.id
          && draft.dynamicWorkspaceIDs.count(where: { $0 == workspaceID }) > 1

      case .dynamicWorkspaceOutsideChain(let chainID, let workspaceID):
        chainID == draft.id
          && draft.dynamicWorkspaceIDs.contains(workspaceID)
          && !draft.workspaceIDs.contains(workspaceID)

      case .workspaceInMultipleChains(let workspaceID, _):
        draft.workspaceIDs.contains(workspaceID)

      case .unknownWorkspace(let chainID, let workspaceID),
           .scratchpadWorkspace(let chainID, let workspaceID):
        chainID == draft.id && draft.workspaceIDs.contains(workspaceID)
      }
    }

    private func workspacesUsedByOtherChains(in profile: Profile) -> Set<Workspace.ID> {
      Set(otherChains(in: profile).flatMap(\.workspaceIDs))
    }

    private func otherChains(in profile: Profile) -> [WorkspaceChain] {
      var chains = profile.workspaceChains
      if let index = editedChainIndex(in: chains) {
        chains.remove(at: index)
      }
      return chains
    }

    /// Before Save, the immutable snapshot is the concurrency guard: if it no
    /// longer exists, the editor must report an external change. After the
    /// synchronous Save, that exact value has legitimately been replaced (and a
    /// duplicate internal ID may have been repaired), so identify the submitted
    /// chain by its user-authored content for the one dismissal frame.
    private func editedChainIndex(in chains: [WorkspaceChain]) -> Int? {
      guard isCommitting else {
        return original.flatMap { chains.firstIndex(of: $0) }
      }
      let submittedName = normalizedChainName(draft.name)
      return chains.firstIndex { chain in
        chain.workspaceIDs == draft.workspaceIDs
          && chain.dynamicWorkspaceIDs == draft.dynamicWorkspaceIDs
          && normalizedChainName(chain.name) == submittedName
      } ?? original.flatMap { chains.firstIndex(of: $0) }
    }

    private func normalizedChainName(_ name: String?) -> String? {
      let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed?.isEmpty == false ? trimmed : nil
    }

  }

  public enum Action {
    case nameChanged(String)
    case workspaceAdded(Workspace.ID)
    case workspaceRemoved(WorkspaceChainReferenceEntry.ID)
    case dynamicChanged(Workspace.ID, Bool)
    case move(WorkspaceChainReferenceEntry.ID, by: Int)
    case dropped(WorkspaceChainReferenceEntry.ID, onto: WorkspaceChainReferenceEntry.ID)
    case saveTapped
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      guard !state.isCommitting else { return .none }
      switch action {
      case .nameChanged(let name):
        state.draft.name = name

      case .workspaceAdded(let id):
        guard state.candidateWorkspaces.contains(where: { $0.id == id }) else { return .none }
        state.draft.workspaceIDs.append(id)

      case .workspaceRemoved(let id):
        guard let index = state.selectedEntries.firstIndex(where: { $0.id == id }) else { return .none }
        state.draft.workspaceIDs.remove(at: index)
        state.draft.dynamicWorkspaceIDs.removeAll { $0 == id.workspaceID }

      case .dynamicChanged(let id, let dynamic):
        guard state.draft.workspaceIDs.contains(id) else { return .none }
        state.draft.dynamicWorkspaceIDs.removeAll { $0 == id }
        if dynamic {
          state.draft.dynamicWorkspaceIDs.append(id)
        }
        state.draft.normalizeDynamicWorkspaceIDs()

      case .move(let id, let offset):
        guard
          offset == -1 || offset == 1,
          let index = state.selectedEntries.firstIndex(where: { $0.id == id }),
          state.draft.workspaceIDs.indices.contains(index + offset)
        else { return .none }
        state.draft.workspaceIDs.swapAt(index, index + offset)
        state.draft.normalizeDynamicWorkspaceIDs()

      case .dropped(let id, let target):
        let entries = state.selectedEntries
        guard
          let sourceIndex = entries.firstIndex(where: { $0.id == id }),
          let targetIndex = entries.firstIndex(where: { $0.id == target }),
          sourceIndex != targetIndex
        else { return .none }
        let moved = state.draft.workspaceIDs.remove(at: sourceIndex)
        state.draft.workspaceIDs.insert(moved, at: targetIndex)
        state.draft.normalizeDynamicWorkspaceIDs()

      case .saveTapped:
        guard state.validation.blockingMessage == nil else { return .none }
        state.draft.normalizeDynamicWorkspaceIDs()
        state.isCommitting = true
      }
      return .none
    }
  }

}
