// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Dependencies
import DependenciesMacros
import Foundation
import os
import OSLog
import YYJSON

// MARK: - LayoutStoreClient

/// Persists per-workspace BSP layout snapshots so every workspace keeps its
/// split axes + ratios across app restarts. Snapshots are keyed by workspace
/// UUID and store a
/// `BSPNode<String>` (bundle-id leaves) — `WindowKey`s are process-
/// scoped and meaningless after a restart, so we serialize the shape
/// and re-hydrate it against live windows on the next activation.
@DependencyClient
struct LayoutStoreClient: Sendable {
  var save: @Sendable (UUID, LayoutSnapshot) async -> Void
  var load: @Sendable (UUID) async -> LayoutSnapshot?
  var clear: @Sendable (UUID) async -> Void
  /// Copy zero or more workspace snapshots with one atomic map write. A source
  /// without a saved snapshot is a successful no-op for that pair.
  var copyLayouts: @Sendable ([UUID: UUID]) async -> Bool = { _ in false }
  /// Remove multiple snapshots with one atomic map write.
  var removeLayouts: @Sendable ([UUID]) async -> Bool = { _ in false }

  /// Capture ordering before a reducer returns an effect. A test client with
  /// individual closure overrides has no backing file or revision registry.
  var reserveWrite: (@Sendable (Set<UUID>) -> LayoutStoreClient)?

  func writer(for destinations: Set<UUID>) -> LayoutStoreClient {
    reserveWrite?(destinations) ?? self
  }
}

// MARK: - LayoutSnapshot

/// On-disk shape of one workspace's tiling memory. Stores the BSP layout keyed
/// by `SlotID` (bundle id + windowID-rank occurrence) so two windows of one app
/// keep distinct, arrangeable positions, plus which slots were fullscreen-zoomed
/// at save time. Parent-zoom (per-leaf, single-tile) is carried by the leaf
/// itself inside `tree`.
public struct LayoutSnapshot: Codable, Hashable, Sendable {

  // MARK: Lifecycle

  public init(tree: BSPNode<SlotID>, fullscreenZoomedSlots: [SlotID] = []) {
    version = Self.currentVersion
    self.tree = tree
    self.fullscreenZoomedSlots = fullscreenZoomedSlots
  }

  init(
    liveTree: BSPNode<WindowKey>,
    fullscreenZoomed: Set<WindowKey>,
    unresolvedSlots: Set<SlotID> = [],
  ) {
    let slots = slotAssignment(liveTree.windows)
    self.init(
      tree: liveTree.mapWindows { slots[$0]! },
      fullscreenZoomedSlots: Set(fullscreenZoomed.compactMap { slots[$0] })
        .union(unresolvedSlots)
        .sorted { ($0.bundleId, $0.occurrence) < ($1.bundleId, $1.occurrence) },
    )
  }

  // MARK: Public

  public static let currentVersion = 2

  /// Schema version. Absent/1 on disk = the legacy bundle-id shape
  /// (`BSPNode<String>` + `fullscreenZoomedBundleIds`), migrated on read.
  public var version: Int
  public var tree: BSPNode<SlotID>
  /// Slots that were *fullscreen*-zoomed at save time. Tatami-specific
  /// multi-window fullscreen: each renders at the workspace work area and is
  /// excluded from the rest of the tree's layout. SlotID-keyed (not a bundle-id
  /// count list) so which window of an app is zoomed is unambiguous.
  public var fullscreenZoomedSlots: [SlotID]

  // MARK: Internal

  /// Migrate a legacy v1 snapshot (bundle-id tree + bundle-id zoom list) to v2.
  /// Occurrence is assigned by per-bundle appearance order in tree traversal,
  /// via `tokenized()` so a stacked leaf's list/order stay paired; zoom entries
  /// map to the Nth occurrence of their bundle by the same order.
  static func migratedFromV1(tree legacy: BSPNode<String>, zoomedBundleIds: [String]) -> LayoutSnapshot {
    let (tokenized, back) = legacy.tokenized()
    var counts = [String: Int]()
    var slotForToken = [Int: SlotID]()
    for token in tokenized.windows {
      let bundleId = back[token]!
      let occurrence = counts[bundleId, default: 0]
      counts[bundleId] = occurrence + 1
      slotForToken[token] = SlotID(bundleId: bundleId, occurrence: occurrence)
    }
    let slotTree = tokenized.mapWindows { slotForToken[$0]! }
    var zoomCounts = [String: Int]()
    let zoomSlots = zoomedBundleIds.map { bundleId -> SlotID in
      let occurrence = zoomCounts[bundleId, default: 0]
      zoomCounts[bundleId] = occurrence + 1
      return SlotID(bundleId: bundleId, occurrence: occurrence)
    }
    return LayoutSnapshot(tree: slotTree, fullscreenZoomedSlots: zoomSlots)
  }

  /// Exact surviving identities retain their slots. Assign each new window to
  /// at most one vacant occurrence of the same app, in deterministic ID order.
  /// Retired bindings remain available so a temporarily hidden window can
  /// reclaim its original slot on a later discovery.
  func restorationBindings(
    keys: [WindowKey],
    retaining previous: [SlotID: WindowKey],
  ) -> [SlotID: WindowKey] {
    let live = Set(keys)
    var bindings = previous
    let assigned = Set(previous.values.filter { live.contains($0) })
    var available = keys.filter { !assigned.contains($0) }
      .sorted { ($0.windowID, $0.pid) < ($1.windowID, $1.pid) }
    for slot in tree.windows.sorted(by: {
      ($0.bundleId, $0.occurrence) < ($1.bundleId, $1.occurrence)
    }) {
      if let key = bindings[slot], live.contains(key) {
        continue
      }
      guard let index = available.firstIndex(where: { $0.bundleId == slot.bundleId }) else { continue }
      let key = available.remove(at: index)
      bindings[slot] = key
    }
    return bindings
  }

}

// MARK: - MigratingSnapshot

/// Per-entry decoder: reads a v2 snapshot, or migrates a legacy v1 one. Wrapped
/// so a single unreadable entry can be skipped (see `readMap`) instead of
/// resetting every workspace's layout.
private struct MigratingSnapshot: Decodable {

  // MARK: Lifecycle

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
    if version >= 2 {
      let tree = try container.decode(BSPNode<SlotID>.self, forKey: .tree)
      let zoom = try container.decodeIfPresent([SlotID].self, forKey: .fullscreenZoomedSlots) ?? []
      snapshot = LayoutSnapshot(tree: tree, fullscreenZoomedSlots: zoom)
    } else {
      let legacyTree = try container.decode(BSPNode<String>.self, forKey: .tree)
      let legacyZoom = try container.decodeIfPresent([String].self, forKey: .fullscreenZoomedBundleIds) ?? []
      snapshot = LayoutSnapshot.migratedFromV1(tree: legacyTree, zoomedBundleIds: legacyZoom)
    }
  }

  // MARK: Internal

  let snapshot: LayoutSnapshot

  // MARK: Private

  private enum CodingKeys: String, CodingKey {
    case version
    case tree
    case fullscreenZoomedSlots
    case fullscreenZoomedBundleIds
  }

}

// MARK: - ResilientSnapshotMap

/// Decodes the whole `layouts.json` map, skipping any single entry that fails
/// to decode/migrate instead of letting one bad workspace reset all of them.
/// The top-level decode still throws if the file isn't a JSON object at all.
private struct ResilientSnapshotMap: Decodable {

  // MARK: Lifecycle

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: AnyKey.self)
    var out = [String: LayoutSnapshot]()
    var dropped = [String]()
    for key in container.allKeys {
      if let entry = try? container.decode(MigratingSnapshot.self, forKey: key) {
        out[key.stringValue] = entry.snapshot
      } else {
        dropped.append(key.stringValue)
      }
    }
    map = out
    skipped = dropped
  }

  // MARK: Internal

  let map: [String: LayoutSnapshot]
  let skipped: [String]

  // MARK: Private

  private struct AnyKey: CodingKey {
    init(stringValue: String) {
      self.stringValue = stringValue
    }

    init?(intValue _: Int) {
      nil
    }

    var stringValue: String

    var intValue: Int? {
      nil
    }
  }

}

// MARK: - LayoutStoreClient + DependencyKey

extension LayoutStoreClient: DependencyKey {
  static let liveValue = live(store: LayoutStore())

  static let testValue = LayoutStoreClient(
    save: { _, _ in },
    load: { _ in nil },
    clear: { _ in },
    copyLayouts: { _ in true },
    removeLayouts: { _ in true },
    reserveWrite: nil,
  )
  static let previewValue = testValue

  static func live(store: LayoutStore, revision: LayoutRevision? = nil) -> LayoutStoreClient {
    LayoutStoreClient(
      save: { id, snapshot in await store.save(workspaceId: id, snapshot: snapshot, revision: revision) },
      load: { id in await store.load(workspaceId: id) },
      clear: { id in await store.clear(workspaceId: id, revision: revision) },
      copyLayouts: { mapping in await store.copyLayouts(mapping, revision: revision) },
      removeLayouts: { ids in await store.removeLayouts(ids, revision: revision) },
      reserveWrite: { ids in live(store: store, revision: store.revisions.reserve(ids)) },
    )
  }
}

extension DependencyValues {
  var layoutStore: LayoutStoreClient {
    get { self[LayoutStoreClient.self] }
    set { self[LayoutStoreClient.self] = newValue }
  }
}

// MARK: - LayoutRevisions

/// An effect may begin after a newer one has already committed. Keep an
/// ordering fence only while there are outstanding intents for that ID.
/// Reservation and retirement never wait for the serial file executor.
final class LayoutRevisions: Sendable {

  // MARK: Internal

  var activeWorkspaceCount: Int {
    state.withLock { $0.entries.count }
  }

  func reserve(_ ids: Set<UUID>) -> LayoutRevision {
    state.withLock { state in
      state.sequence += 1
      for id in ids { state.entries[id, default: Entry()].outstanding += 1 }
      return LayoutRevision(owner: self, ids: ids, sequence: state.sequence)
    }
  }

  /// Admit the whole transaction or none. The serial store calls this at
  /// the last synchronous boundary before reading or modifying its map.
  /// A failed write leaves the durable cache untouched but cannot authorize
  /// an older delayed edit to replace the last good snapshot.
  func admit(_ revision: LayoutRevision?, for ids: Set<UUID>) -> Bool {
    let revision = revision ?? reserve(ids)
    precondition(revision.owner === self && revision.ids == ids)
    // The revision's final release takes the same admission lock.
    defer { withExtendedLifetime(revision) { } }
    return state.withLock { state in
      guard ids.allSatisfy({ state.entries[$0, default: Entry()].accepted < revision.sequence }) else { return false }
      for id in ids { state.entries[id, default: Entry()].accepted = revision.sequence }
      return true
    }
  }

  // MARK: Fileprivate

  fileprivate func release(_ ids: Set<UUID>) {
    state.withLock { state in
      for id in ids {
        guard var entry = state.entries[id] else { continue }
        entry.outstanding -= 1
        state.entries[id] = entry.outstanding == 0 ? nil : entry
      }
    }
  }

  // MARK: Private

  private struct Entry {
    var outstanding = 0
    var accepted: UInt64 = 0
  }

  private struct State {
    var sequence: UInt64 = 0
    var entries = [UUID: Entry]()
  }

  private let state = OSAllocatedUnfairLock(initialState: State())

}

// MARK: - LayoutRevision

final class LayoutRevision: Sendable {

  // MARK: Lifecycle

  fileprivate init(owner: LayoutRevisions, ids: Set<UUID>, sequence: UInt64) {
    self.owner = owner
    self.ids = ids
    self.sequence = sequence
  }

  deinit { owner.release(ids) }

  // MARK: Fileprivate

  fileprivate let owner: LayoutRevisions
  fileprivate let ids: Set<UUID>
  fileprivate let sequence: UInt64

}

// MARK: - LayoutStore

/// Single JSON file (`layouts.json`) next to `config.toml`, holding a
/// `[workspaceUUID: LayoutSnapshot]` map. The actor's serial executor
/// is the only writer/reader, so concurrent activations can't race on
/// the file. The whole map is small (one snapshot per workspace) so a
/// full rewrite per save is fine.
actor LayoutStore {

  // MARK: Lifecycle

  init(fileURL: URL = ConfigLocation.directory.appendingPathComponent("layouts.json", isDirectory: false)) {
    self.fileURL = fileURL
  }

  // MARK: Internal

  nonisolated let revisions = LayoutRevisions()

  nonisolated var unownedExecutor: UnownedSerialExecutor {
    executor.asUnownedSerialExecutor()
  }

  func save(workspaceId: UUID, snapshot: LayoutSnapshot, revision: LayoutRevision? = nil) {
    guard !Task.isCancelled, revisions.admit(revision, for: [workspaceId]) else { return }
    guard var map = loadedMap() else { return }
    guard map[workspaceId.uuidString] != snapshot else { return }
    map[workspaceId.uuidString] = snapshot
    guard writeMap(map) else { return }
    cachedMap = map
  }

  func load(workspaceId: UUID) -> LayoutSnapshot? {
    loadedMap()?[workspaceId.uuidString]
  }

  func clear(workspaceId: UUID, revision: LayoutRevision? = nil) {
    _ = removeLayouts([workspaceId], revision: revision)
  }

  func removeLayouts(_ workspaceIDs: [UUID], revision: LayoutRevision? = nil) -> Bool {
    guard revisions.admit(revision, for: Set(workspaceIDs)) else { return false }
    guard var map = loadedMap() else { return false }
    var changed = false
    for id in workspaceIDs {
      changed = map.removeValue(forKey: id.uuidString) != nil || changed
    }
    guard changed else { return true }
    guard writeMap(map) else { return false }
    cachedMap = map
    return true
  }

  func copyLayouts(_ mapping: [UUID: UUID], revision: LayoutRevision? = nil) -> Bool {
    guard !Task.isCancelled, revisions.admit(revision, for: Set(mapping.values)) else { return false }
    guard let current = loadedMap() else { return false }
    var updated = current
    for (source, destination) in mapping {
      if let snapshot = current[source.uuidString] {
        updated[destination.uuidString] = snapshot
      }
    }
    guard updated != current else { return true }
    guard writeMap(updated) else { return false }
    cachedMap = updated
    return true
  }

  // MARK: Private

  private let executor = DispatchSerialQueue(label: "dev.PangMo5.Tatami.LayoutStore", qos: .utility)

  private let fileURL: URL
  /// In-memory source of truth, read from disk once; saves write through.
  /// Re-reading + re-decoding the whole file before every save was pure
  /// disk churn (one full decode per committed resize/drag/BSP operation).
  private var cachedMap: [String: LayoutSnapshot]?

  private func loadedMap() -> [String: LayoutSnapshot]? {
    if let cachedMap {
      return cachedMap
    }
    guard let loaded = readMap() else { return nil }
    cachedMap = loaded
    return loaded
  }

  private func readMap() -> [String: LayoutSnapshot]? {
    @Dependency(\.errorReporter) var reporter
    let data: Data
    do {
      data = try Data(contentsOf: fileURL)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      // Only a missing file establishes an empty first-run snapshot.
      reporter.resolve("Layouts")
      return [:]
    } catch {
      reportReadFailure(error)
      return nil
    }
    do {
      // Decode per entry (v2 or migrated-v1) so one unreadable workspace is
      // skipped rather than resetting every workspace's layout.
      let decoded = try YYJSONDecoder().decode(ResilientSnapshotMap.self, from: data)
      if decoded.skipped.isEmpty {
        reporter.resolve("Layouts")
      } else {
        // Not silent: a skipped entry is a real (partial) loss, surface it.
        reporter.report(
          "Layouts",
          String(
            localized:
            "\(decoded.skipped.count) workspace layout(s) could not be read and were reset"
          ),
          "workspaceIds: \(decoded.skipped.joined(separator: ", "))",
        )
      }
      return decoded.map
    } catch {
      reportReadFailure(error)
      return nil
    }
  }

  private func reportReadFailure(_ error: any Error) {
    @Dependency(\.errorReporter) var reporter
    reporter.report(
      "Layouts",
      String(localized: "layouts.json could not be read — saved layouts reset"),
      ErrorReportClient.describe(error),
    )
  }

  private func writeMap(_ map: [String: LayoutSnapshot]) -> Bool {
    @Dependency(\.errorReporter) var reporter
    do {
      try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      let data = try YYJSONEncoder().encode(map)
      try data.write(to: fileURL, options: .atomic)
      reporter.resolve("Layouts")
      return true
    } catch {
      logger.error("layout save failed: \(error.localizedDescription, privacy: .public)")
      reporter.report(
        "Layouts",
        String(localized: "layouts.json could not be saved — layout changes won't persist"),
        ErrorReportClient.describe(error),
      )
      return false
    }
  }

}

private let logger = Logger(subsystem: "dev.PangMo5.Tatami", category: "LayoutStore")
