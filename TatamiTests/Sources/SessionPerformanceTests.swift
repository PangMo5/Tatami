// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct SessionPerformanceTests {
  @Test(arguments: [LayoutMode.floating, .unmanaged])
  func `moving a nontiled member never rewrites sibling frames`(layout: LayoutMode) async {
    let tile = WindowKey(pid: 1, windowID: 10, bundleId: "app.tile")
    let other = WindowKey(pid: 2, windowID: 20, bundleId: "app.notes")
    let workspace = Workspace(name: "Work", apps: [
      AppAssignment(bundleIdentifier: tile.bundleId, name: "Tile"),
      AppAssignment(bundleIdentifier: other.bundleId, name: "Notes", layout: layout),
    ])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Default", workspaces: [workspace])] }
    state.activeWorkspacesByDisplay["Main"] = workspace.id
    state.tilingTrees[workspace.id] = .leaf(tile)
    let frame = CGRect(x: 50, y: 75, width: 500, height: 300)
    let markerUpdates = LockIsolated<[CGWindowID?]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.dragPreview.hide = { }
      $0.marker.windowPresentationChanged = { id in markerUpdates.withValue { $0.append(id) } }
      $0.windowTiler.apply = { _ in Issue.record("A drag outside the BSP tree must not start a writer") }
    }
    store.exhaustivity = .off
    await store.send(.windowChanged(.windowMoved(key: other, frame: frame)))
    await store.send(.windowChanged(.windowDragEnded(
      trackedWindowID: other.windowID,
      key: other,
      frame: frame,
      pointerMoved: true,
      pointerLocation: frame.origin,
    )))
    await store.finish()
    #expect(store.state.drag == .idle)
    #expect(store.state.layoutWriteGeneration == 0)
    #expect(store.state.tilingTrees[workspace.id] == .leaf(tile))
    #expect(markerUpdates.value == [other.windowID])
  }

  @Test
  func `PID candidates never resurrect a terminated app or evict a relaunched owner`() {
    var reports = ReportedApplicationPIDs()
    let revision = reports.terminationRevision
    reports.record([1: "editor", 2: "editor", 3: "chat"], revision: revision)
    reports.remove(pid: 1, bundleID: "editor")
    reports.record([1: "editor"], revision: revision)
    #expect(reports.candidates(for: "editor") == [2])
    reports.record([1: "browser"], revision: reports.terminationRevision)
    reports.remove(pid: 1, bundleID: "editor")
    reports.remove(pid: 0, bundleID: "editor")
    #expect(reports.candidates(for: "editor").isEmpty)
    #expect(reports.candidates(for: "browser") == [1])
    #expect(reports.candidates(for: "chat") == [3])
  }

  @Test
  func `a stable discovery needs no display IPC or BSP writer`() async {
    let key = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(bundleIdentifier: key.bundleId, name: "Editor")])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Default", workspaces: [workspace])] }
    state.activeWorkspacesByDisplay["Main"] = workspace.id
    state.connectedDisplays = ["Main"]
    state.tilingTrees[workspace.id] = .leaf(key)
    state.windowSwitcherMRU[workspace.id] = [key]
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.displays.all = { Issue.record("Unexpected display scan")
        return []
      }
      $0.displays.workArea = { _ in Issue.record("Unexpected work area lookup")
        return .zero
      }
      $0.windowTiler.apply = { _ in Issue.record("Unexpected frame write") }
    }
    await store.send(.syncAppWindowsResolved(bundleId: key.bundleId, resizableKeys: [key], onScreenFrames: [:]))
    await store.finish()
  }

  @Test
  func `a restored window with unchanged membership gets targeted verification`() async {
    let key = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(bundleIdentifier: key.bundleId, name: "Editor")])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.settings.layout.gapOuter = 0
    }
    state.activeWorkspacesByDisplay["Main"] = workspace.id
    state.tilingTrees[workspace.id] = .leaf(key)
    state.pendingWindowServerPresentationWindows = [key]
    let area = CGRect(x: 0, y: 0, width: 1200, height: 800)
    let scans = LockIsolated<[[WindowKey]]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.displays.workArea = { _ in area }
      $0.windowSnapshot.targetedOnScreenWindowFramesAsync = { keys in
        scans.withValue { $0.append(keys) }
        return .value([key.windowID: area])
      }
      $0.windowSnapshot.onScreenWindowFrames = { Issue.record("Unrelated windows must not be scanned")
        return [:]
      }
      $0.windowTiler.apply = { _ in Issue.record("No drift to repair") }
    }
    store.exhaustivity = .off
    await store.send(.syncAppWindowsResolved(bundleId: key.bundleId, resizableKeys: [key], onScreenFrames: [:]))
    await store.receive(\.presentationFramesResolved)
    await store.finish()
    #expect(scans.value == [[key]])
    #expect(store.state.pendingWindowServerPresentationWindows.isEmpty)
    #expect(store.state.presentationConvergenceWindows == [key])
    WindowFrameWriteTracker.shared.setMonitoredKeys([])
  }

  @Test
  func `switching workspaces releases repair metadata and exact window death retires floating history`() {
    var state = WorkspaceActivationFeature.State()
    let id = UUID()
    state.activeWorkspacesByDisplay["Main"] = id
    let permanent = WindowKey(pid: 1, windowID: 1, bundleId: "app.editor")
    state.windowSwitcherMRU[id] = [permanent]
    for number in 2...500 {
      let transient = WindowKey(pid: 1, windowID: UInt32(number), bundleId: permanent.bundleId)
      state.tilingTrees[id] = .leaf(transient)
      state.armPresentationMonitoring([transient], preservesPointer: true)
      state.dirtyPresentationSnapshotWindows.insert(transient)
      state.presentationRepairAttempts[transient] = 2
      state.windowSwitcherMRU[id]?.append(transient)
      state.sharedWindowDisplayOwners[transient] = "Main"
      state.retireWindowServerIdentity(transient.windowID)
    }
    state.tilingTrees[id] = .leaf(permanent)
    state.armPresentationMonitoring([permanent], preservesPointer: false)
    #expect(state.windowSwitcherMRU[id] == [permanent])
    #expect(state.sharedWindowDisplayOwners.isEmpty)
    #expect(state.presentationConvergenceWindows == [permanent])
    #expect(state.presentationPreservesPointerWindows.isEmpty)
    #expect(state.dirtyPresentationSnapshotWindows.isEmpty)
    #expect(state.presentationRepairAttempts.isEmpty)
    WindowFrameWriteTracker.shared.setMonitoredKeys([])
  }

  @Test
  func `menu commands perform their system effects in order`() async {
    let trace = LockIsolated<[String]>([])
    let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
      $0.appCommands.activate = { trace.withValue { $0.append("activate") } }
      $0.updater.checkForUpdates = { _ in trace.withValue { $0.append("update") } }
      $0.appCommands.revealConfiguration = { trace.withValue { $0.append("reveal") } }
      $0.appCommands.quit = { trace.withValue { $0.append("quit") } }
    }
    await store.send(.checkForUpdatesTapped).finish()
    await store.send(.revealConfigurationTapped).finish()
    await store.send(.quitTapped).finish()
    #expect(trace.value == ["activate", "update", "reveal", "quit"])
  }
}
