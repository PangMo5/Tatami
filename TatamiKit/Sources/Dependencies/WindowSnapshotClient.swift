// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import CoreGraphics
import Dependencies
import DependenciesMacros
import DequeModule
import Foundation

/// Performs only the synchronous AX messaging portion of focused-window
/// resolution. The async dependency runs this on a per-process serial worker
/// so the main event loop and unrelated apps remain available when one app is
/// busy.
private func resolveFocusedWindowKey(pid: pid_t, bundleId: String) -> WindowKey? {
  let axApp = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(axApp, 0.25)
  var raw: CFTypeRef?
  guard
    AXUIElementCopyAttributeValue(
      axApp,
      kAXFocusedWindowAttribute as CFString,
      &raw,
    ) == .success,
    let value = raw,
    CFGetTypeID(value) == AXUIElementGetTypeID()
  else { return nil }
  let window = value as! AXUIElement
  AXUIElementSetMessagingTimeout(window, 0.25)
  return WindowKey(
    axWindow: window,
    pid: pid,
    bundleId: bundleId,
  )
}

/// A preserved app's last AX focus can still point to its document while that
/// document is behind the active workspace. Require a visible normal-level
/// focused window and verify its app owns the frontmost normal surface at its
/// center. Elevated controls and other displays do not count as work focus.
func isForegroundWorkWindow(_ key: WindowKey, in windows: [WindowServerWindow]) -> Bool {
  guard
    let focused = windows.first(where: { $0.id == key.windowID && $0.surface.ownerPID == key.pid }),
    focused.surface.layer == 0,
    focused.alpha > 0,
    focused.surface.frame.width > 1,
    focused.surface.frame.height > 1
  else { return false }
  let center = CGPoint(x: focused.surface.frame.midX, y: focused.surface.frame.midY)
  return windows.first(where: {
    $0.surface.layer == 0 && $0.alpha > 0
      && $0.surface.frame.width > 1 && $0.surface.frame.height > 1
      && $0.surface.frame.contains(center)
  })?.surface.ownerPID == key.pid
}

private func liveFrontmostWorkWindow(_ bundleId: String, expectedPID: pid_t) async -> WindowKey? {
  guard
    let app = NSWorkspace.shared.frontmostApplication,
    app.bundleIdentifier == bundleId,
    let pid = await applicationProcessIdentifier(app),
    expectedPID <= 0 || expectedPID == pid,
    !Task.isCancelled
  else { return nil }
  let cancellation = AXReadCancellationFlag()
  let key: WindowKey? = await withTaskCancellationHandler {
    await withCheckedContinuation { continuation in
      windowReadAXQueues.enqueue(for: pid) {
        guard
          !cancellation.isCancelled,
          let key = resolveFocusedWindowKey(pid: pid, bundleId: bundleId)
        else {
          continuation.resume(returning: nil)
          return
        }
        let windows = readWindowServerWindows([.optionOnScreenOnly, .excludeDesktopElements])
        continuation.resume(returning: !cancellation.isCancelled && isForegroundWorkWindow(key, in: windows) ? key : nil)
      }
    }
  } onCancel: { cancellation.cancel() }
  guard
    !Task.isCancelled,
    !app.isTerminated,
    NSWorkspace.shared.frontmostApplication?.isEqual(app) == true
  else { return nil }
  return key
}

// MARK: - FrontmostAppIdentity

private struct FrontmostAppIdentity: Sendable {
  var pid: pid_t
  var bundleId: String
}

private let windowReadAXQueues = AXPIDSerialQueueRegistry(
  label: "dev.PangMo5.Tatami.ax-window-read"
)

private let windowMetadataAXQueue = DispatchQueue(
  label: "dev.PangMo5.Tatami.ax-window-metadata",
  qos: .userInitiated,
)

// MARK: - WindowDiscoveryRequest

struct WindowDiscoveryRequest: Sendable {
  struct Process: Hashable, Sendable {
    var bundleId: String
    var pid: pid_t
  }

  var processes: [Process]
  /// Global epoch used only to filter the result at commit.
  var scanStartEpoch: UInt64
  /// Per-bundle generations distinguish a real state change from another
  /// consumer joining the same PID scan. Only the former requests a trailing
  /// refresh.
  var invalidationGenerations: [String: UInt64]

  func invalidationGeneration(for process: Process) -> UInt64 {
    invalidationGenerations[process.bundleId, default: 0]
  }
}

// MARK: - WindowDiscoveryCoordinator

/// Each target PID executes at most one capability-complete AX scan at a time.
/// Requests for different eligibility views or overlapping bundle groups share
/// that process flight, while unrelated PIDs remain free to progress in
/// parallel. A newer invalidation queues one trailing scan; merely adding
/// another waiter does not.
actor WindowDiscoveryCoordinator {

  // MARK: Lifecycle

  init(scan: Scan? = nil) {
    self.scan = scan ?? { process, _, sls, cancellation in
      await withCheckedContinuation { continuation in
        windowReadAXQueues.enqueue(for: process.pid) {
          continuation.resume(
            returning: cancellation.isCancelled
              ? WindowCapabilityDiscovery()
              : discoverWindowCapabilities(
                forBundleIds: [process.bundleId],
                pidsByBundle: [process.bundleId: [process.pid]],
                sls: sls,
                isCancelled: { cancellation.isCancelled },
              )
          )
        }
      }
    }
  }

  // MARK: Internal

  typealias Scan = @Sendable (
    _ process: WindowDiscoveryRequest.Process,
    _ invalidationGeneration: UInt64,
    _ sls: SLSClient,
    _ cancellation: WindowDiscoveryCancellation,
  ) async -> WindowCapabilityDiscovery

  func discover(
    _ request: WindowDiscoveryRequest,
    sls: SLSClient,
  ) async throws -> WindowCapabilityDiscovery {
    guard !request.processes.isEmpty else {
      return WindowCapabilityDiscovery()
    }

    return try await withThrowingTaskGroup(
      of: (Int, WindowCapabilityDiscovery).self
    ) { group in
      for (index, process) in request.processes.enumerated() {
        group.addTask {
          let discovery = try await self.discover(
            process,
            invalidationGeneration: request.invalidationGeneration(for: process),
            sls: sls,
          )
          return (index, discovery)
        }
      }

      var ordered = [WindowCapabilityDiscovery?](
        repeating: nil,
        count: request.processes.count,
      )
      for try await (index, discovery) in group {
        ordered[index] = discovery
      }
      return Self.merge(ordered.compactMap { $0 })
    }
  }

  func inFlightWaiterCount(
    for process: WindowDiscoveryRequest.Process
  ) -> Int {
    inFlight[process]?.waiters.count ?? 0
  }

  // MARK: Private

  private struct PendingRefresh {
    var invalidationGeneration: UInt64
    var sls: SLSClient
  }

  private struct InFlight {
    var generation: UInt64
    var invalidationGeneration: UInt64
    var task: Task<WindowCapabilityDiscovery, Never>
    var cancellation: AXReadCancellationFlag
    var pendingRefresh: PendingRefresh?
    var waiters = [UUID: CheckedContinuation<WindowCapabilityDiscovery, any Error>]()
  }

  private let scan: Scan
  private var generation: UInt64 = 0
  private var inFlight = [WindowDiscoveryRequest.Process: InFlight]()

  private nonisolated static func merge(
    _ discoveries: [WindowCapabilityDiscovery]
  ) -> WindowCapabilityDiscovery {
    var merged = WindowCapabilityDiscovery()
    for discovery in discoveries {
      merged.movableKeys += discovery.movableKeys
      merged.resizableKeys += discovery.resizableKeys
      merged.unreachable.formUnion(discovery.unreachable)
      merged.retained.formUnion(discovery.retained)
      merged.unclassifiedKeys += discovery.unclassifiedKeys
    }
    if !merged.unreachable.isEmpty {
      merged.movableKeys.removeAll {
        merged.unreachable.contains($0.bundleId)
      }
      merged.resizableKeys.removeAll {
        merged.unreachable.contains($0.bundleId)
      }
      merged.unclassifiedKeys.removeAll { merged.unreachable.contains($0.bundleId) }
    }
    merged.retained.subtract(merged.movableKeys.map(\.windowID))
    return merged
  }

  private func discover(
    _ process: WindowDiscoveryRequest.Process,
    invalidationGeneration: UInt64,
    sls: SLSClient,
  ) async throws -> WindowCapabilityDiscovery {
    let waiterID = UUID()
    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      return try await withCheckedThrowingContinuation { continuation in
        register(
          continuation,
          id: waiterID,
          process: process,
          invalidationGeneration: invalidationGeneration,
          sls: sls,
        )
      }
    } onCancel: {
      Task {
        await self.cancelWaiter(id: waiterID, process: process)
      }
    }
  }

  private func makeInFlight(
    _ process: WindowDiscoveryRequest.Process,
    invalidationGeneration: UInt64,
    sls: SLSClient,
    waiters: [UUID: CheckedContinuation<WindowCapabilityDiscovery, any Error>] = [:],
  ) -> InFlight {
    generation &+= 1
    let currentGeneration = generation
    let cancellation = AXReadCancellationFlag()
    let scan = scan
    let task = Task {
      await scan(
        process,
        invalidationGeneration,
        sls,
        WindowDiscoveryCancellation {
          cancellation.isCancelled || Task.isCancelled
        },
      )
    }
    return InFlight(
      generation: currentGeneration,
      invalidationGeneration: invalidationGeneration,
      task: task,
      cancellation: cancellation,
      pendingRefresh: nil,
      waiters: waiters,
    )
  }

  private func register(
    _ continuation: CheckedContinuation<WindowCapabilityDiscovery, any Error>,
    id: UUID,
    process: WindowDiscoveryRequest.Process,
    invalidationGeneration: UInt64,
    sls: SLSClient,
  ) {
    if var existing = inFlight[process] {
      if invalidationGeneration > existing.invalidationGeneration {
        if let pending = existing.pendingRefresh {
          if invalidationGeneration > pending.invalidationGeneration {
            existing.pendingRefresh = PendingRefresh(
              invalidationGeneration: invalidationGeneration,
              sls: sls,
            )
          }
        } else {
          existing.pendingRefresh = PendingRefresh(
            invalidationGeneration: invalidationGeneration,
            sls: sls,
          )
        }
      }
      existing.waiters[id] = continuation
      inFlight[process] = existing
      return
    }

    var entry = makeInFlight(
      process,
      invalidationGeneration: invalidationGeneration,
      sls: sls,
    )
    entry.waiters[id] = continuation
    inFlight[process] = entry
    observeCompletion(
      process: process,
      generation: entry.generation,
      task: entry.task,
    )
  }

  private func observeCompletion(
    process: WindowDiscoveryRequest.Process,
    generation: UInt64,
    task: Task<WindowCapabilityDiscovery, Never>,
  ) {
    Task {
      let result = await task.value
      scanCompleted(
        process: process,
        generation: generation,
        result: result,
      )
    }
  }

  private func scanCompleted(
    process: WindowDiscoveryRequest.Process,
    generation: UInt64,
    result: WindowCapabilityDiscovery,
  ) {
    guard let current = inFlight[process], current.generation == generation
    else { return }

    if let pending = current.pendingRefresh, !current.waiters.isEmpty {
      let trailing = makeInFlight(
        process,
        invalidationGeneration: pending.invalidationGeneration,
        sls: pending.sls,
        waiters: current.waiters,
      )
      inFlight[process] = trailing
      observeCompletion(
        process: process,
        generation: trailing.generation,
        task: trailing.task,
      )
      return
    }

    inFlight[process] = nil
    for continuation in current.waiters.values {
      continuation.resume(returning: result)
    }
  }

  private func cancelWaiter(
    id: UUID,
    process: WindowDiscoveryRequest.Process,
  ) {
    guard
      var current = inFlight[process],
      let continuation = current.waiters.removeValue(forKey: id)
    else { return }

    continuation.resume(throwing: CancellationError())
    if current.waiters.isEmpty {
      current.cancellation.cancel()
      current.task.cancel()
      inFlight[process] = nil
    } else {
      inFlight[process] = current
    }
  }

}

private func makeWindowDiscoveryRequest(
  bundleIds: [String],
  cache: WindowKeyCache,
) async -> WindowDiscoveryRequest {
  let (scanStartEpoch, invalidationGenerations) = await MainActor.run {
    (cache.currentInvalidationEpoch, cache.invalidationGenerations(for: bundleIds))
  }
  let pids = await runningPIDsByBundle(bundleIds)
  var seen = Set<WindowDiscoveryRequest.Process>()
  return WindowDiscoveryRequest(
    processes: bundleIds.flatMap { bundleId in
      (pids[bundleId] ?? []).map {
        WindowDiscoveryRequest.Process(bundleId: bundleId, pid: $0)
      }
    }.filter { seen.insert($0).inserted },
    scanStartEpoch: scanStartEpoch,
    invalidationGenerations: invalidationGenerations,
  )
}

private func liveFocusedWindowKeyAsync() async -> WindowKey? {
  guard
    let app = NSWorkspace.shared.frontmostApplication,
    let bundleId = app.bundleIdentifier,
    let pid = await applicationProcessIdentifier(app),
    !Task.isCancelled,
    NSWorkspace.shared.frontmostApplication?.isEqual(app) == true
  else { return nil }
  let identity = FrontmostAppIdentity(pid: pid, bundleId: bundleId)
  let key = await resolveFocusedWindowKeyAsync(identity)
  guard !Task.isCancelled, NSWorkspace.shared.frontmostApplication?.isEqual(app) == true else { return nil }
  return key
}

private func resolveFocusedWindowKeyAsync(
  _ identity: FrontmostAppIdentity
) async -> WindowKey? {
  let cancellation = AXReadCancellationFlag()
  return await withTaskCancellationHandler {
    await withCheckedContinuation { continuation in
      windowReadAXQueues.enqueue(for: identity.pid) {
        let resolved =
          cancellation.isCancelled
            ? nil
            : resolveFocusedWindowKey(
              pid: identity.pid,
              bundleId: identity.bundleId,
            )
        continuation.resume(
          returning: cancellation.isCancelled ? nil : resolved
        )
      }
    }
  } onCancel: {
    cancellation.cancel()
  }
}

/// Resolve exact identities from one AX enumeration of the owning process.
/// This also covers floating windows selected by MRU restoration.
private func liveWindowFrames(
  pid: pid_t,
  ids: Set<CGWindowID>,
  cancellation: AXReadCancellationFlag,
) -> [CGWindowID: CGRect] {
  guard !cancellation.isCancelled, !ids.isEmpty else { return [:] }
  let axApp = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(axApp, 0.25)
  var raw: CFTypeRef?
  guard
    AXUIElementCopyAttributeValue(
      axApp,
      kAXWindowsAttribute as CFString,
      &raw,
    ) == .success,
    let windows = raw as? [AXUIElement]
  else { return [:] }
  var frames = [CGWindowID: CGRect]()
  for window in windows {
    guard !cancellation.isCancelled else { return [:] }
    var wid: CGWindowID = 0
    guard _AXUIElementGetWindow(window, &wid) == .success, ids.contains(wid) else { continue }
    AXUIElementSetMessagingTimeout(window, 0.25)
    frames[wid] = AXWindowGeometry.frame(of: window)
    if frames.count == ids.count {
      break
    }
  }
  return frames
}

private func liveWindowFramesAsync(pid: pid_t, ids: Set<CGWindowID>) async -> [CGWindowID: CGRect] {
  let cancellation = AXReadCancellationFlag()
  return await withTaskCancellationHandler {
    await withCheckedContinuation { continuation in
      windowReadAXQueues.enqueue(for: pid) {
        let frames = liveWindowFrames(pid: pid, ids: ids, cancellation: cancellation)
        continuation.resume(returning: cancellation.isCancelled ? [:] : frames)
      }
    }
  } onCancel: {
    cancellation.cancel()
  }
}

/// Validate cached/discovered identities against WindowServer without
/// requiring them to be on screen. A hidden window being unhidden is live
/// before `.optionOnScreenOnly` publishes it; checking the exact candidate
/// also avoids materializing dictionaries for every system window.
func liveExistingWindowKeys(
  _ keys: [WindowKey],
  descriptions: (Set<CGWindowID>) -> [[String: Any]]? = readWindowDescriptions,
) -> Set<WindowKey>? {
  guard !keys.isEmpty else { return [] }
  guard let windows = descriptions(Set(keys.map(\.windowID))) else { return nil }
  var owners = [CGWindowID: pid_t]()
  for entry in windows {
    guard
      let id = entry[kCGWindowNumber as String] as? CGWindowID,
      let pid = entry[kCGWindowOwnerPID as String] as? pid_t
    else { continue }
    owners[id] = pid
  }
  return Set(keys.filter { owners[$0.windowID] == $0.pid })
}

private func liveWindowTitles(
  _ keys: [WindowKey],
  isCancelled: @Sendable () -> Bool = { false },
) -> [WindowKey: String] {
  guard !keys.isEmpty, !isCancelled() else { return [:] }
  var out = [WindowKey: String]()
  for (pid, group) in Dictionary(grouping: keys, by: \.pid) {
    if isCancelled() {
      break
    }
    let axApp = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(axApp, 0.25)
    var raw: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &raw) == .success,
      let windows = raw as? [AXUIElement]
    else { continue }
    var requested = Set(group.map(\.windowID))
    var titleByWindowID = [CGWindowID: String]()
    for window in windows {
      if isCancelled() {
        break
      }
      AXUIElementSetMessagingTimeout(window, 0.25)
      var wid: CGWindowID = 0
      guard
        _AXUIElementGetWindow(window, &wid) == .success,
        wid != 0,
        requested.remove(wid) != nil
      else { continue }
      var titleRaw: CFTypeRef?
      if
        AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRaw) == .success,
        let title = titleRaw as? String,
        !title.isEmpty
      {
        titleByWindowID[wid] = title
      }
      if requested.isEmpty {
        break
      }
    }
    for key in group where titleByWindowID[key.windowID] != nil {
      out[key] = titleByWindowID[key.windowID]
    }
  }
  return out
}

private func liveWindowTitlesAsync(_ keys: [WindowKey]) async -> [WindowKey: String] {
  let cancellation = AXReadCancellationFlag()
  return await withTaskCancellationHandler {
    await withCheckedContinuation { continuation in
      windowMetadataAXQueue.async {
        continuation.resume(
          returning: cancellation.isCancelled
            ? [:]
            : liveWindowTitles(keys, isCancelled: { cancellation.isCancelled })
        )
      }
    }
  } onCancel: {
    cancellation.cancel()
  }
}

// MARK: - FrontmostApp

/// The frontmost regular app, as the activation reducer cares about it.
struct FrontmostApp: Equatable, Sendable {
  var pid: pid_t = 0
  var bundleId: String
  var name: String
}

// MARK: - AsyncWindowSnapshot

/// Async live endpoints are unavailable in lightweight dependency tests unless
/// explicitly stubbed. This wrapper distinguishes that from a real optional
/// result such as "there is no focused window".
enum AsyncWindowSnapshot<Value: Sendable>: Sendable {
  case unavailable
  case value(Value)
}

// MARK: - WindowKeyCacheLookup

/// Cache-only result that preserves the difference between an entry that has
/// never been scanned and an authoritative scan that found no eligible windows.
///
/// For a multi-bundle request, `.hit` means every requested bundle is warm;
/// one or more missing entries produce `.miss`.
enum WindowKeyCacheLookup: Equatable, Sendable {
  case miss
  case hit([WindowKey])
}

// MARK: - WindowCapabilitySnapshot

/// Keys derived from one AX capability enumeration. Resizable windows are
/// always a subset of movable windows, but both views are kept because tiled
/// and unmanaged workspace members use different eligibility rules.
struct WindowCapabilitySnapshot: Equatable, Sendable {
  var movableKeys: [WindowKey]
  var resizableKeys: [WindowKey]
  var unclassifiedKeys = [WindowKey]()
  /// Fresh enumeration confirmed no usable window identity; timeouts and stale scans never
  /// enter this set, even when there is no cached key to retain.
  var emptyBundleIds = Set<String>()
}

// MARK: - WindowPlacementSnapshot

/// One WindowServer census keeps placement separate from current visibility.
/// A live AX-discovered window can be off-screen after a monitor-layout change.
struct WindowPlacementSnapshot: Equatable, Sendable {
  init(frames: [WindowKey: CGRect], onScreenFrames: [CGWindowID: CGRect]) {
    self.frames = frames
    self.onScreenFrames = onScreenFrames
  }

  init(windows: [WindowServerWindow], keys: [WindowKey]) {
    let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    frames = Dictionary(keys.compactMap { key -> (WindowKey, CGRect)? in
      guard let window = byID[key.windowID], window.surface.ownerPID == key.pid else { return nil }
      return (key, window.surface.frame)
    }, uniquingKeysWith: { first, _ in first })
    onScreenFrames = Dictionary(
      windows.filter(\.isOnScreen).map { ($0.id, $0.surface.frame) },
      uniquingKeysWith: { first, _ in first },
    )
  }

  var frames: [WindowKey: CGRect]
  var onScreenFrames: [CGWindowID: CGRect]
}

// MARK: - WindowSnapshotClient

/// Live window/app state behind a testable dependency boundary. The synchronous
/// lookup overrides remain for lightweight tests; the live implementation
/// rejects synchronous IPC endpoints. Cache-only reads remain synchronous.
/// AX and WindowServer requests use the async worker endpoints.
@DependencyClient
struct WindowSnapshotClient: Sendable {
  /// All visible, regular, tile-able windows of the given bundle ids
  /// (see `discoverWindowKeys` for the filtering rules). A fresh AX scan
  /// that also refreshes `WindowKeyCache`, so every event-driven sync
  /// doubles as cache maintenance. Bundles whose app didn't answer (AX
  /// timeout) report their last-known keys instead of nothing.
  var discoverKeys:
    @Sendable (_ bundleIds: [String], _ requireResizable: Bool) -> [WindowKey] = { _, _ in [] }
  /// Async discovery for event-driven reconciliation. Only the AppKit process
  /// snapshot and cache commit touch `MainActor`; timeout-prone AX IPC runs on
  /// user-initiated per-PID workers and is single-flight per target process.
  var discoverKeysAsync:
    @Sendable (_ bundleIds: [String], _ requireResizable: Bool) async
    -> AsyncWindowSnapshot<[WindowKey]> = { _, _ in .unavailable }
  /// Combined discovery for a caller that needs both eligibility views. The
  /// live implementation performs one AX enumeration and refreshes both cache
  /// variants from that same snapshot.
  var discoverCapabilitiesAsync:
    @Sendable (_ bundleIds: [String]) async
    -> AsyncWindowSnapshot<WindowCapabilitySnapshot> = { _ in .unavailable }
  /// Synchronous cache-only snapshot for reducer computations. A miss returns
  /// no key and never falls through to AX IPC on the main actor; callers that
  /// require a warm-or-discover result use `cachedKeysAsync`.
  var cachedKeys:
    @Sendable (_ bundleIds: [String], _ requireResizable: Bool) -> [WindowKey] = { _, _ in [] }
  /// Async cache-only lookup. Unlike `cachedKeysAsync`, this endpoint never
  /// discovers through AX: `.miss` and `.hit([])` remain distinct so the caller
  /// explicitly owns any follow-up discovery policy.
  var cachedKeysOnlyAsync:
    @Sendable (_ bundleIds: [String], _ requireResizable: Bool) async
    -> WindowKeyCacheLookup = { _, _ in .miss }
  /// Async cache-first discovery for activation. Warm hits return immediately;
  /// only missing bundles cross to the AX worker.
  var cachedKeysAsync:
    @Sendable (_ bundleIds: [String], _ requireResizable: Bool) async
    -> AsyncWindowSnapshot<[WindowKey]> = { _, _ in .unavailable }
  /// Remove every cached window for a process that has terminated. This is an
  /// authoritative lifecycle signal, so activation must not serve its stale
  /// window ids while a later discovery catches up.
  var invalidateBundle: @Sendable (_ bundleId: String) -> Void = { _ in }
  /// Remove only one terminated process while preserving cached windows owned
  /// by another live process with the same bundle identifier.
  var invalidateProcess: @Sendable (_ pid: pid_t, _ bundleId: String) -> Void = { _, _ in }
  /// Advance one bundle's discovery generation without discarding its
  /// last-known keys. Visibility edges use this to force an in-flight stale
  /// scan to run one trailing pass while preserving timeout fallback.
  var markBundleDirty: @Sendable (_ bundleId: String) -> Void = { _ in }
  /// Remove exact WindowServer ids confirmed destroyed or pruned off-screen.
  /// Keeps cache-first activation from briefly laying out a dead tile.
  var invalidateWindowIDs: @Sendable (_ windowIDs: Set<CGWindowID>) -> Void = { _ in }
  /// Resolve a watched WindowServer id back to its last-known application.
  /// Visibility notifications carry only the id; retaining this mapping lets a
  /// later 815 edge re-discover the one app without a global AX sweep.
  var cachedWindowKey: @Sendable (_ windowID: CGWindowID) -> WindowKey? = { _ in nil }
  /// The `WindowKey` of the focused window of the frontmost app.
  var focusedWindowKey: @Sendable () -> WindowKey?
  /// Async focused-window resolution for effects and user-input paths. AppKit
  /// identity is captured briefly on `MainActor`; synchronous AX IPC runs on a
  /// per-process serial user-initiated worker.
  var focusedWindowKeyAsync:
    @Sendable () async -> AsyncWindowSnapshot<WindowKey?> = { .unavailable }
  var focusedWindowKeyForAppAsync:
    @Sendable (_ pid: pid_t, _ bundleId: String) async
    -> AsyncWindowSnapshot<WindowKey?> = { _, _ in .unavailable }
  /// Current AX frame for one exact window, including floating/unmanaged
  /// windows that have no entry in the BSP frame map.
  var windowFrame: @Sendable (_ key: WindowKey) -> CGRect? = { _ in nil }
  var windowFrameAsync:
    @Sendable (_ key: WindowKey) async -> AsyncWindowSnapshot<CGRect?> = { _ in .unavailable }
  var acknowledgedWindowFrames:
    @Sendable (_ pid: pid_t, _ ids: Set<CGWindowID>) async -> AsyncWindowSnapshot<[CGWindowID: CGRect]> = { _, _ in .unavailable }
  /// Exact visible geometry for focus/MFF. A newly opened app can display its
  /// window before it answers AX frame requests. WindowServer owns the visible
  /// surface and does not wait on that app's run loop.
  var visibleWindowFrameAsync:
    @Sendable (_ key: WindowKey) async -> AsyncWindowSnapshot<CGRect?> = { _ in .unavailable }
  /// Fresh geometry for every on-screen window from one WindowServer snapshot.
  /// This is local IPC rather than a per-app AX round trip.
  var onScreenWindowFrames: @Sendable () -> [CGWindowID: CGRect] = { [:] }
  /// Targeted current geometry when the consumer already knows the window
  /// identities. Hidden or replaced windows never supply a visible frame.
  var targetedOnScreenWindowFramesAsync:
    @Sendable ([WindowKey]) async -> AsyncWindowSnapshot<[CGWindowID: CGRect]> = { _ in .unavailable }
  /// Placement for eligible identities, including off-screen windows, plus
  /// independent on-screen evidence from the same worker-side census. nil is
  /// an unavailable census, not an authoritative absence of windows.
  var placementSnapshotAsync:
    @Sendable ([WindowKey]) async -> AsyncWindowSnapshot<WindowPlacementSnapshot?> = { _ in .unavailable }

  /// The same local snapshot with owner/layer metadata. Visibility transitions
  /// use it to recognize a CGWindowID swap from the same physical native-tab
  /// group without waiting for a second AX event or a guessed delay.
  var onScreenWindowSurfaces:
    @Sendable () -> [CGWindowID: WindowServerSurface] = { [:] }
  var onScreenWindowSurfacesAsync:
    @Sendable () async -> AsyncWindowSnapshot<[CGWindowID: WindowServerSurface]?> = { .unavailable }
  /// Preserves WindowServer's front-to-back order for the onboarding diagrams.
  var onScreenWindowsInStackingOrder:
    @Sendable () async -> [WindowServerWindow]? = { nil }
  /// The frontmost app (bundle id + localized name), if any.
  var frontmostApp: @Sendable () -> FrontmostApp?
  var frontmostAppAsync: @Sendable () async -> AsyncWindowSnapshot<FrontmostApp?> = { .unavailable }
  var frontmostWorkWindowAsync:
    @Sendable (_ bundleId: String, _ pid: pid_t) async -> WindowKey? = { _, _ in nil }
  /// Window numbers of every window currently on screen.
  var onScreenWindowIDs: @Sendable () -> Set<CGWindowID> = { [] }
  /// Which exact cached/discovered identities still exist in WindowServer,
  /// including live hidden windows not yet published as on-screen.
  var existingWindowKeys:
    @Sendable (_ keys: [WindowKey]) -> Set<WindowKey> = { _ in [] }
  /// A nil value denotes an unavailable WindowServer query. Only a successful
  /// query can establish that all candidates have actually closed.
  var existingWindowKeysAsync:
    @Sendable ([WindowKey]) async -> AsyncWindowSnapshot<Set<WindowKey>?> = { _ in .unavailable }
  /// Bundle ids of every running app (any activation policy — the
  /// skip-empty cycle counts background-only members too).
  var runningBundleIds: @Sendable () -> Set<String> = { [] }
  /// AX window titles for the given keys, for the GUI layout preview to
  /// disambiguate several windows of the same app. Best-effort: windows that
  /// don't answer / have no title are simply absent from the result.
  var windowTitles: @Sendable (_ keys: [WindowKey]) -> [WindowKey: String] = { _ in [:] }
  var windowTitlesAsync:
    @Sendable (_ keys: [WindowKey]) async
    -> AsyncWindowSnapshot<[WindowKey: String]> = { _ in .unavailable }
}

extension WindowSnapshotClient {
  func placementSnapshotOffMain(_ keys: [WindowKey]) async -> WindowPlacementSnapshot? {
    switch await placementSnapshotAsync(keys) {
    case .value(let snapshot): return snapshot
    case .unavailable:
      // Existing dependency fixtures supply visible geometry only. This
      // adapter is never used by the live client, whose failure is .value(nil).
      guard let visible = await onScreenWindowFramesOffMain() else { return nil }
      let frames = Dictionary(
        keys.compactMap { key in visible[key.windowID].map { (key, $0) } },
        uniquingKeysWith: { first, _ in first },
      )
      return WindowPlacementSnapshot(frames: frames, onScreenFrames: visible)
    }
  }

  func onScreenWindowSurfacesOffMain() async -> [CGWindowID: WindowServerSurface]? {
    switch await onScreenWindowSurfacesAsync() {
    case .value(let surfaces): surfaces
    case .unavailable: onScreenWindowSurfaces()
    }
  }

  func onScreenWindowFramesOffMain() async -> [CGWindowID: CGRect]? {
    switch await onScreenWindowSurfacesAsync() {
    case .value(let surfaces): surfaces?.mapValues(\.frame)
    case .unavailable: onScreenWindowFrames()
    }
  }

  func onScreenWindowFramesOffMain(_ keys: [WindowKey]) async -> [CGWindowID: CGRect] {
    guard !keys.isEmpty, !Task.isCancelled else { return [:] }
    switch await targetedOnScreenWindowFramesAsync(keys) {
    case .value(let frames):
      return frames
    case .unavailable:
      // Existing test dependencies supply the full geometry endpoint.
      let ids = Set(keys.map(\.windowID))
      return await onScreenWindowFramesOffMain()?.filter { ids.contains($0.key) } ?? [:]
    }
  }

  /// During native zoom, WindowServer can publish the new size before the
  /// origin. Confirm drift with the owning app before charging a failed
  /// repair or learning a size constraint. Missing surfaces stay missing.
  func verifiedPresentationFrames(
    _ keys: Set<WindowKey>,
    checkingAgainst targets: [WindowKey: CGRect],
  ) async -> [CGWindowID: CGRect] {
    var frames = await onScreenWindowFramesOffMain(Array(keys))
    guard !targets.isEmpty, !Task.isCancelled else { return frames }
    var pending = [pid_t: Set<CGWindowID>]()
    for (key, target) in targets {
      guard
        let frame = frames[key.windowID],
        WindowTilerClient.frameWritePlan(current: frame, target: target, tolerance: 1.5) != .none
      else { continue }
      pending[key.pid, default: []].insert(key.windowID)
    }
    guard !pending.isEmpty else { return frames }
    await withTaskGroup(of: (Set<CGWindowID>, AsyncWindowSnapshot<[CGWindowID: CGRect]>).self) { group in
      for (pid, ids) in pending {
        group.addTask { [acknowledgedWindowFrames] in
          (ids, await acknowledgedWindowFrames(pid, ids))
        }
      }
      for await (ids, snapshot) in group {
        // Lightweight clients provide one authoritative frame source. The
        // live endpoint returns .value, omitting any unconfirmed identities.
        guard case .value(let acknowledged) = snapshot else { continue }
        for id in ids { frames[id] = acknowledged[id] }
      }
    }
    return frames
  }

  func onScreenWindowIDsOffMain() async -> Set<CGWindowID>? {
    switch await onScreenWindowSurfacesAsync() {
    case .value(let surfaces): surfaces.map { Set($0.keys) }
    case .unavailable: onScreenWindowIDs()
    }
  }

  func existingWindowKeysOffMain(_ keys: [WindowKey]) async -> Set<WindowKey>? {
    switch await existingWindowKeysAsync(keys) {
    case .value(let keys): keys
    case .unavailable: existingWindowKeys(keys)
    }
  }

  func frontmostAppOffMain() async -> FrontmostApp? {
    switch await frontmostAppAsync() {
    case .value(let app): app
    case .unavailable: frontmostApp()
    }
  }

  func discoverCapabilitiesOffMain(
    _ bundleIds: [String]
  ) async -> WindowCapabilitySnapshot {
    switch await discoverCapabilitiesAsync(bundleIds) {
    case .value(let snapshot):
      return snapshot
    case .unavailable:
      // Lightweight dependency tests commonly override only the established
      // per-mode API. Preserve that fallback contract for them.
      async let movableDiscovery = discoverKeysOffMain(bundleIds, false)
      async let resizableDiscovery = discoverKeysOffMain(bundleIds, true)
      let (movableKeys, resizableKeys) = await (
        movableDiscovery,
        resizableDiscovery,
      )
      return WindowCapabilitySnapshot(
        movableKeys: movableKeys,
        resizableKeys: resizableKeys,
      )
    }
  }

  func discoverKeysOffMain(
    _ bundleIds: [String],
    _ requireResizable: Bool,
  ) async -> [WindowKey] {
    switch await discoverKeysAsync(bundleIds, requireResizable) {
    case .value(let keys):
      keys
    case .unavailable:
      await MainActor.run {
        discoverKeys(bundleIds, requireResizable)
      }
    }
  }

  func cachedKeysOffMain(
    _ bundleIds: [String],
    _ requireResizable: Bool,
  ) async -> [WindowKey] {
    switch await cachedKeysAsync(bundleIds, requireResizable) {
    case .value(let keys):
      keys
    case .unavailable:
      await MainActor.run {
        cachedKeys(bundleIds, requireResizable)
      }
    }
  }

  /// Resolve a cache-first discovery without accepting an invalidated cold
  /// scan as an authoritative empty result.
  ///
  /// A genuine empty scan warms the cache with `.hit([])`. If invalidation
  /// wins while the first scan is in flight, the cache remains `.miss`; only
  /// that race gets one fresh discovery.
  func stableCachedKeysOffMain(
    _ bundleIds: [String],
    _ requireResizable: Bool,
  ) async -> [WindowKey] {
    let keys = await cachedKeysOffMain(bundleIds, requireResizable)
    guard keys.isEmpty else { return keys }

    switch await cachedKeysOnlyOffMain(bundleIds, requireResizable) {
    case .hit(let stableKeys):
      return stableKeys
    case .miss:
      return await discoverKeysOffMain(bundleIds, requireResizable)
    }
  }

  func cachedKeysOnlyOffMain(
    _ bundleIds: [String],
    _ requireResizable: Bool,
  ) async -> WindowKeyCacheLookup {
    await cachedKeysOnlyAsync(bundleIds, requireResizable)
  }

  func focusedWindowKeyOffMain() async -> WindowKey? {
    switch await focusedWindowKeyAsync() {
    case .value(let key):
      key
    case .unavailable:
      await MainActor.run {
        focusedWindowKey()
      }
    }
  }

  func focusedWindowKeyOffMain(_ app: FrontmostApp) async -> WindowKey? {
    switch await focusedWindowKeyForAppAsync(app.pid, app.bundleId) {
    case .value(let key):
      key
    case .unavailable:
      await MainActor.run {
        focusedWindowKey()
      }
    }
  }

  func visibleWindowFrameOffMain(_ key: WindowKey, expectedFrame: CGRect? = nil) async -> CGRect? {
    switch await visibleWindowFrameAsync(key) {
    case .value(let frame):
      guard !Task.isCancelled else { return nil }
      guard
        let surface = frame,
        let expectedFrame,
        WindowTilerClient.frameWritePlan(current: surface, target: expectedFrame) != .none
      else { return frame }
      // A visible surface can still carry the previous size after AX setters
      // return. Read the app's acknowledged geometry, including minimum sizes.
      // Authoritative absence above must never revive an old AX-only surface.
      let acknowledged = await windowFrameOffMain(key)
      @Dependency(\.debugLog) var debugLog
      debugLog.log(
        "Focus",
        "post-layout geometry \(key.bundleId)#\(key.windowID) "
          + "surface=\(surface) expected=\(expectedFrame) "
          + "acknowledged=\(String(describing: acknowledged))",
      )
      return acknowledged

    // Lightweight dependency overrides supply the synchronous AX-shaped
    // endpoint. The live endpoint always returns .value, including absence.
    case .unavailable: return await windowFrameOffMain(key)
    }
  }

  func windowFrameOffMain(_ key: WindowKey) async -> CGRect? {
    switch await windowFrameAsync(key) {
    case .value(let frame):
      frame
    case .unavailable:
      await MainActor.run {
        windowFrame(key)
      }
    }
  }

  func windowTitlesOffMain(_ keys: [WindowKey]) async -> [WindowKey: String] {
    switch await windowTitlesAsync(keys) {
    case .value(let titles):
      titles
    case .unavailable:
      await MainActor.run {
        windowTitles(keys)
      }
    }
  }
}

// MARK: DependencyKey

extension WindowSnapshotClient: DependencyKey {
  static let liveValue: WindowSnapshotClient = {
    let cache = MainActor.assumeIsolated { WindowKeyCache() }
    let discoveryCoordinator = WindowDiscoveryCoordinator()
    let metadataWorker = BlockingWorkQueue(label: "dev.PangMo5.Tatami.window-metadata")
    return WindowSnapshotClient(
      discoverKeys: { _, _ in
        preconditionFailure("Live window discovery requires discoverKeysOffMain")
      },
      discoverKeysAsync: { bundleIds, requireResizable in
        let request = await makeWindowDiscoveryRequest(bundleIds: bundleIds, cache: cache)
        @Dependency(\.sls) var sls
        let capabilityDiscovery: WindowCapabilityDiscovery
        do {
          capabilityDiscovery = try await discoveryCoordinator.discover(
            request,
            sls: sls,
          )
        } catch {
          return await MainActor.run {
            .value(cache.resolvedCachedKeys(
              bundleIds,
              requireResizable: requireResizable,
            ))
          }
        }
        return await MainActor.run {
          let snapshot = cache.storeAndResolve(
            capabilityDiscovery,
            bundleIds: bundleIds,
            ifUnchangedSince: request.scanStartEpoch,
          )
          return .value(
            requireResizable ? snapshot.resizableKeys : snapshot.movableKeys
          )
        }
      },
      discoverCapabilitiesAsync: { bundleIds in
        let request = await makeWindowDiscoveryRequest(bundleIds: bundleIds, cache: cache)
        @Dependency(\.sls) var sls
        let capabilityDiscovery: WindowCapabilityDiscovery
        do {
          capabilityDiscovery = try await discoveryCoordinator.discover(
            request,
            sls: sls,
          )
        } catch {
          return await MainActor.run {
            .value(WindowCapabilitySnapshot(
              movableKeys: cache.resolvedCachedKeys(
                bundleIds,
                requireResizable: false,
              ),
              resizableKeys: cache.resolvedCachedKeys(
                bundleIds,
                requireResizable: true,
              ),
            ))
          }
        }
        return await MainActor.run {
          .value(cache.storeAndResolve(
            capabilityDiscovery,
            bundleIds: bundleIds,
            ifUnchangedSince: request.scanStartEpoch,
          ))
        }
      },
      cachedKeys: { bundleIds, requireResizable in
        MainActor.assumeIsolated {
          cache.resolvedCachedKeys(
            bundleIds,
            requireResizable: requireResizable,
          )
        }
      },
      cachedKeysOnlyAsync: { bundleIds, requireResizable in
        await MainActor.run {
          guard
            let keys = cache.cached(
              bundleIds,
              requireResizable: requireResizable,
            )
          else { return .miss }
          return .hit(keys)
        }
      },
      cachedKeysAsync: { bundleIds, requireResizable in
        let missing = await MainActor.run {
          cache.missingBundleIds(
            bundleIds,
            requireResizable: requireResizable,
          )
        }
        if missing.isEmpty {
          return await MainActor.run {
            .value(cache.resolvedCachedKeys(
              bundleIds,
              requireResizable: requireResizable,
            ))
          }
        }

        let request = await makeWindowDiscoveryRequest(bundleIds: missing, cache: cache)
        @Dependency(\.sls) var sls
        let capabilityDiscovery: WindowCapabilityDiscovery
        do {
          capabilityDiscovery = try await discoveryCoordinator.discover(
            request,
            sls: sls,
          )
        } catch {
          return await MainActor.run {
            .value(cache.resolvedCachedKeys(
              bundleIds,
              requireResizable: requireResizable,
            ))
          }
        }
        return await MainActor.run {
          _ = cache.storeAndResolve(
            capabilityDiscovery,
            bundleIds: missing,
            ifUnchangedSince: request.scanStartEpoch,
          )
          return .value(cache.resolvedCachedKeys(
            bundleIds,
            requireResizable: requireResizable,
          ))
        }
      },
      invalidateBundle: { bundleId in
        MainActor.assumeIsolated { cache.invalidate(bundleId: bundleId) }
      },
      invalidateProcess: { pid, bundleId in
        MainActor.assumeIsolated {
          cache.invalidate(pid: pid, bundleId: bundleId)
        }
      },
      markBundleDirty: { bundleId in
        MainActor.assumeIsolated { cache.markDirty(bundleId: bundleId) }
      },
      invalidateWindowIDs: { windowIDs in
        MainActor.assumeIsolated { cache.invalidate(windowIDs: windowIDs) }
      },
      cachedWindowKey: { windowID in
        MainActor.assumeIsolated { cache.cachedKey(windowID: windowID) }
      },
      focusedWindowKey: {
        preconditionFailure("Live focused-window reads require focusedWindowKeyOffMain")
      },
      focusedWindowKeyAsync: {
        .value(await liveFocusedWindowKeyAsync())
      },
      focusedWindowKeyForAppAsync: { pid, bundleId in
        if pid <= 0 {
          guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleId else {
            return .value(nil)
          }
          return .value(await liveFocusedWindowKeyAsync())
        }
        return .value(await resolveFocusedWindowKeyAsync(
          FrontmostAppIdentity(pid: pid, bundleId: bundleId)
        ))
      },
      windowFrame: { _ in
        preconditionFailure("Live window-frame reads require windowFrameOffMain")
      },
      windowFrameAsync: { key in
        .value(await liveWindowFramesAsync(pid: key.pid, ids: [key.windowID])[key.windowID])
      },
      acknowledgedWindowFrames: { pid, ids in
        .value(await liveWindowFramesAsync(pid: pid, ids: ids))
      },
      visibleWindowFrameAsync: { key in
        .value(await metadataWorker.run {
          readOnScreenWindowFrames([key], requireVisibleSurface: true)[key.windowID]
        })
      },
      onScreenWindowFrames: {
        preconditionFailure("Live WindowServer reads require onScreenWindowFramesOffMain")
      },
      targetedOnScreenWindowFramesAsync: { keys in
        .value(await metadataWorker.run { readOnScreenWindowFrames(keys) })
      },
      placementSnapshotAsync: { keys in
        .value(await windowPlacementSnapshot(keys))
      },
      onScreenWindowSurfaces: {
        preconditionFailure("Live WindowServer reads require onScreenWindowSurfacesOffMain")
      },
      onScreenWindowSurfacesAsync: {
        guard let windows = await windowServerWindowsIfAvailable([.optionOnScreenOnly, .excludeDesktopElements])
        else { return .value(nil) }
        return .value(Dictionary(windows.map { ($0.id, $0.surface) }, uniquingKeysWith: { first, _ in first }))
      },
      onScreenWindowsInStackingOrder: {
        await windowServerWindowsIfAvailable([.optionOnScreenOnly, .excludeDesktopElements])
      },
      frontmostApp: {
        MainActor.assumeIsolated {
          NSWorkspace.shared.frontmostApplication.flatMap { app in
            guard
              let bundleId = app.bundleIdentifier,
              !bundleId.isEmpty
            else { return nil }
            return FrontmostApp(
              pid: cachedApplicationProcessIdentifier(app) ?? 0,
              bundleId: bundleId,
              name: app.localizedName ?? "",
            )
          }
        }
      },
      frontmostAppAsync: {
        guard
          let app = NSWorkspace.shared.frontmostApplication,
          let bundleId = app.bundleIdentifier,
          let pid = await applicationProcessIdentifier(app),
          !Task.isCancelled,
          NSWorkspace.shared.frontmostApplication?.isEqual(app) == true
        else { return .value(nil) }
        return .value(FrontmostApp(pid: pid, bundleId: bundleId, name: app.localizedName ?? ""))
      },
      frontmostWorkWindowAsync: { await liveFrontmostWorkWindow($0, expectedPID: $1) },
      onScreenWindowIDs: {
        preconditionFailure("Live WindowServer reads require onScreenWindowIDsOffMain")
      },
      existingWindowKeys: { _ in
        preconditionFailure("Live WindowServer reads require existingWindowKeysOffMain")
      },
      existingWindowKeysAsync: { keys in
        .value(await metadataWorker.run { liveExistingWindowKeys(keys) })
      },
      runningBundleIds: {
        MainActor.assumeIsolated {
          Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        }
      },
      windowTitles: { _ in
        preconditionFailure("Live window-title reads require windowTitlesOffMain")
      },
      windowTitlesAsync: { keys in
        .value(await liveWindowTitlesAsync(keys))
      },
    )
  }()

  static let testValue = WindowSnapshotClient(
    discoverKeys: { _, _ in [] },
    discoverKeysAsync: { _, _ in .unavailable },
    discoverCapabilitiesAsync: { _ in .unavailable },
    cachedKeys: { _, _ in [] },
    cachedKeysOnlyAsync: { _, _ in .miss },
    cachedKeysAsync: { _, _ in .unavailable },
    invalidateBundle: { _ in },
    invalidateProcess: { _, _ in },
    markBundleDirty: { _ in },
    invalidateWindowIDs: { _ in },
    cachedWindowKey: { _ in nil },
    focusedWindowKey: { nil },
    focusedWindowKeyAsync: { .unavailable },
    focusedWindowKeyForAppAsync: { _, _ in .unavailable },
    windowFrame: { _ in nil },
    windowFrameAsync: { _ in .unavailable },
    acknowledgedWindowFrames: { _, _ in .unavailable },
    visibleWindowFrameAsync: { _ in .unavailable },
    onScreenWindowFrames: { [:] },
    targetedOnScreenWindowFramesAsync: { _ in .unavailable },
    placementSnapshotAsync: { _ in .unavailable },
    onScreenWindowSurfaces: { [:] },
    onScreenWindowSurfacesAsync: { .unavailable },
    onScreenWindowsInStackingOrder: { nil },
    frontmostApp: { nil },
    frontmostAppAsync: { .unavailable },
    frontmostWorkWindowAsync: { _, _ in nil },
    onScreenWindowIDs: { [] },
    existingWindowKeys: { _ in [] },
    existingWindowKeysAsync: { _ in .unavailable },
    runningBundleIds: { [] },
    windowTitles: { _ in [:] },
    windowTitlesAsync: { _ in .unavailable },
  )
  static let previewValue = testValue
}

// MARK: - InvalidationHistory

/// Bounded history of invalidations. A scan predating an evicted record
/// must conservatively reject unknown identities. New scans remain eligible.
struct InvalidationHistory<ID: Hashable> {

  // MARK: Lifecycle

  init(capacity: Int) {
    self.capacity = capacity
  }

  // MARK: Internal

  subscript(id: ID) -> UInt64 {
    epochs[id] ?? floor
  }

  mutating func record(_ id: ID, epoch: UInt64) {
    epochs[id] = epoch
    order.append((id, epoch))
    while epochs.count > capacity {
      let oldest = order.removeFirst()
      guard epochs[oldest.id] == oldest.epoch else { continue }
      floor = oldest.epoch
      epochs[oldest.id] = nil
    }
    if order.count > capacity * 2 {
      order.removeAll { epochs[$0.id] != $0.epoch }
    }
  }

  // MARK: Private

  private let capacity: Int
  private var epochs = [ID: UInt64]()
  private var order = Deque<(id: ID, epoch: UInt64)>()
  private var floor: UInt64 = 0

}

// MARK: - WindowKeyCache

/// Last-known `discoverWindowKeys` result per (bundle id, resizability).
///
/// Every AX discovery call is a synchronous IPC round trip serviced by
/// the *target app's* run loop — there is no async AX API — so under
/// system load a single rescan of all registered apps costs hundreds of
/// milliseconds on the main thread (measured: 50–120 ms idle, 1.2 s+
/// spikes). The cache removes that scan from the activation hot path.
///
/// Freshness is maintained by the paths that already learn about window
/// changes: every observer-driven reconciliation (window create/destroy,
/// miniaturize, app lifecycle, Space change, wake) refreshes this cache, while
/// observer installation emits one synthetic reconcile to close the arming
/// race. Activation serves warm entries immediately and resolves only misses
/// on the AX worker. An app whose bundle was never scanned is a miss, never a
/// stale hit.
@MainActor
final class WindowKeyCache {

  // MARK: Internal

  /// Async discovery captures this monotonic epoch. Commit checks are scoped
  /// to the bundle and exact window ids that changed, so an unrelated app's
  /// invalidation cannot discard an otherwise valid scan.
  private(set) var currentInvalidationEpoch: UInt64 = 0

  func cached(_ bundleId: String, requireResizable: Bool) -> [WindowKey]? {
    entries[Key(bundleId: bundleId, requireResizable: requireResizable)]
  }

  /// Return the requested bundles in caller order only when every entry is
  /// warm. A single miss stays distinguishable from a cached empty result.
  func cached(
    _ bundleIds: [String],
    requireResizable: Bool,
  ) -> [WindowKey]? {
    var result = [WindowKey]()
    for bundleId in bundleIds {
      guard let keys = cached(bundleId, requireResizable: requireResizable)
      else { return nil }
      result += keys
    }
    return result
  }

  func missingBundleIds(
    _ bundleIds: [String],
    requireResizable: Bool,
  ) -> [String] {
    bundleIds.filter {
      cached($0, requireResizable: requireResizable) == nil
    }
  }

  func resolvedCachedKeys(
    _ bundleIds: [String],
    requireResizable: Bool,
  ) -> [WindowKey] {
    bundleIds.flatMap {
      cached($0, requireResizable: requireResizable) ?? []
    }
  }

  func invalidationGeneration(for bundleIds: [String]) -> UInt64 {
    bundleIds.reduce(unknownWindowInvalidationEpoch) {
      max($0, bundleInvalidationEpoch[$1])
    }
  }

  func invalidationGenerations(
    for bundleIds: [String]
  ) -> [String: UInt64] {
    var generations = [String: UInt64]()
    for bundleId in bundleIds {
      generations[bundleId] = invalidationGeneration(for: [bundleId])
    }
    return generations
  }

  func invalidate(bundleId: String) {
    currentInvalidationEpoch &+= 1
    bundleInvalidationEpoch.record(bundleId, epoch: currentInvalidationEpoch)
    let keys = entries.keys.filter { $0.bundleId == bundleId }
    guard !keys.isEmpty else { return }
    for key in keys { entries[key] = nil }
    publishManagedWindows()
  }

  func invalidate(pid: pid_t, bundleId: String) {
    currentInvalidationEpoch &+= 1
    bundleInvalidationEpoch.record(bundleId, epoch: currentInvalidationEpoch)
    var changed = false
    for key in Array(entries.keys) where key.bundleId == bundleId {
      guard let cached = entries[key] else { continue }
      let filtered = cached.filter { $0.pid != pid }
      guard cached.isEmpty || filtered.count != cached.count else { continue }
      entries[key] = filtered.isEmpty ? nil : filtered
      changed = true
    }
    if changed {
      publishManagedWindows()
    }
  }

  /// Record a visibility/membership edge without throwing away last-known
  /// identities. An AX timeout after unhide can then still serve the cache,
  /// while scans that began before this edge are rejected and refreshed.
  func markDirty(bundleId: String) {
    currentInvalidationEpoch &+= 1
    bundleInvalidationEpoch.record(bundleId, epoch: currentInvalidationEpoch)
    // Empty observations cannot serve as a last-known window. In particular
    // a fullscreen surface may become resizable again after a Space change.
    for resizable in [true, false] {
      let key = Key(bundleId: bundleId, requireResizable: resizable)
      if entries[key]?.isEmpty == true {
        entries[key] = nil
      }
    }
  }

  func invalidate(windowIDs: Set<CGWindowID>) {
    guard !windowIDs.isEmpty else { return }
    currentInvalidationEpoch &+= 1
    var matchedWindowIDs = Set<CGWindowID>()
    for key in Array(entries.keys) {
      guard let cached = entries[key], cached.contains(where: { windowIDs.contains($0.windowID) }) else { continue }
      let filtered = cached.filter { window in
        guard windowIDs.contains(window.windowID) else { return true }
        matchedWindowIDs.insert(window.windowID)
        return false
      }
      bundleInvalidationEpoch.record(key.bundleId, epoch: currentInvalidationEpoch)
      entries[key] = filtered.isEmpty ? nil : filtered
    }
    if !windowIDs.isSubset(of: matchedWindowIDs) {
      unknownWindowInvalidationEpoch = currentInvalidationEpoch
    }
    for id in windowIDs { windowInvalidationEpoch.record(id, epoch: currentInvalidationEpoch) }
    if !matchedWindowIDs.isEmpty {
      publishManagedWindows()
    }
  }

  func cachedKey(windowID: CGWindowID) -> WindowKey? {
    for keys in entries.values {
      if let key = keys.first(where: { $0.windowID == windowID }) {
        return key
      }
    }
    return nil
  }

  /// Store a fresh scan's result for every *requested* bundle id — a
  /// bundle that returned no windows (not running, all minimized) caches
  /// an empty list, so the next read doesn't rescan it. Unreachable
  /// bundles (AX timeout) keep their previous entry: a timeout is not an
  /// answer, and overwriting with nothing would poison every consumer
  /// until the app recovers.
  func store(_ discovery: WindowDiscovery, bundleIds: [String], requireResizable: Bool) {
    if updateEntries(discovery, bundleIds: bundleIds, requireResizable: requireResizable) {
      publishManagedWindows()
    }
  }

  /// Commit a discovery and read the resulting authoritative cache entries.
  /// `updateEntries` preserves prior keys for unreachable bundles and transient
  /// subrole flaps, so resolving from the cache avoids duplicating that
  /// correctness policy in the synchronous and async call paths.
  func storeAndResolve(
    _ discovery: WindowDiscovery,
    bundleIds: [String],
    requireResizable: Bool,
    ifUnchangedSince expectedInvalidationEpoch: UInt64? = nil,
  ) -> [WindowKey] {
    let result = updateAndResolve(
      discovery,
      bundleIds: bundleIds,
      requireResizable: requireResizable,
      ifUnchangedSince: expectedInvalidationEpoch,
    )
    if result.changed {
      publishManagedWindows()
    }
    return result.keys
  }

  /// Commit both eligibility views from one capability-complete scan. Applying
  /// the same invalidation epoch to each view keeps them coherent while still
  /// returning the exact per-mode cache result (including retained/unreachable
  /// preservation).
  func storeAndResolve(
    _ discovery: WindowCapabilityDiscovery,
    bundleIds: [String],
    ifUnchangedSince expectedInvalidationEpoch: UInt64? = nil,
  ) -> WindowCapabilitySnapshot {
    let (movableKeys, movableChanged) = updateAndResolve(
      discovery.discovery(requireResizable: false),
      bundleIds: bundleIds,
      requireResizable: false,
      ifUnchangedSince: expectedInvalidationEpoch,
    )
    let (resizableKeys, resizableChanged) = updateAndResolve(
      discovery.discovery(requireResizable: true),
      bundleIds: bundleIds,
      requireResizable: true,
      ifUnchangedSince: expectedInvalidationEpoch,
    )
    // Publish a single coherent population. A mixed old/new view would
    // momentarily expose retired ids to FFM and resubscribe SLS twice.
    if movableChanged || resizableChanged {
      publishManagedWindows()
    }
    let observedBundles = Set((discovery.movableKeys + discovery.resizableKeys + discovery.unclassifiedKeys
        + movableKeys + resizableKeys).map(\.bundleId))
    let emptyBundles = Set(bundleIds).subtracting(discovery.unreachable).subtracting(observedBundles).filter { bundleId in
      guard let epoch = expectedInvalidationEpoch else { return true }
      return invalidationGeneration(for: [bundleId]) <= epoch
    }
    return WindowCapabilitySnapshot(
      movableKeys: movableKeys,
      resizableKeys: resizableKeys,
      unclassifiedKeys: discovery.unclassifiedKeys.filter { key in
        guard bundleIds.contains(key.bundleId), !discovery.unreachable.contains(key.bundleId) else { return false }
        guard let epoch = expectedInvalidationEpoch else { return true }
        return bundleInvalidationEpoch[key.bundleId] <= epoch
          && invalidationEpoch(for: key.windowID) <= epoch
      },
      emptyBundleIds: emptyBundles,
    )
  }

  // MARK: Private

  private struct Key: Hashable {
    var bundleId: String
    var requireResizable: Bool
  }

  private var entries = [Key: [WindowKey]]()
  private var bundleInvalidationEpoch = InvalidationHistory<String>(capacity: 512)
  private var windowInvalidationEpoch = InvalidationHistory<CGWindowID>(capacity: 4_096)
  private var unknownWindowInvalidationEpoch: UInt64 = 0
  /// Last id set handed to `setManaged` / `sls.watchWindows`. An unchanged
  /// window population — the common case, since most discoveries (focus
  /// change, resize, front-switch reconcile) add or remove nothing — skips
  /// the redundant Set copy under lock and the SLS re-subscribe.
  private var lastPublishedIDs = Set<CGWindowID>()

  private func updateEntries(_ discovery: WindowDiscovery, bundleIds: [String], requireResizable: Bool) -> Bool {
    var changed = false
    let grouped = Dictionary(grouping: discovery.keys, by: \.bundleId)
    for bundleId in bundleIds where !discovery.unreachable.contains(bundleId) {
      let cacheKey = Key(bundleId: bundleId, requireResizable: requireResizable)
      var fresh = grouped[bundleId] ?? []
      // A window that only flapped its subrole this pass is still enumerated,
      // so keep its last-known key rather than overwriting it away — the same
      // "couldn't classify ≠ closed" guarantee `unreachable` gives a whole
      // bundle, applied per window. It re-validates on the next clean scan.
      if !discovery.retained.isEmpty {
        let freshIDs = Set(fresh.map(\.windowID))
        fresh += (entries[cacheKey] ?? []).filter {
          discovery.retained.contains($0.windowID) && !freshIDs.contains($0.windowID)
        }
      }
      guard entries[cacheKey] != fresh else { continue }
      entries[cacheKey] = fresh
      changed = true
    }
    return changed
  }

  private func updateAndResolve(
    _ discovery: WindowDiscovery,
    bundleIds: [String],
    requireResizable: Bool,
    ifUnchangedSince expectedInvalidationEpoch: UInt64?,
  ) -> (keys: [WindowKey], changed: Bool) {
    var eligibleDiscovery = discovery
    var eligibleBundleIds = bundleIds
    if let expectedInvalidationEpoch {
      eligibleBundleIds = bundleIds.filter {
        bundleInvalidationEpoch[$0] <= expectedInvalidationEpoch
      }
      let eligibleBundles = Set(eligibleBundleIds)
      eligibleDiscovery.keys = discovery.keys.filter {
        eligibleBundles.contains($0.bundleId)
          && invalidationEpoch(for: $0.windowID) <= expectedInvalidationEpoch
      }
      eligibleDiscovery.unreachable = discovery.unreachable.intersection(eligibleBundles)
      eligibleDiscovery.retained = Set(discovery.retained.filter {
        invalidationEpoch(for: $0) <= expectedInvalidationEpoch
      })
    }
    if
      eligibleBundleIds.count != bundleIds.count
      || eligibleDiscovery.keys.count != discovery.keys.count
    {
      @Dependency(\.debugLog) var debugLog
      debugLog.log(
        "Tiler",
        "filtered stale discovery after cache invalidation: \(bundleIds)",
      )
    }
    let changed = updateEntries(
      eligibleDiscovery,
      bundleIds: eligibleBundleIds,
      requireResizable: requireResizable,
    )
    if !eligibleDiscovery.unreachable.isEmpty {
      @Dependency(\.debugLog) var debugLog
      for bundleId in eligibleDiscovery.unreachable {
        let stale = cached(bundleId, requireResizable: requireResizable) ?? []
        debugLog.log(
          "Tiler",
          "\(bundleId) unreachable (AX timeout) — serving \(stale.count) cached keys",
        )
      }
    }
    return (resolvedCachedKeys(bundleIds, requireResizable: requireResizable), changed)
  }

  private func invalidationEpoch(for windowID: CGWindowID) -> UInt64 {
    windowInvalidationEpoch[windowID]
  }

  /// Publish the managed-window id set for the FFM hit-test after a commit.
  private func publishManagedWindows() {
    let ids = Set(entries.values.flatMap { $0 }.map(\.windowID))
    // Both sinks are idempotent "set state to this" calls; when the id set is
    // unchanged the previous publish already left them in this exact state.
    guard ids != lastPublishedIDs else { return }
    lastPublishedIDs = ids
    @Dependency(\.managedWindows) var managedWindows
    @Dependency(\.sls) var sls
    managedWindows.setManaged(ids)
    // Subscribe the same set to WindowServer destruction events so a
    // hide-on-close window (no AX destroy, e.g. KakaoTalk) still gets
    // reclaimed.
    sls.watchWindows(Array(ids))
  }

}

// MARK: - WindowDiscoveryCancellation

struct WindowDiscoveryCancellation: Sendable {

  // MARK: Lifecycle

  init(_ isCancelled: @escaping @Sendable () -> Bool) {
    checkCancellation = isCancelled
  }

  // MARK: Internal

  var isCancelled: Bool {
    checkCancellation()
  }

  // MARK: Private

  private let checkCancellation: @Sendable () -> Bool

}

// MARK: - AXReadCancellationFlag

private final class AXReadCancellationFlag: @unchecked Sendable {

  // MARK: Internal

  var isCancelled: Bool {
    lock.withLock { cancelled }
  }

  func cancel() {
    lock.withLock { cancelled = true }
  }

  // MARK: Private

  private let lock = NSLock()
  private var cancelled = false

}

extension DependencyValues {
  var windowSnapshot: WindowSnapshotClient {
    get { self[WindowSnapshotClient.self] }
    set { self[WindowSnapshotClient.self] = newValue }
  }
}
