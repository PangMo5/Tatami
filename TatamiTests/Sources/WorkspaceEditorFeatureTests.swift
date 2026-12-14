// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct WorkspaceEditorFeatureTests {
  @Test
  func `live geometry ignores discovery and titles while labels follow the current window`() throws {
    let app = AppAssignment(bundleIdentifier: "app.docs", name: "Docs")
    let workspace = Workspace(name: "Work", apps: [app])
    let key = WindowKey(pid: 7, windowID: 14, bundleId: app.bundleIdentifier)
    let other = WindowKey(pid: 7, windowID: 15, bundleId: app.bundleIdentifier)
    var state = WorkspaceLayoutFeature.State(workspaceId: workspace.id)
    state.$config = Shared(value: AppConfig(profiles: [Profile(name: "Main", workspaces: [workspace])]))
    state.isActive = true
    state.liveTree = .leaf(key)
    state.windowKeys = [key]
    let initial = try #require(state.preview)
    let title = initial.label(for: key.bundleId, liveKey: key, slot: nil)
    #expect(title.text(in: state.windowTitles) == "Docs")
    state.windowKeys.insert(other)
    state.windowTitles = [key: "Current", other: "Other"]
    state.liveRestorationBindings = [SlotID(bundleId: key.bundleId, occurrence: 0): other]
    #expect(state.preview == initial)
    #expect(title.text(in: state.windowTitles) == "Current")
    state.liveTree = .leaf(other)
    #expect(state.preview != initial)
  }

  @Test
  func `preview title resolution shares the retained slot and the scratchpad placement`() throws {
    let app = AppAssignment(bundleIdentifier: "app.notes", name: "Notes")
    let workspace = Workspace(name: "Scratch", kind: .scratchpad, borrowEdge: .left, borrowFraction: 0.35, apps: [app])
    let profile = Profile(name: "Main", workspaces: [workspace])
    let current = WindowKey(pid: 7, windowID: 14, bundleId: app.bundleIdentifier)
    let slot = SlotID(bundleId: app.bundleIdentifier, occurrence: 1)
    var state = WorkspaceLayoutFeature.State(workspaceId: workspace.id)
    state.$config = Shared(value: AppConfig(profiles: [profile]))
    state.windowKeys = [current]
    state.presentBundleIds = [current.bundleId]
    state.windowTitles = [current: "Outline"]
    state.liveRestorationBindings = [slot: current]
    state.layoutSnapshot = LayoutSnapshot(tree: .leaf(slot))
    let preview = try #require(state.preview)
    #expect(preview.layout == state.resolved)
    #expect(preview.scratchpadEdge == .left)
    #expect(preview.fraction == 0.35)
    #expect(preview.label(for: current.bundleId, liveKey: nil, slot: slot).text(in: state.windowTitles) == "Outline")
    #expect(preview.label(for: current.bundleId, liveKey: nil, slot: nil).text(in: state.windowTitles) == "Notes")
  }

  @Test
  func `a late preview load cannot replace another workspace or overwrite a newer local edit`() async {
    let workspace = Workspace(name: "Current")
    var state = WorkspaceLayoutFeature.State(workspaceId: workspace.id)
    let current = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "app.current", occurrence: 0)))
    let stale = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "app.previous", occurrence: 0)))
    state.layoutSnapshot = current
    let store = TestStore(initialState: state) { WorkspaceLayoutFeature() }
    await store.send(.layoutSnapshotLoaded(workspaceID: UUID(), previous: current, snapshot: stale))
    await store.send(.layoutSnapshotLoaded(workspaceID: workspace.id, previous: nil, snapshot: stale)) {
      $0.snapshotLoadedFor = workspace.id
    }
    #expect(store.state.layoutSnapshot == current)
  }

  @Test
  func `chain editing keeps configuration unchanged until a validated save`() async throws {
    let a = Workspace(name: "A")
    let b = Workspace(name: "B")
    let c = Workspace(name: "C")
    let d = Workspace(name: "D")
    let e = Workspace(name: "E")
    let scratch = Workspace(name: "Scratch", kind: .scratchpad)
    let other = WorkspaceChain(name: "Other", workspaceIDs: [d.id, e.id])
    let profile = Profile(name: "Work", workspaceChains: [other], workspaces: [a, b, c, d, e, scratch])
    let state = ProfileDetailFeature.State(profileId: profile.id)
    state.$config = Shared(value: AppConfig(profiles: [profile]))
    let store = TestStore(initialState: state) { ProfileDetailFeature() } withDependencies: {
      $0.uuid = .incrementing
    }
    store.exhaustivity = .off

    await store.send(.workspaceChainTapped(nil))
    #expect(store.state.chainEditor?.candidateWorkspaces.map(\.id) == [a.id, b.id, c.id])
    await store.send(.chainEditor(.presented(.workspaceAdded(scratch.id))))
    await store.send(.chainEditor(.presented(.workspaceAdded(d.id))))
    await store.send(.chainEditor(.presented(.workspaceAdded(a.id))))
    await store.send(.chainEditor(.presented(.workspaceAdded(a.id))))
    await store.send(.chainEditor(.presented(.saveTapped)))
    #expect(store.state.chainEditor?.draft.workspaceIDs == [a.id])
    #expect(store.state.chainEditor?.validation.blockingMessage != nil)

    await store.send(.chainEditor(.presented(.workspaceAdded(b.id))))
    await store.send(.chainEditor(.presented(.workspaceAdded(c.id))))
    await store.send(.chainEditor(.presented(.dynamicChanged(a.id, true))))
    await store.send(.chainEditor(.presented(.dynamicChanged(c.id, true))))
    let entries = try #require(store.state.chainEditor?.selectedEntries)
    try #require(entries.count == 3)
    await store.send(.chainEditor(.presented(.dropped(entries[0].id, onto: entries[2].id))))
    await store.send(.chainEditor(.presented(.move(entries[1].id, by: 1))))
    await store.send(.chainEditor(.presented(.nameChanged("  Studio  "))))
    #expect(store.state.chainEditor?.draft.workspaceIDs == [c.id, b.id, a.id])
    #expect(store.state.chainEditor?.draft.dynamicWorkspaceIDs == [c.id, a.id])
    #expect(store.state.profile?.workspaceChains == [other])

    await store.send(.chainEditor(.presented(.saveTapped)))
    await store.receive(\.delegate)
    #expect(store.state.chainEditor == nil)
    #expect(store.state.profile?.workspaceChains.last?.name == "Studio")
    #expect(store.state.profile?.workspaceChains.last?.workspaceIDs == [c.id, b.id, a.id])
    #expect(store.state.profile?.workspaceChains.last?.dynamicWorkspaceIDs == [c.id, a.id])
  }

  @Test
  func `chain editor identifies duplicate occurrences and rejects an externally replaced original`() async throws {
    let a = Workspace(name: "A")
    let b = Workspace(name: "B")
    let chain = WorkspaceChain(name: "Original", workspaceIDs: [a.id, b.id, a.id])
    let profile = Profile(name: "Work", workspaceChains: [chain], workspaces: [a, b])
    let state = ProfileDetailFeature.State(profileId: profile.id)
    let config = Shared(value: AppConfig(profiles: [profile]))
    state.$config = config
    let store = TestStore(initialState: state) { ProfileDetailFeature() }
    store.exhaustivity = .off
    await store.send(.workspaceChainTapped(chain))
    let duplicate = try #require(store.state.chainEditor?.selectedEntries.last)
    #expect(duplicate.id.occurrence == 1)
    #expect(store.state.chainEditor?.validation.blockingMessage != nil)
    await store.send(.chainEditor(.presented(.workspaceRemoved(duplicate.id))))
    #expect(store.state.chainEditor?.draft.workspaceIDs == [a.id, b.id])
    #expect(store.state.chainEditor?.validation.blockingMessage == nil)
    config.withLock { $0.profiles[0].workspaceChains[0].name = "External" }
    await store.send(.chainEditor(.presented(.saveTapped)))
    #expect(store.state.chainEditor?.validation.blockingMessage != nil)
    #expect(store.state.profile?.workspaceChains.first?.name == "External")
  }

  @Test
  func `profile activation controls change one rule at a time and preserve the all any rule`() async {
    let display = DisplayName(uuid: "display-id", name: "External")
    let profile = Profile(name: "Work")
    var state = ProfileDetailFeature.State(profileId: profile.id)
    state.$config = Shared(value: AppConfig(profiles: [profile]))
    state.availableDisplays = [display, DisplayName("Laptop")]
    let store = TestStore(initialState: state) { ProfileDetailFeature() }
    store.exhaustivity = .off

    await store.send(.autoActivationEdited(.enabled(true)))
    await store.send(.autoActivationEdited(.countMode(.atLeast)))
    #expect(store.state.profile?.autoActivation?.displayCount == .atLeast(2))
    await store.send(.autoActivationEdited(.requirement(display, .required)))
    await store.send(.autoActivationEdited(.count(3)))
    await store.send(.autoActivationEdited(.requirement(display, .excluded)))
    #expect(store.state.profile?.autoActivation?.displayCount == .atLeast(3))
    #expect(store.state.profile?.autoActivation?.whenConnected == nil)
    #expect(store.state.profile?.autoActivation?.whenDisconnected == [display])
    await store.send(.autoActivationEdited(.requirement(display, .any)))
    await store.send(.autoActivationEdited(.countMode(.any)))
    #expect(store.state.profile?.autoActivation == ProfileActivation())
    await store.send(.autoActivationEdited(.enabled(false)))
    #expect(store.state.profile?.autoActivation == nil)
  }

  @Test
  func `workspace stack move requires confirmation and commits the selected apps atomically`() async throws {
    let a = AppAssignment(bundleIdentifier: "app.a", name: "A")
    let b = AppAssignment(bundleIdentifier: "app.b", name: "B", layout: .floating)
    let source = StackGroup(name: "Source", bundleIdentifiers: [b.bundleIdentifier])
    let workspace = Workspace(name: "Work", apps: [a, b], stackGroups: [source])
    let profile = Profile(name: "Main", workspaces: [workspace])
    let state = WorkspaceDetailFeature.State(workspaceId: workspace.id)
    state.$config = Shared(value: AppConfig(profiles: [profile]))
    let store = TestStore(initialState: state) { WorkspaceDetailFeature() } withDependencies: {
      $0.uuid = .incrementing
    }
    store.exhaustivity = .off
    await store.send(.stackGroupTapped(nil))
    await store.send(.stackGroupEditor(.presented(.nameChanged("  Review  "))))
    await store.send(.stackGroupEditor(.presented(.appTapped(a.bundleIdentifier))))
    await store.send(.stackGroupEditor(.presented(.appTapped(b.bundleIdentifier))))
    #expect(store.state.stackGroupEditor?.selected == [a.bundleIdentifier])
    let move = try #require(store.state.stackGroupEditor?.occupied.first)
    await store.send(.stackGroupEditor(.presented(.moveTapped(move))))
    #expect(store.state.stackGroupEditor?.alert != nil)
    await store.send(.stackGroupEditor(.presented(.alert(.presented(.confirmMove(move))))))
    #expect(store.state.stackGroupEditor?.containsNonTiledApps == true)
    #expect(store.state.workspace?.stackGroups == workspace.stackGroups)

    await store.send(.stackGroupEditor(.presented(.saveTapped)))
    await store.receive(\.stackGroupsApplied)
    #expect(store.state.stackGroupEditor == nil)
    #expect(store.state.workspace?.stackGroups.count == 1)
    #expect(store.state.workspace?.stackGroups.first?.name == "Review")
    #expect(store.state.workspace?.stackGroups.first?.bundleIdentifiers == ["app.a", "app.b"])
  }

  @Test
  func `custom stack names supersede generation and stale results cannot override the draft`() async throws {
    let app = SharedApp(bundleIdentifier: "app.mail", name: "Mail")
    let state = SharedAppsFeature.State()
    state.$config = Shared(value: AppConfig(sharedApps: [app]))
    let locale = Locale(identifier: "en")
    let gate = AsyncStream<Void>.makeStream()
    let store = TestStore(initialState: state) { SharedAppsFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.workspaceSuggestion.suggestStackName = { request in
        for await _ in gate.stream { break }
        return StackGroupNameSuggestion(request: request, name: "Planning")
      }
    }
    store.exhaustivity = .off
    await store.send(.stackGroupTapped(nil))
    await store.send(.stackGroupEditor(.presented(.localeChanged(locale))))
    await store.send(.stackGroupEditor(.presented(.appTapped(app.bundleIdentifier))))
    let request = try #require(store.state.stackGroupEditor?.inFlight)
    #expect(store.state.stackGroupEditor?.canSave == false)
    await store.send(.stackGroupEditor(.presented(.nameChanged("Inbox"))))
    gate.continuation.finish()
    let delayed = StackGroupNameSuggestion(request: request, name: "Planning")
    await store.send(.stackGroupEditor(.presented(.nameResolved(request, delayed))))
    #expect(store.state.stackGroupEditor?.hasSuggestion == false)
    #expect(store.state.stackGroupEditor?.canSave == true)
    await store.send(.stackGroupEditor(.presented(.saveTapped)))
    await store.receive(\.stackGroupsApplied)
    #expect(store.state.config.sharedStackGroups.first?.name == "Inbox")
    #expect(store.state.stackGroupEditor == nil)
  }

  @Test
  func `a shared stack edited elsewhere cannot be overwritten or removed by a stale draft`() async {
    let app = SharedApp(bundleIdentifier: "app.mail", name: "Mail")
    let group = StackGroup(name: "Original", bundleIdentifiers: [app.bundleIdentifier])
    let state = SharedAppsFeature.State()
    let config = Shared(value: AppConfig(sharedApps: [app], sharedStackGroups: [group]))
    state.$config = config
    let store = TestStore(initialState: state) { SharedAppsFeature() }
    store.exhaustivity = .off
    await store.send(.stackGroupTapped(group.id))
    await store.send(.stackGroupEditor(.presented(.nameChanged("Draft"))))
    config.withLock { $0.sharedStackGroups[0].name = "External" }
    await store.send(.stackGroupEditor(.presented(.saveTapped)))
    #expect(store.state.stackGroupEditor?.alert != nil)
    #expect(store.state.config.sharedStackGroups.first?.name == "External")
    await store.send(.stackGroupEditor(.presented(.alert(.dismiss))))
    await store.send(.stackGroupEditor(.presented(.removeTapped)))
    await store.send(.stackGroupEditor(.presented(.removal(.presented(.confirm)))))
    #expect(store.state.config.sharedStackGroups.first?.name == "External")
    await store.send(.stackGroupEditor(.presented(.alert(.presented(.reviewChanges)))))
    #expect(store.state.stackGroupEditor?.name == "External")
  }
}
