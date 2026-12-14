// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Darwin
import Foundation
import TatamiCLIProtocol
import Testing
@testable import TatamiKit

struct WindowBatchTests {
  @Test
  func `a read arriving during IPC requires new evidence but pending reads can share the next scan`() async {
    let calls = LockIsolated<[Int]>([])
    let values = AsyncStream<Int>.makeStream()
    let started = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let reader = QueuedSnapshotReader<Int, Int>(label: "test.snapshots") { key in
      let invocation = calls.withValue { calls in calls.append(key)
        return calls.count
      }
      if invocation == 1 {
        started.continuation.yield(())
        if release.wait(timeout: .now() + 5) != .success {
          Issue.record("Read was not released")
        }
      }
      return invocation
    }
    let receive: @Sendable (Int) -> Void = { values.continuation.yield($0) }
    reader.enqueue(1, receive: receive)
    var start = started.stream.makeAsyncIterator()
    _ = await start.next()
    reader.enqueue(1, receive: receive)
    reader.enqueue(1, receive: receive)
    reader.enqueue(2, receive: receive)
    release.signal()
    var results = [Int]()
    for await value in values.stream.prefix(4) { results.append(value) }
    #expect(results == [1, 2, 2, 3])
    #expect(calls.value == [1, 1, 2])
    #expect(await reader.snapshot(for: 1) == 4)
  }

  @Test @MainActor
  func `visibility invalidates an empty discovery but preserves a known fallback identity`() {
    withDependencies {
      $0.managedWindows.setManaged = { _ in }
      $0.sls.watchWindows = { _ in }
    } operation: {
      let key = WindowKey(pid: 1, windowID: 55, bundleId: "editor")
      let cache = WindowKeyCache()
      cache.store(WindowDiscovery(keys: [key]), bundleIds: ["editor"], requireResizable: false)
      cache.store(WindowDiscovery(), bundleIds: ["editor"], requireResizable: true)
      let before = cache.currentInvalidationEpoch
      cache.markDirty(bundleId: "editor")
      #expect(cache.cached("editor", requireResizable: true) == nil)
      #expect(cache.cached("editor", requireResizable: false) == [key])
      for _ in 0..<1100 { cache.markDirty(bundleId: "other.\\(i)") }
      let late = cache.storeAndResolve(
        WindowDiscovery(keys: [key]),
        bundleIds: ["editor"],
        requireResizable: true,
        ifUnchangedSince: before,
      )
      #expect(late.isEmpty)
      #expect(cache.cached("editor", requireResizable: true) == nil)
      let fresh = cache.storeAndResolve(
        WindowDiscovery(keys: [key]),
        bundleIds: ["editor"],
        requireResizable: true,
        ifUnchangedSince: cache.currentInvalidationEpoch,
      )
      #expect(fresh == [key])
    }
  }

  @Test
  func `invalidation compaction preserves the latest epoch despite duplicate IDs`() {
    var history = InvalidationHistory<Int>(capacity: 2)
    history.record(1, epoch: 1)
    for epoch in 2...100 { history.record(2, epoch: UInt64(epoch)) }
    history.record(3, epoch: 101)
    #expect(history[1] == 1)
    #expect(history[2] == 100)
    #expect(history[3] == 101)
    history.record(4, epoch: 102)
    #expect(history[1] == 100)
  }

  @MainActor @Test(arguments: [true, false])
  func `a global reconciliation shares scans and never prunes from unavailable geometry`(available: Bool) async {
    let first = WindowKey(pid: 1, windowID: 100, bundleId: "app.one")
    let second = WindowKey(pid: 2, windowID: 101, bundleId: "app.two")
    let keys = [first, second]
    let workspace = Workspace(name: "Active", apps: keys.map { AppAssignment(bundleIdentifier: $0.bundleId, name: $0.bundleId) })
    let area = CGRect(x: 0, y: 0, width: 1200, height: 800)
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Main", workspaces: [workspace])] }
    state.activeWorkspacesByDisplay = ["Main": workspace.id]
    state.connectedDisplays = ["Main"]
    state.tilingTrees[workspace.id] = .build(keys, in: area)
    let reads = LockIsolated(0)
    let spaces = LockIsolated(0)
    let scans = LockIsolated<[[String]]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.sls.desktopSpaces = {
        spaces.withValue { $0 += 1 }
        return DesktopSpaces(displays: [.init(uuid: "Main", currentSpace: 1, isUserDesktop: true, userDesktops: [1])])
      }
      $0.windowSnapshot.discoverKeys = { ids, _ in
        scans.withValue { $0.append(ids) }
        return available ? keys : []
      }
      $0.windowSnapshot.onScreenWindowSurfacesAsync = {
        reads.withValue { $0 += 1 }
        return .value(available
          ? Dictionary(uniqueKeysWithValues: keys.map {
            ($0.windowID, WindowServerSurface(ownerPID: $0.pid, layer: 0, frame: area))
          })
          : nil)
      }
      $0.windowTiler.apply = { _ in Issue.record("Stable or unavailable geometry must not produce writes") }
    }
    store.exhaustivity = .off
    await store.send(.reconcileAllTrackedApps)
    await store.receive(\.syncAppWindowsResolved)
    await store.receive(\.syncAppWindowsResolved)
    await store.finish()
    #expect(store.state.tilingTrees[workspace.id]?.windows == keys)
    #expect(store.state.windowSyncBundleIdsInFlight.isEmpty)
    #expect(reads.value == 1)
    #expect(spaces.value == 2)
    #expect(scans.value == [["app.one", "app.two"]])
  }

  @MainActor @Test
  func `a delayed focus reply cannot clear a newer native focus`() async {
    let old = WindowKey(pid: 12, windowID: 21, bundleId: "app.one")
    let new = WindowKey(pid: 34, windowID: 43, bundleId: "app.two")
    var state = WorkspaceActivationFeature.State()
    state.lastObservedFocusedWindow = new
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.windowSnapshot.frontmostApp = { FrontmostApp(pid: new.pid, bundleId: new.bundleId, name: "Two") }
    }
    await store.send(.activatedAppFocusResolved(
      bundleID: old.bundleId,
      pid: old.pid,
      generation: 0,
      previousFocus: new,
      key: old,
    ))
    await store.send(.activatedAppFocusResolved(
      bundleID: new.bundleId,
      pid: new.pid,
      generation: 0,
      previousFocus: old,
      key: nil,
    ))
    #expect(store.state.lastObservedFocusedWindow == new)
  }

  @MainActor @Test
  func `queued server edges retain hide show order and avoid duplicate queries`() async {
    let key = WindowKey(pid: 12, windowID: 21, bundleId: "app.one")
    let ws = Workspace(name: "Test")
    var state = WorkspaceActivationFeature.State()
    state.activeWorkspacesByDisplay["Main"] = ws.id
    state.windowServerReadInFlight = true
    state.tilingTrees[ws.id] = .leaf(key)
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.windowSnapshot.cachedWindowKey = { $0 == key.windowID ? key : nil }
      $0.sls.desktopSpaces = { Issue.record("A redundant Space read was scheduled")
        return nil
      }
    }
    store.exhaustivity = .off
    await store.send(.windowServerSnapshotRequested(.becameVisible(999)))
    for _ in 0..<10 {
      await store.send(.windowServerSnapshotRequested(.becameInvisible(key.windowID)))
      await store.send(.windowServerSnapshotRequested(.becameVisible(key.windowID)))
    }
    await store.finish()
    #expect(Array(store.state.queuedWindowEvents) == [.becameInvisible(key.windowID), .becameVisible(key.windowID)])
  }

  @Test
  func `disabled logging does not evaluate expensive diagnostics`() {
    let client = DebugLogClient.testValue
    var reads = 0
    func expensive() -> String {
      reads += 1
      return "expensive"
    }
    client.log("Diagnostic", expensive())
    #expect(reads == 0)
  }

  @Test
  func `bulk construction matches sequential insertion including partial rows and portrait displays`() {
    for ratio: CGFloat in [0.25, 0.5, 0.71] {
      for display in [CGRect(x: 0, y: 0, width: 1379, height: 872), CGRect(x: -800, y: 50, width: 800, height: 1300)] {
        var tree = BSPNode<Int>.leaf(0)
        for index in 1...65 {
          tree = tree.inserting(index, in: display, defaultRatio: ratio)
          #expect(BSPNode.build(Array(0...index), in: display, defaultRatio: ratio) == tree)
        }
      }
    }
  }

  @Test
  func `fence lookup measures each leaf once across a deep stack of splits`() throws {
    let area = CGRect(x: 0, y: 0, width: 2600, height: 1200)
    let tree = try #require(BSPNode.build(Array(1...40), in: area)).bspBalanced(in: area, splitAxis: .vertical)
    var measured = [Int]()
    let path = tree.fence(of: 40, direction: .north, in: area, gap: 2, minimumSize: { id in
      measured.append(id)
      return CGSize(width: 100, height: 40)
    })
    #expect(path == nil)
    #expect(measured == tree.windows)
  }

  @Test
  func `socket framing preserves unicode across boundaries and rejects oversized or stalled requests`() throws {
    var pair = [Int32](repeating: -1, count: 2)
    try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
    defer { for fd in pair { Darwin.close(fd) } }
    let body = Data((String(repeating: "a", count: 4095) + "윈도우").utf8)
    let line = body + Data("\nignored".utf8)
    let sent = line.withUnsafeBytes { Darwin.write(pair[0], $0.baseAddress, $0.count) }
    #expect(sent == line.count)
    #expect(try SocketLine.read(fd: pair[1], limit: body.count) == body)
    #expect(throws: POSIXError.self) { try SocketLine.read(fd: pair[1], limit: 50, deadline: .now()) }
    _ = line.withUnsafeBytes { Darwin.write(pair[0], $0.baseAddress, $0.count) }
    #expect(throws: POSIXError.self) { try SocketLine.read(fd: pair[1], limit: 20) }
  }
}
