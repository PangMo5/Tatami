// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import Dependencies
import DependenciesMacros
import Foundation
import OSLog

// MARK: - WindowTilerClient

/// Applies a precomputed set of `(WindowKey → frame)` assignments via
/// Accessibility. BSP tree math lives in the reducer; this dependency
/// just talks to AX, handles the macOS-fullscreen exit dance, and
/// suppresses system animations with the `AXEnhancedUserInterface`
/// toggle so frames snap into place without animation. No custom
/// animation pipeline — frames are written directly.
@DependencyClient
struct WindowTilerClient: Sendable {
  var apply: @Sendable (FrameApplication) async -> Void
}

// MARK: - FrameApplication

struct FrameApplication: Sendable, Hashable {
  var windowFrames: [WindowKey: CGRect]
  /// User-driven BSP mutations need the newest complete frame set to win even
  /// when an older same-app AX batch was already executing when cancelled.
  /// Ordinary activation/layout passes keep the fresh-geometry skip fast path.
  var forceAllFrames = false
}

// MARK: - WindowFrameApplyCoordinator

/// Keeps unrelated apps out of each other's AX critical path.
///
/// Each submission reserves its place on every PID lane before taking the fast
/// WindowServer snapshot. A lane that was busy at reservation time always gets
/// one queued revalidation after all earlier operations complete, so an
/// older partial write cannot land after the fast path and leave stale geometry
/// behind. Reservations are submitted in-order even when concurrent preflights
/// finish out-of-order.
final class WindowFrameApplyCoordinator: Sendable {

  // MARK: Lifecycle

  init(
    currentFrames: @escaping CurrentFrames,
    applyForPID: @escaping ApplyForPID,
    didSkip: @escaping DidSkip = { _ in },
  ) {
    self.currentFrames = currentFrames
    self.applyForPID = applyForPID
    self.didSkip = didSkip
  }

  // MARK: Internal

  enum Skip: Sendable, Equatable {
    case request(frameCount: Int)
    case pid(pid_t, frameCount: Int)
  }

  typealias CancellationCheck = @Sendable () -> Bool
  typealias CurrentFrames = @Sendable ([WindowKey]) -> [CGWindowID: CGRect]
  typealias ApplyForPID = @Sendable (
    _ pid: pid_t,
    _ frames: [WindowKey: CGRect],
    _ visibleFrames: [CGWindowID: CGRect],
    _ forceAllFrames: Bool,
    _ isCancelled: @escaping CancellationCheck,
  ) -> Void
  typealias DidSkip = @Sendable (Skip) -> Void

  var activePIDCount: Int {
    laneRegistry.activePIDCount
  }

  func apply(_ request: FrameApplication) async {
    guard !request.windowFrames.isEmpty, !Task.isCancelled else { return }

    let framesByPID = Dictionary(grouping: request.windowFrames, by: { $0.key.pid })
      .mapValues { Dictionary(uniqueKeysWithValues: $0) }
    let tickets = laneRegistry.reserve(pids: framesByPID.keys)

    // A forced mutation never consumes current geometry. A busy lane must wait
    // for its older writer before reading geometry, so exclude it from the
    // shared preflight too. Keep synchronous IPC off the cooperative executor.
    let idleKeys = request.forceAllFrames ? [] : request.windowFrames.keys.filter {
      tickets[$0.pid]?.wasBusy == false
    }
    let visible: [CGWindowID: CGRect] =
      if idleKeys.isEmpty {
        [:]
      } else {
        await preflightQueue.run { [currentFrames] in currentFrames(idleKeys) }
      }

    var queued = [PIDWork]()
    for (pid, frames) in framesByPID {
      guard let ticket = tickets[pid] else { preconditionFailure("Missing PID reservation") }
      let pending = ticket.wasBusy
        ? frames
        : WindowTilerClient.framesNeedingApply(
          targets: frames,
          visibleFrames: visible,
          forceAllFrames: request.forceAllFrames,
        )
      if pending.isEmpty || Task.isCancelled {
        laneRegistry.completeWithoutWork(ticket)
      } else {
        queued.append(PIDWork(ticket: ticket, frames: pending))
      }
    }
    guard !queued.isEmpty else {
      if !Task.isCancelled {
        didSkip(.request(frameCount: request.windowFrames.count))
      }
      return
    }

    let cancellation = SynchronousCancellationFlag()
    await withTaskCancellationHandler {
      await withTaskGroup(of: Void.self) { group in
        for item in queued {
          group.addTask { [self] in
            await laneRegistry.perform(item.ticket) { [self] in
              let isCancelled: CancellationCheck = { cancellation.isCancelled }
              guard !isCancelled() else { return }
              let pid = item.ticket.pid
              let current: [CGWindowID: CGRect]
              let pending: [WindowKey: CGRect]
              if item.ticket.wasBusy, !request.forceAllFrames {
                current = currentFrames(Array(item.frames.keys))
                pending = WindowTilerClient.framesNeedingApply(targets: item.frames, visibleFrames: current)
              } else {
                current = visible
                pending = item.frames
              }
              guard !pending.isEmpty else {
                didSkip(.pid(pid, frameCount: item.frames.count))
                return
              }
              guard !isCancelled() else { return }
              applyForPID(pid, pending, current, request.forceAllFrames, isCancelled)
            }
          }
        }
      }
    } onCancel: {
      cancellation.cancel()
    }
  }

  // MARK: Private

  private struct PIDWork: Sendable {
    var ticket: WindowFrameApplyLaneRegistry.Ticket
    var frames: [WindowKey: CGRect]
  }

  private let currentFrames: CurrentFrames
  private let applyForPID: ApplyForPID
  private let didSkip: DidSkip
  private let laneRegistry = WindowFrameApplyLaneRegistry()
  private let preflightQueue = BlockingWorkQueue(label: "dev.PangMo5.Tatami.frame-preflight")

}

// MARK: - WindowFrameApplyLaneRegistry

/// The lock guards admission and submission order only. Dispatch the ready
/// prefix before unlocking so a later submitter cannot overtake it. AX work
/// runs on independent queues and never owns this lock during IPC.
private final class WindowFrameApplyLaneRegistry: @unchecked Sendable {

  // MARK: Internal

  struct Ticket: Sendable {
    let pid: pid_t
    let number: UInt64
    let wasBusy: Bool
  }

  var activePIDCount: Int {
    lock.withLock { lanes.count }
  }

  func reserve(pids: some Sequence<pid_t>) -> [pid_t: Ticket] {
    lock.withLock {
      var tickets = [pid_t: Ticket]()
      for pid in pids {
        let lane = lanes[pid] ?? Lane(pid: pid)
        lanes[pid] = lane
        tickets[pid] = Ticket(pid: pid, number: lane.nextTicket, wasBusy: lane.outstanding > 0)
        lane.nextTicket &+= 1
        lane.outstanding += 1
      }
      return tickets
    }
  }

  func completeWithoutWork(_ ticket: Ticket) {
    submit(ticket, .noWork)
  }

  func perform(
    _ ticket: Ticket,
    _ operation: @escaping @Sendable () -> Void,
  ) async {
    await withCheckedContinuation { continuation in
      submit(ticket, .work(operation, continuation))
    }
  }

  // MARK: Private

  private enum Submission {
    case noWork
    case work(@Sendable () -> Void, CheckedContinuation<Void, Never>)
  }

  private final class Lane {

    // MARK: Lifecycle

    init(pid: pid_t) {
      self.pid = pid
    }

    // MARK: Internal

    let pid: pid_t
    var nextTicket: UInt64 = 0
    var nextToEnqueue: UInt64 = 0
    var outstanding = 0
    var submissions = [UInt64: Submission]()
    lazy var queue = DispatchQueue(
      label: "dev.PangMo5.Tatami.ax-frame-apply.\(pid)",
      qos: .userInitiated,
    )

  }

  private let lock = NSLock()
  private var lanes = [pid_t: Lane]()

  private func submit(_ ticket: Ticket, _ submission: Submission) {
    let pid = ticket.pid
    lock.withLock {
      guard let lane = lanes[pid] else { preconditionFailure("Missing PID lane") }
      lane.submissions[ticket.number] = submission
      while let next = lane.submissions.removeValue(forKey: lane.nextToEnqueue) {
        lane.nextToEnqueue &+= 1
        switch next {
        case .noWork:
          finishLocked(pid)
        case .work(let operation, let continuation):
          lane.queue.async { [self] in
            operation()
            lock.withLock { finishLocked(pid) }
            continuation.resume()
          }
        }
      }
    }
  }

  /// Hold the lane across queued work and any unsubmitted preflight. A PID
  /// can be reused after a relaunch, so an idle queue has no lasting owner.
  private func finishLocked(_ pid: pid_t) {
    guard let lane = lanes[pid] else { preconditionFailure("Missing PID lane") }
    lane.outstanding -= 1
    if lane.outstanding == 0 {
      lanes[pid] = nil
    }
  }

}

// MARK: - WindowTilerClient + DependencyKey

extension WindowTilerClient: DependencyKey {

  // MARK: Internal

  enum FrameWritePlan: Equatable {
    case none
    case resizeOnly
    case moveOnly
    case resizeAndMove
    case moveResizeAndMove
    case moveAndResizeTwice

    // MARK: Internal

    func apply(
      setPosition: () -> AXError,
      setSize: () -> AXError,
      isCancelled: () -> Bool = { false },
    ) -> String {
      guard self != .none else { return "skipped-current" }
      var positionError: AXError?
      var sizeError: AXError?
      for attribute in attributes {
        guard !isCancelled() else { return "cancelled" }
        switch attribute {
        case .position: positionError = setPosition()
        case .size: sizeError = setSize()
        }
      }
      if positionError.map({ $0 != .success }) != true, sizeError.map({ $0 != .success }) != true {
        return "ok"
      }
      return [
        positionError.map { "pos=\($0.rawValue)" },
        sizeError.map { "size=\($0.rawValue)" },
      ].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: Private

    private enum Attribute { case position, size }

    private var attributes: [Attribute] {
      switch self {
      case .none: []
      case .resizeOnly: [.size]
      case .moveOnly: [.position]
      case .resizeAndMove: [.size, .position]
      case .moveResizeAndMove: [.position, .size, .position]
      case .moveAndResizeTwice: [.position, .size, .position, .size]
      }
    }
  }

  static let liveValue = WindowTilerClient { request in
    guard !request.windowFrames.isEmpty else { return }
    guard !Task.isCancelled else { return }
    // Non-prompting check: prompting here would re-pop the system dialog on
    // every tile pass while ungranted. The single startup prompt + the
    // Settings → General → Permissions UI own the prompting.
    let trusted = await permissionQueue.run { AXIsProcessTrusted() }
    guard trusted else {
      logger.warning(
        """
        Accessibility permission not granted — open System Settings → \
        Privacy & Security → Accessibility and enable Tatami.
        """
      )
      @Dependency(\.debugLog) var debugLog
      debugLog.log("Tiler", "apply skipped: accessibility not granted")
      return
    }
    guard !Task.isCancelled else { return }
    await frameApplyCoordinator.apply(request)
  }

  static let testValue = WindowTilerClient(apply: { _ in })
  static let previewValue = testValue

  /// Select the smallest AX mutation that can converge the current frame.
  ///
  /// A resize at the same origin never crosses displays, and a pure move
  /// cannot be clamped to a different size. Only a simultaneous move and
  /// resize (or an off-screen window without fresh geometry) needs the
  /// origin-aware ordering. Growing at an old bottom/right origin can be
  /// clamped even on the same display; move first to make room, then restore
  /// the position after the app applies its own size constraints.
  static func frameWritePlan(
    current: CGRect?,
    target: CGRect,
    crossesDisplays: Bool? = nil,
    tolerance: CGFloat = 1,
  ) -> FrameWritePlan {
    guard let current else { return .moveAndResizeTwice }

    let originIsCurrent =
      abs(current.minX - target.minX) <= tolerance
        && abs(current.minY - target.minY) <= tolerance
    let sizeIsCurrent =
      abs(current.width - target.width) <= tolerance
        && abs(current.height - target.height) <= tolerance

    switch (originIsCurrent, sizeIsCurrent) {
    case (true, true):
      return .none
    case (true, false):
      return .resizeOnly
    case (false, true):
      return .moveOnly
    case (false, false):
      guard crossesDisplays == false else { return .moveAndResizeTwice }
      let grows = target.width > current.width + tolerance
        || target.height > current.height + tolerance
      return grows ? .moveResizeAndMove : .resizeAndMove
    }
  }

  /// Keep only targets whose fresh WindowServer geometry is absent or drifted.
  /// Internal for deterministic unit tests; the live path supplies one snapshot
  /// per tile pass, never an event-lagged cache.
  static func framesNeedingApply(
    targets: [WindowKey: CGRect],
    visibleFrames: [CGWindowID: CGRect],
    tolerance: CGFloat = 1,
    forceAllFrames: Bool = false,
  ) -> [WindowKey: CGRect] {
    if forceAllFrames {
      return targets
    }
    var pending = [WindowKey: CGRect]()
    pending.reserveCapacity(targets.count)
    for (key, target) in targets {
      if
        frameWritePlan(
          current: visibleFrames[key.windowID],
          target: target,
          tolerance: tolerance,
        ) != .none
      {
        pending[key] = target
      }
    }
    return pending
  }

  // MARK: Private

  private static let permissionQueue = BlockingWorkQueue(label: "dev.PangMo5.Tatami.frame-trust")
  private static let frameApplyCoordinator = WindowFrameApplyCoordinator(
    currentFrames: { readOnScreenWindowFrames($0) },
    applyForPID: { pid, frames, visibleFrames, forceAllFrames, isCancelled in
      applyForApp(
        pid: pid,
        entries: Array(frames),
        visibleFrames: visibleFrames,
        forceAllFrames: forceAllFrames,
        isCancelled: isCancelled,
      )
    },
    didSkip: { skip in
      @Dependency(\.debugLog) var debugLog
      switch skip {
      case .request(let frameCount):
        debugLog.log("Tiler", "apply skipped: all \(frameCount) frames current")
      case .pid(let pid, let frameCount):
        debugLog.log(
          "Tiler",
          "apply pid=\(pid) skipped after revalidation: all \(frameCount) frames current",
        )
      }
    },
  )

  private static func applyForApp(
    pid: pid_t,
    entries: [(key: WindowKey, value: CGRect)],
    visibleFrames: [CGWindowID: CGRect],
    forceAllFrames: Bool,
    isCancelled: @escaping @Sendable () -> Bool,
  ) {
    @Dependency(\.debugLog) var debugLog
    let logging = debugLog.isEnabled()
    let axApp = AXUIElementCreateApplication(pid)
    // Cap how long any single AX write can occupy the worker. The default has
    // no practical ceiling, so one unresponsive app could otherwise wedge all
    // later frame writes indefinitely.
    AXUIElementSetMessagingTimeout(axApp, 1.0)

    // Stop resolving AX identities once all requested targets are found.
    var raw: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(
        axApp,
        kAXWindowsAttribute as CFString,
        &raw,
      ) == .success,
      let windows = raw as? [AXUIElement]
    else {
      // The whole app's frames silently don't land when this fails (busy
      // or hung app) — the "tiling didn't update" trace needs the line.
      debugLog.log("Tiler", "apply pid=\(pid): AX window list unavailable — skipped")
      return
    }
    guard !isCancelled() else { return }

    var missing = Set(entries.map { $0.key.windowID })
    var lookup = [CGWindowID: AXUIElement]()
    for window in windows {
      guard !isCancelled() else { return }
      var wid: CGWindowID = 0
      if _AXUIElementGetWindow(window, &wid) == .success, wid != 0, missing.remove(wid) != nil {
        lookup[wid] = window
        if missing.isEmpty {
          break
        }
      }
    }
    if lookup.isEmpty {
      for (key, _) in entries {
        debugLog.log("Tiler", "apply \(key.bundleId)#\(key.windowID) → missing-window")
      }
      return
    }

    // AXEnhancedUserInterface workaround. With the attribute ON,
    // AppKit animates every AX frame change (Chrome/Electron
    // especially) — the "windows slide into place" effect. If it's on,
    // turn it OFF for the duration of the move/resize, then restore.
    // We do NOT turn it on otherwise — doing so causes stray
    // animations.
    let enhanced = "AXEnhancedUserInterface" as CFString
    var enhancedWasOn = false
    var enhancedRaw: CFTypeRef?
    guard !isCancelled() else { return }
    if
      AXUIElementCopyAttributeValue(axApp, enhanced, &enhancedRaw) == .success,
      let value = enhancedRaw as? Bool
    {
      enhancedWasOn = value
    }
    guard !isCancelled() else { return }
    if enhancedWasOn {
      _ = AXUIElementSetAttributeValue(axApp, enhanced, kCFBooleanFalse)
    }
    defer {
      if enhancedWasOn {
        _ = AXUIElementSetAttributeValue(axApp, enhanced, kCFBooleanTrue)
      }
    }

    for (key, frame) in entries {
      guard !isCancelled() else { return }
      guard let window = lookup[key.windowID] else {
        debugLog.log("Tiler", "apply \(key.bundleId)#\(key.windowID) → missing-window")
        continue
      }
      let outcome = applyFrame(
        frame,
        key: key,
        currentFrame: forceAllFrames ? nil : visibleFrames[key.windowID],
        to: window,
        isCancelled: isCancelled,
      )
      if logging {
        debugLog.log(
          "Tiler",
          "apply \(key.bundleId)#\(key.windowID) → \(frame) = \(outcome)",
        )
      }
    }
  }

  private static func applyFrame(
    _ frame: CGRect,
    key: WindowKey,
    currentFrame: CGRect?,
    to window: AXUIElement,
    isCancelled: @escaping @Sendable () -> Bool,
  ) -> String {
    // A native-fullscreen window is not ours to lay out. The old behavior
    // forced it out of fullscreen (`AXFullScreen = false`) before writing the
    // tiled frame — so the space-change reconcile that fires the instant the
    // user enters fullscreen bounced them straight back to the Desktop. Leave
    // it alone; per-display Desktop ownership also gates reconciliation.
    guard !isCancelled() else { return "cancelled" }
    if isFullScreen(window) {
      return "skipped-fullscreen"
    }
    guard !isCancelled() else { return "cancelled" }

    // Only actual setters can emit an echo. Keep the guard for a partial or
    // timed-out write, but never resurrect it for an already retired element.
    let tracker = WindowFrameWriteTracker.shared
    var generation: UInt64?
    var expectsEcho = true
    defer {
      if let generation {
        tracker.finish(key, generation: generation, expectsEcho: expectsEcho)
      }
    }
    func write(_ attribute: CFString, _ value: AXValue) -> AXError {
      if generation == nil {
        generation = tracker.begin(key, target: frame)
      }
      let result = AXUIElementSetAttributeValue(window, attribute, value)
      expectsEcho = result != .invalidUIElement
      return result
    }
    func setPosition() -> AXError {
      var position = CGPoint(x: frame.minX, y: frame.minY)
      guard let value = AXValueCreate(.cgPoint, &position) else { return .success }
      return write(kAXPositionAttribute as CFString, value)
    }
    func setSize() -> AXError {
      var size = CGSize(width: frame.width, height: frame.height)
      guard let value = AXValueCreate(.cgSize, &size) else { return .success }
      return write(kAXSizeAttribute as CFString, value)
    }

    let crossesDisplays = currentFrame.flatMap {
      displayID(containing: CGPoint(x: $0.midX, y: $0.midY))
    }.flatMap { currentDisplay in
      displayID(containing: CGPoint(x: frame.midX, y: frame.midY))
        .map { $0 != currentDisplay }
    }

    return frameWritePlan(
      current: currentFrame,
      target: frame,
      crossesDisplays: crossesDisplays,
    ).apply(setPosition: setPosition, setSize: setSize, isCancelled: isCancelled)
  }

  private static func displayID(containing point: CGPoint) -> CGDirectDisplayID? {
    var displayID: CGDirectDisplayID = 0
    var count: UInt32 = 0
    guard
      CGGetDisplaysWithPoint(point, 1, &displayID, &count) == .success,
      count > 0
    else { return nil }
    return displayID
  }

  private static func isFullScreen(_ window: AXUIElement) -> Bool {
    var raw: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(
      window,
      "AXFullScreen" as CFString,
      &raw,
    )
    guard result == .success, let value = raw as? Bool else { return false }
    return value
  }

}

// MARK: - SynchronousCancellationFlag

/// GCD callbacks don't inherit Swift task cancellation. This lock-backed flag
/// bridges `withTaskCancellationHandler` into the synchronous AX worker and is
/// intentionally synchronous; an actor cannot be queried between blocking C
/// calls without making the worker itself asynchronous.
private final class SynchronousCancellationFlag: @unchecked Sendable {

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
  var windowTiler: WindowTilerClient {
    get { self[WindowTilerClient.self] }
    set { self[WindowTilerClient.self] = newValue }
  }
}

// MARK: - ScreenGeometry

/// Resolve the AX work area of the named screen (or the main screen
/// if `name` is nil). Top-origin, anchored to the primary screen —
/// same convention as `kAXPositionAttribute`.
enum ScreenGeometry {
  @MainActor
  static func bounds(for name: DisplayName?) -> CGRect {
    guard let screen = DisplayResolver.screenOrPrimary(for: name), let primary = DisplayResolver.primaryScreen()
    else { return .zero }
    return topOrigin(screen.frame, primaryHeight: primary.frame.height)
  }

  static func topOrigin(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
  }

  @MainActor
  static func workArea(for name: DisplayName?) -> CGRect {
    // Resolve UUID → name → primary; the primary display also anchors the
    // AX (top-left) coordinate flip.
    guard
      let screen = DisplayResolver.screenOrPrimary(for: name),
      let primary = DisplayResolver.primaryScreen()
    else { return .zero }
    return topOrigin(screen.visibleFrame, primaryHeight: primary.frame.height)
  }
}

// MARK: - WindowServerSurface

/// WindowServer geometry in AX/CG top-origin coordinates, captured off-main
/// before reducers use it to partition already-discovered window identities.
struct WindowServerSurface: Equatable, Sendable {
  var ownerPID: pid_t
  var layer: Int
  var frame: CGRect
}

// MARK: - WindowServerWindow

struct WindowServerWindow: Sendable {
  var id: CGWindowID
  var surface: WindowServerSurface
  var title: String?
  var alpha: Double = 1
  var isOnScreen = true
}

private let windowServerReads = QueuedSnapshotReader<CGWindowListOption.RawValue, [WindowServerWindow]?>(
  label: "dev.PangMo5.Tatami.window-server-read",
  read: { readWindowServerWindowsIfAvailable(CGWindowListOption(rawValue: $0)) },
)

func windowServerWindows(_ options: CGWindowListOption) async -> [WindowServerWindow] {
  await windowServerWindowsIfAvailable(options) ?? []
}

func windowServerWindowsIfAvailable(_ options: CGWindowListOption) async -> [WindowServerWindow]? {
  await windowServerReads.snapshot(for: options.rawValue)
}

func windowPlacementSnapshot(_ keys: [WindowKey]) async -> WindowPlacementSnapshot? {
  guard let windows = await windowServerWindowsIfAvailable([.optionAll, .excludeDesktopElements]) else { return nil }
  return WindowPlacementSnapshot(windows: windows, keys: keys)
}

/// Synchronous core for the dedicated frame writer and snapshot workers only.
func readWindowServerWindows(_ options: CGWindowListOption) -> [WindowServerWindow] {
  readWindowServerWindowsIfAvailable(options) ?? []
}

func readWindowServerWindowsIfAvailable(_ options: CGWindowListOption) -> [WindowServerWindow]? {
  precondition(!Thread.isMainThread, "WindowServer IPC must run on a worker")
  guard let entries = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
  return entries.compactMap(windowServerWindow)
}

private func windowServerWindow(_ entry: [String: Any]) -> WindowServerWindow? {
  guard
    let id = entry[kCGWindowNumber as String] as? CGWindowID,
    let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
    let layer = entry[kCGWindowLayer as String] as? Int,
    let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat],
    let x = bounds["X"],
    let y = bounds["Y"],
    let width = bounds["Width"],
    let height = bounds["Height"]
  else { return nil }
  return WindowServerWindow(
    id: id,
    surface: WindowServerSurface(
      ownerPID: pid,
      layer: layer,
      frame: CGRect(x: x, y: y, width: width, height: height),
    ),
    title: entry[kCGWindowName as String] as? String,
    alpha: (entry[kCGWindowAlpha as String] as? Double) ?? 1,
    isOnScreen: (entry[kCGWindowIsOnscreen as String] as? Bool) ?? false,
  )
}

/// A targeted read includes hidden windows. Match both the owner and the
/// current visibility before accepting geometry for tiling or presentation.
/// Pointer warping additionally requires a nontransparent, real-sized surface.
func readOnScreenWindowFrames(
  _ keys: [WindowKey],
  requireVisibleSurface: Bool = false,
  descriptions: (Set<CGWindowID>) -> [[String: Any]]? = readWindowDescriptions,
) -> [CGWindowID: CGRect] {
  let requested = Dictionary(grouping: keys, by: \.windowID)
  guard !requested.isEmpty, let entries = descriptions(Set(requested.keys)) else { return [:] }
  var frames = [CGWindowID: CGRect]()
  for entry in entries {
    guard
      let window = windowServerWindow(entry),
      window.isOnScreen,
      requested[window.id]?.contains(where: { $0.pid == window.surface.ownerPID }) == true
    else { continue }
    let frame = window.surface.frame
    if requireVisibleSurface, !(window.alpha > 0 && frame.width > 1 && frame.height > 1) {
      continue
    }
    frames[window.id] = frame
  }
  return frames
}

// MARK: - WindowServerLayerEvidence

enum WindowServerLayerEvidence: Equatable, Sendable {
  /// The whole CoreGraphics query failed. Preserve the existing AX path: a
  /// transient service outage is not evidence that a regular window changed.
  case unavailable
  /// The query succeeded but this AX window had no matching surface. It raced
  /// out of WindowServer (or changed owner) and must not enter a fresh tree.
  case missing
  case value(Int)
}

// MARK: - WindowDiscoveryIdentityDisposition

enum WindowDiscoveryIdentityDisposition: Equatable, Sendable {
  case inspectCapabilities
  case reject(reason: String)
  case retain(subrole: String)
}

/// Apply cheap identity gates before the per-window AX capability round trips.
/// Layer zero is the ordinary application-window plane. Elevated surfaces such
/// as browser picture-in-picture windows can still advertise themselves as
/// movable, resizable `AXStandardWindow`s, so AX capabilities alone are not a
/// sufficient tiling contract. The layer gate intentionally precedes subrole
/// retention: a known PiP surface must not survive as a transient dialog flap.
func classifyWindowIdentity(
  minimized: Bool,
  layer: WindowServerLayerEvidence,
  subrole: String?,
) -> WindowDiscoveryIdentityDisposition {
  if minimized {
    return .reject(reason: "minimized")
  }
  switch layer {
  case .missing:
    return .reject(reason: "noWindowServerDescription")
  case .value(let value) where value != 0:
    return .reject(reason: "layer=\(value)")
  case .unavailable,
       .value:
    break
  }
  if let subrole, subrole != kAXStandardWindowSubrole as String {
    return .retain(subrole: subrole)
  }
  return .inspectCapabilities
}

/// Resolve a set of exact identities in one WindowServer call. CoreGraphics
/// takes an unretained CFArray of opaque CGWindowID values (nil callbacks).
func readWindowDescriptions(_ windowIDs: Set<CGWindowID>) -> [[String: Any]]? {
  precondition(!Thread.isMainThread, "WindowServer IPC must run on a worker")
  let requested = windowIDs.subtracting([kCGNullWindowID])
  guard !requested.isEmpty else { return [] }

  var opaqueIDs: [UnsafeRawPointer?] = requested.map {
    UnsafeRawPointer(bitPattern: UInt($0))
  }
  return opaqueIDs.withUnsafeMutableBufferPointer {
    values -> [[String: Any]]? in
    guard
      let windowArray = CFArrayCreate(
        kCFAllocatorDefault,
        values.baseAddress,
        values.count,
        nil,
      ),
      let raw = CGWindowListCreateDescriptionFromArray(windowArray)
    else { return nil }
    return raw as? [[String: Any]]
  }
}

private func windowServerLayers(
  for windowIDs: [CGWindowID],
  ownerPID: pid_t,
) -> [CGWindowID: Int]? {
  let requested = Set(windowIDs)
  guard let descriptions = readWindowDescriptions(requested) else { return nil }

  var layers = [CGWindowID: Int]()
  layers.reserveCapacity(descriptions.count)
  for entry in descriptions {
    guard
      let windowID = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
      let describedPID = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
      describedPID == ownerPID,
      let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue
    else { continue }
    guard requested.contains(windowID) else { continue }
    layers[windowID] = layer
  }
  return layers
}

/// Bound every AX message this process sends (call once at startup).
///
/// The per-app-element `AXUIElementSetMessagingTimeout(axApp, …)` calls
/// only cover messages to that app element itself — the *window* elements
/// pulled out of `kAXWindowsAttribute` keep the system default (~6 s), so
/// one beachballing app (Electron mid-GC, a paused-in-debugger app) could
/// occupy an AX worker for 6 s × per-window calls per tile pass. Setting the
/// timeout on the system-wide element makes it the process-global default for
/// all elements; per-element values still override it.
@MainActor
func boundGlobalAXMessagingTimeout() {
  AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)
}

@MainActor
@discardableResult
func ensureAccessibilityTrust() -> Bool {
  if AXIsProcessTrusted() {
    return true
  }
  let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
  return AXIsProcessTrustedWithOptions(options)
}

/// Non-prompting check of the current Accessibility trust state. Use for
/// status display; use `ensureAccessibilityTrust()` to also prompt.
@MainActor
func isAccessibilityTrusted() -> Bool {
  AXIsProcessTrusted()
}

// MARK: - WindowDiscovery

/// Result of an AX window-discovery pass.
struct WindowDiscovery: Sendable {
  var keys = [WindowKey]()
  /// Bundles where an AX read failed outright (messaging timeout — a
  /// busy, hung, or dying app): "couldn't ask", as opposed to "asked and
  /// there were no windows". Their keys are *omitted* from `keys`;
  /// consumers must preserve last-known state for them instead of
  /// treating the app as windowless — otherwise one slow app under
  /// system load reads as "all windows closed" and gets dropped from
  /// trees, mirrors, and markers.
  var unreachable = Set<String>()
  /// Windows AX enumerated this pass but rejected *only* because their
  /// subrole momentarily read as non-standard (e.g. `AXDialog`). macOS
  /// flaps a window's subrole transiently — Activity Monitor's own main
  /// window reports `AXDialog` for a beat at launch — so a window a
  /// consumer already tracks must not be treated as closed on the strength
  /// of one flap. Its `WindowKey` is absent from `keys` (it failed the
  /// standard-subrole gate), so consumers preserve the last-known key for
  /// these ids, exactly as they do for `unreachable` bundles.
  var retained = Set<CGWindowID>()
}

// MARK: - WindowCapabilityDiscovery

/// Capability-complete result of one AX enumeration. Building both views from
/// one pass prevents a mixed tiled/unmanaged app from paying the per-window AX
/// cost twice for the same process snapshot.
struct WindowCapabilityDiscovery: Sendable {
  var movableKeys = [WindowKey]()
  var resizableKeys = [WindowKey]()
  var unreachable = Set<String>()
  var retained = Set<CGWindowID>()
  /// Enumerated identities whose subrole is temporarily unclassified. These
  /// bound saved preview occurrences without granting tiling eligibility.
  var unclassifiedKeys = [WindowKey]()

  func discovery(requireResizable: Bool) -> WindowDiscovery {
    WindowDiscovery(
      keys: requireResizable ? resizableKeys : movableKeys,
      unreachable: unreachable,
      retained: retained,
    )
  }
}

/// All visible, regular, tile-able windows that belong to the given
/// bundle identifiers, paired with their `WindowKey`s. Used by the
/// activation reducer to compute the BSP target set.
///
/// Sticky-window filtering uses the provided `SLSClient` (a window
/// that lives in more than one Space is "pinned to all desktops" and
/// must not be tiled). Windows AX cannot enumerate are *not* recovered
/// via remote-token brute-force — that fallback was removed for
/// being too brittle. Windows the OS hides from AX (e.g. some apps'
/// Notification-Center popups) will simply not be tiled.
///
/// `requireResizable` is the tiling default: the BSP pass must be able to
/// write the window's size. Floating discovery passes `false` — a mirror
/// only needs the window to be movable, and fixed-size windows (the iOS
/// Simulator's device windows report `AXSize` as not settable) float fine.
/// Capture the AppKit-owned running-application snapshot briefly, before AX
/// discovery moves to Tatami's serialized worker. Apple exposes AX observer
/// run-loop selection but does not explicitly document general AX thread
/// safety, so AX references stay confined to the worker that creates them.
func runningPIDsByBundle(_ bundleIds: [String]) async -> [String: [pid_t]] {
  guard !bundleIds.isEmpty else { return [:] }
  let requested = Set(bundleIds)
  var pidsByBundle = [String: [pid_t]]()
  // Activation policy can query LaunchServices. Resolve it only for requested
  // bundles and let the PID resolver validate process lifetime once.
  let running = NSWorkspace.shared.runningApplications.filter {
    guard let bundleId = $0.bundleIdentifier, requested.contains(bundleId) else { return false }
    return $0.activationPolicy == .regular
  }
  guard !running.isEmpty else { return [:] }
  for (app, pid) in await applicationProcessIdentifiers(running) {
    if let bundleId = app.bundleIdentifier {
      pidsByBundle[bundleId, default: []].append(pid)
    }
  }
  for bundleId in pidsByBundle.keys {
    pidsByBundle[bundleId]?.sort()
  }
  return pidsByBundle
}

/// AX-only discovery core. Callers provide a main-actor-captured process
/// snapshot, allowing the synchronous IPC to run on an ordinary worker.

/// Enumerate each process once and classify every eligible window into both
/// movable and resizable views from the same AX capability reads.
func discoverWindowCapabilities(
  forBundleIds bundleIds: [String],
  pidsByBundle: [String: [pid_t]],
  sls: SLSClient,
  isCancelled: @escaping @Sendable () -> Bool = { false },
) -> WindowCapabilityDiscovery {
  guard !bundleIds.isEmpty, !isCancelled() else {
    return WindowCapabilityDiscovery()
  }
  @Dependency(\.debugLog) var debugLog
  // Per-window reject/keep bookkeeping exists only for the log line —
  // don't pay for the strings and arrays while logging is off.
  let logging = debugLog.isEnabled()

  var movableKeys = [WindowKey]()
  var resizableKeys = [WindowKey]()
  var unreachable = Set<String>()
  var retainedIDs = Set<CGWindowID>()
  var unclassifiedKeys = [WindowKey]()
  let attrs = [
    kAXMinimizedAttribute,
    kAXSubroleAttribute,
  ] as CFArray
  for bundleId in bundleIds {
    if isCancelled() {
      break
    }
    let pids = pidsByBundle[bundleId] ?? []
    guard !pids.isEmpty else {
      debugLog.log("Tiler", "discover \(bundleId): no running pid")
      continue
    }
    for pid in pids {
      if isCancelled() {
        break
      }
      let axApp = AXUIElementCreateApplication(pid)
      // Same rationale as the tile pass: bound the per-message wait so a
      // hung app can't occupy the discovery worker indefinitely.
      AXUIElementSetMessagingTimeout(axApp, 1.0)
      var raw: CFTypeRef?
      let windowsError = AXUIElementCopyAttributeValue(
        axApp,
        kAXWindowsAttribute as CFString,
        &raw,
      )
      guard windowsError == .success, let windows = raw as? [AXUIElement] else {
        // `.noValue` / `.attributeUnsupported` are real answers ("no
        // windows"); anything else means the app never replied — a
        // timeout must not read as "all windows closed".
        if windowsError != .noValue, windowsError != .attributeUnsupported {
          unreachable.insert(bundleId)
        }
        debugLog.log(
          "Tiler",
          "discover \(bundleId) pid=\(pid): AX kAXWindowsAttribute err=\(windowsError.rawValue)",
        )
        continue
      }
      let movableBefore = movableKeys.count
      let resizableBefore = resizableKeys.count
      var identifiedWindows = [(element: AXUIElement, windowID: CGWindowID)]()
      identifiedWindows.reserveCapacity(windows.count)
      for window in windows {
        guard !isCancelled() else { break }
        var windowID: CGWindowID = 0
        _ = _AXUIElementGetWindow(window, &windowID)
        identifiedWindows.append((window, windowID))
      }
      guard !isCancelled() else { break }
      let windowServerLayers = windowServerLayers(
        for: identifiedWindows.map { $0.windowID },
        ownerPID: pid,
      )
      if windowServerLayers == nil {
        debugLog.log(
          "Tiler",
          "discover \(bundleId) pid=\(pid): WindowServer layer snapshot unavailable; preserving AX eligibility",
        )
      }
      var rejected = [String]()
      func reject(_ widProbe: CGWindowID, _ reason: @autoclosure () -> String) {
        if logging {
          rejected.append("\(widProbe):\(reason())")
        }
      }
      for (window, widProbe) in identifiedWindows {
        if isCancelled() {
          break
        }
        var valuesRef: CFArray?
        var minimized = false
        var subrole: String?
        let attrsError = AXUIElementCopyMultipleAttributeValues(
          window,
          attrs,
          AXCopyMultipleAttributeOptions(),
          &valuesRef,
        )
        // An app that stops replying mid-enumeration would make every
        // remaining window wait out the full timeout too — mark it
        // unreachable and stop asking.
        if attrsError == .cannotComplete {
          unreachable.insert(bundleId)
          reject(widProbe, "timeout")
          break
        }
        if attrsError == .success, let values = valuesRef as? [Any], values.count == 2 {
          minimized = (values[0] as? Bool) ?? false
          subrole = values[1] as? String
        }
        if widProbe == kCGNullWindowID {
          reject(widProbe, "noWid")
          continue
        }
        let layerEvidence: WindowServerLayerEvidence =
          if let windowServerLayers {
            windowServerLayers[widProbe].map {
              .value($0)
            } ?? .missing
          } else {
            .unavailable
          }
        switch classifyWindowIdentity(
          minimized: minimized,
          layer: layerEvidence,
          subrole: subrole,
        ) {
        case .inspectCapabilities:
          break

        case .reject(let reason):
          reject(widProbe, reason)
          continue

        case .retain(let subrole):
          // A subrole flap is transient (see `WindowDiscovery.retained`):
          // record the id so consumers keep tracking a window that's still
          // enumerated, rather than dropping it as closed. Known nonzero-layer
          // surfaces were rejected above and never receive this grace.
          if widProbe != 0 {
            retainedIDs.insert(widProbe)
            unclassifiedKeys.append(WindowKey(pid: pid, windowID: widProbe, bundleId: bundleId))
          }
          reject(widProbe, "subrole=\(subrole)")
          continue
        }
        // Position must be settable for either consumer. Size determines only
        // membership in the tiled subset; a fixed-size window remains valid
        // for the unmanaged/movable cache.
        var movable: DarwinBoolean = false
        var resizable: DarwinBoolean = false
        let movError = AXUIElementIsAttributeSettable(
          window,
          kAXPositionAttribute as CFString,
          &movable,
        )
        if movError == .cannotComplete {
          unreachable.insert(bundleId)
          reject(widProbe, "timeout")
          break
        }
        guard movable.boolValue else {
          reject(widProbe, "notMovable")
          continue
        }
        guard !isCancelled() else { break }
        let resError = AXUIElementIsAttributeSettable(
          window,
          kAXSizeAttribute as CFString,
          &resizable,
        )
        if resError == .cannotComplete {
          unreachable.insert(bundleId)
          reject(widProbe, "timeout")
          break
        }
        guard !isCancelled() else { break }
        // The AX identity already resolved for the owner/layer check. Use the
        // same ID for Spaces and both capability views.
        if sls.spacesForWindow(widProbe).count > 1 {
          reject(widProbe, "sticky")
          continue
        }
        let key = WindowKey(pid: pid, windowID: widProbe, bundleId: bundleId)
        movableKeys.append(key)
        if resizable.boolValue {
          resizableKeys.append(key)
        }
      }
      if logging {
        let movableKept = movableKeys[movableBefore...].map(\.windowID)
        let resizableKept = resizableKeys[resizableBefore...].map(\.windowID)
        debugLog.log(
          "Tiler",
          "discover \(bundleId) pid=\(pid) axCount=\(windows.count) "
            + "movable=\(movableKept) resizable=\(resizableKept) rejected=\(rejected)",
        )
      }
    }
  }
  // An unreachable bundle contributes no keys at all — a partial list
  // (the windows validated before the timeout hit) would read as "the
  // other windows closed". Consumers substitute last-known state.
  if !unreachable.isEmpty {
    movableKeys.removeAll { unreachable.contains($0.bundleId) }
    resizableKeys.removeAll { unreachable.contains($0.bundleId) }
  }
  // A retained id that *did* validate on a later pid/bundle in this same scan
  // is genuinely standard — don't also flag it as flapped.
  retainedIDs.subtract(movableKeys.map(\.windowID))
  return WindowCapabilityDiscovery(
    movableKeys: movableKeys,
    resizableKeys: resizableKeys,
    unreachable: unreachable,
    retained: retainedIDs,
    unclassifiedKeys: unclassifiedKeys,
  )
}

private let logger = Logger(subsystem: "dev.PangMo5.Tatami", category: "WindowTiler")
