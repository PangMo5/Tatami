// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct SyncReviewFeatureTests {
  @Test
  func `duplicate workspace children remember choices while excluded and repeated app IDs appear once`() async {
    let assignment = AppAssignment(bundleIdentifier: "app.test", name: "Test")
    let workspace = Workspace(name: "Source", apps: [assignment, assignment])
    let profile = Profile(name: "Original", workspaces: [workspace])
    let baseline = AppConfig(profiles: [profile])
    let review = WorkspaceListFeature.DuplicationReview(source: .profile(profile), baseline: baseline)
    let state = SyncReviewFeature.State(operation: .duplicate(review), config: Shared(value: baseline))
    let store = TestStore(initialState: state) { SyncReviewFeature() }
    let parent = WorkspaceListFeature.DuplicationOptionID.includeWorkspace(workspace.id)
    let child = WorkspaceListFeature.DuplicationOptionID.app(assignment.bundleIdentifier, in: workspace.id)
    let layout = WorkspaceListFeature.DuplicationOptionID.layout(workspace.id)
    #expect(state.groups.flatMap(\.items).count(where: { $0.id == child }) == 1)
    store.exhaustivity = .off
    await store.send(.itemToggled(child, false))
    await store.send(.itemToggled(parent, false))
    await store.send(.itemToggled(child, true))
    #expect(store.state.excluded.isSuperset(of: [layout, child, parent]))
    #expect(store.state.canApply)
    await store.send(.itemToggled(parent, true))
    #expect(store.state.excluded == [child])
    await store.send(.applyTapped)
    await store.receive {
      if case .delegate(.apply(suppressFuture: false)) = $0 {
        true
      } else {
        false
      }
    }
    #expect(store.state.alert == nil)
  }

  @Test
  func `copy confirmation freezes selected changes and persists suppression only on commit`() async {
    let added = AppAssignment(bundleIdentifier: "app.added", name: "Added")
    let removed = AppAssignment(bundleIdentifier: "app.removed", name: "Removed")
    let source = Workspace(name: "Source", apps: [added])
    let target = Workspace(name: "Target", apps: [removed])
    let profile = Profile(name: "Main", workspaces: [source, target])
    let baseline = AppConfig(profiles: [profile])
    let state = WorkspaceDetailFeature.State(workspaceId: target.id)
    state.$config = Shared(value: baseline)
    let committed = LockIsolated<[AppConfig]>([])
    let store = TestStore(initialState: state) { WorkspaceDetailFeature() } withDependencies: {
      $0.configPersistence.captureRevision = { expected in
        #expect(expected == baseline)
        return nil
      }
      $0.configPersistence.commit = { config, expected, _, updated, reserve in
        #expect(expected == baseline)
        #expect(reserve())
        committed.withValue { $0.append(updated) }
        config.withLock { $0 = updated }
      }
    }
    store.exhaustivity = .off
    await store.send(.copyFromTapped(profile: profile.id, workspace: source.id))
    let addedID = WorkspaceListFeature.DuplicationOptionID.app(added.bundleIdentifier, in: target.id)
    await store.send(.syncReview(.presented(.applyTapped)))
    #expect(store.state.syncReview?.alert != nil)
    await store.send(.syncReview(.presented(.itemToggled(addedID, false))))
    #expect(store.state.syncReview?.selected.contains(addedID) == true)
    await store.send(.syncReview(.presented(.suppressionChanged(true))))
    await store.send(.syncReview(.presented(.alert(.dismiss))))
    #expect(store.state.config == baseline)
    #expect(store.state.syncReview?.suppressFuture == false)
    await store.send(.syncReview(.presented(.applyTapped)))
    await store.send(.syncReview(.presented(.suppressionChanged(true))))
    await store.send(.syncReview(.presented(.alert(.presented(.confirm)))))
    await store.receive(\.persistenceFinished)
    await store.finish()
    #expect(store.state.syncReview == nil)
    #expect(committed.value.count == 1)
    #expect(committed.value.first?.workspace(id: target.id)?.apps == [added])
    #expect(committed.value.first?.settings.confirmations[.copyWorkspace] == false)
    #expect(committed.value.first?.settings.confirmations[.copyProfile] == true)
  }

  @Test
  func `same name profile copy applies only checked items to the reviewed destination`() async throws {
    let target = Workspace(name: "Work")
    let source = Workspace(name: "Work", apps: [AppAssignment(bundleIdentifier: "app.test", name: "Test")])
    let other = Workspace(name: "Other")
    let origin = Profile(name: "Source", workspaces: [source, other])
    let destination = Profile(name: "Destination", workspaces: [target])
    let baseline = AppConfig(profiles: [origin, destination])
    let state = ProfileDetailFeature.State(profileId: destination.id)
    state.$config = Shared(value: baseline)
    let store = TestStore(initialState: state) { ProfileDetailFeature() } withDependencies: {
      $0.configPersistence.captureRevision = { _ in nil }
      $0.configPersistence.commit = { config, _, _, updated, _ in config.withLock { $0 = updated } }
    }
    store.exhaustivity = .off
    await store.send(.copyFromTapped(origin.id))
    let review = try #require(store.state.syncReview)
    #expect(review.groups.map(\.id) == [target.id.uuidString])
    let row = try #require(review.groups.first?.items.first)
    await store.send(.syncReview(.presented(.itemToggled(row.id, false))))
    #expect(store.state.syncReview?.canApply == false)
    await store.send(.syncReview(.presented(.applyTapped)))
    #expect(store.state.syncReview != nil)
    await store.send(.syncReview(.presented(.itemToggled(row.id, true))))
    await store.send(.syncReview(.presented(.applyTapped)))
    await store.receive(\.persistenceFinished)
    await store.finish()
    #expect(store.state.syncReview == nil)
    #expect(store.state.config.workspace(id: target.id)?.apps == source.apps)
  }

  @Test
  func `workspace shortcut deep link and live preview work before the editor appears`() async {
    let workspace = Workspace(name: "Work")
    let window = WindowKey(pid: 101, windowID: 121, bundleId: "app.test")
    var state = AppFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Default", workspaces: [workspace])] }
    state.settings.searchText = "focus"
    state.activation.tilingTrees[workspace.id] = .leaf(window)
    state.activation.fullscreenZoomed[workspace.id] = [window]
    state.activation.activeWorkspacesByDisplay["Main"] = workspace.id
    let store = TestStore(initialState: state) { AppFeature() }
    store.exhaustivity = .off
    await store.send(.workspaceList(.sidebarSelected(.workspace(workspace.id))))
    #expect(store.state.workspaceList.detail?.layout.liveTree == .leaf(window))
    #expect(store.state.workspaceList.detail?.layout.liveZoomed == [window])
    #expect(store.state.workspaceList.detail?.layout.isActive == true)
    await store.send(.workspaceList(.detail(.openWorkspaceKeysTapped)))
    await store.receive(\.settings.sectionRequested)
    #expect(store.state.selectedTab == .settings)
    #expect(store.state.settings.pane == .workspaceKeys)
    #expect(store.state.settings.searchText.isEmpty)
  }
}
