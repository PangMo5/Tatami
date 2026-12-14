// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import Dependencies
import Testing
@testable import TatamiKit

struct InputAndPresentationLifetimeTests {

  @Test
  func `keyboard focus between windows of one app reopens hover admission`() {
    let focus = HoverFocusOwnership()
    let first = MirrorWindowRegistry.Target(pid: 10, windowID: 11)
    #expect(focus.select(first))
    focus.observed(windowID: first.windowID, generation: focus.observation(for: first.pid))
    #expect(!focus.select(first))
    focus.observed(windowID: 12, generation: focus.observation(for: 20))
    #expect(!focus.select(first))
    focus.observed(windowID: 12, generation: focus.observation(for: first.pid))
    #expect(focus.select(first))
    focus.observed(windowID: nil, generation: focus.observation(for: first.pid))
    #expect(focus.select(first))
  }

  @Test
  func `late same-app AX resolution cannot invalidate a newer pointer request`() {
    let focus = HoverFocusOwnership()
    let first = MirrorWindowRegistry.Target(pid: 10, windowID: 11)
    let second = MirrorWindowRegistry.Target(pid: 10, windowID: 12)
    #expect(focus.select(first))
    let old = focus.observation(for: first.pid)
    #expect(focus.select(second))
    focus.observed(windowID: first.windowID, generation: old)
    #expect(focus.target == second)
    #expect(focus.select(first))
    focus.observed(windowID: second.windowID, generation: old)
    #expect(focus.target == first)
    focus.clear()
    focus.observed(windowID: first.windowID, generation: old)
    #expect(focus.target == nil)
  }

  @Test
  func `unmanaged pointer hits expire on membership mirror display or identity changes`() {
    let hit = IgnoredPointerWindow(id: 11, display: CGRect(x: 0, y: 0, width: 800, height: 600))
    func skipsScan(_ id: CGWindowID, x: CGFloat = 100, managed: Bool = false, mirror: Bool = false) -> Bool {
      hit.stillIgnored(
        windowUnderPointer: id,
        at: CGPoint(x: x, y: 100),
        isManaged: { _ in managed },
        mayContainMirror: { mirror },
      )
    }
    #expect(skipsScan(11))
    #expect(!skipsScan(11, managed: true))
    #expect(!skipsScan(11, mirror: true))
    #expect(!skipsScan(11, x: 850))
    #expect(!skipsScan(12))
    #expect(!skipsScan(0))
  }

  @Test
  func `a focus handover shares one stack and verifies hidden siblings in one identity query`() {
    let visible = WindowKey(pid: 10, windowID: 1, bundleId: "app.editor")
    let hidden = WindowKey(pid: 10, windowID: 2, bundleId: "app.editor")
    let retired = WindowKey(pid: 11, windowID: 3, bundleId: "app.notes")
    var reads = 0
    var lookups = [[WindowKey]]()
    let evidence = FloatingFocusEvidence.capture(
      [visible, hidden, retired],
      checksOcclusion: true,
      onScreen: {
        reads += 1
        return [
          WindowServerWindow(id: 1, surface: .init(ownerPID: 10, layer: 0, frame: .zero), title: nil),
          WindowServerWindow(id: 3, surface: .init(ownerPID: 99, layer: 0, frame: .zero), title: nil),
        ]
      },
      lookup: { keys in
        lookups.append(keys)
        return [hidden]
      },
    )
    #expect(reads == 1)
    #expect(lookups == [[hidden, retired]])
    #expect(evidence?.existing == [visible, hidden])
    let ordinary = FloatingFocusEvidence.capture(
      [visible, hidden],
      checksOcclusion: false,
      onScreen: { reads += 1
        return nil
      },
      lookup: { keys in
        lookups.append(keys)
        return Set(keys)
      },
    )
    #expect(ordinary?.existing == [visible, hidden])
    #expect(reads == 1)
    #expect(lookups == [[hidden, retired], [visible, hidden]])
    #expect(FloatingFocusEvidence.capture([hidden], checksOcclusion: false, lookup: { _ in nil }) == nil)
    #expect(FloatingFocusEvidence.capture([visible], checksOcclusion: true, onScreen: { nil }) == nil)
  }

  @Test
  func `permission callbacks use the published session and stop immediately on revocation`() async {
    let queries = LockIsolated(0)
    let stopped = AsyncStream<Void>.makeStream()
    let access = EventTapAccess(
      isTrusted: {
        queries.withValue { $0 += 1 }
        return true
      },
      canCaptureInput: { false },
      startMonitoring: { _ in { } },
    )
    #expect(access.register { stopped.continuation.finish() } != nil)
    for _ in 0..<10_000 {
      #expect(access.permitsCallbackInput)
    }
    #expect(queries.value == 0)
    access.revalidateCaptureAccess()
    for await _ in stopped.stream { }
    #expect(!access.permitsCallbackInput)
    #expect(queries.value == 1)
    #expect(access.register { } == nil)
  }

  @Test
  func `a disabled permission probe replies to pending input without running unrelated sources`() throws {
    func pending(_ count: UnsafeMutablePointer<Int>) throws -> CFRunLoopSource {
      var context = CFRunLoopSourceContext()
      context.info = UnsafeMutableRawPointer(count)
      context.perform = { $0?.assumingMemoryBound(to: Int.self).pointee += 1 }
      let source = try #require(CFRunLoopSourceCreate(nil, 0, &context))
      CFRunLoopSourceSignal(source)
      return source
    }

    var replies = 0
    var unrelated = 0
    try withUnsafeMutablePointer(to: &replies) { reply in
      try withUnsafeMutablePointer(to: &unrelated) { other in
        let source = try pending(reply)
        let ordinary = try pending(other)
        let loop = CFRunLoopGetCurrent()
        CFRunLoopAddSource(loop, ordinary, .defaultMode)
        defer { CFRunLoopRemoveSource(loop, ordinary, .defaultMode) }
        EventTapAccess.drainDisabledProbe(source)
        EventTapAccess.drainDisabledProbe(source)
      }
    }
    #expect(replies == 1)
    #expect(unrelated == 0)
  }

  @Test
  func `event tap sources attach and detach in the installation turn`() async {
    let state = await withCheckedContinuation { continuation in
      EventTapThread.shared.perform {
        var context = CFRunLoopSourceContext()
        context.perform = { _ in }
        let source = CFRunLoopSourceCreate(nil, 0, &context)!
        let loop = CFRunLoopGetCurrent()
        EventTapThread.shared.addSource(source)
        let installed = CFRunLoopContainsSource(loop, source, .defaultMode)
        EventTapThread.shared.removeSource(source)
        let removed = !CFRunLoopContainsSource(loop, source, .defaultMode)
        continuation.resume(returning: installed && removed)
      }
    }
    #expect(state)
  }

  @Test
  func `a physical callback supplying a proxy retires its wake while retaining exact acknowledgment`() throws {
    var acknowledgments = MirrorInputAcknowledgments()
    let wake = acknowledgments.requestWake()
    #expect(acknowledgments.pendingWakeTag == wake)
    let event = try #require(CGEvent(
      mouseEventSource: nil,
      mouseType: .leftMouseDragged,
      mouseCursorPosition: .zero,
      mouseButton: .left,
    ))
    let replay = try #require(nativeMirrorReplayEvent(event, tag: MirrorInputEventOrigin.tag(windowID: 4)))
    acknowledgments.posted(replay)
    #expect(acknowledgments.pendingWakeTag == nil)
    #expect(acknowledgments.hasPending)
    let rejected = acknowledgments.accept(event)
    #expect(!rejected)
    let accepted = acknowledgments.accept(replay)
    #expect(accepted)
    #expect(!acknowledgments.hasPending)
    let next = acknowledgments.requestWake()
    #expect(next != wake)
    acknowledgments.reset()
    #expect(acknowledgments.pendingWakeTag == nil)
  }

  @Test
  func `old deadline deliveries cannot cancel a later relay or a completed gesture`() {
    var watch = MirrorInputDeadline()
    let start = DispatchTime.now()
    let initial = watch.arm("hit-test", now: start)
    let next = watch.arm("preparation", now: start + .milliseconds(10))
    #expect(watch.expire(now: initial) == nil)
    #expect(watch.expire(now: next) == "preparation")
    #expect(watch.expire(now: next) == nil)
    for offset in 0..<10_000 {
      _ = watch.arm("relay", now: next + .microseconds(offset))
      watch.disarm()
    }
    #expect(watch.expire(now: next + .seconds(3)) == nil)
  }

  @Test
  func `overview exit and unavailable captures cannot perpetuate frame polling`() {
    let key = WindowKey(pid: 10, windowID: 11, bundleId: "app.editor")
    let other = WindowKey(pid: 20, windowID: 12, bundleId: "app.reader")
    let start = ContinuousClock.now
    var watch = MarkerPresentationWatch()
    watch.start([key], now: start)
    #expect(watch.shouldWait(for: [key], now: start))
    #expect(watch.shouldWait(for: nil, now: start))
    #expect(!watch.shouldWait(for: [other], now: start))
    for ms in stride(from: 30, through: 240, by: 30) {
      watch.start([key], now: start + .milliseconds(ms), isNewTransition: false)
    }
    #expect(!watch.shouldWait(for: [key], now: start + .milliseconds(250)))
    #expect(!watch.shouldWait(for: nil, now: start + .milliseconds(250)))

    let later = start + .seconds(1)
    watch.start([other], now: later)
    #expect(watch.shouldWait(for: [other], now: later))
    watch.remove(other)
    #expect(!watch.shouldWait(for: [other], now: later))
  }

}
