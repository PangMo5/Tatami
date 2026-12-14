// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ApplicationServices
import Dependencies
import Testing
@testable import TatamiKit

struct WindowObserverLifetimeTests {

  @Test
  func `a failed setter retires only its own generation`() {
    let tracker = WindowFrameWriteTracker()
    let key = WindowKey(pid: 1, windowID: 100, bundleId: "app.writes")
    let superseded = tracker.begin(key, target: .zero)
    let current = tracker.begin(key, target: .zero)
    tracker.finish(key, generation: superseded, expectsEcho: false)
    #expect(tracker.geometryReadDisposition(for: key, pointerDriven: true) == .suppressOwnWrite)
    tracker.finish(key, generation: current, expectsEcho: false)
    #expect(tracker.geometryReadDisposition(for: key, pointerDriven: false) == .ignore)
  }

  @Test
  func `write guards retire only on exact native termination even without echoes`() {
    let tracker = WindowFrameWriteTracker()
    let survivor = WindowKey(pid: 2, windowID: 101, bundleId: "app.siblings")
    let target = CGRect(x: 10, y: 20, width: 900, height: 700)
    let generation = tracker.begin(survivor, target: target)
    tracker.finish(survivor, generation: generation)

    for id in CGWindowID(1_000)..<11_000 {
      let key = WindowKey(pid: 1, windowID: id, bundleId: survivor.bundleId)
      let write = tracker.begin(key, target: target)
      tracker.finish(key, generation: write)
      tracker.windowDidTerminate(id)
      #expect(tracker.geometryReadDisposition(for: key, pointerDriven: false) == .ignore)
    }

    let closed = WindowKey(pid: 1, windowID: 102, bundleId: survivor.bundleId)
    let inFlight = tracker.begin(closed, target: target)
    tracker.processDidTerminate(closed.pid)
    tracker.finish(closed, generation: inFlight)
    #expect(tracker.geometryReadDisposition(for: closed, pointerDriven: false) == .ignore)
    #expect(tracker.geometryReadDisposition(for: survivor, pointerDriven: false) == .read)
    #expect(tracker.routeGeometryEvent(for: survivor, frame: target, pointerDriven: true) == .ignore)
  }

  @Test
  func `window creation registers only newly observed AX elements`() {
    var subscriptions = AXNotificationSubscriptions<Int>(["moved", "resized", "destroyed"])
    var calls = 0
    for count in 1...100 {
      let ready = subscriptions.refresh(Array(1...count)) { _, _ in
        calls += 1
        return .success
      }
      #expect(ready)
    }
    #expect(calls == 300)

    subscriptions.remove(1)
    let refreshed = subscriptions.refresh([1, 2]) { _, _ in
      calls += 1
      return .notificationAlreadyRegistered
    }
    #expect(refreshed)
    #expect(calls == 303)

    // The previous successful enumeration retired element 3 even if no
    // destroy callback arrived. Reuse must arm all three notifications.
    let reappeared = subscriptions.refresh([1, 2, 3]) { _, _ in
      calls += 1
      return .success
    }
    #expect(reappeared)
    #expect(calls == 306)
  }

  @Test
  func `unsupported window notifications do not drive retries or mask transient failures`() {
    var subscriptions = AXNotificationSubscriptions<Int>(["moved", "destroyed"])
    let first = subscriptions.refresh([1, 2], retryUnsupported: false) { element, name in
      if element == 1 {
        return .notificationUnsupported
      }
      return name == "moved" ? .cannotComplete : .success
    }
    #expect(!first)
    var calls = [Int: [String]]()
    let recovered = subscriptions.refresh([1, 2], retryUnsupported: false) { element, name in
      calls[element, default: []].append(name)
      return element == 1 ? .notificationUnsupported : .success
    }
    #expect(recovered)
    #expect(calls == [1: ["moved", "destroyed"], 2: ["moved"]])

    calls.removeAll()
    let refreshed = subscriptions.refresh([1, 2, 3], retryUnsupported: false) { element, name in
      calls[element, default: []].append(name)
      return .success
    }
    #expect(refreshed)
    #expect(calls == [1: ["moved", "destroyed"], 3: ["moved", "destroyed"]])
  }

  @Test
  func `partial AX readiness retries every failed registration without replaying successes`() {
    var subscriptions = AXNotificationSubscriptions<Int>(["focus", "title", "created"])
    let installed = subscriptions.refresh([1]) { _, name in
      switch name {
      case "title": .notificationUnsupported
      case "created": .cannotComplete
      default: .success
      }
    }
    #expect(!installed)
    var retry = [String]()
    let ready = subscriptions.refresh([1]) { _, name in
      retry.append(name)
      return .success
    }
    #expect(ready)
    #expect(retry == ["title", "created"])
  }

  @Test
  func `a cancelled switch cannot cancel another request's shared observer startup`() async {
    let candidate = RunningAppSnapshot(pid: 101, bundleId: "app.shared")
    let started = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let installed = LockIsolated(0)
    let registry = WindowObserverRegistry(eventSink: CoalescingWindowEventBuffer()) { pid, id, _ in
      WindowObservedAppHandle(
        pid: pid,
        bundleId: id,
        install: {
          started.continuation.finish()
          for await _ in release.stream { }
          guard !Task.isCancelled else { return nil }
          installed.withValue { $0 += 1 }
          return 1
        },
        tearDown: { },
        stopThread: { },
      )
    }
    let snapshot = RunningAppsSnapshot(candidates: [candidate], livePids: [candidate.pid])
    let first = Task {
      await registry.observe(bundleIds: [candidate.bundleId]) { _, _ in snapshot }
    }
    for await _ in started.stream { }
    await registry.observe(bundleIds: [candidate.bundleId]) { _, _ in snapshot }
    first.cancel()
    release.continuation.finish()
    await first.value
    #expect(installed.value == 1)
  }

  @Test
  func `concurrent scoped app snapshots preserve pending interest and forget retired processes`() async {
    let first = RunningAppSnapshot(pid: 101, bundleId: "app.first")
    let second = RunningAppSnapshot(pid: 102, bundleId: "app.second")
    let started = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let installed = LockIsolated<[pid_t]>([])
    let retired = LockIsolated<[pid_t]>([])
    let registry = WindowObserverRegistry(eventSink: CoalescingWindowEventBuffer()) { pid, id, _ in
      WindowObservedAppHandle(
        pid: pid,
        bundleId: id,
        install: {
          installed.withValue { $0.append(pid) }
          return 1
        },
        tearDown: { retired.withValue { $0.append(pid) } },
        stopThread: { },
      )
    }
    let slow = Task {
      await registry.observe(bundleIds: [first.bundleId]) { requested, tracked in
        #expect(requested == [first.bundleId])
        #expect(tracked == requested)
        started.continuation.finish()
        for await _ in release.stream { }
        return RunningAppsSnapshot(candidates: [first], livePids: [first.pid])
      }
    }
    for await _ in started.stream { }

    await registry.observe(bundleIds: [second.bundleId]) { requested, tracked in
      #expect(requested == [second.bundleId])
      #expect(tracked == [first.bundleId, second.bundleId])
      return RunningAppsSnapshot(candidates: [second], livePids: [first.pid, second.pid])
    }
    release.continuation.finish()
    await slow.value
    #expect(installed.value == [second.pid, first.pid])
    #expect(retired.value.isEmpty)

    await registry.observe(bundleIds: []) { requested, tracked in
      #expect(requested.isEmpty)
      #expect(tracked == [first.bundleId, second.bundleId])
      return RunningAppsSnapshot(candidates: [], livePids: [first.pid])
    }
    await registry.observe(bundleIds: [first.bundleId]) { _, tracked in
      #expect(tracked == [first.bundleId])
      return RunningAppsSnapshot(candidates: [first], livePids: [first.pid])
    }
    #expect(retired.value == [second.pid])
    #expect(installed.value == [second.pid, first.pid])
  }

}
