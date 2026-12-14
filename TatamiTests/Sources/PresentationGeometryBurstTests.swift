// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct PresentationGeometryBurstTests {

  // MARK: Internal

  @Test
  func `a stale WindowServer size cannot become a minimum for both windows of the app`() async {
    let left = Self.first
    let right = Self.second
    let target = CGRect(x: 0, y: 0, width: 800, height: 1000)
    let sibling = target.offsetBy(dx: 800, dy: 0)
    let reads = LockIsolated(0)
    let writes = LockIsolated(0)
    let store = TestStore(initialState: makeState(adapt: true)) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { _ in writes.withValue { $0 += 1 } }
      $0.windowSnapshot.targetedOnScreenWindowFramesAsync = { _ in
        .value([
          left.windowID: CGRect(x: 0, y: 0, width: 960, height: 1000),
          right.windowID: CGRect(x: 960, y: 0, width: 640, height: 1000),
        ])
      }
      $0.windowSnapshot.acknowledgedWindowFrames = { pid, ids in
        reads.withValue { $0 += 1 }
        #expect(pid == left.pid)
        #expect(ids == [left.windowID, right.windowID])
        return .value([left.windowID: target, right.windowID: sibling])
      }
    }
    store.exhaustivity = .off
    await store.send(.displayGeometryChanged)
    await store.receive(\.presentationFramesResolved)
    await store.finish()
    #expect(reads.value == 1)
    #expect(writes.value == 1)
    #expect(store.state.observedMinimumSizes.byBundleId[left.bundleId]?.width == 640)
    #expect(store.state.presentationRepairAttempts.isEmpty)
  }

  @Test
  func `verification skips matching and hidden windows and discards an unavailable AX size`() async {
    let left = Self.first
    let right = Self.second
    let target = CGRect(x: 0, y: 0, width: 800, height: 1000)
    let oversized = CGRect(x: 0, y: 0, width: 920, height: 1000)
    let targets = [left: target, right: target.offsetBy(dx: 800, dy: 0)]
    let calls = LockIsolated(0)
    var snapshot = WindowSnapshotClient.testValue
    snapshot.targetedOnScreenWindowFramesAsync = { _ in .value([left.windowID: target]) }
    snapshot.acknowledgedWindowFrames = { _, ids in
      calls.withValue { $0 += 1 }
      #expect(ids == [left.windowID])
      return .value([:])
    }
    let visible = await snapshot.verifiedPresentationFrames([left, right], checkingAgainst: targets)
    #expect(visible == [left.windowID: target])
    #expect(calls.value == 0)
    snapshot.targetedOnScreenWindowFramesAsync = { _ in .value([left.windowID: oversized]) }
    let unchecked = await snapshot.verifiedPresentationFrames([left, right], checkingAgainst: [:])
    #expect(unchecked == [left.windowID: oversized])
    #expect(calls.value == 0)
    let stale = await snapshot.verifiedPresentationFrames([left, right], checkingAgainst: targets)
    #expect(stale.isEmpty)
    #expect(calls.value == 1)
  }

  @Test(arguments: [false, true])
  func `a late WindowServer origin after native zoom does not disarm a restored tile`(adapt: Bool) async {
    let key = Self.second
    let target = CGRect(x: 800, y: 0, width: 800, height: 1000)
    let stale = CGRect(x: 0, y: 0, width: 800, height: 1000)
    let writes = LockIsolated(0)
    let reads = LockIsolated(0)
    let store = TestStore(initialState: makeState(adapt: adapt)) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { _ in writes.withValue { $0 += 1 } }
      $0.windowSnapshot.targetedOnScreenWindowFramesAsync = { _ in .value([key.windowID: stale]) }
      $0.windowSnapshot.acknowledgedWindowFrames = { pid, ids in
        #expect(pid == key.pid)
        #expect(ids == [key.windowID])
        reads.withValue { $0 += 1 }
        return .value([key.windowID: target])
      }
    }
    store.exhaustivity = .off
    for count in 1...2 {
      await store.send(.windowChanged(.windowFrameChanged(key: key, frame: Self.area)))
      await store.finish()
      await store.skipReceivedActions(strict: false)
      #expect(store.state.presentationConvergenceWindows.contains(key))
      #expect(store.state.presentationRepairAttempts.isEmpty)
      #expect(writes.value == count)
      #expect(reads.value == count)
    }
  }

  @Test(arguments: [false, true])
  func `same-process native zoom burst spends one repair while the writer is suspended`(adapt: Bool) async {
    let first = Self.first
    let second = Self.second
    let zoom = Self.area
    let started = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let writes = LockIsolated(0)
    let reads = LockIsolated(0)
    let frames = LockIsolated<[CGWindowID: CGRect]>([:])
    let store = TestStore(initialState: makeState(adapt: adapt)) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { request in
        let firstWrite = writes.withValue {
          $0 += 1
          return $0 == 1
        }
        if firstWrite {
          started.continuation.finish()
          for await _ in release.stream { }
        }
        #expect(!Task.isCancelled)
        frames.setValue(Dictionary(uniqueKeysWithValues: request.windowFrames.map { ($0.key.windowID, $0.value) }))
      }
      $0.windowSnapshot.onScreenWindowFrames = {
        reads.withValue { $0 += 1 }
        return frames.value
      }
    }
    store.exhaustivity = .off

    await store.send(.windowChanged(.windowFrameChanged(key: first, frame: zoom)))
    for await _ in started.stream { }
    for _ in 0..<24 {
      await store.send(.windowChanged(.windowFrameChanged(key: first, frame: zoom)))
    }
    // Sibling callbacks from the same app belong to the same layout write.
    await store.send(.windowChanged(.windowFrameChanged(key: second, frame: zoom)))
    #expect(store.state.layoutWriteGeneration == 1)
    #expect(store.state.presentationRepairAttempts == [first: 1])
    #expect(store.state.dirtyPresentationSnapshotWindows == [first, second])
    #expect(reads.value == 0)

    release.continuation.finish()
    await store.receive(\.layoutWriteFinished)
    await store.receive(\.presentationFramesResolved)
    await store.finish()

    #expect(writes.value == 1)
    #expect(reads.value == 1)
    #expect(store.state.presentationWrites.isEmpty)
    #expect(store.state.presentationRepairAttempts.isEmpty)
    #expect(store.state.presentationConvergenceWindows == [first, second])
    #expect(store.state.dirtyPresentationSnapshotWindows.isEmpty)
    if adapt {
      #expect(store.state.observedMinimumSizes.byBundleId[first.bundleId]?.width == 640)
    }
  }

  @Test
  func `an unsolicited oversized native frame is not a rejected minimum`() async {
    let first = Self.first
    let target = CGRect(x: 0, y: 0, width: 800, height: 1000)
    let unsolicited = CGRect(x: 0, y: 0, width: 1100, height: 1000)
    let applied = LockIsolated<[CGRect]>([])
    let store = TestStore(initialState: makeState(adapt: true)) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { request in
        if let frame = request.windowFrames[first] {
          applied.withValue { $0.append(frame) }
        }
      }
      $0.windowSnapshot.onScreenWindowFrames = { [first.windowID: target] }
    }
    store.exhaustivity = .off
    await store.send(.windowChanged(.windowFrameChanged(key: first, frame: unsolicited)))
    #expect(store.state.observedMinimumSizes.byBundleId[first.bundleId]?.width == 640)
    await store.receive(\.presentationFramesResolved)
    await store.finish()
    #expect(applied.value == [target])
    #expect(store.state.observedMinimumSizes.byBundleId[first.bundleId]?.width == 640)
  }

  @Test
  func `a busy display does not postpone the first repair on another display`() async {
    let other = WindowKey(pid: 2, windowID: 201, bundleId: "app.second")
    let workspace = Workspace(name: "Other")
    let secondDisplay = DisplayName("Other")
    var state = makeState(adapt: false)
    _ = state.$config.withLock { $0.profiles[0].workspaces.append(workspace) }
    state.activeWorkspacesByDisplay[secondDisplay] = workspace.id
    state.tilingTrees[workspace.id] = .leaf(other)
    state.presentationConvergenceWindows.insert(other)
    state.layoutWriteGeneration = 1
    state.activeLayoutWriteGenerations = [1]
    state.presentationWrites = [1: [Self.first, Self.second]]
    let applied = LockIsolated<[Set<WindowKey>]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { request in
        applied.withValue { $0.append(Set(request.windowFrames.keys)) }
      }
    }
    store.exhaustivity = .off
    await store.send(.windowChanged(.windowFrameChanged(key: other, frame: Self.area.insetBy(dx: 24, dy: 12))))
    await store.receive(\.layoutWriteFinished)
    #expect(applied.value == [[other]])
    #expect(store.state.activeLayoutWriteGenerations == [1])
    await store.send(.layoutWriteFinished(generation: 1, verificationKeys: []))
    await store.finish()
  }

  @Test(arguments: [false, true], [false, true])
  func `three verified rejections disarm only the refusing window`(adapt: Bool, borrowed: Bool) async {
    let first = Self.first
    let second = Self.second
    let zoom = Self.area
    let writes = LockIsolated(0)
    let reads = LockIsolated(0)
    let store = TestStore(initialState: makeState(adapt: adapt, borrowed: borrowed)) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { _ in writes.withValue { $0 += 1 } }
      $0.windowSnapshot.onScreenWindowFrames = {
        let count = reads.withValue {
          $0 += 1
          return $0
        }
        // Bound a broken implementation so a lost rejection cap fails
        // deterministically instead of leaving a never-ending test effect.
        return count <= 3 ? [first.windowID: zoom] : [:]
      }
    }
    store.exhaustivity = .off
    await store.send(.windowChanged(.windowFrameChanged(key: first, frame: zoom)))
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(writes.value == 3)
    #expect(reads.value == 3)
    #expect(store.state.presentationRepairAttempts.isEmpty)
    #expect(store.state.presentationConvergenceWindows == [second])
    #expect(store.state.presentationWrites.isEmpty)
  }

  @Test
  func `a change during post-write verification receives one fresh trailing read`() async {
    let first = Self.first
    let zoom = Self.area
    let target = CGRect(x: 0, y: 0, width: 800, height: 1000)
    let snapshotStarted = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let writes = LockIsolated(0)
    let reads = LockIsolated(0)
    let store = TestStore(initialState: makeState(adapt: false)) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.workArea = { _ in Self.area }
      $0.windowTiler.apply = { _ in writes.withValue { $0 += 1 } }
      $0.windowSnapshot.targetedOnScreenWindowFramesAsync = { _ in
        let count = reads.withValue {
          $0 += 1
          return $0
        }
        if count == 1 {
          snapshotStarted.continuation.finish()
          for await _ in release.stream { }
        }
        // The first census predates the second restore. The trailing
        // census sees it and a final read verifies the second correction.
        return .value([first.windowID: count == 2 ? zoom : target])
      }
    }
    store.exhaustivity = .off
    await store.send(.windowChanged(.windowFrameChanged(key: first, frame: zoom)))
    await store.receive(\.layoutWriteFinished)
    for await _ in snapshotStarted.stream { }
    for _ in 0..<4 {
      await store.send(.windowChanged(.windowFrameChanged(key: first, frame: zoom)))
    }
    #expect(store.state.layoutWriteGeneration == 1)
    #expect(store.state.dirtyPresentationSnapshotWindows == [first])
    release.continuation.finish()
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(writes.value == 2)
    #expect(reads.value == 3)
    #expect(store.state.presentationRepairAttempts.isEmpty)
    #expect(store.state.presentationConvergenceWindows.contains(first))
  }

  // MARK: Private

  nonisolated private static let first = WindowKey(pid: 1, windowID: 101, bundleId: "app.notes")
  nonisolated private static let second = WindowKey(pid: 1, windowID: 102, bundleId: "app.notes")
  nonisolated private static let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)

  private func makeState(adapt: Bool, borrowed: Bool = false) -> WorkspaceActivationFeature.State {
    let first = Self.first
    let second = Self.second
    let display = DisplayName("Main")
    let host = Workspace(name: "Host")
    let guest = Workspace(name: "Guest")
    let profile = Profile(name: "Default", workspaces: [host, guest])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0 = AppConfig(profiles: [profile], activeProfileId: profile.id)
      $0.settings.layout.gapInner = 0
      $0.settings.layout.gapOuter = 0
      $0.settings.layout.adaptToAppMinimumSizes = adapt
    }
    state.focusedDisplay = display
    state.activeWorkspacesByDisplay[display] = host.id
    if borrowed {
      state.tilingTrees[host.id] = .leaf(first)
      state.tilingTrees[guest.id] = .leaf(second)
      state.compositionsByDisplay[display] = Composition(
        host: host.id,
        borrowed: [BorrowedSlot(workspace: guest.id, edge: .right, fraction: 0.5)],
      )
    } else {
      state.tilingTrees[host.id] = .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(first), right: .leaf(second)))
    }
    state.presentationConvergenceWindows = [first, second]
    if adapt {
      state.observedMinimumSizes = ObservedMinimumSizes(byBundleId: [first.bundleId: CGSize(width: 640, height: 0)])
    }
    return state
  }

}
