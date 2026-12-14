// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import CoreGraphics
import Dependencies
import Foundation

// MARK: - WindowKey

/// Stable, hashable identifier for a single macOS window.
///
/// Composed of the owning process pid and the system-wide
/// `CGWindowID`. Bound to a particular window for its lifetime — when
/// the user closes it, the same id never recurs, so it's safe to use
/// as the BSP tree leaf key.
public struct WindowKey: Hashable, Sendable, Codable {

  // MARK: Lifecycle

  public init(pid: pid_t, windowID: CGWindowID, bundleId: String) {
    self.pid = pid
    self.windowID = windowID
    self.bundleId = bundleId
  }

  // MARK: Public

  public var pid: pid_t
  public var windowID: CGWindowID
  public var bundleId: String

  /// Identity is `(pid, windowID)` — both are fixed for the window's lifetime
  /// and the pair never recurs. `bundleId` is a non-identifying payload
  /// (functionally determined by the window), so excluding it from equality
  /// and hashing keeps every Set / dictionary / BSP-leaf-key semantics
  /// identical while dropping per-key String hashing from every tree walk,
  /// frames lookup, and membership pass.
  public static func ==(lhs: WindowKey, rhs: WindowKey) -> Bool {
    lhs.pid == rhs.pid && lhs.windowID == rhs.windowID
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(pid)
    hasher.combine(windowID)
  }

}

// MARK: - SlotID

/// Occurrence-stable slot identity for a persisted layout leaf.
///
/// A saved layout can't reference a live `WindowKey` (pid/windowID are
/// reassigned across sessions), and a bare bundle id can't tell two windows of
/// one app apart. `SlotID` closes the gap: `occurrence` is the window's rank
/// among its app's windows sorted by `windowID` ascending. Within a session
/// windowIDs are stable, so a given window keeps its slot and a swap of two
/// same-app leaves persists which occurrence sits where. Across a full restart
/// windowIDs are reassigned, so the mapping is best-effort then.
public struct SlotID: Hashable, Sendable, Codable {
  public init(bundleId: String, occurrence: Int) {
    self.bundleId = bundleId
    self.occurrence = occurrence
  }

  public var bundleId: String
  public var occurrence: Int
}

/// Assign each live window its `SlotID` — occurrence = windowID-ascending rank
/// within its bundle. The Accessibility window order is unstable (and can drop
/// fullscreen windows), so windowID is the deterministic anchor.
public func slotAssignment(_ keys: [WindowKey]) -> [WindowKey: SlotID] {
  var byBundle = [String: [WindowKey]]()
  for key in keys { byBundle[key.bundleId, default: []].append(key) }
  var out = [WindowKey: SlotID]()
  for (bundleId, group) in byBundle {
    for (idx, key) in group.sorted(by: { $0.windowID < $1.windowID }).enumerated() {
      out[key] = SlotID(bundleId: bundleId, occurrence: idx)
    }
  }
  return out
}

/// Inverse of `slotAssignment` — the live window for each slot.
public func slotToKey(_ keys: [WindowKey]) -> [SlotID: WindowKey] {
  var out = [SlotID: WindowKey]()
  for (key, slot) in slotAssignment(keys) { out[slot] = key }
  return out
}

/// Private Accessibility bridge that maps an `AXUIElement` to its
/// `CGWindowID`. Apple has shipped this symbol since 10.10; every
/// common macOS tiling tool relies on it because the public AX API
/// has no other way to correlate an AX window handle with a CGS
/// window record.
@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(
  _ element: AXUIElement,
  _ identifier: UnsafeMutablePointer<CGWindowID>,
) -> AXError

extension WindowKey {
  /// Resolve a window's `WindowKey` from its `AXUIElement`. Fails if
  /// the bridge does (usually means the window has already been
  /// destroyed).
  public init?(axWindow: AXUIElement, pid: pid_t, bundleId: String) {
    var wid: CGWindowID = 0
    guard _AXUIElementGetWindow(axWindow, &wid) == .success, wid != 0 else {
      return nil
    }
    self.init(pid: pid, windowID: wid, bundleId: bundleId)
  }
}

/// Raise + focus a specific window. The gentle path uses public AX; the
/// force-front path routes through `SLSClient.focusWindow`.
/// `forceFront` (deliberate switches: window cycling, directional focus,
/// activation) makes the target the frontmost *application* via SLPS, so a
/// cross-app switch actually moves keyboard focus. Focus-follows-mouse selects
/// between these paths by comparing the current and target processes below.
@MainActor
public func focusWindow(
  pid: pid_t,
  windowID: CGWindowID,
  forceFront: Bool = false,
) async {
  await focusWindow(
    pid: pid,
    windowID: windowID,
    forceFront: forceFront,
    willPerformAXFocus: nil,
  )
}

@MainActor
private func focusWindow(
  pid: pid_t,
  windowID: CGWindowID,
  forceFront: Bool,
  willPerformAXFocus: (@Sendable () -> Void)?,
) async {
  @Dependency(\.overlayAwareness) var overlayAwareness
  let isEligible: @Sendable () -> Bool = {
    !overlayAwareness.isBackgroundedProcess(pid)
  }
  guard !Task.isCancelled, isEligible() else { return }
  // Capture user-intent order on MainActor before the mirror commit suspension
  // or the hop to the generic AX worker. Issuing this token inside the worker
  // lets an older suspended request start later and invalidate a newer focus.
  let request = focusAXLatestRequest.begin()
  // The overlay returns only after its restored panels are presented.
  // Keep focus ordering across this suspension; no fixed timing beat is needed.
  guard let restoredMirrors = await MirrorWindowRegistry.shared.notifyWillFocus(pid: pid) else { return }
  @Dependency(\.debugLog) var debugLog
  debugLog.log(
    "FocusDiag",
    "focusWindow pid=\(pid) wid=\(windowID) deferred=\(restoredMirrors) front=\(forceFront)",
  )
  guard
    !Task.isCancelled,
    focusAXLatestRequest.isCurrent(request),
    isEligible()
  else { return }

  // AppKit activation stays on the main actor. All timeout-prone AX lookup,
  // reads, writes, and raises run on the dedicated focus worker below.
  if !forceFront {
    guard
      !Task.isCancelled,
      focusAXLatestRequest.isCurrent(request),
      isEligible()
    else { return }
    if NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
      NSRunningApplication(processIdentifier: pid)?.activate()
    }
  }
  @Dependency(\.sls) var sls
  let focusStarted = ContinuousClock.now
  let result = await performFocusOffMain(
    pid: pid,
    windowID: windowID,
    forceFront: forceFront,
    fallbackToAppFront: true,
    sls: sls,
    request: request,
    isEligible: isEligible,
    willPerformAXFocus: willPerformAXFocus,
  )
  guard
    !Task.isCancelled,
    focusAXLatestRequest.isCurrent(request),
    isEligible()
  else { return }
  if case .activateApp = result {
    NSRunningApplication(processIdentifier: pid)?.activate()
  }
  debugLog.log(
    "FocusDiag",
    "focus completion pid=\(pid) wid=\(windowID) result=\(result) "
      + "hidden=\(NSRunningApplication(processIdentifier: pid)?.isHidden ?? true) "
      + "frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil") "
      + "elapsed=\(focusStarted.duration(to: .now))",
  )
  if case .completed = result, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
    await MirrorWindowRegistry.shared.notifyDidFocus(pid: pid, windowID: windowID)
  }
}

/// Focus policy for a hover target. AX raise is sufficient within one app, but
/// a different app must become the WindowServer front process; otherwise the
/// window can raise visually while keyboard focus stays in the old app. Treat
/// an unknown frontmost process as a required transfer too.
func focusFollowsMouseNeedsFrontmostTransfer(
  frontmostPID: pid_t?,
  targetPID: pid_t,
) -> Bool {
  frontmostPID != targetPID
}

/// Focus a hover target using the least forceful path that satisfies FFM's
/// contract. Same-app window changes remain a plain AX raise; cross-app changes
/// use the same synthesized user-generated SLS focus as other reliable window
/// switches, including on a secondary display.
@MainActor
func focusWindowFollowingMouse(
  pid: pid_t,
  windowID: CGWindowID,
  willPerformAXFocus: @escaping @Sendable () -> Void,
) async {
  let frontmostPID = NSWorkspace.shared.frontmostApplication.flatMap(cachedApplicationProcessIdentifier)
  await focusWindow(
    pid: pid,
    windowID: windowID,
    forceFront: focusFollowsMouseNeedsFrontmostTransfer(
      frontmostPID: frontmostPID,
      targetPID: pid,
    ),
    willPerformAXFocus: willPerformAXFocus,
  )
}

/// Force an app to the front when we don't have a specific target window (a
/// workspace switch whose focus target has no MRU / pinned window — e.g. first
/// visit to a workspace). Resolves the app's main window (else its first) and
/// routes through the same SLPS force-front path, so an accessory app actually
/// transfers the frontmost application even on a secondary display. Falls back
/// to a best-effort `activate()` only if no AX window can be resolved.
@MainActor
public func focusAppFront(pid: pid_t, excludingWindowIDs: Set<CGWindowID> = []) async {
  @Dependency(\.overlayAwareness) var overlayAwareness
  let isEligible: @Sendable () -> Bool = {
    !overlayAwareness.isBackgroundedProcess(pid)
  }
  guard !Task.isCancelled, isEligible() else { return }
  let request = focusAXLatestRequest.begin()
  guard
    await MirrorWindowRegistry.shared.notifyWillFocus(pid: pid) != nil,
    !Task.isCancelled,
    focusAXLatestRequest.isCurrent(request),
    isEligible()
  else { return }
  @Dependency(\.sls) var sls
  let result = await focusAppFrontOffMain(
    pid: pid,
    excludingWindowIDs: excludingWindowIDs,
    sls: sls,
    request: request,
    isEligible: isEligible,
  )
  guard
    !Task.isCancelled,
    focusAXLatestRequest.isCurrent(request),
    isEligible()
  else { return }
  if case .activateApp = result {
    NSRunningApplication(processIdentifier: pid)?.activate()
  }
}

// MARK: - FocusAXResult

enum FocusAXResult: Sendable, Equatable {
  case completed
  case activateApp
  case cancelled
}

/// AX calls are synchronous cross-process IPC. Each process gets one serial,
/// user-initiated lane: focus order stays deterministic within an app, while a
/// busy app can no longer hold up focus requests for unrelated processes.
private let focusAXQueues = AXPIDSerialQueueRegistry(
  label: "dev.PangMo5.Tatami.ax-window-focus"
)
private let focusAXLatestRequest = FocusAXLatestRequest()
private let focusAXMutationLock = NSLock()
private let focusAXMessagingTimeout: Float = 0.25

private let focusAXFenceQueue = BlockingWorkQueue(label: "dev.PangMo5.Tatami.ax-focus-fence")

/// Publish cancellation immediately, without waiting for in-flight AX IPC.
/// Visibility transactions await the mutation fence before changing visibility.
func invalidatePendingWindowFocus() {
  _ = focusAXLatestRequest.begin()
}

func awaitPendingWindowFocusMutations() async {
  await focusAXFenceQueue.run {
    focusAXMutationLock.withLock { }
  }
}

// MARK: - AXPIDSerialQueueRegistry

/// Maps synchronous AX IPC to one serial GCD lane per target process.
///
/// Count accepted operations until they return, including cancelled work.
/// A lane can vanish only when no queued or executing IPC still owns it.
/// All mutable state is protected by the admission lock.
final class AXPIDSerialQueueRegistry: @unchecked Sendable {

  // MARK: Lifecycle

  init(label: String) {
    self.label = label
  }

  // MARK: Internal

  var activePIDCount: Int {
    lock.withLock { lanes.count }
  }

  func enqueue(for pid: pid_t, _ operation: @escaping @Sendable () -> Void) {
    lock.withLock {
      let lane = lanes[pid] ?? Lane(queue: DispatchQueue(
        label: "\(label).pid-\(pid)",
        qos: .userInitiated,
      ))
      lanes[pid] = lane
      lane.pending += 1
      lane.queue.async { [self] in
        operation()
        lock.withLock {
          guard let active = lanes[pid] else { preconditionFailure("Missing AX lane") }
          active.pending -= 1
          if active.pending == 0 {
            lanes[pid] = nil
          }
        }
      }
    }
  }

  // MARK: Private

  private final class Lane {

    // MARK: Lifecycle

    init(queue: DispatchQueue) {
      self.queue = queue
    }

    // MARK: Internal

    let queue: DispatchQueue
    var pending = 0

  }

  private let label: String
  private let lock = NSLock()
  private var lanes = [pid_t: Lane]()

}

// MARK: - FocusAXLatestRequest

/// A process-independent sequence keeps concurrent PID lanes latest-wins.
///
/// Reads and target lookup may overlap across apps, but every blocking step
/// checks this generation before the final mutation. The mutation itself is a
/// short global critical section so an older request cannot pass its last
/// check, pause, and steal focus back after a newer PID has focused.
final class FocusAXLatestRequest: @unchecked Sendable {

  // MARK: Internal

  func begin() -> UInt64 {
    lock.withLock {
      generation &+= 1
      return generation
    }
  }

  func isCurrent(_ candidate: UInt64) -> Bool {
    lock.withLock { generation == candidate }
  }

  // MARK: Private

  private let lock = NSLock()
  private var generation: UInt64 = 0

}

// MARK: - FocusAXCancellationFlag

/// GCD work does not inherit Swift task cancellation. This synchronous flag is
/// checked before and between blocking AX messages so a superseded FFM request
/// can leave the serial lane without applying stale focus.
private final class FocusAXCancellationFlag: @unchecked Sendable {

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

private func performFocusOffMain(
  pid: pid_t,
  windowID: CGWindowID,
  forceFront: Bool,
  fallbackToAppFront: Bool,
  sls: SLSClient,
  request: UInt64,
  isEligible: @escaping @Sendable () -> Bool,
  willPerformAXFocus: (@Sendable () -> Void)?,
) async -> FocusAXResult {
  let cancellation = FocusAXCancellationFlag()
  return await withTaskCancellationHandler {
    await withCheckedContinuation { continuation in
      focusAXQueues.enqueue(for: pid) {
        continuation.resume(
          returning: performFocusAX(
            pid: pid,
            windowID: windowID,
            forceFront: forceFront,
            fallbackToAppFront: fallbackToAppFront,
            sls: sls,
            isCancelled: {
              cancellation.isCancelled
                || !focusAXLatestRequest.isCurrent(request)
                || !isEligible()
            },
            willPerformAXFocus: willPerformAXFocus,
          )
        )
      }
    }
  } onCancel: {
    cancellation.cancel()
  }
}

private func focusAppFrontOffMain(
  pid: pid_t,
  excludingWindowIDs: Set<CGWindowID>,
  sls: SLSClient,
  request: UInt64,
  isEligible: @escaping @Sendable () -> Bool,
) async -> FocusAXResult {
  let cancellation = FocusAXCancellationFlag()
  return await withTaskCancellationHandler {
    await withCheckedContinuation { continuation in
      focusAXQueues.enqueue(for: pid) {
        continuation.resume(
          returning: focusAppFrontAX(
            pid: pid,
            excludingWindowIDs: excludingWindowIDs,
            sls: sls,
            isCancelled: {
              cancellation.isCancelled
                || !focusAXLatestRequest.isCurrent(request)
                || !isEligible()
            },
          )
        )
      }
    }
  } onCancel: {
    cancellation.cancel()
  }
}

private func focusAppFrontAX(
  pid: pid_t,
  excludingWindowIDs: Set<CGWindowID> = [],
  sls: SLSClient,
  isCancelled: @Sendable () -> Bool,
) -> FocusAXResult {
  guard !isCancelled() else { return .cancelled }
  let axApp = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(axApp, focusAXMessagingTimeout)
  var raw: CFTypeRef?
  guard !isCancelled() else { return .cancelled }
  if
    AXUIElementCopyAttributeValue(axApp, kAXMainWindowAttribute as CFString, &raw) == .success,
    let value = raw,
    CFGetTypeID(value) == AXUIElementGetTypeID()
  {
    let element = value as! AXUIElement
    AXUIElementSetMessagingTimeout(element, focusAXMessagingTimeout)
    guard !isCancelled() else { return .cancelled }
    if !axWindowIsMinimized(element) {
      guard !isCancelled() else { return .cancelled }
      var windowID: CGWindowID = 0
      if
        _AXUIElementGetWindow(element, &windowID) == .success,
        windowID != 0,
        !excludingWindowIDs.contains(windowID)
      {
        return focusResolvedWindowAX(
          pid: pid,
          windowID: windowID,
          window: element,
          forceFront: true,
          sls: sls,
          isCancelled: isCancelled,
          checkMinimized: false,
        )
      }
    }
  }
  guard !isCancelled() else { return .cancelled }
  raw = nil
  if
    AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &raw) == .success,
    let windows = raw as? [AXUIElement]
  {
    for element in windows {
      guard !isCancelled() else { return .cancelled }
      AXUIElementSetMessagingTimeout(element, focusAXMessagingTimeout)
      guard !axWindowIsMinimized(element) else { continue }
      guard !isCancelled() else { return .cancelled }
      var windowID: CGWindowID = 0
      guard
        _AXUIElementGetWindow(element, &windowID) == .success,
        windowID != 0,
        !excludingWindowIDs.contains(windowID)
      else { continue }
      return focusResolvedWindowAX(
        pid: pid,
        windowID: windowID,
        window: element,
        forceFront: true,
        sls: sls,
        isCancelled: isCancelled,
        checkMinimized: false,
      )
    }
  }
  return isCancelled() || !excludingWindowIDs.isEmpty ? .cancelled : .activateApp
}

private func performFocusAX(
  pid: pid_t,
  windowID: CGWindowID,
  forceFront: Bool = false,
  fallbackToAppFront: Bool = true,
  sls: SLSClient,
  isCancelled: @Sendable () -> Bool,
  willPerformAXFocus: (@Sendable () -> Void)?,
) -> FocusAXResult {
  guard !isCancelled() else { return .cancelled }
  let axApp = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(axApp, focusAXMessagingTimeout)
  // FFM can re-enter the window it already focused after an MFF warp resets
  // event-tap deduplication. A no-op AX main/raise is not guaranteed to emit a
  // focus notification, so recording pointer origin for it would leave a
  // phantom queue entry. Cross-app `forceFront` must still transfer the front
  // process even when this app remembers the same focused window.
  if
    !forceFront,
    willPerformAXFocus != nil,
    focusedWindowID(of: axApp) == windowID
  {
    return .completed
  }
  guard !isCancelled() else { return .cancelled }
  var raw: CFTypeRef?
  guard
    AXUIElementCopyAttributeValue(
      axApp,
      kAXWindowsAttribute as CFString,
      &raw,
    ) == .success,
    let windows = raw as? [AXUIElement]
  else {
    // Window list unreadable — ask the main actor to bring the app up after
    // the worker returns, preserving the old deliberate-switch fallback.
    return focusAXFallbackResult(
      forceFront: forceFront,
      isCancelled: isCancelled,
    )
  }
  for window in windows {
    guard !isCancelled() else { return .cancelled }
    AXUIElementSetMessagingTimeout(window, focusAXMessagingTimeout)
    var wid: CGWindowID = 0
    guard _AXUIElementGetWindow(window, &wid) == .success, wid == windowID else { continue }
    return focusResolvedWindowAX(
      pid: pid,
      windowID: windowID,
      window: window,
      forceFront: forceFront,
      sls: sls,
      isCancelled: isCancelled,
      willPerformAXFocus: willPerformAXFocus,
    )
  }
  // An MRU key can go stale between the reducer's last sync and activation.
  // Deliberate focus then fronts the app's current main/first non-minimized
  // window instead of silently leaving keyboard focus in the old workspace.
  if forceFront, fallbackToAppFront {
    return focusAppFrontAX(pid: pid, sls: sls, isCancelled: isCancelled)
  }
  return isCancelled() ? .cancelled : .completed
}

/// A blocking AX lookup can become stale while it waits on the target app.
/// Revalidate the request before asking MainActor to run the AppKit fallback;
/// returning `.activateApp` for a superseded request would steal focus back.
func focusAXFallbackResult(
  forceFront: Bool,
  isCancelled: @Sendable () -> Bool,
) -> FocusAXResult {
  guard !isCancelled() else { return .cancelled }
  return forceFront ? .activateApp : .completed
}

private func focusedWindowID(of app: AXUIElement) -> CGWindowID? {
  var raw: CFTypeRef?
  guard
    AXUIElementCopyAttributeValue(
      app,
      kAXFocusedWindowAttribute as CFString,
      &raw,
    ) == .success,
    let value = raw,
    CFGetTypeID(value) == AXUIElementGetTypeID()
  else { return nil }
  var windowID: CGWindowID = 0
  guard
    _AXUIElementGetWindow(value as! AXUIElement, &windowID) == .success,
    windowID != 0
  else { return nil }
  return windowID
}

private func focusResolvedWindowAX(
  pid: pid_t,
  windowID: CGWindowID,
  window: AXUIElement,
  forceFront: Bool,
  sls: SLSClient,
  isCancelled: @Sendable () -> Bool,
  checkMinimized: Bool = true,
  willPerformAXFocus: (@Sendable () -> Void)? = nil,
) -> FocusAXResult {
  guard !isCancelled() else { return .cancelled }
  // Never de-minimize a window the user minimized: raising a minimized
  // window restores it. Auto-open is the only intended restore path.
  if checkMinimized, axWindowIsMinimized(window) {
    return .completed
  }
  // Pointer-origin bookkeeping must happen only after this request reaches
  // the serial AX lane and survives cancellation. Recording in the caller
  // leaves a phantom origin when a newer mouse move cancels queued work.
  let applied = focusAXMutationLock.withLock {
    guard
      beginAXFocusMutationIfCurrent(
        isCancelled: isCancelled,
        willPerformAXFocus: willPerformAXFocus,
      )
    else { return false }
    AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
    if forceFront {
      // A deliberate switch must make `pid` the frontmost *application* so
      // keyboard focus follows and the focus resolver (frontmost-app based)
      // observes the change — otherwise cross-app window cycling stalls, the
      // window raising but the front app never changing. NSRunningApplication
      // .activate() from an accessory app can't do this reliably (esp. on a
      // secondary display); SLPS can (and does the AX raise itself).
      sls.focusWindow(pid, windowID, window)
    } else {
      AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }
    return true
  }
  return applied ? .completed : .cancelled
}

/// Treat origin recording and the following synchronous AX mutation as one
/// admission edge: once admitted, cancellation is observed only after the
/// mutation. This prevents a canceled queued FFM request from leaving origin
/// state without ever issuing the focus operation it describes.
func beginAXFocusMutationIfCurrent(
  isCancelled: @Sendable () -> Bool,
  willPerformAXFocus: (@Sendable () -> Void)?,
) -> Bool {
  guard !isCancelled() else { return false }
  willPerformAXFocus?()
  return true
}

/// Whether an AX window element is minimized. Missing/unreadable attribute
/// reads as not-minimized (raise proceeds) — the conservative default.
func axWindowIsMinimized(_ window: AXUIElement) -> Bool {
  var raw: CFTypeRef?
  guard
    AXUIElementCopyAttributeValue(
      window,
      kAXMinimizedAttribute as CFString,
      &raw,
    ) == .success,
    let value = raw as? Bool
  else { return false }
  return value
}
