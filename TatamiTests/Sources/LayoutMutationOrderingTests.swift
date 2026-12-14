// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

struct LayoutMutationOrderingTests {
  @Test
  func `delayed layout writes cannot overwrite an edit clear copy or removal`() async {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = LayoutStore(fileURL: directory.appendingPathComponent("layouts.json"))
    let client = LayoutStoreClient.live(store: store)
    let source = UUID()
    let id = UUID()
    let first = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "first", occurrence: 0)))
    let second = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "second", occurrence: 0)))
    await client.writer(for: [source]).save(source, second)
    do {
      let stale = client.writer(for: [id])
      await client.writer(for: [id]).save(id, second)
      await stale.save(id, first)
      #expect(await client.load(id) == second)

      let oldSave = client.writer(for: [id])
      await client.writer(for: [id]).clear(id)
      await oldSave.save(id, first)
      #expect(await client.load(id) == nil)

      let oldClear = client.writer(for: [id])
      #expect(await client.writer(for: [id]).copyLayouts([source: id]))
      await oldClear.clear(id)
      #expect(await client.load(id) == second)

      let oldCopy = client.writer(for: [id])
      #expect(await client.writer(for: [id]).removeLayouts([id]))
      #expect(await oldCopy.copyLayouts([source: id]) == false)
      #expect(await client.load(id) == nil)
    }
    #expect(store.revisions.activeWorkspaceCount == 0)
  }

  @Test
  func `failed disk replacement preserves the prior cache and rejects late obsolete work`() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("layouts.json")
    let client = LayoutStoreClient.live(store: LayoutStore(fileURL: url))
    let id = UUID()
    let saved = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "saved", occurrence: 0)))
    let obsolete = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "obsolete", occurrence: 0)))
    let latest = LayoutSnapshot(tree: .leaf(SlotID(bundleId: "latest", occurrence: 0)))
    let reports = LockIsolated<[String]>([])
    try await withDependencies {
      $0.errorReporter.report = { domain, _, _ in reports.withValue { $0.append(domain) } }
      $0.errorReporter.resolve = { _ in }
    } operation: {
      await client.writer(for: [id]).save(id, saved)
      let stale = client.writer(for: [id])
      let backup = directory.appendingPathComponent("prior.json")
      try FileManager.default.moveItem(at: url, to: backup)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
      await client.writer(for: [id]).save(id, latest)
      #expect(reports.value == ["Layouts"])
      #expect(await client.load(id) == saved)
      try FileManager.default.removeItem(at: url)
      try FileManager.default.moveItem(at: backup, to: url)
      await stale.save(id, obsolete)
      #expect(await client.load(id) == saved)
      #expect(await LayoutStore(fileURL: url).load(workspaceId: id) == saved)
      await client.writer(for: [id]).save(id, latest)
      #expect(await LayoutStore(fileURL: url).load(workspaceId: id) == latest)
    }
  }

  @Test
  func `cancelled queued work never writes and releases its revision`() async {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = LayoutStore(fileURL: directory.appendingPathComponent("layouts.json"))
    let client = LayoutStoreClient.live(store: store)
    let id = UUID()
    let gate = AsyncStream<Void>.makeStream()
    let task = Task { [writer = client.writer(for: [id])] in
      for await _ in gate.stream { break }
      await writer.save(id, LayoutSnapshot(tree: .leaf(SlotID(bundleId: "cancelled", occurrence: 0))))
    }
    task.cancel()
    gate.continuation.finish()
    await task.value
    #expect(await client.load(id) == nil)
    #expect(store.revisions.activeWorkspaceCount == 0)
  }

  @Test
  @MainActor
  func `a blocked layout write cannot hold up activation or the focus tail`() async {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.editor")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(bundleIdentifier: key.bundleId, name: "Editor")])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock { $0.profiles = [Profile(name: "Main", workspaces: [workspace])] }
    let display = DisplayName("Monitor")
    state.connectedDisplays = [display]
    let writes = LockIsolated(0)
    let applied = LockIsolated(false)
    let gate = AsyncStream<Void>.makeStream()
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.current = { display }
      $0.windowSnapshot.cachedKeysOnlyAsync = { _, _ in .hit([key]) }
      $0.windowTiler.apply = { _ in applied.setValue(true) }
      $0.layoutStore.save = { _, _ in
        #expect(applied.value)
        writes.withValue { $0 += 1 }
        for await _ in gate.stream { break }
      }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.activate(workspaceId: workspace.id, setFocus: true))
    await store.receive(\.activationLayoutApplied)
    await store.receive(\.activationTailFinished)
    #expect(!store.state.isActivating)
    #expect(store.state.activeWorkspace(on: display) == workspace.id)
    gate.continuation.finish()
    await store.finish()
    #expect(writes.value == 1)
    await store.send(.activationLayoutApplied(workspaceId: workspace.id, generation: 1))
    await store.finish()
    #expect(writes.value == 1)
  }
}
