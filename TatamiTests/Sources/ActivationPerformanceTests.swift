// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Testing
@testable import TatamiKit

struct ActivationPerformanceTests {
  @Test
  func `window census is limited to display scoping and eligible auto open decisions`() async {
    let display = DisplayName("Monitor")
    var request = ActivationRequest(
      workspace: Workspace(name: "Work"),
      sharedApps: [],
      targetDisplay: display,
    )
    let reads = LockIsolated<[CGWindowListOption]>([])
    let read: @Sendable (CGWindowListOption) async -> [WindowServerWindow]? = { options in
      reads.withValue { $0.append(options) }
      return []
    }

    _ = await request.windowEvidence(multipleDisplays: false, read: read)
    #expect(reads.value.isEmpty)
    _ = await request.windowEvidence(multipleDisplays: true, read: read)
    #expect(reads.value == [[.optionOnScreenOnly, .excludeDesktopElements]])
    request.sharedApps = [SharedApp(bundleIdentifier: "app.shared", name: "Shared", autoOpen: true)]
    _ = await request.windowEvidence(multipleDisplays: false, read: read)
    #expect(reads.value.count == 2)
    request.setFocus = false
    _ = await request.windowEvidence(multipleDisplays: false, read: read)
    #expect(reads.value.count == 2)
    request.setFocus = true
    request.sharedApps = []
    request.workspace.apps = [AppAssignment(bundleIdentifier: "app.editor", name: "Editor", autoOpen: true)]
    _ = await request.windowEvidence(multipleDisplays: false, read: read)
    #expect(reads.value.count == 3)
    #expect(await request.windowEvidence(multipleDisplays: false, read: { _ in nil }) == nil)
  }

  @Test
  func `Borrow resolves visible and reusable hidden windows from one census with exact owners`() async throws {
    let hidden = WindowKey(pid: 20, windowID: 11, bundleId: "app.notes")
    let stale = WindowKey(pid: 20, windowID: 12, bundleId: "app.notes")
    let request = ActivationRequest(
      workspace: Workspace(name: "Work"),
      sharedApps: [],
      targetDisplay: DisplayName("Monitor"),
      setFocus: false,
      borrowedApps: [AppAssignment(bundleIdentifier: hidden.bundleId, name: "Notes", autoOpen: true)],
      knownWindows: [hidden, stale],
    )
    let reads = LockIsolated<[CGWindowListOption]>([])
    let evidence = await request.windowEvidence(multipleDisplays: true) { options in
      reads.withValue { $0.append(options) }
      return [
        WindowServerWindow(id: 10, surface: .init(ownerPID: 10, layer: 0, frame: .zero), title: nil),
        WindowServerWindow(id: 11, surface: .init(ownerPID: 20, layer: 0, frame: .zero), title: nil, isOnScreen: false),
        WindowServerWindow(id: 12, surface: .init(ownerPID: 30, layer: 0, frame: .zero), title: nil, isOnScreen: false),
      ]
    }
    let windows = try #require(evidence)
    #expect(reads.value == [[.optionAll, .excludeDesktopElements]])
    #expect(windows.onScreen.map(\.id) == [10])
    #expect(windows.existingKnownWindows == [hidden])
  }

  @Test
  @MainActor
  func `an unavailable Borrow census retains the old layout and does not focus an unverified window`() async {
    let display = DisplayName("Monitor")
    let hostKey = WindowKey(pid: 10, windowID: 100, bundleId: "app.editor")
    let key = WindowKey(pid: 20, windowID: 200, bundleId: "app.notes")
    let host = Workspace(name: "Host")
    let target = Workspace(name: "Notes", apps: [AppAssignment(bundleIdentifier: key.bundleId, name: "Notes")])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Default", workspaces: [host, target])] }
    state.connectedDisplays = [display]
    state.activeWorkspacesByDisplay = [display: host.id]
    state.tilingTrees = [host.id: .leaf(hostKey), target.id: .leaf(key)]
    let scans = LockIsolated(0)
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.displays.current = { display }
      $0.windowSnapshot.cachedKeysOnlyAsync = { _, _ in .hit([key]) }
      $0.windowSnapshot.existingWindowKeysAsync = { _ in .value(nil) }
      $0.windowSnapshot.discoverKeys = { _, _ in
        scans.withValue { $0 += 1 }
        return [key]
      }
      $0.focusManager.focusWindow = { _ in Issue.record("An unverified Borrow must not focus a cached window") }
    }
    store.exhaustivity = .off
    await store.send(.borrow(workspaceId: target.id, edge: .right))
    await store.receive {
      if case .borrowWindowVerificationUnavailable = $0 {
        true
      } else {
        false
      }
    }
    #expect(store.state.tilingTrees[target.id] == .leaf(key))
    #expect(store.state.borrowHydrationsByDisplay.isEmpty)
    #expect(store.state.pendingBorrowCompletionByDisplay.isEmpty)
    #expect(store.state.presentationConvergenceWindows.contains(key))
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(scans.value == 1)
    #expect(store.state.pendingAppClaims.isEmpty)
    #expect(store.state.tilingTrees[target.id] == .leaf(key))
  }

  @Test
  @MainActor
  func `a stale census failure cannot retire a later Borrow`() async {
    let display = DisplayName("Monitor")
    let host = Workspace(name: "Host")
    let target = Workspace(name: "Notes")
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Default", workspaces: [host, target])] }
    state.connectedDisplays = [display]
    state.activeWorkspacesByDisplay = [display: host.id]
    state.compositionsByDisplay[display] = Composition(
      host: host.id,
      borrowed: [BorrowedSlot(workspace: target.id, edge: .right, fraction: 0.4)],
    )
    state.borrowGenerationByDisplay[display] = 2
    state.pendingAppClaims.insert(target.id)
    state.borrowHydrationsByDisplay[display] = .init(workspaceId: target.id, generation: 2)
    state.pendingBorrowCompletionByDisplay[display] = .init(workspaceId: target.id, generation: 2)
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() }
    await store.send(.borrowWindowVerificationUnavailable(
      display: display,
      workspaceId: target.id,
      generation: 1,
      restoredLayout: nil,
    ))
    await store.finish()
  }

  @Test
  @MainActor
  func `warm activation reads one ordered cache snapshot and one work area before tiling`() async {
    let display = DisplayName("Monitor")
    let first = WindowKey(pid: 10, windowID: 300, bundleId: "app.editor")
    let second = WindowKey(pid: 20, windowID: 200, bundleId: "app.notes")
    let keys = [first, second]
    let workspace = Workspace(name: "Work", apps: keys.map {
      AppAssignment(bundleIdentifier: $0.bundleId, name: $0.bundleId)
    })
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.settings.layout.gapOuter = 10
      $0.settings.layout.gapInner = 0
    }
    state.connectedDisplays = [display]
    let area = CGRect(x: 10, y: 20, width: 1_200, height: 700)
    let cacheReads = LockIsolated<[[String]]>([])
    let areaReads = LockIsolated(0)
    let boundsReads = LockIsolated(0)
    let applications = LockIsolated<[FrameApplication]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.current = { display }
      $0.displays.all = { [display] }
      $0.displays.workArea = { _ in
        MainActor.preconditionIsolated()
        areaReads.withValue { $0 += 1 }
        return area
      }
      $0.displays.bounds = { _ in
        boundsReads.withValue { $0 += 1 }
        return area
      }
      $0.windowSnapshot.cachedKeysOnlyAsync = { bundleIDs, resizable in
        #expect(resizable)
        cacheReads.withValue { $0.append(bundleIDs) }
        return .hit(keys.filter { bundleIDs.contains($0.bundleId) })
      }
      $0.windowSnapshot.cachedKeysAsync = { _, _ in
        Issue.record("A warm workspace should not start per-bundle discovery")
        return .value([])
      }
      $0.windowTiler.apply = { request in
        #expect(areaReads.value == 1)
        #expect(boundsReads.value == 0)
        applications.withValue { $0.append(request) }
      }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.activate(workspaceId: workspace.id, setFocus: true))
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(cacheReads.value == [keys.map(\.bundleId)])
    #expect(applications.value.count == 1)
    #expect(applications.value.first?.windowFrames.values.reduce(CGRect.null) { $0.union($1) } == area.insetBy(dx: 10, dy: 10))
    #expect(store.state.tilingTrees[workspace.id]?.windows == keys)
  }
}
