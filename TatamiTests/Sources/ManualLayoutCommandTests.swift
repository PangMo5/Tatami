// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Testing
@testable import TatamiKit

@MainActor
struct ManualLayoutCommandTests {
  @Test(arguments: [LayoutEditOp.balance, .resetLayout])
  func `editing a borrowed layout updates its live tiles and saves only the borrower`(edit: LayoutEditOp) async {
    let host = Workspace(name: "Host")
    let borrower = Workspace(name: "Guest", apps: [
      AppAssignment(bundleIdentifier: "app.editor", name: "Editor")
    ])
    let display = DisplayName("Main")
    let hostKey = WindowKey(pid: 1, windowID: 1, bundleId: "app.host")
    let first = WindowKey(pid: 2, windowID: 2, bundleId: "app.editor")
    let second = WindowKey(pid: 2, windowID: 3, bundleId: "app.editor")
    let original = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.3, left: .leaf(first), right: .leaf(second)))
    let composition = Composition(
      host: host.id,
      borrowed: [BorrowedSlot(workspace: borrower.id, edge: .right, fraction: 0.4)],
    )
    var state = AppFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [host, borrower])]
      $0.settings.layout = .init(gapInner: 0, gapOuter: 0)
    }
    state.activation.focusedDisplay = display
    state.activation.activeWorkspacesByDisplay[display] = host.id
    state.activation.compositionsByDisplay[display] = composition
    state.activation.tilingTrees[host.id] = .leaf(hostKey)
    state.activation.tilingTrees[borrower.id] = original
    let writes = LockIsolated<[LayoutSnapshot]>([])
    let applications = LockIsolated<[FrameApplication]>([])
    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1200, height: 900) }
      $0.layoutStore.save = { id, snapshot in
        #expect(id == borrower.id)
        writes.withValue { $0.append(snapshot) }
      }
      $0.windowTiler.apply = { request in applications.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off
    await store.send(.editorWindowOpenChanged(true))
    await store.send(.workspaceList(.sidebarSelected(.workspace(borrower.id))))
    #expect(store.state.workspaceList.detail?.layout.isActive == false)
    #expect(store.state.workspaceList.detail?.layout.resolved == .live(original, zoomed: []))
    await store.send(.workspaceList(.detail(.layout(edit == .balance ? .balance : .resetLayout))))
    await store.receive {
      guard case .activation(.layoutEdited(let id, let op)) = $0 else { return false }
      return id == borrower.id && op == edit
    }
    await store.finish()

    // Only the borrower's 480 × 900 region is portrait. Reset uses that
    // region's axis, while Balance keeps the existing vertical divider.
    let expected = BSPNode.branch(BSPBranch(
      split: edit == .balance ? .vertical : .horizontal,
      ratio: 0.5,
      left: .leaf(first),
      right: .leaf(second),
    ))
    #expect(store.state.activation.compositionsByDisplay[display] == composition)
    #expect(store.state.activation.tilingTrees[host.id] == .leaf(hostKey))
    #expect(store.state.activation.tilingTrees[borrower.id] == expected)
    #expect(store.state.workspaceList.detail?.layout.resolved == .live(expected, zoomed: []))
    #expect(writes.value == [LayoutSnapshot(liveTree: expected, fullscreenZoomed: [])])
    var frames = expected.frames(in: CGRect(x: 720, y: 0, width: 480, height: 900), gap: 0)
    frames[hostKey] = CGRect(x: 0, y: 0, width: 720, height: 900)
    #expect(applications.value.map(\.windowFrames) == [frames])
  }

  @Test(arguments: [WorkspaceActivationFeature.BSPOp.balance, .resetLayout])
  func `a no-op layout command preserves a pending same-app window and its zoom`(
    op: WorkspaceActivationFeature.BSPOp
  ) async {
    let display = DisplayName("Main")
    let workspace = Workspace(name: "Docs")
    let key = WindowKey(pid: 1, windowID: 1, bundleId: "app.docs")
    let present = SlotID(bundleId: key.bundleId, occurrence: 0)
    let missing = SlotID(bundleId: key.bundleId, occurrence: 1)
    let saved = LayoutSnapshot(
      tree: .branch(.init(split: .horizontal, ratio: 0.3, left: .leaf(present), right: .leaf(missing))),
      fullscreenZoomedSlots: [missing],
    )
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.settings.hud.enabled = false
    }
    state.focusedDisplay = display
    state.activeWorkspacesByDisplay[display] = workspace.id
    state.tilingTrees[workspace.id] = .leaf(key)
    state.pendingLayoutRestorations[workspace.id] = saved
    state.layoutRestorationBindings[workspace.id] = [present: key]
    state.unresolvedFullscreenZoomSlots[workspace.id] = [missing]
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.layoutStore.save = { _, _ in Issue.record("A partial live tree must not overwrite the pending layout") }
    }
    store.exhaustivity = .off
    await store.send(.bspOpResolved(windowKey: key, op: op))
    await store.finish()
    #expect(store.state.pendingLayoutRestorations[workspace.id] == saved)
    #expect(store.state.layoutRestorationBindings[workspace.id] == [present: key])
    #expect(store.state.unresolvedFullscreenZoomSlots[workspace.id] == [missing])
  }

  @Test(arguments: [false, true])
  func `a focused nonmember cannot reset the primary workspace`(sameApp: Bool) async {
    let display = DisplayName("Main")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(bundleIdentifier: "app.editor", name: "Editor")])
    let a = WindowKey(pid: 1, windowID: 1, bundleId: "app.editor")
    let b = WindowKey(pid: 1, windowID: 2, bundleId: "app.editor")
    let outsider = WindowKey(pid: sameApp ? 1 : 3, windowID: 3, bundleId: sameApp ? "app.editor" : "app.other")
    let tree = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.75, left: .leaf(a), right: .leaf(b)))
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Default", workspaces: [workspace])] }
    state.focusedDisplay = display
    state.activeWorkspacesByDisplay[display] = workspace.id
    state.tilingTrees[workspace.id] = tree
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.windowSnapshot.focusedWindowKey = { outsider }
      $0.layoutStore.save = { _, _ in Issue.record("A nonmember cannot reset saved splits") }
      $0.windowTiler.apply = { _ in Issue.record("A nonmember cannot reset live tiles") }
    }
    store.exhaustivity = .off
    await store.send(.bspResetLayout)
    await store.receive {
      guard case .bspOpResolved(let key, .resetLayout) = $0 else { return false }
      return key == outsider
    }
    await store.finish()
    #expect(store.state.tilingTrees[workspace.id] == tree)
  }
}
