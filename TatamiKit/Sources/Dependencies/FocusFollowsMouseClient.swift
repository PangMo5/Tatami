// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import Dependencies
import DependenciesMacros
import Foundation
import os
import OSLog

// MARK: - FocusFollowsMouseClient

/// Mouse-driven focus: while enabled, the app under the cursor becomes
/// frontmost. A configurable modifier temporarily suspends the
/// behavior.
@DependencyClient
struct FocusFollowsMouseClient: Sendable {
  /// Apply new settings. Pass `enabled = false` to tear the monitor down.
  var configure: @Sendable (FocusFollowsMouseConfig) async -> Void
}

// MARK: - FocusFollowsMouseConfig

struct FocusFollowsMouseConfig: Sendable, Hashable {
  init(
    enabled: Bool,
    disableModifier: FocusFollowsMouseModifier,
    ignoreFullscreen: Bool = true,
  ) {
    self.enabled = enabled
    self.disableModifier = disableModifier
    self.ignoreFullscreen = ignoreFullscreen
  }

  var enabled: Bool
  var disableModifier: FocusFollowsMouseModifier
  /// Skip full-display windows only while staying on the same display.
  var ignoreFullscreen: Bool
}

// MARK: - FocusFollowsMouseClient + DependencyKey

extension FocusFollowsMouseClient: DependencyKey {
  static let liveValue: FocusFollowsMouseClient = {
    @Dependency(\.debugLog) var debugLog
    @Dependency(\.focusEventOrigin) var focusEventOrigin
    @Dependency(\.managedWindows) var managedWindows
    @Dependency(\.overlayAwareness) var overlayAwareness
    let controller = LiveFocusFollowsMouseController(
      debugLog: debugLog,
      focusEventOrigin: focusEventOrigin,
      managedWindows: managedWindows,
      overlayAwareness: overlayAwareness,
    )
    return FocusFollowsMouseClient { config in
      await controller.configure(config)
    }
  }()

  static let testValue = FocusFollowsMouseClient(configure: { _ in })
  static let previewValue = testValue
}

extension DependencyValues {
  var focusFollowsMouse: FocusFollowsMouseClient {
    get { self[FocusFollowsMouseClient.self] }
    set { self[FocusFollowsMouseClient.self] = newValue }
  }
}

// MARK: - LiveFocusFollowsMouseController

/// Owns the system-wide event tap and latest-input state for the lifetime
/// of the process. Reconfiguring tears the tap down and reinstalls it;
/// disabling stops it. We use a `CGEventTap` (session-level, listen-
/// only) rather than `NSEvent.addGlobalMonitorForEvents` so mouse
/// movement still reaches us while other apps are mid-drag — global
/// monitors miss events whenever the active drag target owns the
/// mouse-tracking session.
private final class LiveFocusFollowsMouseController: @unchecked Sendable {

  // MARK: Lifecycle

  init(
    debugLog: DebugLogClient,
    focusEventOrigin: FocusEventOriginClient,
    managedWindows: ManagedWindowsClient,
    overlayAwareness: OverlayAwarenessClient,
  ) {
    self.debugLog = debugLog
    self.focusEventOrigin = focusEventOrigin
    self.managedWindows = managedWindows
    self.overlayAwareness = overlayAwareness
  }

  // MARK: Internal

  func configure(_ next: FocusFollowsMouseConfig) async {
    // The event thread owns input bookkeeping; a separate serial worker reads
    // WindowServer. Neither the main thread nor the event tap waits for IPC.
    EventTapThread.shared.perform { [self] in
      installOrTearDown(next)
    }
  }

  // MARK: Fileprivate

  fileprivate var config = FocusFollowsMouseConfig(enabled: false, disableModifier: .option)
  fileprivate let debugLog: DebugLogClient

  /// Macros / heavy work in some apps can starve the tap; macOS responds
  /// by sending a `tapDisabledByTimeout` event and turning the tap off.
  /// Flip it back on so focus-follows-mouse keeps working.
  fileprivate func reEnableTap() {
    EventTapAccess.shared.revalidateCaptureAccess()
    guard EventTapAccess.shared.permitsCallbackInput else { return }
    if let tap = eventTap {
      debugLog.log("FocusDiag", "ffm tap disabled by system — re-enabling")
      CGEvent.tapEnable(tap: tap, enable: true)
    }
  }

  /// Runs on the event-tap thread. Capture the latest input without waiting
  /// for WindowServer or imposing a timing interval. The focus task hops
  /// briefly to the main actor for AppKit identity + mirror handoff, while its
  /// timeout-prone Accessibility lookup/read/write runs on the focus worker.
  fileprivate func handle(
    location: CGPoint,
    flags: CGEventFlags,
    timestamp: CGEventTimestamp,
    windowUnderPointer: CGWindowID,
  ) {
    guard config.enabled else { return }
    guard !MirrorWindowRegistry.shared.isNativeInputActive() else {
      cancelPendingInput(at: location)
      return
    }
    if modifiersIndicateDisable(flags) {
      cancelPendingInput(at: location)
      return
    }

    let warpEvaluation = ProgrammaticPointerWarpGate.shared.evaluateMouseMove(
      at: location,
      timestamp: timestamp,
    )
    if warpEvaluation.generation != lastObservedWarpGeneration {
      lastObservedWarpGeneration = warpEvaluation.generation
      lastLoggedSuppressedWarpGeneration = nil
      pointerInputs.invalidate()
      hoverFocus.clear()
      ignoredWindow = nil
      focusTask?.cancel()
      focusTask = nil
      displayContext.origin = warpEvaluation.warpDestination
    }
    guard warpEvaluation.allowsFocus else {
      if
        debugLog.isEnabled(),
        lastLoggedSuppressedWarpGeneration != warpEvaluation.generation
      {
        lastLoggedSuppressedWarpGeneration = warpEvaluation.generation
        debugLog.log(
          "FocusDiag",
          "ffm suppress programmatic move generation=\(warpEvaluation.generation) at=(\(Int(location.x)),\(Int(location.y)))",
        )
      }
      return
    }

    // Native event identity avoids another WindowServer scan while moving
    // within the already-selected normal window. Mirrors still need redirection.
    if
      let lastFocusedTarget = hoverFocus.target,
      windowUnderPointer == lastFocusedTarget.windowID,
      managedWindows.isManaged(windowUnderPointer),
      !overlayAwareness.isBackgroundedProcess(lastFocusedTarget.pid)
    {
      // A quick departure and return must revoke the queued departure sample.
      pointerInputs.invalidate()
      displayContext.origin = location
      return
    }
    if ignoredWindow?.stillIgnored(
      windowUnderPointer: windowUnderPointer,
      at: location,
      isManaged: managedWindows.isManaged,
      mayContainMirror: { MirrorWindowRegistry.shared.mayContainMirror(at: location) },
    ) == true {
      // Keep the previous managed origin for cross-display gap detection.
      pointerInputs.invalidate()
      return
    }
    let sample = PointerSample(
      location: location,
      warpGeneration: warpEvaluation.generation,
      windowUnderPointer: windowUnderPointer,
    )
    guard pointerInputs.offer(sample) else { return }
    hitTestQueue.async { [self] in
      let windows = readWindowServerWindows([.optionOnScreenOnly, .excludeDesktopElements])
      let displays = Self.currentDisplayBounds()
      EventTapThread.shared.perform { [self] in
        guard
          EventTapAccess.shared.permitsCallbackInput,
          let latest = pointerInputs.takeLatest(),
          config.enabled
        else { return }
        applyHitTest(latest, windows: windows, displays: displays)
      }
    }
  }

  fileprivate func modifiersChanged(_ flags: CGEventFlags) {
    if modifiersIndicateDisable(flags) {
      cancelPendingInput()
    }
  }

  // MARK: Private

  private struct PointerSample: Sendable {
    var location: CGPoint
    var warpGeneration: UInt64
    var windowUnderPointer: CGWindowID
  }

  private let hoverFocus = HoverFocusOwnership.shared
  private var ignoredWindow: IgnoredPointerWindow?
  private var activationObserver: any NSObjectProtocol?

  private let hitTestQueue = DispatchQueue(label: "dev.PangMo5.Tatami.ffm-hit-test", qos: .userInteractive)
  private var pointerInputs = LatestFocusInputBuffer<PointerSample>()
  private var eventTap: CFMachPort?
  private var accessRegistration: UUID?
  private var runLoopSource: CFRunLoopSource?
  /// The in-flight focus hop. A newer fire cancels it so only the latest
  /// cursor target is applied — touched only on the event-tap thread, like
  /// the rest of this controller's lock-free state.
  private var focusTask: Task<Void, Never>?
  /// Last MFF warp generation observed on the event-tap thread. A generation
  /// change invalidates both the FFM window dedup and any queued focus hop.
  private var lastObservedWarpGeneration: UInt64 = 0
  private var lastLoggedSuppressedWarpGeneration: UInt64?
  /// Keep the origin until a managed target is admitted. A border gap or
  /// coalesced move must not consume the cross-display focus intent.
  private var displayContext = FocusFollowsMouseDisplayContext()
  private let focusEventOrigin: FocusEventOriginClient
  private let managedWindows: ManagedWindowsClient
  private let overlayAwareness: OverlayAwarenessClient

  /// Bounds of the display under `point`, in the global top-left Quartz space
  /// that `CGWindowList` bounds and `CGEvent` locations also use. Uses Core
  /// Graphics display services, which are safe to call off the main thread.
  private static func currentDisplayBounds() -> [CGRect] {
    var count: UInt32 = 0
    guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
    return ids.map(CGDisplayBounds)
  }

  private func cancelPendingInput(at location: CGPoint? = nil) {
    pointerInputs.invalidate()
    focusTask?.cancel()
    focusTask = nil
    hoverFocus.clear()
    ignoredWindow = nil
    displayContext.origin = location ?? CGEvent(source: nil)?.location
  }

  private func applyHitTest(_ sample: PointerSample, windows: [WindowServerWindow], displays: [CGRect]) {
    guard !MirrorWindowRegistry.shared.isNativeInputActive() else {
      cancelPendingInput(at: sample.location)
      return
    }
    guard ProgrammaticPointerWarpGate.shared.isCurrent(generation: sample.warpGeneration) else { return }
    let location = sample.location
    ignoredWindow = nil
    guard let info = topmostWindow(
      at: location,
      windowUnderPointer: sample.windowUnderPointer,
      windows: windows,
      displays: displays,
    ) else {
      focusTask?.cancel()
      hoverFocus.clear()
      return
    }
    displayContext.origin = location
    // Dedup on the window, not the app — moving between two windows of
    // the same app (e.g. two Ghostty windows) must still move focus.
    let target = MirrorWindowRegistry.Target(pid: info.pid, windowID: info.windowID)
    guard hoverFocus.select(target) else { return }
    if debugLog.isEnabled() {
      debugLog.log(
        "FocusDiag",
        "ffm fire pid=\(info.pid) wid=\(info.windowID) at=(\(Int(location.x)),\(Int(location.y)))",
      )
    }

    // Focus the specific window under the cursor so same-app movement lands on
    // the right window and cross-app movement transfers the frontmost process.
    // The latter needs the SLS user-generated focus path: plain
    // `NSRunningApplication.activate()` can leave keyboard focus in the old app,
    // especially with a secondary display connected.
    let pid = info.pid
    let windowID = info.windowID
    // Coalesce: cancel any still-pending hop so a burst of moves under
    // main-thread contention applies only the latest target — a queued hop
    // for a window the cursor has already left would land focus on the wrong
    // window. Latest-fire-wins.
    focusTask?.cancel()
    focusTask = Task { @MainActor in
      guard
        !Task.isCancelled,
        EventTapAccess.shared.permitsCallbackInput,
        !MirrorWindowRegistry.shared.isNativeInputActive(),
        !overlayAwareness.isBackgroundedProcess(pid),
        ProgrammaticPointerWarpGate.shared.isCurrent(
          generation: sample.warpGeneration
        )
      else { return }
      await focusWindowFollowingMouse(
        pid: pid,
        windowID: windowID,
        willPerformAXFocus: {
          self.focusEventOrigin.recordPointerDrivenFocus(windowID)
        },
      )
    }
  }

  /// Runs on the event-tap thread (via `configure` / the tap callback).
  private func installOrTearDown(_ next: FocusFollowsMouseConfig) {
    if config != next {
      cancelPendingInput()
    }
    config = next
    if next.enabled, eventTap == nil {
      install()
    } else if !next.enabled, eventTap != nil {
      teardown()
    }
  }

  private func install() {
    guard EventTapAccess.shared.permitsInput() else { return }
    // Listen for mouseMoved + the two tap-disabled signals so we can
    // re-enable if the system hangs the tap.
    let mask =
      (1 << CGEventType.mouseMoved.rawValue) |
      (1 << CGEventType.flagsChanged.rawValue) |
      (1 << CGEventType.tapDisabledByTimeout.rawValue) |
      (1 << CGEventType.tapDisabledByUserInput.rawValue)
    let info = Unmanaged.passUnretained(self).toOpaque()
    // `.defaultTap`, not `.listenOnly`: TCC gates active taps on
    // Accessibility but listen-only taps on Input Monitoring — every
    // listen-only tapCreate (even mouse-only, even with Accessibility
    // granted) pops the "receive keystrokes from any application"
    // warning and lists the app under Privacy → Input Monitoring. The
    // callback passes events through unmodified.
    guard
      let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: CGEventMask(mask),
        callback: focusFollowsMouseCallback,
        userInfo: info,
      )
    else {
      logger.error("CGEvent.tapCreate failed — check Accessibility permission")
      debugLog.log("FocusDiag", "ffm tap create FAILED (accessibility?)")
      return
    }
    guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
      CFMachPortInvalidate(tap)
      logger.error("focus-follows-mouse: failed to create run loop source")
      debugLog.log("FocusDiag", "ffm tap: run loop source FAILED")
      return
    }
    EventTapThread.shared.addSource(source)
    CGEvent.tapEnable(tap: tap, enable: true)
    eventTap = tap
    runLoopSource = source
    accessRegistration = EventTapAccess.shared.register { [weak self] in
      EventTapThread.shared.perform { [weak self] in self?.teardown() }
    }
    guard accessRegistration != nil else {
      teardown()
      return
    }
    // Activation by keyboard, Dock or another display can leave the pointer
    // over the previous app. Its next move must perform a fresh hit test.
    activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: nil,
    ) { [weak self] notification in
      let pid = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
      EventTapThread.shared.perform { [weak self] in
        guard let self else { return }
        if hoverFocus.target?.pid != pid {
          hoverFocus.clear()
        }
        ignoredWindow = nil
      }
    }
    debugLog.log("FocusDiag", "ffm tap installed")
  }

  private func teardown() {
    if let activationObserver {
      NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
      self.activationObserver = nil
    }
    EventTapAccess.shared.unregister(accessRegistration)
    accessRegistration = nil
    if let tap = eventTap {
      CGEvent.tapEnable(tap: tap, enable: false)
      CFMachPortInvalidate(tap)
    }
    if let src = runLoopSource {
      EventTapThread.shared.removeSource(src)
    }
    eventTap = nil
    runLoopSource = nil
    // Drop any pending focus hop so a move captured just before disable
    // can't move focus after FFM was turned off.
    cancelPendingInput()
    debugLog.log("FocusDiag", "ffm tap removed")
  }

  private func modifiersIndicateDisable(_ flags: CGEventFlags) -> Bool {
    switch config.disableModifier {
    case .none: false
    case .option: flags.contains(.maskAlternate)
    case .command: flags.contains(.maskCommand)
    case .control: flags.contains(.maskControl)
    case .shift: flags.contains(.maskShift)
    }
  }

  private func topmostWindow(
    at point: CGPoint,
    windowUnderPointer: CGWindowID,
    windows: [WindowServerWindow],
    displays: [CGRect],
  ) -> (pid: pid_t, windowID: CGWindowID, bounds: CGRect)? {
    // One lock acquisition for the mirror snapshot instead of one per entry.
    let mirrorTargets = MirrorWindowRegistry.shared.allTargets()
    let markerIDs = MirrorWindowRegistry.shared.markerWindowIDs()
    // Single pass in front-to-back z-order (the list's natural order),
    // stopping at the first hit — materializing the full window array per
    // fire is unnecessary allocation churn.
    // Only the bounds of the layer-0 windows *in front of* the hit are
    // kept, for the full-screen gap guard below.
    var frontBounds = [CGRect]()
    var candidate: (pid: pid_t, windowID: CGWindowID, bounds: CGRect)?
    for entry in windows where !markerIDs.contains(entry.id) {
      let pidNumber = entry.surface.ownerPID
      let windowNumber = entry.id
      let bounds = entry.surface.frame
      // A visible floating-mirror panel stands in for the window it
      // mirrors: hovering the mirror must focus the real floating window,
      // not the tile that happens to sit underneath the panel — otherwise
      // FFM and the overlay fight over focus during the hand-off.
      let alpha = entry.alpha
      if
        alpha > 0,
        let target = mirrorTargets[windowNumber],
        !overlayAwareness.isBackgroundedProcess(target.pid)
      {
        if bounds.contains(point) {
          if debugLog.isEnabled() {
            debugLog.log(
              "FocusDiag",
              "ffm mirror-redirect panel=\(windowNumber) alpha=\(alpha) -> pid=\(target.pid) wid=\(target.windowID)",
            )
          }
          candidate = (target.pid, target.windowID, bounds)
          break
        }
        continue
      }
      guard entry.surface.layer == 0, alpha > 0 else { continue }
      if bounds.contains(point) {
        // Only follow into a window Tatami manages. An unmanaged window on
        // top (notification banner, our own overlay) means leave focus put
        // — don't focus it, don't punch through to what's beneath it.
        if managedWindows.isManaged(windowNumber) {
          if !overlayAwareness.isBackgroundedProcess(pidNumber) {
            candidate = (pidNumber, windowNumber, bounds)
          }
        } else if windowNumber == windowUnderPointer, let display = displays.first(where: { $0.contains(point) }) {
          ignoredWindow = IgnoredPointerWindow(id: windowNumber, display: display)
        }
        break
      }
      frontBounds.append(bounds)
    }
    guard let candidate else { return nil }

    return displayContext.allowsFocus(
      on: candidate.bounds,
      at: point,
      displays: displays,
      frontBounds: frontBounds,
      ignoreFullscreen: config.ignoreFullscreen,
    ) ? candidate : nil
  }

}

// MARK: - HoverFocusOwnership

/// EventTapThread selects a hover target. The app's AX thread can invalidate
/// that exact selection when keyboard focus moves within the same process,
/// which does not emit an application activation. AX observations never set
/// a target or cancel pending pointer input. No lock crosses a system call.
final class HoverFocusOwnership: Sendable {

  // MARK: Internal

  static let shared = HoverFocusOwnership()

  var target: MirrorWindowRegistry.Target? {
    state.withLock { $0.target }
  }

  func select(_ target: MirrorWindowRegistry.Target) -> Bool {
    state.withLock {
      guard $0.target != target else { return false }
      $0.generation &+= 1
      $0.target = target
      return true
    }
  }

  func clear() {
    state.withLock { $0.target = nil }
  }

  /// Capture before the potentially blocking AX role/window lookup. A
  /// newer pointer selection (including A → B → A) owns a new generation.
  func observation(for pid: pid_t) -> UInt64? {
    state.withLock { $0.target?.pid == pid ? $0.generation : nil }
  }

  func observed(windowID: CGWindowID?, generation: UInt64?) {
    guard let generation else { return }
    state.withLock {
      if $0.generation == generation, $0.target?.windowID != windowID {
        $0.target = nil
      }
    }
  }

  // MARK: Private

  private struct State: Sendable {
    var generation: UInt64 = 0
    var target: MirrorWindowRegistry.Target?
  }

  private let state = OSAllocatedUnfairLock(initialState: State())

}

// MARK: - IgnoredPointerWindow

/// Only an exact match between the event and the frontmost normal window
/// can suppress a scan. A fullscreen gap, missing snapshot or unknown event
/// identity never enters this cache.
struct IgnoredPointerWindow: Sendable {
  let id: CGWindowID
  let display: CGRect

  func stillIgnored(
    windowUnderPointer: CGWindowID,
    at location: CGPoint,
    isManaged: (CGWindowID) -> Bool,
    mayContainMirror: () -> Bool,
  ) -> Bool {
    id != 0 && id == windowUnderPointer && display.contains(location)
      && !isManaged(id) && !mayContainMirror()
  }
}

// MARK: - FocusFollowsMouseDisplayContext

struct FocusFollowsMouseDisplayContext: Sendable {

  // MARK: Internal

  var origin: CGPoint?

  func allowsFocus(
    on bounds: CGRect,
    at point: CGPoint,
    displays: [CGRect],
    frontBounds: [CGRect],
    ignoreFullscreen: Bool,
  ) -> Bool {
    guard let display = displays.first(where: { $0.contains(point) }), covers(bounds, display) else {
      return true
    }
    let originDisplay = origin.flatMap { origin in displays.first { $0.contains(origin) } }
    let crossedDisplay = originDisplay.map { $0 != display } ?? false
    if ignoreFullscreen, !crossedDisplay {
      return false
    }
    // A full-display background showing through a front tile's spacing must
    // not steal focus, including while crossing into a different display.
    let gapMargin: CGFloat = 24
    return !frontBounds.contains { bounds in
      display.intersects(bounds)
        && !covers(bounds, display)
        && bounds.insetBy(dx: -gapMargin, dy: -gapMargin).contains(point)
    }
  }

  // MARK: Private

  /// True when `rect` fills at least 90% of `display` — i.e. a full-screen /
  /// maximized window rather than a tiled region.
  private func covers(_ rect: CGRect, _ display: CGRect) -> Bool {
    let overlap = rect.intersection(display)
    guard !overlap.isNull else { return false }
    let displayArea = display.width * display.height
    guard displayArea > 0 else { return false }
    return (overlap.width * overlap.height) / displayArea >= 0.9
  }

}

/// CGEventTap C callback. Hops onto the controller via the retained-
/// unmanaged pointer in `userInfo`. Observes only — returns the event
/// unmodified.
private func focusFollowsMouseCallback(
  proxy _: CGEventTapProxy,
  type: CGEventType,
  event: CGEvent,
  refcon: UnsafeMutableRawPointer?,
) -> Unmanaged<CGEvent>? {
  guard EventTapAccess.shared.permitsCallbackInput else { return Unmanaged.passUnretained(event) }
  guard let refcon else { return Unmanaged.passUnretained(event) }
  let controller = Unmanaged<LiveFocusFollowsMouseController>
    .fromOpaque(refcon).takeUnretainedValue()
  // The run-loop source lives on the shared event-tap thread, so this
  // callback already runs there — the controller's state is touched only
  // from this thread, so we call straight in. Extract the event's Sendable
  // scalars (location + flags) so we never retain the non-Sendable
  // `CGEvent` beyond the callback.
  switch type {
  case .mouseMoved:
    let location = event.location
    let flags = event.flags
    let timestamp = event.timestamp
    controller.handle(
      location: location,
      flags: flags,
      timestamp: timestamp,
      windowUnderPointer: CGWindowID(clamping: event.getIntegerValueField(.mouseEventWindowUnderMousePointer)),
    )

  case .flagsChanged:
    controller.modifiersChanged(event.flags)

  case .tapDisabledByTimeout,
       .tapDisabledByUserInput:
    controller.reEnableTap()

  default:
    break
  }
  return Unmanaged.passUnretained(event)
}

private let logger = Logger(subsystem: "dev.PangMo5.Tatami", category: "FocusFollowsMouse")

// MARK: - LatestFocusInputBuffer

/// Confined to the event thread. At most one read is active and one newest
/// sample is retained; completion consumes that sample even if motion stopped.
struct LatestFocusInputBuffer<Value> {

  // MARK: Internal

  mutating func offer(_ value: Value) -> Bool {
    latest = value
    guard !isReading else { return false }
    isReading = true
    return true
  }

  mutating func takeLatest() -> Value? {
    defer { latest = nil
      isReading = false
    }
    return latest
  }

  mutating func invalidate() {
    latest = nil
  }

  // MARK: Private

  private var latest: Value?
  private var isReading = false

}
