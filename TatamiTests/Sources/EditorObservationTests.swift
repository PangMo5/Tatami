// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Dependencies
import Foundation
import Testing
@testable import TatamiKit

// MARK: - EditorObservationTests

@MainActor
struct EditorObservationTests {
  @Test
  func `closed editor stops mirroring live changes and reopens with current selection`() async {
    let workspace = Workspace(name: "Docs")
    let key = WindowKey(pid: 1, windowID: 2, bundleId: "editor")
    var state = AppFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Main", workspaces: [workspace])] }
    state.activation.tilingTrees[workspace.id] = .leaf(key)
    let store = TestStore(initialState: state) { AppFeature() }
    store.exhaustivity = .off
    await store.send(.editorWindowOpenChanged(true))
    await store.send(.workspaceList(.sidebarSelected(.workspace(workspace.id))))
    #expect(store.state.workspaceList.detail?.layout.liveTree == .leaf(key))
    await store.send(.editorWindowOpenChanged(false))
    await store.receive(\.workspaceList.detail.layout.editorClosed)
    await store.send(.activation(.invalidateResidentLayout(workspaceId: workspace.id)))
    #expect(store.state.activation.tilingTrees[workspace.id] == nil)
    #expect(store.state.workspaceList.detail?.layout.liveTree == .leaf(key))
    await store.send(.editorWindowOpenChanged(true))
    #expect(store.state.workspaceList.detail?.layout.workspaceId == workspace.id)
    #expect(store.state.workspaceList.detail?.layout.liveTree == nil)
    await store.finish()
  }

  @Test
  func `preview subscribes before reading and only refreshes the affected bundle`() async {
    let a = WindowKey(pid: 1, windowID: 10, bundleId: "a")
    let b = WindowKey(pid: 2, windowID: 20, bundleId: "b")
    let workspace = Workspace(name: "Docs", apps: [a, b].map { AppAssignment(bundleIdentifier: $0.bundleId, name: $0.bundleId) })
    let state = WorkspaceLayoutFeature.State(workspaceId: workspace.id)
    state.$config.withLock { $0.profiles = [Profile(name: "Main", workspaces: [workspace])] }
    let demand = WindowTitleDemand()
    let appEvents = AsyncStream<AppLaunchEvent>.makeStream()
    let reads = LockIsolated<[[String]]>([])
    let titleQueries = LockIsolated<[Set<WindowKey>]>([])
    let store = TestStore(initialState: state) { WorkspaceLayoutFeature() } withDependencies: {
      $0.windowObserver.previewUpdates = { ids in
        WindowPreviewUpdates(bundleIDs: ids, appEvents: appEvents.stream, demand: demand, demandChanged: { })
      }
      $0.windowSnapshot.discoverCapabilitiesAsync = { ids in
        #expect(demand.requested == ["a", "b"])
        reads.withValue { $0.append(ids) }
        let keys = [a, b].filter { ids.contains($0.bundleId) }
        return .value(.init(movableKeys: keys, resizableKeys: keys))
      }
      $0.windowSnapshot.windowTitlesAsync = { keys in
        let count = titleQueries.withValue {
          $0.append(Set(keys))
          return $0.count
        }
        if count == 1 {
          for _ in 0..<2_000 { demand.notify("a", .title(a)) }
        }
        return .value(Dictionary(uniqueKeysWithValues: keys.map { ($0, "\($0.bundleId)\(count)") }))
      }
    }
    store.exhaustivity = .off
    let task = await store.send(.loadWindowTitles(bundleIds: ["a", "b"]))
    await store.receive(\.windowInfoLoaded)
    await store.receive(\.windowInfoLoaded)
    #expect(store.state.windowTitles == [a: "a2", b: "b1"])
    #expect(reads.value == [["a", "b"]])
    demand.notify("unrelated", .title(nil))
    appEvents.continuation.yield(.activated(bundleId: "unrelated", pid: 3))
    appEvents.continuation.yield(.activated(bundleId: "b", pid: 2))
    await store.receive(\.windowInfoLoaded)
    #expect(store.state.windowTitles == [a: "a2", b: "b3"])
    #expect(reads.value == [["a", "b"], ["b"]])
    #expect(titleQueries.value == [[a, b], [a], [b]])
    await store.send(.editorClosed)
    await task.finish()
    #expect(demand.requested.isEmpty)
    #expect(!store.state.previewReady)
  }

  @Test
  func `overlapping previews arm title observations only while requested`() async {
    let demand = WindowTitleDemand()
    let changes = LockIsolated<[Bool]>([])
    let registry = WindowObserverRegistry(eventSink: CoalescingWindowEventBuffer(), titleDemand: demand) { pid, id, _ in
      WindowObservedAppHandle(
        pid: pid,
        bundleId: id,
        install: { 1 },
        tearDown: { },
        stopThread: { },
        setTitleObservation: { enabled in changes.withValue { $0.append(enabled) } },
      )
    }
    let first = demand.subscribe(["a"], demandChanged: { }, notify: { _, _ in })
    await registry.refreshTitleDemand()
    await registry.installOrUpdate(snapshotGeneration: 1, bundleIds: ["a", "b"], candidates: [
      RunningAppSnapshot(pid: 1, bundleId: "a"),
      RunningAppSnapshot(pid: 2, bundleId: "b"),
    ], livePids: [1, 2])
    let next = demand.subscribe(["a"], demandChanged: { }, notify: { _, _ in })
    first()
    await registry.refreshTitleDemand()
    #expect(changes.value == [true])
    next()
    await registry.refreshTitleDemand()
    #expect(changes.value == [true, false])
    #expect(demand.requested.isEmpty)
  }

  @Test
  func `unrelated settings changes leave registrations and event taps untouched`() async {
    let state = AppFeature.State()
    let focus = LockIsolated(0)
    let gestures = LockIsolated(0)
    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.focusFollowsMouse.configure = { _ in focus.withValue { $0 += 1 } }
      $0.gestures.stop = { gestures.withValue { $0 += 1 } }
      $0.gestures.start = { _ in }
      $0.hotKeys.register = { _ in Issue.record("An unrelated setting must not touch Magnet") }
    }
    store.exhaustivity = .off
    var settings = state.config.settings
    await store.send(.settingsChanged(settings)).finish()
    settings.hud.enabled.toggle()
    settings.gestures.threeFinger.left = .focusLeft
    settings.focus.mouseFollowsFocus.toggle()
    await store.send(.settingsChanged(settings)).finish()
    #expect(focus.value == 1)
    #expect(gestures.value == 1)
    settings.focus.focusFollowsMouse.toggle()
    await store.send(.settingsChanged(settings)).finish()
    #expect(focus.value == 2)
    #expect(gestures.value == 1)
  }

  @Test
  func `Magnet deltas release both sides before swaps and preserve first eligible duplicate`() {
    let left = HotKey(carbonKeyCode: 1, carbonModifiers: 256)
    let right = HotKey(carbonKeyCode: 2, carbonModifiers: 256)
    let a = HotKeyBinding(action: .focusLeft, hotKey: left)
    let b = HotKeyBinding(action: .focusRight, hotKey: right)
    let c = HotKeyBinding(action: .focusLeft, hotKey: right)
    let d = HotKeyBinding(action: .focusRight, hotKey: left)
    var state = HotKeyRegistrations()
    var order = [String]()
    func apply(_ bindings: [HotKeyBinding], accept: Bool = true) {
      state.reconcile(bindings, resolve: { $0 }, unregister: { _ in order.append("remove") }, register: { _ in
        order.append("add")
        return accept
      })
    }
    apply([a, b])
    order = []
    apply([a, b])
    #expect(order.isEmpty)
    apply([c, d])
    #expect(order == ["remove", "remove", "add", "add"])
    apply([a, d])
    #expect(state.active == [.focusLeft: left])
    apply([d, a])
    #expect(state.active == [.focusRight: left])
    apply([])
    apply([a], accept: false)
    #expect(state.active.isEmpty)
    apply([a])
    #expect(state.active == [.focusLeft: left])
  }
}

extension EditorObservationTests {
  @Test
  func `a workspace-only external shortcut edit updates Magnet even when settings are unchanged`() async throws {
    let a = try #require(HotKey(parsing: "ctrl - a"))
    let b = try #require(HotKey(parsing: "ctrl - b"))
    let first = Workspace(name: "First", activateShortcut: a)
    let second = Workspace(name: "Second", activateShortcut: b)
    let state = HotKeysFeature.State()
    let config = state.$config
    config.withLock { $0 = AppConfig(profiles: [Profile(name: "Main", workspaces: [first, second])]) }
    let registrations = LockIsolated<[[HotKeyBinding]]>([])
    let store = Store(initialState: state) { HotKeysFeature() } withDependencies: {
      $0.hotKeys.events = { .finished }
      $0.hotKeys.register = { bindings in registrations.withValue { $0.append(bindings) } }
    }
    let observation = store.send(.onAppear(store.externalEvents))
    defer { observation.cancel() }
    for count in 1...2 {
      let deadline = ContinuousClock.now + .seconds(3)
      while registrations.value.count < count, ContinuousClock.now < deadline { await Task.yield() }
      try #require(registrations.value.count == count)
      if count == 1 {
        config.withLock {
          $0.mutateWorkspace(first.id) { $0.activateShortcut = b }
          $0.mutateWorkspace(second.id) { $0.activateShortcut = a }
        }
      }
    }
    #expect(registrations.value.map { $0.map(\.hotKey) } == [[a, b], [b, a]])
  }

  @Test
  func `watch identity ignores sibling writes and detects replacements even with equal contents`() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("config.toml")
    #expect(try AsyncConfigStore.watchMatches(file, descriptor: nil))
    let bytes = Data("config".utf8)
    try bytes.write(to: file)
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let descriptor = handle.fileDescriptor
    #expect(try AsyncConfigStore.watchMatches(file, descriptor: descriptor))
    try bytes.write(to: directory.appendingPathComponent("layouts.json"), options: .atomic)
    #expect(try AsyncConfigStore.watchMatches(file, descriptor: descriptor))
    try bytes.write(to: file, options: .atomic)
    #expect(try !AsyncConfigStore.watchMatches(file, descriptor: descriptor))
    try FileManager.default.removeItem(at: file)
    #expect(try !AsyncConfigStore.watchMatches(file, descriptor: descriptor))
  }
}

extension EditorObservationTests {
  @Test
  func `preview follows replacement tabs from title or focus alone and preserves unknown evidence`() async {
    let old = WindowKey(pid: 1, windowID: 10, bundleId: "a")
    let tab = WindowKey(pid: 1, windowID: 11, bundleId: "a")
    let relaunched = WindowKey(pid: 2, windowID: 11, bundleId: "a")
    let other = WindowKey(pid: 3, windowID: 20, bundleId: "b")
    let workspace = Workspace(
      name: "Docs",
      apps: [old, other].map { AppAssignment(bundleIdentifier: $0.bundleId, name: $0.bundleId) },
    )
    let state = WorkspaceLayoutFeature.State(workspaceId: workspace.id)
    state.$config.withLock { $0.profiles = [Profile(name: "Main", workspaces: [workspace])] }
    let demand = WindowTitleDemand()
    let reads = LockIsolated<[[String]]>([])
    let titleQueries = LockIsolated<[Set<WindowKey>]>([])
    let store = TestStore(initialState: state) { WorkspaceLayoutFeature() } withDependencies: {
      $0.windowObserver.previewUpdates = { ids in
        WindowPreviewUpdates(bundleIDs: ids, appEvents: .finished, demand: demand, demandChanged: { })
      }
      $0.windowSnapshot.discoverCapabilitiesAsync = { ids in
        let count = reads.withValue {
          $0.append(ids)
          return $0.count
        }
        switch count {
        case 1:
          return .value(.init(movableKeys: [old, other], resizableKeys: [old, other]))

        case 2:
          return .value(.init(movableKeys: [], resizableKeys: [], unclassifiedKeys: [tab]))

        case 3:
          return .value(.init(movableKeys: [relaunched], resizableKeys: [relaunched]))

        case 4:
          // A failed membership refresh does not erase the last confirmed
          // title. The independent bundle's next update makes this observable.
          demand.notify("b", .title(other))
          return .value(.init(movableKeys: [], resizableKeys: []))

        default:
          return .value(.init(movableKeys: [other], resizableKeys: [other], emptyBundleIds: ["a"]))
        }
      }
      $0.windowSnapshot.windowTitlesAsync = { keys in
        let count = titleQueries.withValue {
          $0.append(Set(keys))
          return $0.count
        }
        return .value(Dictionary(uniqueKeysWithValues: keys.map { ($0, "title-\(count)") }))
      }
    }
    store.exhaustivity = .off
    let initial = await store.send(.loadWindowTitles(bundleIds: ["a", "b"]))
    await store.receive(\.windowInfoLoaded)
    let generation = store.state.windowInfoRequestGeneration
    demand.notify("a", .title(tab))
    await store.receive(\.windowInfoLoaded)
    #expect(store.state.windowKeys == [tab, other])
    #expect(store.state.windowTitles[old] == nil)
    demand.notify("a", .focus(relaunched))
    await store.receive(\.windowInfoLoaded)
    #expect(store.state.windowKeys == [relaunched, other])
    demand.notify("a", .title(nil))
    await store.receive(\.windowInfoLoaded)
    #expect(store.state.windowTitles == [relaunched: "title-3", other: "title-4"])
    #expect(reads.value == [["a", "b"], ["a"], ["a"], ["a"]])
    #expect(titleQueries.value == [[old, other], [tab], [relaunched], [other]])
    await store.send(.editorClosed)
    await initial.finish()
    #expect(demand.requested.isEmpty)
    let reopened = await store.send(.loadWindowTitles(bundleIds: ["a", "b"]))
    await store.receive(\.windowInfoLoaded)
    await store.send(.windowInfoLoaded(workspaceId: workspace.id, generation: generation, titles: [old: "stale"], present: ["a"]))
    #expect(store.state.windowKeys == [other])
    #expect(store.state.emptyBundleIds == ["a"])
    await reopened.cancel()
    await store.finish()
    #expect(demand.requested.isEmpty)
  }

  @Test
  func `late title events cannot mask a coalesced replacement or resolve an unused AX element`() {
    let old = WindowKey(pid: 1, windowID: 10, bundleId: "a")
    let replacement = WindowKey(pid: 1, windowID: 11, bundleId: "a")
    var changes = WindowPreviewUpdates.Changes()
    changes.record(.title(replacement), for: "a")
    changes.record(.title(old), for: "a")
    #expect(changes.membership == ["a"])
    let demand = WindowTitleDemand()
    func unexpected() -> WindowKey? {
      Issue.record("Unused AX element resolved")
      return nil
    }
    demand.notify("a", .title(unexpected()))
  }
}
