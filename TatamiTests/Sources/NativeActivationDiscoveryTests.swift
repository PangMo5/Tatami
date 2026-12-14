// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct NativeActivationDiscoveryTests {
  @Test(arguments: [false, true])
  func `warm preparation reconciles only a different display returning home without another notification`(
    returnsHome: Bool
  ) async {
    let left = DesktopSpacesTests.left
    let right = DesktopSpacesTests.right
    let resident = WindowKey(pid: 1, windowID: 101, bundleId: "app.resident")
    let added = WindowKey(pid: 2, windowID: 202, bundleId: "app.new")
    let target = Workspace(name: "Target", displayHint: right)
    let previous = Workspace(name: "Previous", displayHint: right)
    let other = Workspace(name: "Left", displayHint: left, apps: [
      AppAssignment(bundleIdentifier: added.bundleId, name: "New")
    ])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Main", workspaces: [other, previous, target])] }
    state.connectedDisplays = [left, right]
    state.activeWorkspacesByDisplay = [left: other.id, right: previous.id]
    state.tilingTrees[other.id] = .leaf(resident)
    state.desktops.observe(DesktopSpacesTests.spaces(), displays: state.connectedDisplays)
    if returnsHome {
      state.desktops.observe(DesktopSpacesTests.spaces(left: 3), displays: state.connectedDisplays)
      state.windowServerHiddenWindows = [resident]
    }
    let scanned = LockIsolated<Set<String>>([])
    let activated = LockIsolated<[Workspace.ID]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.all = { [left, right] }
      $0.displays.current = { right }
      $0.sls.desktopSpaces = { DesktopSpacesTests.spaces() }
      $0.managedDesktop.prepare = { request in
        #expect(request.display == right)
        return .prepared(DesktopSpacesTests.spaces(), requiresReconciliation: false)
      }
      $0.workspaceManager.activate = { request in activated.withValue { $0.append(request.workspace.id) } }
      $0.windowSnapshot.discoverKeysAsync = { bundles, _ in
        #expect(activated.value == [target.id])
        scanned.withValue { $0.formUnion(bundles) }
        return .value([resident, added].filter { bundles.contains($0.bundleId) })
      }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.activate(workspaceId: target.id, setFocus: true, interactionDisplay: right))
    await store.receive(\.activationTailFinished)
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(activated.value == [target.id])
    #expect(scanned.value == (returnsHome ? [resident.bundleId, added.bundleId] : []))
    #expect(Set(store.state.tilingTrees[other.id]?.windows ?? []) == (returnsHome ? [resident, added] : [resident]))
    #expect(store.state.activeWorkspacesByDisplay == [left: other.id, right: target.id])
    #expect(store.state.windowServerHiddenWindows.isEmpty)
    #expect(store.state.pendingWindowSyncBundleIds.isEmpty)
  }

  @Test
  func `native verification keeps a surviving home and only adopts an authoritative replacement`() {
    let request = ManagedDesktopPreparation(
      id: UUID(),
      display: DesktopSpacesTests.left,
      home: 1,
      bundleIDs: ["app.editor"],
      requestedAtUptime: 1,
    )
    var snapshot = DesktopSpacesTests.spaces(left: 3)
    #expect(ManagedDesktopNavigator.validatedRequest(request, in: snapshot) == request)
    snapshot.displays[0].userDesktops.remove(1)
    #expect(ManagedDesktopNavigator.validatedRequest(request, in: snapshot)?.home == 3)
    snapshot.displays[0].currentSpace = 9
    snapshot.displays[0].isUserDesktop = false
    #expect(ManagedDesktopNavigator.validatedRequest(request, in: snapshot)?.home == 3)
    snapshot.displays[0].userDesktops = []
    #expect(ManagedDesktopNavigator.validatedRequest(request, in: snapshot) == nil)
    snapshot.displays.removeFirst()
    #expect(ManagedDesktopNavigator.validatedRequest(request, in: snapshot) == nil)
  }

  @Test(arguments: [false, true], [false, true])
  func `native fullscreen exit rediscovers both workspace and shared apps after reveal`(
    editorIsShared: Bool,
    navigatorChangedFullscreen: Bool,
  ) async {
    let display = DesktopSpacesTests.left
    let editor = WindowKey(pid: 7, windowID: 701, bundleId: "app.editor")
    let docs = WindowKey(pid: 8, windowID: 801, bundleId: "app.docs")
    let local = editorIsShared ? docs : editor
    let shared = editorIsShared ? editor : docs
    let target = Workspace(name: "Write", apps: [AppAssignment(bundleIdentifier: local.bundleId, name: "Local")])
    let review = Workspace(name: "Review")
    let profile = Profile(name: "Main", workspaces: [review, target])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [profile]
      $0.sharedApps = [SharedApp(bundleIdentifier: shared.bundleId, name: "Shared")]
    }
    state.connectedDisplays = [display]
    state.activeWorkspacesByDisplay = [display: review.id]
    var initial = DesktopSpacesTests.spaces()
    initial.displays[0].fullscreenWindows = [.init(spaceID: 9, windowID: editor.windowID, pid: editor.pid)]
    state.desktops.observe(initial, displays: [display])
    let events = LockIsolated<[String]>([])
    let dirty = LockIsolated<Set<String>>([])
    let applications = LockIsolated<[FrameApplication]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.current = { display }
      $0.displays.all = { [display] }
      $0.sls.desktopSpaces = {
        events.withValue { $0.append("spaces") }
        return DesktopSpacesTests.spaces()
      }
      $0.managedDesktop.prepare = { request in
        #expect(request.bundleIDs == [editor.bundleId, docs.bundleId])
        events.withValue { $0.append("prepare") }
        // Fullscreen may already have finished exiting as verification starts.
        return .prepared(DesktopSpacesTests.spaces(), requiresReconciliation: navigatorChangedFullscreen)
      }
      $0.windowSnapshot.invalidateBundle = { _ in Issue.record("Native changes must preserve nonempty timeout evidence") }
      $0.windowSnapshot.markBundleDirty = { bundle in _ = dirty.withValue { $0.insert(bundle) } }
      $0.workspaceManager.activate = { _ in events.withValue { $0.append("reveal") } }
      // The stale cache includes a genuine pre-return empty result for Editor.
      $0.windowSnapshot.cachedKeysOnlyAsync = { _, _ in .hit([docs]) }
      $0.windowSnapshot.cachedKeysAsync = { _, _ in .value([docs]) }
      $0.windowSnapshot.discoverKeysAsync = { bundles, _ in
        events.withValue { $0.append("discover") }
        return .value(bundles.compactMap { bundle in [editor, docs].first { $0.bundleId == bundle } })
      }
      $0.windowTiler.apply = { application in applications.withValue { $0.append(application) } }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.activate(workspaceId: target.id, setFocus: true, interactionDisplay: display))
    await store.receive(\.activationTailFinished)
    await store.finish()
    #expect(events.value.prefix(3) == ["prepare", "reveal", "discover"])
    #expect(dirty.value == [editor.bundleId, docs.bundleId])
    #expect(Set(store.state.tilingTrees[target.id]?.windows ?? []) == [editor, docs])
    #expect(applications.value.first?.windowFrames.count == 2)
  }

  @Test(arguments: [false, true])
  func `missing or cancelled Desktop verification never releases a stale activation`(cancelled: Bool) async {
    let display = DesktopSpacesTests.left
    let workspace = Workspace(name: "Write")
    let profile = Profile(name: "Main", workspaces: [workspace])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [profile] }
    state.connectedDisplays = [display]
    state.desktops.observe(DesktopSpacesTests.spaces(), displays: [display])
    let id = UUID()
    state.pendingManagedDesktopActivation = .init(
      id: id,
      workspace: workspace,
      profileID: profile.id,
      display: display,
      setFocus: true,
      interactionDisplay: display,
      followsCursor: false,
      continuesCLIActivation: false,
      cliRequestID: nil,
      requestedAtUptime: 1,
      isPreparing: true,
    )
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.workspaceManager.activate = { _ in Issue.record("Unexpected activation") }
      $0.windowSnapshot.invalidateBundle = { _ in Issue.record("Unexpected invalidation") }
      $0.sls.desktopSpaces = { DesktopSpacesTests.spaces() }
    }
    store.exhaustivity = .off
    await store.send(.managedDesktopPrepared(
      id: id,
      spaces: cancelled ? DesktopSpacesTests.spaces() : nil,
      error: nil,
      cancelled: cancelled,
    ))
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(store.state.pendingManagedDesktopActivation == nil)
    #expect(!store.state.isActivating)
  }
}
