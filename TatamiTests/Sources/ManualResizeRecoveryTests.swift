// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct ManualResizeRecoveryTests {

  // MARK: Internal

  @Test(arguments: [false, true], [false, true])
  func `an exterior corner resize restores the sole visible tile only on mouse up`(
    axEvents: Bool,
    zoomedSibling: Bool,
  ) async {
    let tree = layout(.leaf(tile), withZoomedSibling: zoomedSibling)
    let store = makeStore(tree: tree)
    let bindings = store.state.layoutRestorationBindings
    if axEvents {
      // Top-left resizing also changes the origin and generates AXMoved.
      await store.send(.windowChanged(.windowResized(key: tile, frame: resized)))
      await store.send(.windowChanged(.windowMoved(key: tile, frame: resized)))
      #expect(store.state.drag == .resizing(.init(key: tile, frame: resized)))
      #expect(applications.value.isEmpty)
    }
    await release(tile, frame: resized, store: store)

    var frames = [tile: fullTile]
    if zoomedSibling {
      frames[zoomed] = fullTile
    }
    #expect(applications.value == [FrameApplication(windowFrames: frames, forceAllFrames: true)])
    #expect(store.state.tilingTrees[id] == tree)
    #expect(store.state.presentationConvergenceWindows.contains(tile))
    #expect(store.state.layoutRestorationBindings == bindings)
    #expect(writes.value.isEmpty)
  }

  @Test(arguments: [false, true])
  func `a corner resize changes only the visible divider and saves the full tree once`(zoomedSibling: Bool) async {
    func split(_ ratio: CGFloat) -> BSPNode<WindowKey> {
      layout(
        .branch(BSPBranch(split: .vertical, ratio: ratio, left: .leaf(peer), right: .leaf(tile))),
        withZoomedSibling: zoomedSibling,
      )
    }
    let store = makeStore(tree: split(0.5))
    // Horizontal motion moves the shared divider. The outer top edge snaps
    // back. Usable width is 1,900 points after the four-point inner gap.
    let dragged = CGRect(x: 1152, y: 240, width: 760, height: 808)
    await store.send(.windowChanged(.windowResized(key: tile, frame: dragged)))
    await release(tile, frame: dragged, store: store)

    let expected = split(0.6)
    var frames = [
      peer: CGRect(x: 8, y: 40, width: 1140, height: 1008),
      tile: CGRect(x: 1152, y: 40, width: 760, height: 1008),
    ]
    if zoomedSibling {
      frames[zoomed] = fullTile
    }
    #expect(applications.value == [FrameApplication(windowFrames: frames, forceAllFrames: true)])
    #expect(store.state.tilingTrees[id] == expected)
    #expect(writes.value == [LayoutSnapshot(liveTree: expected, fullscreenZoomed: zoomedSibling ? [zoomed] : [])])
  }

  @Test
  func `an outer corner cannot move an untouched divider when only AX reports the final frame`() async {
    let tree = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.5, left: .leaf(tile), right: .leaf(peer)))
    let store = makeStore(tree: tree)
    let dragged = CGRect(x: 481, y: 240, width: 477, height: 808)
    await store.send(.windowChanged(.windowResized(key: tile, frame: dragged)))
    await store.send(.windowChanged(.windowDragEnded(
      trackedWindowID: tile.windowID,
      key: nil,
      frame: nil,
      pointerMoved: true,
    )))
    await store.finish()

    let frames = [
      tile: CGRect(x: 8, y: 40, width: 950, height: 1008),
      peer: CGRect(x: 962, y: 40, width: 950, height: 1008),
    ]
    #expect(applications.value == [FrameApplication(windowFrames: frames, forceAllFrames: true)])
    #expect(store.state.drag == .idle)
    #expect(store.state.tilingTrees[id] == tree)
    #expect(writes.value.isEmpty)
  }

  @Test
  func `a resize ending within pixel tolerance neither writes frames nor saves a layout`() async {
    let store = makeStore(tree: .leaf(tile))
    await store.send(.windowChanged(.windowResized(key: tile, frame: resized)))
    await release(tile, frame: CGRect(x: 9, y: 41, width: 1903, height: 1007), store: store)
    #expect(applications.value.isEmpty)
    #expect(writes.value.isEmpty)
  }

  @Test(arguments: [LayoutMode?.some(.floating), .unmanaged, nil])
  func `resizing a window outside the tree leaves both it and its tiled neighbor alone`(mode: LayoutMode?) async {
    let extra = mode.map { AppAssignment(bundleIdentifier: peer.bundleId, name: "Other", layout: $0) }
    let store = makeStore(tree: .leaf(tile), extra: extra)
    await store.send(.windowChanged(.windowResized(key: peer, frame: resized)))
    await release(peer, frame: resized, store: store)
    #expect(store.state.tilingTrees[id] == .leaf(tile))
    #expect(applications.value.isEmpty)
    #expect(writes.value.isEmpty)
  }

  @Test
  func `paused tiling leaves a manually resized window alone`() async {
    let store = makeStore(tree: .leaf(tile), paused: true)
    await store.send(.windowChanged(.windowResized(key: tile, frame: resized)))
    await release(tile, frame: resized, store: store)
    #expect(applications.value.isEmpty)
    #expect(writes.value.isEmpty)
  }

  // MARK: Private

  private let id = UUID()
  private let tile = WindowKey(pid: 10, windowID: 72, bundleId: "app.tile")
  private let peer = WindowKey(pid: 11, windowID: 73, bundleId: "app.peer")
  private let zoomed = WindowKey(pid: 12, windowID: 74, bundleId: "app.zoomed")
  private let resized = CGRect(x: 481, y: 240, width: 1431, height: 808)
  private let fullTile = CGRect(x: 8, y: 40, width: 1904, height: 1008)
  private let applications = LockIsolated<[FrameApplication]>([])
  private let writes = LockIsolated<[LayoutSnapshot]>([])

  private func layout(_ visible: BSPNode<WindowKey>, withZoomedSibling: Bool) -> BSPNode<WindowKey> {
    guard withZoomedSibling else { return visible }
    return .branch(BSPBranch(split: .vertical, ratio: 0.3, left: .leaf(zoomed), right: visible))
  }

  private func makeStore(
    tree: BSPNode<WindowKey>,
    extra: AppAssignment? = nil,
    paused: Bool = false,
  ) -> TestStoreOf<WorkspaceActivationFeature> {
    let display = DisplayName("Primary")
    var apps = tree.windows.map { AppAssignment(bundleIdentifier: $0.bundleId, name: $0.bundleId) }
    if let extra {
      apps.append(extra)
    }
    let workspace = Workspace(id: id, name: "Resize", apps: apps)
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.settings.layout.gapOuter = 8
      $0.settings.layout.gapInner = 4
      $0.settings.focus.mouseFollowsFocus = true
    }
    state.focusedDisplay = display
    state.activeWorkspacesByDisplay = [display: id]
    state.tilingTrees[id] = tree
    state.layoutRestorationBindings[id] = slotToKey(tree.windows)
    if tree.windows.contains(zoomed) {
      state.fullscreenZoomed[id] = [zoomed]
    }
    state.isTilingPaused = paused
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: { [applications, writes, id] in
      $0.displays.workArea = { _ in CGRect(x: 0, y: 32, width: 1920, height: 1024) }
      $0.dragPreview.hide = { }
      $0.mouse.warp = { _ in Issue.record("Pointer-driven layout must preserve the cursor") }
      $0.windowTiler.apply = { frames in applications.withValue { $0.append(frames) } }
      $0.layoutStore.save = { workspaceID, snapshot in
        #expect(workspaceID == id)
        writes.withValue { $0.append(snapshot) }
      }
    }
    store.exhaustivity = .off
    return store
  }

  private func release(_ key: WindowKey, frame: CGRect, store: TestStoreOf<WorkspaceActivationFeature>) async {
    await store.send(.windowChanged(.windowDragEnded(
      trackedWindowID: key.windowID,
      key: key,
      frame: frame,
      pointerMoved: true,
    )))
    await store.finish()
    #expect(store.state.drag == .idle)
  }

}
