// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ApplicationServices
import CoreGraphics
import Dependencies
import Foundation
import Testing
@testable import TatamiKit

// MARK: - WindowTilerClientTests

struct WindowTilerClientTests {

  @Test
  func `targeted geometry batches identities and distinguishes hidden windows from replacements`() {
    let visible = WindowKey(pid: 1, windowID: 10, bundleId: "visible")
    let hidden = WindowKey(pid: 2, windowID: 20, bundleId: "hidden")
    let replaced = WindowKey(pid: 3, windowID: 30, bundleId: "replaced")
    let transparent = WindowKey(pid: 4, windowID: 40, bundleId: "transparent")
    let missing = WindowKey(pid: 5, windowID: 50, bundleId: "missing")
    let keys = [visible, hidden, replaced, transparent, missing, hidden]
    let frame = CGRect(x: 10, y: 20, width: 500, height: 600)
    var queries = [Set<CGWindowID>]()
    func descriptions(_ ids: Set<CGWindowID>) -> [[String: Any]]? {
      queries.append(ids)
      return [visible, hidden, replaced, transparent].map { key in
        [
          kCGWindowNumber as String: key.windowID,
          kCGWindowOwnerPID as String: key == replaced ? 100 : key.pid,
          kCGWindowLayer as String: 0,
          kCGWindowIsOnscreen as String: key != hidden,
          kCGWindowAlpha as String: key == transparent ? 0.0 : 1.0,
          kCGWindowBounds as String: [
            "X": frame.minX,
            "Y": frame.minY,
            "Width": frame.width,
            "Height": frame.height,
          ],
        ]
      }
    }
    let existing = liveExistingWindowKeys(keys, descriptions: descriptions)
    #expect(existing == [visible, hidden, transparent])
    let frames = readOnScreenWindowFrames(keys, descriptions: descriptions)
    #expect(frames == [visible.windowID: frame, transparent.windowID: frame])
    let pointerFrames = readOnScreenWindowFrames(keys, requireVisibleSurface: true, descriptions: descriptions)
    #expect(pointerFrames == [visible.windowID: frame])
    #expect(queries == Array(repeating: Set(keys.map(\.windowID)), count: 3))
  }

  @Test
  func `unavailable identity validation cannot confirm that a hidden Borrow window has closed`() async {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app")
    #expect(liveExistingWindowKeys([key], descriptions: { _ in nil }) == nil)
    #expect(liveExistingWindowKeys([key], descriptions: { _ in [] }) == [])
    #expect(liveExistingWindowKeys([], descriptions: { _ in nil }) == [])
    var client = WindowSnapshotClient.testValue
    client.existingWindowKeysAsync = { _ in .value(nil) }
    client.existingWindowKeys = { _ in
      Issue.record("An unavailable live snapshot must not query the synchronous fixture")
      return []
    }
    #expect(await client.existingWindowKeysOffMain([key]) == nil)
  }

  @Test
  func `an exact presentation read never reuses a full display census`() async {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app")
    let requests = LockIsolated<[[WindowKey]]>([])
    var client = WindowSnapshotClient.testValue
    client.targetedOnScreenWindowFramesAsync = { keys in
      requests.withValue { $0.append(keys) }
      return .value([:])
    }
    client.onScreenWindowFrames = {
      Issue.record("Unexpected full census")
      return [:]
    }
    #expect(await client.onScreenWindowFramesOffMain([key]).isEmpty)
    #expect(await client.onScreenWindowFramesOffMain([]).isEmpty)
    #expect(requests.value == [[key]])
  }

  @Test(arguments: [true, false], [true, false])
  func `same display frame writes converge when the app clamps to its current screen edges`(
    vertical: Bool,
    grows: Bool,
  ) {
    let area = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let half = vertical
      ? CGRect(x: 0, y: 400, width: 1000, height: 400)
      : CGRect(x: 500, y: 0, width: 500, height: 800)
    let target = grows ? area : half
    var actual = grows ? half : area
    let plan = WindowTilerClient.frameWritePlan(current: actual, target: target, crossesDisplays: false)
    let outcome = plan.apply(
      setPosition: {
        actual.origin.x = min(target.minX, area.maxX - actual.width)
        actual.origin.y = min(target.minY, area.maxY - actual.height)
        return .success
      },
      setSize: {
        actual.size.width = min(target.width, area.maxX - actual.minX)
        actual.size.height = min(target.height, area.maxY - actual.minY)
        return .success
      },
    )
    #expect(outcome == "ok")
    #expect(actual == target)
  }

  @Test(arguments: [1, 2])
  func `cancelled frame writes stop before the next position or size mutation`(cancelAfter: Int) {
    var writes = 0
    let outcome = WindowTilerClient.FrameWritePlan.moveResizeAndMove.apply(
      setPosition: { writes += 1
        return .success
      },
      setSize: { writes += 1
        return .success
      },
      isCancelled: { writes >= cancelAfter },
    )
    #expect(outcome == "cancelled")
    #expect(writes == cancelAfter)
  }

  @Test
  func `verified process identity reuses ownership without enumerating windows again`() {
    var cache = ApplicationProcessIdentifierCache<String>()
    var scans = 0
    var validations = 0
    for _ in 0..<10 {
      let pid = cache.resolve(
        application: "Preview instance",
        reportedPID: -1,
        belongsToApplication: { pid in
          validations += 1
          return pid == 20
        },
        windowOwnerPIDs: {
          scans += 1
          return [20]
        },
      )
      #expect(pid == 20)
    }
    #expect(scans == 1)
    #expect(validations == 10)
  }

  @Test
  func `reused PID is rejected and a new owner is resolved`() {
    var cache = ApplicationProcessIdentifierCache<String>()
    #expect(cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { $0 == 20 },
      windowOwnerPIDs: { [20] },
    ) == 20)
    #expect(cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { $0 == 30 },
      windowOwnerPIDs: { [20, 30] },
    ) == 30)
    #expect(cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { _ in false },
      windowOwnerPIDs: { [20, 30] },
    ) == nil)
  }

  @Test
  func `unresolved process is retried when a window appears`() {
    var cache = ApplicationProcessIdentifierCache<String>()
    #expect(cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { _ in true },
      windowOwnerPIDs: { [] },
    ) == nil)
    #expect(cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { $0 == 20 },
      windowOwnerPIDs: { [20] },
    ) == 20)
  }

  @Test
  func `terminated application identities are removed from the cache`() {
    var cache = ApplicationProcessIdentifierCache<String>()
    _ = cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { $0 == 20 },
      windowOwnerPIDs: { [20] },
    )
    cache.removeTerminated { $0 == "Preview instance" }
    var rescanned = false
    #expect(cache.resolve(
      application: "Preview instance",
      reportedPID: -1,
      belongsToApplication: { $0 == 20 },
      windowOwnerPIDs: { rescanned = true
        return [20]
      },
    ) == 20)
    #expect(rescanned)
  }

  @Test
  func `pidless live app resolves its verified window owner including hidden windows`() {
    #expect(resolveApplicationProcessIdentifier(
      reportedPID: -1,
      windowOwnerPIDs: [-1, 0, 20, 20, 30],
      belongsToApplication: { $0 == 20 },
    ) == 20)
  }

  @Test
  func `process identity never selects an unrelated or ambiguous owner`() {
    #expect(resolveApplicationProcessIdentifier(
      reportedPID: -1,
      windowOwnerPIDs: [20, 30],
      belongsToApplication: { _ in false },
    ) == nil)
    #expect(resolveApplicationProcessIdentifier(
      reportedPID: -1,
      windowOwnerPIDs: [20, 30],
      belongsToApplication: { _ in true },
    ) == nil)
    #expect(resolveApplicationProcessIdentifier(
      reportedPID: -1,
      windowOwnerPIDs: [],
      belongsToApplication: { _ in true },
    ) == nil)
  }

  @Test
  func `valid app PID needs no window owner lookup`() {
    #expect(resolveApplicationProcessIdentifier(
      reportedPID: 10,
      windowOwnerPIDs: [20],
      belongsToApplication: { _ in
        Issue.record("A valid AppKit PID must not enumerate WindowServer owners")
        return true
      },
    ) == 10)
  }

  @Test(arguments: [
    (
      WindowServerLayerEvidence.value(0),
      "AXStandardWindow",
      WindowDiscoveryIdentityDisposition.inspectCapabilities,
    ),
    (
      WindowServerLayerEvidence.value(3),
      "AXStandardWindow",
      WindowDiscoveryIdentityDisposition.reject(reason: "layer=3"),
    ),
    (
      WindowServerLayerEvidence.value(3),
      "AXSystemDialog",
      WindowDiscoveryIdentityDisposition.reject(reason: "layer=3"),
    ),
    (
      WindowServerLayerEvidence.value(0),
      "AXSystemDialog",
      WindowDiscoveryIdentityDisposition.retain(subrole: "AXSystemDialog"),
    ),
    (
      WindowServerLayerEvidence.unavailable,
      "AXStandardWindow",
      WindowDiscoveryIdentityDisposition.inspectCapabilities,
    ),
    (
      WindowServerLayerEvidence.missing,
      "AXStandardWindow",
      WindowDiscoveryIdentityDisposition.reject(reason: "noWindowServerDescription"),
    ),
  ])
  func `window identity gates distinguish normal windows from PiP surfaces`(
    _ layer: WindowServerLayerEvidence,
    _ subrole: String,
    _ expected: WindowDiscoveryIdentityDisposition,
  ) {
    #expect(
      classifyWindowIdentity(
        minimized: false,
        layer: layer,
        subrole: subrole,
      ) == expected
    )
  }

  @Test
  func `minimized identity is rejected before capability inspection`() {
    #expect(
      classifyWindowIdentity(
        minimized: true,
        layer: .value(0),
        subrole: "AXStandardWindow",
      ) == .reject(reason: "minimized")
    )
  }

  @Test
  func `one capability result derives movable and resizable discoveries`() {
    let fixedSize = WindowKey(pid: 1, windowID: 10, bundleId: "app.fixed")
    let flexible = WindowKey(pid: 2, windowID: 20, bundleId: "app.flexible")
    let capabilities = WindowCapabilityDiscovery(
      movableKeys: [fixedSize, flexible],
      resizableKeys: [flexible],
      unreachable: ["app.busy"],
      retained: [30],
    )

    let movable = capabilities.discovery(requireResizable: false)
    let resizable = capabilities.discovery(requireResizable: true)

    #expect(movable.keys == [fixedSize, flexible])
    #expect(resizable.keys == [flexible])
    #expect(movable.unreachable == resizable.unreachable)
    #expect(movable.retained == resizable.retained)
  }

  @Test
  func `frame writes use the smallest safe AX mutation`() {
    let current = CGRect(x: 8, y: 41, width: 800, height: 600)

    #expect(
      WindowTilerClient.frameWritePlan(current: current, target: current) == .none
    )
    #expect(
      WindowTilerClient.frameWritePlan(
        current: current,
        target: CGRect(x: 8, y: 41, width: 600, height: 600),
      ) == .resizeOnly
    )
    #expect(
      WindowTilerClient.frameWritePlan(
        current: current,
        target: CGRect(x: 400, y: 41, width: 800, height: 600),
      ) == .moveOnly
    )
    #expect(
      WindowTilerClient.frameWritePlan(
        current: current,
        target: CGRect(x: 400, y: 41, width: 600, height: 600),
        crossesDisplays: false,
      ) == .resizeAndMove
    )
    #expect(
      WindowTilerClient.frameWritePlan(
        current: current,
        target: CGRect(x: 400, y: 41, width: 600, height: 600),
        crossesDisplays: true,
      ) == .moveAndResizeTwice
    )
    #expect(
      WindowTilerClient.frameWritePlan(current: nil, target: current)
        == .moveAndResizeTwice
    )
  }

  @Test
  func `fresh window server frames skip only current targets`() {
    let current = WindowKey(pid: 1, windowID: 10, bundleId: "app.current")
    let withinTolerance = WindowKey(pid: 2, windowID: 20, bundleId: "app.tolerance")
    let drifted = WindowKey(pid: 3, windowID: 30, bundleId: "app.drifted")
    let offscreen = WindowKey(pid: 4, windowID: 40, bundleId: "app.offscreen")
    let target = CGRect(x: 8, y: 41, width: 800, height: 600)

    let pending = WindowTilerClient.framesNeedingApply(
      targets: [
        current: target,
        withinTolerance: target,
        drifted: target,
        offscreen: target,
      ],
      visibleFrames: [
        current.windowID: target,
        withinTolerance.windowID: target.offsetBy(dx: 0.5, dy: -0.5),
        drifted.windowID: target.offsetBy(dx: 3, dy: 0),
      ],
    )

    #expect(pending == [drifted: target, offscreen: target])

    let forced = WindowTilerClient.framesNeedingApply(
      targets: [
        current: target,
        withinTolerance: target,
        drifted: target,
        offscreen: target,
      ],
      visibleFrames: [
        current.windowID: target,
        withinTolerance.windowID: target,
        drifted.windowID: target,
        offscreen.windowID: target,
      ],
      forceAllFrames: true,
    )

    #expect(Set(forced.keys) == [current, withinTolerance, drifted, offscreen])
  }

  @Test
  func `current frames finish from fast preflight without entering a PID lane`() async {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.current")
    let target = CGRect(x: 8, y: 41, width: 800, height: 600)
    let snapshotCount = LockIsolated(0)
    let appliedPIDs = LockIsolated<[pid_t]>([])
    let skipped = LockIsolated<[WindowFrameApplyCoordinator.Skip]>([])
    let coordinator = WindowFrameApplyCoordinator(
      currentFrames: { keys in
        #expect(keys == [key])
        #expect(!Thread.isMainThread)
        snapshotCount.withValue { $0 += 1 }
        return [key.windowID: target]
      },
      applyForPID: { pid, _, _, _, _ in
        appliedPIDs.withValue { $0.append(pid) }
      },
      didSkip: { value in
        skipped.withValue { $0.append(value) }
      },
    )

    await coordinator.apply(FrameApplication(windowFrames: [key: target]))

    #expect(snapshotCount.value == 1)
    #expect(appliedPIDs.value.isEmpty)
    #expect(skipped.value == [.request(frameCount: 1)])
    #expect(coordinator.activePIDCount == 0)
  }

  @Test
  func `idle PID lane reuses the fast preflight snapshot`() async {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.revalidate")
    let target = CGRect(x: 8, y: 41, width: 800, height: 600)
    let snapshotCount = LockIsolated(0)
    let appliedPIDs = LockIsolated<[pid_t]>([])
    let skipped = LockIsolated<[WindowFrameApplyCoordinator.Skip]>([])
    let coordinator = WindowFrameApplyCoordinator(
      currentFrames: { keys in
        #expect(keys == [key])
        return snapshotCount.withValue { count in
          count += 1
          return count == 1 ? [:] : [key.windowID: target]
        }
      },
      applyForPID: { pid, _, _, _, _ in
        appliedPIDs.withValue { $0.append(pid) }
      },
      didSkip: { value in
        skipped.withValue { $0.append(value) }
      },
    )

    await coordinator.apply(FrameApplication(windowFrames: [key: target]))

    #expect(snapshotCount.value == 1)
    #expect(appliedPIDs.value == [key.pid])
    #expect(skipped.value.isEmpty)
    #expect(coordinator.activePIDCount == 0)
  }

  @Test
  func `forced BSP writes skip WindowServer and retire lanes across PID churn`() async {
    let target = CGRect(x: 8, y: 41, width: 800, height: 600)
    let applied = LockIsolated<[WindowKey]>([])
    let coordinator = WindowFrameApplyCoordinator(
      currentFrames: { _ in
        Issue.record("A forced write does not consume a geometry snapshot")
        return [:]
      },
      applyForPID: { pid, frames, visible, forced, _ in
        #expect(forced && visible.isEmpty)
        #expect(frames.keys.allSatisfy { $0.pid == pid })
        applied.withValue { $0.append(contentsOf: frames.keys) }
      },
    )
    let keys = (1...100).map { WindowKey(pid: pid_t($0), windowID: CGWindowID($0), bundleId: "app") }
    for key in keys {
      await coordinator.apply(FrameApplication(windowFrames: [key: target], forceAllFrames: true))
    }
    #expect(applied.value == keys)
    #expect(coordinator.activePIDCount == 0)
  }

  @Test
  func `blocked PID does not hold up another PID lane`() async {
    let blocked = WindowKey(pid: 1, windowID: 10, bundleId: "app.blocked")
    let independent = WindowKey(pid: 2, windowID: 20, bundleId: "app.independent")
    let target = CGRect(x: 8, y: 41, width: 800, height: 600)
    let releaseBlockedPID = DispatchSemaphore(value: 0)
    let (startedPIDs, startedPIDsContinuation) = AsyncStream<pid_t>.makeStream(
      bufferingPolicy: .unbounded
    )
    let coordinator = WindowFrameApplyCoordinator(
      currentFrames: { keys in
        #expect(Set(keys) == [blocked, independent])
        return [:]
      },
      applyForPID: { pid, _, _, _, _ in
        startedPIDsContinuation.yield(pid)
        if pid == blocked.pid {
          releaseBlockedPID.wait()
        }
      },
    )

    let application = Task {
      await coordinator.apply(FrameApplication(windowFrames: [
        blocked: target,
        independent: target,
      ]))
    }
    let bothStarted = await receives(
      [blocked.pid, independent.pid],
      from: startedPIDs,
    )
    releaseBlockedPID.signal()
    startedPIDsContinuation.finish()
    await application.value

    #expect(bothStarted)
    #expect(coordinator.activePIDCount == 0)
  }

  @Test
  func `cancelled preflight releases overlapping tickets without delaying an independent forced write`() async {
    let busy = WindowKey(pid: 1, windowID: 10, bundleId: "app.busy")
    let idle = WindowKey(pid: 2, windowID: 20, bundleId: "app.idle")
    let target = CGRect(x: 10, y: 20, width: 500, height: 600)
    let release = DispatchSemaphore(value: 0)
    let events = AsyncStream<String>.makeStream()
    let writes = LockIsolated<[pid_t]>([])
    let coordinator = WindowFrameApplyCoordinator(
      currentFrames: { keys in
        #expect(keys == [busy])
        events.continuation.yield("preflight")
        release.wait()
        return [:]
      },
      applyForPID: { pid, _, _, forced, _ in
        #expect(forced)
        writes.withValue { $0.append(pid) }
        if pid == idle.pid {
          events.continuation.yield("independent")
        }
      },
    )
    let older = Task {
      await coordinator.apply(FrameApplication(windowFrames: [busy: target]))
    }
    let started = await receives(["preflight"], from: events.stream)
    older.cancel()
    let replacement = Task {
      await coordinator.apply(FrameApplication(
        windowFrames: [busy: target, idle: target],
        forceAllFrames: true,
      ))
    }
    let independentFinished = await receives(["independent"], from: events.stream)
    release.signal()
    await older.value
    await replacement.value
    events.continuation.finish()
    #expect(started)
    #expect(independentFinished)
    #expect(writes.value == [idle.pid, busy.pid])
    #expect(coordinator.activePIDCount == 0)
  }

  @Test
  func `busy PID revalidates a current preflight after an older write`() async {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.latest")
    let idle = WindowKey(pid: 2, windowID: 20, bundleId: "app.idle")
    let staleTarget = CGRect(x: 8, y: 41, width: 800, height: 600)
    let latestTarget = CGRect(x: 8, y: 41, width: 600, height: 600)
    let visibleFrames = LockIsolated<[CGWindowID: CGRect]>([:])
    let snapshotCount = LockIsolated(0)
    let writes = LockIsolated<[CGRect]>([])
    let releaseStaleWrite = DispatchSemaphore(value: 0)
    let (events, eventsContinuation) = AsyncStream<String>.makeStream(
      bufferingPolicy: .unbounded
    )
    let coordinator = WindowFrameApplyCoordinator(
      currentFrames: { keys in
        let count = snapshotCount.withValue {
          $0 += 1
          return $0
        }
        if count == 2 {
          #expect(keys == [idle])
          eventsContinuation.yield("latest-preflight")
          return [idle.windowID: latestTarget]
        }
        #expect(keys == [key])
        return visibleFrames.value
      },
      applyForPID: { _, frames, _, _, isCancelled in
        guard let target = frames[key] else { return }
        if target == staleTarget {
          eventsContinuation.yield("stale-started")
          releaseStaleWrite.wait()
        }
        guard !isCancelled() else { return }
        visibleFrames.withValue { $0[key.windowID] = target }
        writes.withValue { $0.append(target) }
      },
    )

    let staleApplication = Task {
      await coordinator.apply(FrameApplication(windowFrames: [key: staleTarget]))
    }
    let staleStarted = await receives(["stale-started"], from: events)
    visibleFrames.withValue { $0[key.windowID] = latestTarget }
    let latestApplication = Task {
      await coordinator.apply(FrameApplication(windowFrames: [key: latestTarget, idle: latestTarget]))
    }
    let latestPreflightFinished = await receives(["latest-preflight"], from: events)
    releaseStaleWrite.signal()
    await staleApplication.value
    await latestApplication.value
    eventsContinuation.finish()

    #expect(staleStarted)
    #expect(latestPreflightFinished)
    #expect(snapshotCount.value == 3)
    #expect(writes.value == [staleTarget, latestTarget])
    #expect(visibleFrames.value[key.windowID] == latestTarget)
    #expect(coordinator.activePIDCount == 0)
  }

}

private func receives<Value: Hashable & Sendable>(
  _ expected: Set<Value>,
  from stream: AsyncStream<Value>,
) async -> Bool {
  await withTaskGroup(of: Bool.self) { group in
    group.addTask {
      var remaining = expected
      for await value in stream {
        remaining.remove(value)
        if remaining.isEmpty {
          return true
        }
      }
      return false
    }
    group.addTask {
      try? await Task.sleep(for: .seconds(2))
      return false
    }
    let result = await group.next() ?? false
    group.cancelAll()
    return result
  }
}
