// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import Dependencies
import DependenciesMacros
import Foundation
import SwiftUI

// MARK: - WindowMarker

/// One independent state badge on a window. A window can have several badges.
struct WindowMarker: Equatable, Sendable {
  enum Kind: Hashable, Sendable {
    case fullscreen
    case floating
    case borrowed
    case shared
    case stacked

    // MARK: Internal

    var title: LocalizedStringResource {
      switch self {
      case .fullscreen: "Fullscreen"
      case .floating: "Floating"
      case .borrowed: "Borrow"
      case .shared: "Shared App"
      case .stacked: "Stacked"
      }
    }

    var scale: Double {
      switch self {
      case .fullscreen,
           .floating: 1
      case .borrowed: 2
      case .shared,
           .stacked: 1.4
      }
    }
  }

  let kind: Kind
  let colorHex: String
  var symbol: String? = nil
}

// MARK: - MarkerTarget

struct MarkerTarget: Equatable, Sendable {
  var badges = [WindowMarker]()
}

// MARK: - SharedMarkerSwitch

/// A foreground switch can place new windows above a stationary shared app.
/// Only the badges on that display lose their proof of visibility.
struct SharedMarkerSwitch: Sendable {
  let display: CGRect
  let unmanagedApps: Set<String>

  func affects(_ key: WindowKey, corner: CGRect) -> Bool {
    unmanagedApps.contains(key.bundleId) && display.contains(CGPoint(x: corner.midX, y: corner.midY))
  }

  func expectsCover(of key: WindowKey, corner: CGRect, tiles: [WindowKey: CGRect]) -> Bool {
    affects(key, corner: corner) && tiles.contains { tile, frame in
      tile != key && !frame.intersection(corner).isEmpty
    }
  }
}

// MARK: - MarkerClient

@DependencyClient
struct MarkerClient: Sendable {
  /// Supply the tiles actually submitted, or an empty set on cancellation.
  typealias FinishSwitch = @Sendable ([WindowKey: CGRect]) -> Void

  /// Replace the set of marked windows. Pass `[:]` to clear all.
  var setTargets: @Sendable (
    _ targets: [WindowKey: MarkerTarget],
    _ size: Double,
    _ corner: MarkerCorner,
    _ hideOnHover: Bool,
  ) async -> Void
  /// Focus can change window order. Recheck which badge corners are exposed.
  var focusChanged: @Sendable () async -> Void
  var beginWorkspaceSwitch: @Sendable (_ display: DisplayName?, _ unmanagedApps: Set<String>) async -> FinishSwitch? =
    { _, _ in nil }
  var windowPresentationChanged: @Sendable (_ windowID: CGWindowID?) async -> Void = { _ in }
}

// MARK: DependencyKey

extension MarkerClient: DependencyKey {
  static let liveValue: MarkerClient = {
    let controller = MainActor.assumeIsolated { MarkerController() }
    let geometry = MarkerGeometryWorker { [weak controller] update in
      controller?.applyGeometryUpdate(update)
    }
    MainActor.assumeIsolated {
      controller.observeCoveringWindows = geometry.updateCoveringWindows
      MirrorWindowRegistry.shared.setMarkerPresentationHandler { [weak controller] target in
        controller?.mirrorPresentationChanged(target, geometry: geometry)
      }
      controller.observeOwnWindowOcclusionChanges { [weak controller] in
        controller?.windowPresentationChanged(windowID: nil, geometry: geometry)
      }
      controller.observeActiveSpaceChanges { [weak controller] in
        guard let request = controller?.preparePlacementRefresh() else { return }
        Task { @MainActor in
          let surfaces = await geometry.snapshot(request.keys, generation: request.generation)
          controller?.applyFocusSnapshot(surfaces, generation: request.generation)
        }
      }
    }
    return MarkerClient(
      setTargets: { targets, size, corner, hideOnHover in
        let request = await MainActor.run {
          controller.prepareTargets(
            targets,
            size: size,
            corner: corner,
            hideOnHover: hideOnHover,
          )
        }
        guard let request else { return }
        let frames = await geometry.updateTargets(
          request.keys,
          generation: request.generation,
        )
        guard !Task.isCancelled else { return }
        await MainActor.run {
          controller.applyTargetSnapshot(
            frames,
            generation: request.generation,
          )
        }
      },
      focusChanged: {
        let request = await MainActor.run {
          controller.preparePlacementRefresh()
        }
        guard let request else { return }
        let frames = await geometry.snapshot(
          request.keys,
          generation: request.generation,
        )
        guard !Task.isCancelled else { return }
        await MainActor.run {
          controller.applyFocusSnapshot(
            frames,
            generation: request.generation,
          )
        }
      },
      beginWorkspaceSwitch: { display, apps in
        await MainActor.run {
          guard !Task.isCancelled else { return nil }
          return controller.beginWorkspaceSwitch(
            SharedMarkerSwitch(display: ScreenGeometry.bounds(for: display), unmanagedApps: apps),
            geometry: geometry,
          )
        }
      },
      windowPresentationChanged: { windowID in
        await MainActor.run { controller.windowPresentationChanged(windowID: windowID, geometry: geometry) }
      },
    )
  }()

  /// Without this, a `TestStore` that forgets to override `\.marker`
  /// constructs the real `MarkerController` (NSPanels) on the test host.
  static let testValue = MarkerClient(
    setTargets: { _, _, _, _ in },
    focusChanged: { },
    beginWorkspaceSwitch: { _, _ in nil },
    windowPresentationChanged: { _ in },
  )
  static let previewValue = testValue
}

extension DependencyValues {
  var marker: MarkerClient {
    get { self[MarkerClient.self] }
    set { self[MarkerClient.self] = newValue }
  }
}

// MARK: - MarkerTargetRefreshRequest

private struct MarkerTargetRefreshRequest: Sendable {
  var generation: UInt64
  var keys: [WindowKey]
}

// MARK: - MarkerFocusRefreshRequest

private struct MarkerFocusRefreshRequest: Sendable {
  var generation: UInt64
  var keys: [WindowKey]
}

// MARK: - MarkerWindowStack

/// Front-to-back WindowServer order. The badge's own rank is never evidence
/// that its owner is exposed; cross-process ordering can separate those two.
struct MarkerWindowStack: Sendable {

  // MARK: Lifecycle

  init(_ windows: [WindowServerWindow]) {
    self.windows = windows
    order = Dictionary(uniqueKeysWithValues: windows.enumerated().map { ($0.element.id, $0.offset) })
  }

  // MARK: Internal

  enum Exposure: Equatable {
    case unavailable
    case exposed
    case covered(WindowKey)
  }

  var order: [CGWindowID: Int]

  /// A normal-level panel participates in macOS window snapping, even
  /// with ignoresMouseEvents enabled. Move the badge one level above a
  /// normal window before mouse-down. Keep floating and mirror levels intact.
  static func nativeBadgeLevel(ownerLayer: Int) -> Int {
    ownerLayer == NSWindow.Level.normal.rawValue ? ownerLayer + 1 : ownerLayer
  }

  func exposure(of frame: CGRect, on owner: CGWindowID, ignoring markers: Set<CGWindowID>) -> Exposure {
    guard
      !frame.isEmpty,
      let rank = order[owner],
      windows[rank].alpha > 0,
      windows[rank].surface.frame.contains(frame)
    else { return .unavailable }
    let layer = windows[rank].surface.layer
    // A normal window can cover the badge's owner even though the badge
    // itself is above that window. Check both levels. Higher layers already
    // composite above both and can include clear areas such as the Dock.
    let badgeLevel = Self.nativeBadgeLevel(ownerLayer: layer)
    let cover = windows[..<rank].first { window in
      (layer...badgeLevel).contains(window.surface.layer) && window.alpha > 0 && !markers.contains(window.id)
        && !window.surface.frame.intersection(frame).isEmpty
    }
    guard let cover else { return .exposed }
    // Observation uses the WindowServer identity. It does not need app rules.
    return .covered(WindowKey(pid: cover.surface.ownerPID, windowID: cover.id, bundleId: ""))
  }

  /// An incoming window can start small, then cover a badge as it tiles.
  /// Observe the frontmost ordinary window before that first resize. This
  /// adds at most one candidate to the actual blockers for the whole stack.
  func upcomingCover(above owner: CGWindowID, ignoring markers: Set<CGWindowID>) -> WindowKey? {
    guard
      let rank = order[owner],
      windows[rank].surface.layer == NSWindow.Level.normal.rawValue,
      let front = windows[..<rank].first(where: {
        $0.surface.layer == NSWindow.Level.normal.rawValue && $0.alpha > 0
          && !$0.surface.frame.isEmpty && !markers.contains($0.id)
      })
    else { return nil }
    return WindowKey(pid: front.surface.ownerPID, windowID: front.id, bundleId: "")
  }

  // MARK: Private

  private let windows: [WindowServerWindow]

}

// MARK: - MarkerGeometryUpdate

private struct MarkerGeometryUpdate: Sendable {
  var snapshot: MarkerNativeSnapshot
  var targetGeneration: UInt64
}

// MARK: - MarkerNativeSnapshot

/// WindowServer orders surfaces, but WindowManager may report Mission Control
/// thumbnails under the original window IDs. These placements carry AX frames.
private struct MarkerNativeSnapshot: Sendable {
  var surfaces: [WindowKey: WindowServerSurface]
  var stack: MarkerWindowStack
  var sequence: UInt64
  var unsettledFrames = Set<WindowKey>()
}

// MARK: - MarkerGeometryCancellationFlag

private final class MarkerGeometryCancellationFlag: @unchecked Sendable {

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

// MARK: - MarkerPresentationWatch

/// A compositor transition starts at an AX change or at overview exit.
/// Polls may add unresolved keys but cannot extend their own lifetime. Use
/// the existing frame-presentation bound for both paths, including a failed
/// census. An unavailable result never publishes an empty marker stack.
struct MarkerPresentationWatch {

  // MARK: Internal

  static let frameInterval: TimeInterval = 1.0 / 30

  mutating func start(
    _ keys: Set<WindowKey>,
    now: ContinuousClock.Instant = .now,
    isNewTransition: Bool = true,
  ) {
    pending.formUnion(keys)
    if isNewTransition || deadline == nil {
      deadline = now + .milliseconds(250)
    }
  }

  mutating func remove(_ key: WindowKey) {
    pending.remove(key)
  }

  func shouldWait(for unsettled: Set<WindowKey>?, now: ContinuousClock.Instant = .now) -> Bool {
    guard let deadline, now < deadline else { return false }
    return unsettled.map { !pending.isDisjoint(with: $0) } ?? true
  }

  // MARK: Private

  private var pending = Set<WindowKey>()
  private var deadline: ContinuousClock.Instant?

}

// MARK: - MarkerGeometryWorker

/// Owns every marker AX element, subscription, and geometry read on a
/// dedicated serial run loop. `MarkerController` receives value snapshots
/// only, so target changes, programmatic tiling callbacks, and focus refreshes
/// never perform cross-process AX messaging on the main actor.
private final class MarkerGeometryWorker: @unchecked Sendable {

  // MARK: Lifecycle

  init(sink: @escaping GeometrySink) {
    self.sink = sink
    let thread = Thread { [weak self] in
      self?.run()
    }
    thread.name = "dev.PangMo5.Tatami.ax-marker-geometry"
    thread.qualityOfService = .userInitiated
    self.thread = thread
    thread.start()
  }

  // MARK: Internal

  typealias GeometrySink = @MainActor @Sendable (MarkerGeometryUpdate) -> Void

  func updateTargets(
    _ keys: [WindowKey],
    generation: UInt64,
  ) async -> MarkerNativeSnapshot? {
    let cancellation = MarkerGeometryCancellationFlag()
    return await withTaskCancellationHandler {
      await perform {
        self.updateTargetsOnThread(
          Set(keys),
          generation: generation,
          isCancelled: { cancellation.isCancelled },
        )
      }
    } onCancel: {
      cancellation.cancel()
    }
  }

  /// Latest-focus-wins: cancel an older queued/in-flight full snapshot before
  /// enqueuing the new one. A blocking AX call itself cannot be interrupted,
  /// but the old pass exits before the next message or UI commit.
  func snapshot(
    _ keys: [WindowKey],
    generation: UInt64,
  ) async -> MarkerNativeSnapshot? {
    let cancellation = MarkerGeometryCancellationFlag()
    let shouldRun = focusLock.withLock { () -> Bool in
      guard generation >= latestFocusSnapshotGeneration else { return false }
      latestFocusSnapshotGeneration = generation
      currentFocusSnapshot?.cancellation.cancel()
      currentFocusSnapshot = (generation, cancellation)
      return true
    }
    guard shouldRun else { return nil }
    let frames = await withTaskCancellationHandler {
      await perform {
        self.snapshotOnThread(
          Set(keys),
          isCancelled: { cancellation.isCancelled },
        )
      }
    } onCancel: {
      cancellation.cancel()
    }
    focusLock.withLock {
      if currentFocusSnapshot?.cancellation === cancellation {
        currentFocusSnapshot = nil
      }
    }
    return frames
  }

  func snapshotOrder(_ keys: Set<WindowKey>) async -> MarkerNativeSnapshot? {
    await perform {
      self.snapshotSurfaces(keys.intersection(self.targetKeys), isCancelled: { false })
    }
  }

  /// Covering windows can move without a focus or pointer event, and can belong
  /// to apps outside the workspace observer. Also track the incoming front window.
  func updateCoveringWindows(_ keys: Set<WindowKey>, generation: UInt64) {
    enqueue { [self] in
      guard generation == targetGeneration, keys != coveringKeys, !targetKeys.isEmpty else { return }
      coveringKeys = keys
      removeStaleElements()
      resolveMissingElements(isCancelled: { false })
      ensureSubscriptions(isCancelled: { false })
      // The covering window may have moved before its observer was installed.
      guard let snapshot = snapshotSurfaces(targetKeys, isCancelled: { false }) else { return }
      let update = MarkerGeometryUpdate(snapshot: snapshot, targetGeneration: generation)
      let sink = sink
      Task { @MainActor in sink(update) }
    }
  }

  // MARK: Fileprivate

  fileprivate func handleGeometryChange(_ element: AXUIElement) {
    var windowID: CGWindowID = 0
    guard
      _AXUIElementGetWindow(element, &windowID) == .success,
      let key = keyByWindowID[windowID],
      observedKeys.contains(key)
    else { return }
    pendingGeometryKeys.insert(key)
    scheduleGeometryDeliveryIfNeeded()
  }

  // MARK: Private

  private let sink: GeometrySink
  private let schedulingLock = NSLock()
  private var pendingOperations = [@Sendable () -> Void]()
  private var thread: Thread?
  private var runLoop: CFRunLoop?

  /// State below is confined to `runLoop`.
  private var targetGeneration: UInt64 = 0
  private var snapshotSequence: UInt64 = 0
  private var targetKeys = Set<WindowKey>()
  private var coveringKeys = Set<WindowKey>()
  private var elements = [WindowKey: AXUIElement]()
  private var nativeFrames = [WindowKey: CGRect]()
  /// While the compositor catches up, repeated polls of a subscribed AX
  /// window at the same server rect need no further synchronous AX queries.
  private var checkedServerFrames = [WindowKey: CGRect]()
  private var keyByWindowID = [CGWindowID: WindowKey]()
  private var observers = [pid_t: AXObserver]()
  private var subscribed = Set<WindowKey>()
  /// At most one MainActor delivery is outstanding. Geometry callbacks
  /// arriving behind it coalesce into the next shared WindowServer snapshot.
  private var pendingGeometryKeys = Set<WindowKey>()
  private var isGeometryDeliveryInFlight = false
  private var overviewWindowIDs = Set<CGWindowID>()
  private var presentationObserver: Timer?
  private var nativeFrameMatches = Set<WindowKey>()
  private var overviewAnimatedWindows = Set<WindowKey>()
  private var presentationWatch = MarkerPresentationWatch()
  private let focusLock = NSLock()
  private var latestFocusSnapshotGeneration: UInt64 = 0
  private var currentFocusSnapshot: (
    generation: UInt64,
    cancellation: MarkerGeometryCancellationFlag,
  )?

  private var observedKeys: Set<WindowKey> {
    targetKeys.union(coveringKeys)
  }

  private static func overviewWindowID(_ window: WindowServerWindow) -> CGWindowID? {
    let application: String
    switch window.surface.layer {
    case 18: application = "com.apple.dock"
    case 19: application = "com.apple.WindowManager"
    default: return nil
    }
    guard
      window.alpha > 0,
      NSRunningApplication(processIdentifier: window.surface.ownerPID)?.bundleIdentifier == application
    else { return nil }
    return window.id
  }

  private static func framesAgree(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
    abs(lhs.minX - rhs.minX) <= 1 && abs(lhs.minY - rhs.minY) <= 1
      && abs(lhs.width - rhs.width) <= 1 && abs(lhs.height - rhs.height) <= 1
  }

  private func run() {
    let workerRunLoop = CFRunLoopGetCurrent()
    RunLoop.current.add(NSMachPort(), forMode: .common)
    schedulingLock.withLock {
      for operation in pendingOperations {
        CFRunLoopPerformBlock(workerRunLoop, CFRunLoopMode.commonModes.rawValue, operation)
      }
      pendingOperations.removeAll(keepingCapacity: true)
      runLoop = workerRunLoop
    }
    while true {
      autoreleasepool {
        _ = CFRunLoopRunInMode(.defaultMode, 60, true)
      }
    }
  }

  private func perform<T: Sendable>(
    _ operation: @escaping @Sendable () -> T
  ) async -> T {
    await withCheckedContinuation { continuation in
      enqueue { continuation.resume(returning: operation()) }
    }
  }

  private func enqueue(_ operation: @escaping @Sendable () -> Void) {
    let workerRunLoop = schedulingLock.withLock { () -> CFRunLoop? in
      guard let runLoop else {
        pendingOperations.append(operation)
        return nil
      }
      CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, operation)
      return runLoop
    }
    if let workerRunLoop {
      CFRunLoopWakeUp(workerRunLoop)
    }
  }

  private func updateTargetsOnThread(
    _ keys: Set<WindowKey>,
    generation: UInt64,
    isCancelled: @Sendable () -> Bool,
  ) -> MarkerNativeSnapshot? {
    guard generation >= targetGeneration, !isCancelled() else { return nil }
    targetGeneration = generation
    targetKeys = keys
    if keys.isEmpty {
      coveringKeys.removeAll()
    }
    removeStaleElements()
    resolveMissingElements(isCancelled: isCancelled)
    ensureSubscriptions(isCancelled: isCancelled)
    return snapshotSurfaces(keys, isCancelled: isCancelled)
  }

  private func snapshotOnThread(
    _ keys: Set<WindowKey>,
    isCancelled: @Sendable () -> Bool,
  ) -> MarkerNativeSnapshot? {
    guard !isCancelled() else { return nil }
    // A target may have been temporarily unreachable during its initial
    // reconcile. Focus is a useful retry signal; resolve only still-missing
    // current targets before taking the fresh frame snapshot.
    resolveMissingElements(isCancelled: isCancelled)
    ensureSubscriptions(isCancelled: isCancelled)
    return snapshotSurfaces(keys.intersection(targetKeys), isCancelled: isCancelled)
  }

  private func resolveMissingElements(
    isCancelled: @Sendable () -> Bool
  ) {
    let missing = observedKeys.filter { elements[$0] == nil }
    for (pid, keys) in Dictionary(grouping: missing, by: \.pid) {
      guard !isCancelled() else { return }
      let app = AXUIElementCreateApplication(pid)
      AXUIElementSetMessagingTimeout(app, 0.25)
      var raw: CFTypeRef?
      guard
        AXUIElementCopyAttributeValue(
          app,
          kAXWindowsAttribute as CFString,
          &raw,
        ) == .success,
        let windows = raw as? [AXUIElement]
      else { continue }
      let requested = Dictionary(uniqueKeysWithValues: keys.map { ($0.windowID, $0) })
      for window in windows {
        guard !isCancelled() else { return }
        var windowID: CGWindowID = 0
        guard
          _AXUIElementGetWindow(window, &windowID) == .success,
          let key = requested[windowID]
        else { continue }
        AXUIElementSetMessagingTimeout(window, 0.25)
        elements[key] = window
        keyByWindowID[windowID] = key
      }
    }
  }

  private func ensureSubscriptions(
    isCancelled: @Sendable () -> Bool
  ) {
    let refcon = Unmanaged.passUnretained(self).toOpaque()
    let movedName = kAXWindowMovedNotification as CFString
    let resizedName = kAXWindowResizedNotification as CFString
    let accepted: (AXError) -> Bool = {
      $0 == .success || $0 == .notificationAlreadyRegistered
    }
    for (key, element) in elements where !subscribed.contains(key) {
      guard !isCancelled() else { return }
      guard let observer = observer(for: key.pid) else { continue }
      let moved = AXObserverAddNotification(
        observer,
        element,
        movedName,
        refcon,
      )
      guard accepted(moved) else { continue }
      guard !isCancelled() else {
        AXObserverRemoveNotification(observer, element, movedName)
        return
      }
      let resized = AXObserverAddNotification(
        observer,
        element,
        resizedName,
        refcon,
      )
      guard accepted(resized), !isCancelled() else {
        AXObserverRemoveNotification(observer, element, movedName)
        if accepted(resized) {
          AXObserverRemoveNotification(observer, element, resizedName)
        }
        if isCancelled() {
          return
        }
        continue
      }
      subscribed.insert(key)
    }
  }

  private func observer(for pid: pid_t) -> AXObserver? {
    if let observer = observers[pid] {
      return observer
    }
    var observer: AXObserver?
    guard
      AXObserverCreate(pid, markerGeometryWorkerCallback, &observer) == .success,
      let observer
    else { return nil }
    CFRunLoopAddSource(
      runLoop,
      AXObserverGetRunLoopSource(observer),
      .commonModes,
    )
    observers[pid] = observer
    return observer
  }

  private func snapshotSurfaces(
    _ keys: Set<WindowKey>,
    forceFrameReadFor: Set<WindowKey> = [],
    isPresentationCheck: Bool = false,
    isCancelled: @Sendable () -> Bool,
  ) -> MarkerNativeSnapshot? {
    guard !keys.isEmpty else {
      if targetKeys.isEmpty {
        stopObservingPresentation()
      }
      snapshotSequence &+= 1
      return MarkerNativeSnapshot(surfaces: [:], stack: MarkerWindowStack([]), sequence: snapshotSequence)
    }
    guard
      !isCancelled(),
      let windows = readWindowServerWindowsIfAvailable([.optionOnScreenOnly, .excludeDesktopElements])
    else { return nil }
    let stack = MarkerWindowStack(windows)
    let order = stack.order
    let overviewIDs = Set(windows.compactMap(Self.overviewWindowID))
    if !overviewIDs.isEmpty {
      for key in nativeFrameMatches.intersection(targetKeys) {
        if
          let index = order[key.windowID],
          let frame = nativeFrames[key],
          windows[index].surface.ownerPID == key.pid,
          !Self.framesAgree(frame, windows[index].surface.frame)
        {
          overviewAnimatedWindows.insert(key)
        }
      }
      overviewWindowIDs = overviewIDs
      checkedServerFrames.removeAll(keepingCapacity: true)
      observePresentation()
      // Mission Control owns this stack until its last surface is gone.
      // Keep the placed panels transient and don't commit preview ordering.
      return nil
    }
    var surfaces = [WindowKey: WindowServerSurface]()
    var unsettledFrames = Set<WindowKey>()
    var changedNativeFrames = Set<WindowKey>()
    for key in keys.union(coveringKeys) {
      guard !isCancelled() else { return nil }
      guard
        let index = order[key.windowID],
        windows[index].surface.ownerPID == key.pid,
        windows[index].alpha > 0
      else { continue }
      var surface = windows[index].surface
      // A matching server frame needs no IPC. Otherwise ask the actual AX
      // window, including when the server is showing a transformed thumbnail.
      let alreadyChecked = isPresentationCheck && subscribed.contains(key) && checkedServerFrames[key] == surface.frame
      if forceFrameReadFor.contains(key) || (!alreadyChecked && nativeFrames[key] != surface.frame) {
        checkedServerFrames[key] = nil
        if let element = elements[key], let frame = AXWindowGeometry.frame(of: element), !frame.isEmpty {
          if nativeFrames[key] != frame {
            changedNativeFrames.insert(key)
          }
          nativeFrames[key] = frame
          checkedServerFrames[key] = surface.frame
        }
      }
      // A temporary AX failure during a transition cannot authorize a new
      // marker location. Retain the last verified frame for this live key.
      guard let frame = nativeFrames[key] else { continue }
      if !Self.framesAgree(frame, surface.frame) {
        unsettledFrames.insert(key)
      }
      surface.frame = frame
      surfaces[key] = surface
    }
    if overviewWindowIDs.isEmpty {
      nativeFrameMatches.subtract(keys)
      nativeFrameMatches.formUnion(Set(surfaces.keys).subtracting(unsettledFrames))
      let pending = changedNativeFrames.intersection(unsettledFrames)
      if !pending.isEmpty {
        // AX can announce the final frame before WindowServer presents it.
        // Follow only that observed transition, with a bound for apps whose
        // AX and server frames never agree (for example, custom title bars).
        presentationWatch.start(pending, isNewTransition: !isPresentationCheck)
        observePresentation()
      }
    }
    snapshotSequence &+= 1
    return MarkerNativeSnapshot(surfaces: surfaces, stack: stack, sequence: snapshotSequence, unsettledFrames: unsettledFrames)
  }

  private func observePresentation() {
    guard presentationObserver == nil else { return }
    // Focus and AX geometry may lead the compositor during native transitions.
    let timer = Timer(timeInterval: MarkerPresentationWatch.frameInterval, repeats: true) { [weak self] _ in
      self?.reconcilePresentation()
    }
    presentationObserver = timer
    RunLoop.current.add(timer, forMode: .common)
  }

  private func reconcilePresentation() {
    guard !targetKeys.isEmpty else {
      stopObservingPresentation()
      return
    }
    for id in overviewWindowIDs {
      guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]] else { break }
      if rows.contains(where: {
        ($0[kCGWindowIsOnscreen as String] as? Bool) == true
          && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0
      }) {
        return
      }
    }
    if !overviewWindowIDs.isEmpty {
      // The last overview surface can leave before its thumbnails finish.
      // Apply the same finite convergence policy as an ordinary AX change.
      presentationWatch.start(overviewAnimatedWindows)
      overviewWindowIDs.removeAll()
      overviewAnimatedWindows.removeAll()
    }
    guard let snapshot = snapshotSurfaces(targetKeys, isPresentationCheck: true, isCancelled: { false }) else {
      // Another overview may already own the stack. Otherwise a failed
      // census must not leave a 30 Hz timer running for the entire session.
      if overviewWindowIDs.isEmpty, !presentationWatch.shouldWait(for: nil) {
        stopObservingPresentation()
      }
      return
    }
    guard !presentationWatch.shouldWait(for: snapshot.unsettledFrames) else { return }
    stopObservingPresentation()
    nativeFrameMatches = Set(snapshot.surfaces.keys).subtracting(snapshot.unsettledFrames)
    let update = MarkerGeometryUpdate(snapshot: snapshot, targetGeneration: targetGeneration)
    let sink = sink
    Task { @MainActor in sink(update) }
  }

  private func stopObservingPresentation() {
    presentationObserver?.invalidate()
    presentationObserver = nil
    overviewWindowIDs.removeAll()
    overviewAnimatedWindows.removeAll()
    presentationWatch = MarkerPresentationWatch()
    checkedServerFrames.removeAll(keepingCapacity: true)
  }

  private func removeStaleElements() {
    let retained = observedKeys
    for key in Array(elements.keys) where !retained.contains(key) {
      if
        subscribed.remove(key) != nil,
        let element = elements[key],
        let observer = observers[key.pid]
      {
        AXObserverRemoveNotification(
          observer,
          element,
          kAXWindowMovedNotification as CFString,
        )
        AXObserverRemoveNotification(
          observer,
          element,
          kAXWindowResizedNotification as CFString,
        )
      }
      elements[key] = nil
      nativeFrames[key] = nil
      checkedServerFrames[key] = nil
      nativeFrameMatches.remove(key)
      overviewAnimatedWindows.remove(key)
      presentationWatch.remove(key)
      keyByWindowID[key.windowID] = nil
      pendingGeometryKeys.remove(key)
    }
    let activePIDs = Set(retained.map(\.pid))
    for pid in Array(observers.keys) where !activePIDs.contains(pid) {
      guard let observer = observers.removeValue(forKey: pid) else { continue }
      CFRunLoopRemoveSource(
        runLoop,
        AXObserverGetRunLoopSource(observer),
        .commonModes,
      )
    }
  }

  private func scheduleGeometryDeliveryIfNeeded() {
    guard
      !isGeometryDeliveryInFlight,
      !pendingGeometryKeys.isEmpty
    else { return }
    let keys = pendingGeometryKeys
    pendingGeometryKeys.removeAll(keepingCapacity: true)
    isGeometryDeliveryInFlight = true
    let snapshot = snapshotSurfaces(targetKeys, forceFrameReadFor: keys, isCancelled: { false })
    let generation = targetGeneration
    let sink = sink
    Task { @MainActor [weak self] in
      if let snapshot {
        sink(MarkerGeometryUpdate(snapshot: snapshot, targetGeneration: generation))
      }
      self?.enqueue { [weak self] in
        guard let self else { return }
        isGeometryDeliveryInFlight = false
        scheduleGeometryDeliveryIfNeeded()
      }
    }
  }

}

private func markerGeometryWorkerCallback(
  observer _: AXObserver,
  element: AXUIElement,
  notification _: CFString,
  refcon: UnsafeMutableRawPointer?,
) {
  guard let refcon else { return }
  let worker = Unmanaged<MarkerGeometryWorker>.fromOpaque(refcon).takeUnretainedValue()
  worker.handleGeometryChange(element)
}

// MARK: - MarkerController

@MainActor
private final class MarkerController {

  // MARK: Internal

  var observeCoveringWindows: (@Sendable (Set<WindowKey>, UInt64) -> Void)?

  func prepareTargets(
    _ targets: [WindowKey: MarkerTarget],
    size: Double,
    corner: MarkerCorner,
    hideOnHover: Bool,
  ) -> MarkerTargetRefreshRequest? {
    let next = Configuration(
      targets: targets,
      size: size,
      corner: corner,
      hideOnHover: hideOnHover,
    )
    // Worker-owned geometry notifications keep positioned markers current.
    // Replaying an identical, complete target would only request the same
    // worker snapshot; a missing frame remains a retry signal.
    if
      configuration == next,
      appliedTargetRefreshGeneration == targetRefreshGeneration,
      targets.keys.allSatisfy({ lastFrame[$0] != nil })
    {
      return nil
    }
    focusRefreshGeneration &+= 1
    targetRefreshGeneration &+= 1
    // An observer update enqueued for the previous generation may have
    // been discarded. Publish the new set once per accepted generation.
    coveringWindows = nil
    configuration = next
    self.hideOnHover = hideOnHover
    if self.corner != corner {
      self.corner = corner
      // Force every panel to reposition from the next worker snapshot — the
      // dot's anchor changed, so cached frames are stale.
      lastFrame.removeAll()
    }
    // The reducer owns the target set, so this is the authoritative point at
    // which a dot's UI lifecycle ends. The worker reconciles AX subscriptions
    // from the returned key snapshot.
    for key in panels.keys.filter({ targets[$0] == nil }) {
      removeWindow(key)
    }
    // Add or update panels for each target.
    for (key, target) in targets {
      let style = Style(badges: target.badges, size: size)
      if panels[key] == nil {
        panels[key] = makePanel(style: style)
      } else if
        styles[key] != style,
        let hosting = panels[key]?.contentView as? NSHostingView<MarkerView>
      {
        hosting.rootView = makeView(style: style)
        lastFrame.removeValue(forKey: key)
      }
      styles[key] = style
    }
    MirrorWindowRegistry.shared.setMarkerWindows(Set(panels.values.compactMap { CGWindowID(exactly: $0.windowNumber) }))
    refreshHoverMonitor()
    return MarkerTargetRefreshRequest(
      generation: targetRefreshGeneration,
      keys: Array(targets.keys),
    )
  }

  func applyTargetSnapshot(
    _ snapshot: MarkerNativeSnapshot?,
    generation: UInt64,
  ) {
    guard generation == targetRefreshGeneration, let snapshot else { return }
    appliedTargetRefreshGeneration = generation
    applySnapshot(snapshot)
  }

  func applyGeometryUpdate(_ update: MarkerGeometryUpdate) {
    guard update.targetGeneration == targetRefreshGeneration else { return }
    applySnapshot(update.snapshot)
  }

  func preparePlacementRefresh() -> MarkerFocusRefreshRequest? {
    guard !panels.isEmpty else { return nil }
    focusRefreshGeneration &+= 1
    return MarkerFocusRefreshRequest(generation: focusRefreshGeneration, keys: Array(panels.keys))
  }

  func applyFocusSnapshot(
    _ snapshot: MarkerNativeSnapshot?,
    generation: UInt64,
  ) {
    guard generation == focusRefreshGeneration, let snapshot else { return }
    applySnapshot(snapshot)
  }

  func observeActiveSpaceChanges(_ refresh: @escaping @MainActor @Sendable () -> Void) {
    activeSpaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil,
      queue: .main,
    ) { _ in
      MainActor.assumeIsolated { refresh() }
    }
  }

  func observeOwnWindowOcclusionChanges(_ refresh: @escaping @MainActor @Sendable () -> Void) {
    ownWindowOcclusionObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.didChangeOcclusionStateNotification,
      object: nil,
      queue: .main,
    ) { notification in
      // A Settings window can uncover a badge without a managed window
      // changing focus or geometry. Badge and mirror panels are not covers
      // that should schedule a new snapshot of their own presentation.
      guard notification.object is NSWindow, !(notification.object is NSPanel) else { return }
      MainActor.assumeIsolated { refresh() }
    }
  }

  func mirrorPresentationChanged(_ target: MirrorWindowRegistry.Target, geometry: MarkerGeometryWorker) {
    guard let key = panels.keys.first(where: { $0.pid == target.pid && $0.windowID == target.windowID }) else { return }
    // Wait for a stack that contains the new presenting surface before
    // showing its badge. Old native visibility cannot authorize a mirror.
    exposedKeys.remove(key)
    updateAlpha(for: key, cursor: NSEvent.mouseLocation)
    windowPresentationChanged(windowID: target.windowID, geometry: geometry)
  }

  /// The badge floats one level above normal windows. Withdraw it before
  /// focus changes, then require a post-switch stack before showing it again.
  func beginWorkspaceSwitch(_ change: SharedMarkerSwitch, geometry: MarkerGeometryWorker) -> MarkerClient.FinishSwitch? {
    guard !panels.isEmpty, !change.display.isEmpty else { return nil }
    let id = UUID()
    switches[id] = change
    for (key, panel) in panels where panel.parent == nil {
      guard let frame = lastFrame[key], change.affects(key, corner: AXWindowGeometry.flipToCG(frame)) else { continue }
      exposedKeys.remove(key)
      hideImmediately(panel)
    }
    return { [weak self] tiles in
      Task { @MainActor in
        guard let self else { return }
        let generation = self.targetRefreshGeneration
        let snapshot = await self.postSwitchSnapshot(change, tiles: tiles, geometry: geometry, generation: generation)
        self.switches[id] = nil
        if let snapshot, generation == self.targetRefreshGeneration, snapshot.sequence >= self.appliedSnapshotSequence {
          self.applySnapshot(snapshot)
        } else {
          self.windowPresentationChanged(windowID: nil, geometry: geometry)
        }
      }
    }
  }

  func windowPresentationChanged(windowID: CGWindowID?, geometry: MarkerGeometryWorker) {
    if let windowID, MirrorWindowRegistry.shared.markerWindowIDs().contains(windowID) {
      return
    }
    guard !panels.isEmpty else { return }
    needsStackRefresh = true
    guard stackRefreshTask == nil else { return }
    stackRefreshTask = Task { @MainActor [weak self] in
      guard let self else { return }
      while needsStackRefresh {
        needsStackRefresh = false
        let generation = targetRefreshGeneration
        guard
          let snapshot = await geometry.snapshotOrder(Set(panels.keys)),
          generation == targetRefreshGeneration
        else { continue }
        applySnapshot(snapshot)
      }
      stackRefreshTask = nil
    }
  }

  // MARK: Private

  private struct Style: Equatable {
    var badges: [WindowMarker]
    var size: Double

    var contentSize: CGSize {
      let widths = badges.map { size * $0.kind.scale }
      return CGSize(
        width: widths.reduce(0, +) + Double(max(0, widths.count - 1)) * 4,
        height: widths.max() ?? 0,
      )
    }
  }

  private struct Configuration: Equatable {
    var targets: [WindowKey: MarkerTarget]
    var size: Double
    var corner: MarkerCorner
    var hideOnHover: Bool
  }

  private var switches = [UUID: SharedMarkerSwitch]()
  private var panels = [WindowKey: NSPanel]()
  private var styles = [WindowKey: Style]()
  private var lastFrame = [WindowKey: NSRect]()
  private var nativeSurfaces = [WindowKey: WindowServerSurface]()
  private var activeSpaceObserver: any NSObjectProtocol?
  private var ownWindowOcclusionObserver: any NSObjectProtocol?
  private var stackRefreshTask: Task<Void, Never>?
  private var needsStackRefresh = false
  private var stack = MarkerWindowStack([])
  private var appliedSnapshotSequence: UInt64 = 0
  private var exposedKeys = Set<WindowKey>()
  private var hoveredKeys = Set<WindowKey>()
  private var coveringWindows: Set<WindowKey>?
  /// Global mouse-moved monitor, installed only while a dot can be visible,
  /// so the hover-fade reacts without a polling timer. Hover needs the
  /// cursor position — a mouse event — which SwiftUI `.onHover` can't give
  /// us here: the panels are `ignoresMouseEvents` (click-through), so they
  /// receive no tracking events at all. A global monitor sees movement in
  /// *other* apps, which is exactly where the dots live.
  private var hoverMonitor: Any?

  private var hideOnHover = true
  private var corner = MarkerCorner.bottomTrailing
  /// Distance from the chosen window corner to the dot's edge.
  private let inset: CGFloat = 10
  /// Small panel padding so the dot's faint drop shadow isn't clipped
  /// at the panel edge.
  private let glowPadding: CGFloat = 2

  private var configuration: Configuration?
  private var focusRefreshGeneration: UInt64 = 0
  private var targetRefreshGeneration: UInt64 = 0
  /// An async target reconcile may be cancelled after the UI configuration
  /// changes but before the worker updates its AX subscriptions. Only skip an
  /// identical request once that generation has actually completed.
  private var appliedTargetRefreshGeneration: UInt64?

  /// A successful AX write can precede both the raise and the resize in
  /// WindowServer. Only wait for corners the submitted layout would cover.
  /// The ordinary placement bound also covers apps that refuse the write.
  private func postSwitchSnapshot(
    _ change: SharedMarkerSwitch,
    tiles: [WindowKey: CGRect],
    geometry: MarkerGeometryWorker,
    generation: UInt64,
  ) async -> MarkerNativeSnapshot? {
    var corners = [WindowKey: CGRect]()
    for (key, panel) in panels where panel.parent == nil {
      guard let frame = lastFrame[key] else { continue }
      let corner = AXWindowGeometry.flipToCG(frame).insetBy(dx: glowPadding, dy: glowPadding)
      if change.expectsCover(of: key, corner: corner, tiles: tiles) {
        corners[key] = corner
      }
    }
    let markerIDs = MirrorWindowRegistry.shared.markerWindowIDs()
    let keys = Set(panels.keys)
    var watch = MarkerPresentationWatch()
    watch.start(Set(corners.keys))
    while !Task.isCancelled, generation == targetRefreshGeneration {
      guard let snapshot = await geometry.snapshotOrder(keys) else { return nil }
      let exposed = corners.filter { key, corner in
        snapshot.stack.exposure(of: corner, on: key.windowID, ignoring: markerIDs) == .exposed
      }
      guard watch.shouldWait(for: Set(exposed.keys)) else { return snapshot }
      try? await Task.sleep(for: .seconds(MarkerPresentationWatch.frameInterval))
    }
    return nil
  }

  private func applySnapshot(_ snapshot: MarkerNativeSnapshot) {
    guard snapshot.sequence >= appliedSnapshotSequence else { return }
    appliedSnapshotSequence = snapshot.sequence
    stack = snapshot.stack
    nativeSurfaces = snapshot.surfaces
    let cursor = NSEvent.mouseLocation
    let markerIDs = Set(panels.values.compactMap { CGWindowID(exactly: $0.windowNumber) })
    let covers = Set(panels.keys.compactMap { refresh($0, cursor: cursor, ignoring: markerIDs) })
    if covers != coveringWindows {
      coveringWindows = covers
      observeCoveringWindows?(covers, targetRefreshGeneration)
    }
    MirrorWindowRegistry.shared.setMarkerWindows(Set(panels.values.compactMap { CGWindowID(exactly: $0.windowNumber) }))
    refreshHoverMonitor()
  }

  private func refresh(_ key: WindowKey, cursor: NSPoint, ignoring markerIDs: Set<CGWindowID>) -> WindowKey? {
    guard let style = styles[key], let panel = panels[key] else { return nil }
    let mirrorID = MirrorWindowRegistry.shared.mirrorWindowID(for: .init(pid: key.pid, windowID: key.windowID))
    let mirror = mirrorID.flatMap { NSApp.window(withWindowNumber: Int($0)) }
      .flatMap { $0.isVisible && $0.alphaValue > 0 ? $0 : nil }
    if panel.parent !== mirror {
      // A frame from the previous parent is not evidence of exposure.
      exposedKeys.remove(key)
      updateAlpha(for: key, cursor: cursor)
      panel.parent?.removeChildWindow(panel)
    }
    let bounds: CGRect
    let sourceID: CGWindowID
    let level: NSWindow.Level
    if let mirror, let mirrorID {
      bounds = AXWindowGeometry.flipToCG(mirror.frame)
      sourceID = mirrorID
      level = mirror.level
    } else if let native = nativeSurfaces[key] {
      bounds = native.frame
      sourceID = key.windowID
      level = NSWindow.Level(rawValue: MarkerWindowStack.nativeBadgeLevel(ownerLayer: native.layer))
    } else {
      panel.orderOut(nil)
      exposedKeys.remove(key)
      lastFrame[key] = nil
      return nil
    }
    let markerRect = dotRect(in: bounds, size: style.contentSize, corner: corner)
    let cocoa = AXWindowGeometry.flipToCocoa(markerRect)
    let content = markerRect.insetBy(dx: glowPadding, dy: glowPadding)
    let exposure = stack.exposure(of: content, on: sourceID, ignoring: markerIDs)
    let switching = mirror == nil && switches.values.contains { $0.affects(key, corner: content) }
    if exposure == .exposed, !switching {
      exposedKeys.insert(key)
    } else {
      exposedKeys.remove(key)
      hideImmediately(panel)
    }
    if panel.frame != cocoa {
      panel.setFrame(cocoa, display: true, animate: false)
    }
    lastFrame[key] = cocoa
    let levelChanged = panel.level != level
    if levelChanged {
      panel.level = level
    }
    if let mirror {
      if panel.parent == nil {
        mirror.addChildWindow(panel, ordered: .above)
      }
    } else {
      let markerRank = CGWindowID(exactly: panel.windowNumber).flatMap { stack.order[$0] }
      let ownerRank = stack.order[sourceID]
      if levelChanged || !panel.isVisible || (ownerRank.map { $0 < (markerRank ?? .max) } ?? false) {
        panel.order(.above, relativeTo: Int(sourceID))
      }
    }
    updateAlpha(for: key, cursor: cursor)
    switch exposure {
    case .covered(let cover):
      return cover
    case .exposed where mirror == nil:
      return stack.upcomingCover(above: sourceID, ignoring: markerIDs)
    case .exposed,
         .unavailable:
      return nil
    }
  }

  private func hideImmediately(_ panel: NSPanel) {
    if panel.alphaValue != 0 {
      panel.alphaValue = 0
    }
  }

  /// Visibility only, from the *cached* dot rect — no AX round trip. Used by
  /// the hover monitor so moving the cursor never triggers AX IPC.
  private func updateAlpha(for key: WindowKey, cursor: NSPoint) {
    guard let panel = panels[key], let cocoa = lastFrame[key] else { return }
    guard exposedKeys.contains(key) else {
      hideImmediately(panel)
      return
    }
    // A queued hover fade can finish after the owner is covered. Give it
    // only the content view. Window visibility belongs to the stack snapshot.
    guard let content = panel.contentView else { return }
    let hovering = hideOnHover && cocoa.insetBy(dx: glowPadding, dy: glowPadding).contains(cursor)
    let target: CGFloat = hovering ? 0 : 1
    // Compare the requested state, since a running fade can still report
    // its start value when the pointer immediately reverses direction.
    let changed = hovering ? hoveredKeys.insert(key).inserted : hoveredKeys.remove(key) != nil
    if changed {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = 0.15
        content.animator().alphaValue = target
      }
    }
    if panel.alphaValue != 1 {
      panel.alphaValue = 1
    }
  }

  private func removeWindow(_ key: WindowKey) {
    if let panel = panels.removeValue(forKey: key) {
      panel.parent?.removeChildWindow(panel)
      panel.orderOut(nil)
    }
    nativeSurfaces[key] = nil
    hoveredKeys.remove(key)
    exposedKeys.remove(key)
    styles.removeValue(forKey: key)
    lastFrame.removeValue(forKey: key)
  }

  /// Install the global mouse-moved monitor only while at least one dot can
  /// be visible; remove it otherwise so an idle marker set costs nothing.
  private func refreshHoverMonitor() {
    let needed = hideOnHover && !exposedKeys.isEmpty
    if needed, hoverMonitor == nil {
      hoverMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
        // AppKit delivers NSEvent monitors on the main thread.
        MainActor.assumeIsolated {
          self?.handleHover(cursor: NSEvent.mouseLocation)
        }
      }
    } else if !needed, let monitor = hoverMonitor {
      NSEvent.removeMonitor(monitor)
      hoverMonitor = nil
    }
  }

  private func handleHover(cursor: NSPoint) {
    for key in panels.keys { updateAlpha(for: key, cursor: cursor) }
  }

  /// Place the panel near the chosen window corner in top-left CG coords.
  /// The panel is sized to include `glowPadding` so the colored shadow
  /// can bloom outside the dot without being clipped.
  private func dotRect(in windowFrame: CGRect, size: CGSize, corner: MarkerCorner) -> CGRect {
    let pad = glowPadding
    let panelSize = CGSize(width: size.width + pad * 2, height: size.height + pad * 2)
    let x: CGFloat
    let y: CGFloat
    switch corner {
    case .topLeading:
      x = windowFrame.minX + inset - pad
      y = windowFrame.minY + inset - pad

    case .topTrailing:
      x = windowFrame.maxX - inset - size.width - pad
      y = windowFrame.minY + inset - pad

    case .bottomLeading:
      x = windowFrame.minX + inset - pad
      y = windowFrame.maxY - inset - size.height - pad

    case .bottomTrailing:
      x = windowFrame.maxX - inset - size.width - pad
      y = windowFrame.maxY - inset - size.height - pad
    }
    return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
  }

  private func makePanel(style: Style) -> NSPanel {
    let panel = NSPanel(
      contentRect: .zero,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false,
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.alphaValue = 0
    // `.transient` makes macOS hide the panel during Exposé / Mission
    // Control / App Switcher overlays automatically — without it the
    // dots float on top of the scaled window thumbnails.
    panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient]
    panel.contentView = NSHostingView(rootView: makeView(style: style))
    return panel
  }

  private func makeView(style: Style) -> MarkerView {
    MarkerView(badges: style.badges, size: CGFloat(style.size), padding: glowPadding)
  }

  /// AX/CG frames use top-left origin against the primary screen.
  /// `NSWindow.setFrame` wants bottom-left Cocoa coordinates.

}

// MARK: - MarkerView

private struct MarkerView: View {
  let badges: [WindowMarker]
  let size: CGFloat
  let padding: CGFloat

  var body: some View {
    HStack(spacing: 4) {
      ForEach(badges, id: \.kind) { badge in
        if let color = Color(hex: badge.colorHex) {
          MarkerBadge(color: color, size: size * CGFloat(badge.kind.scale), symbol: badge.symbol)
            .accessibilityLabel(Text(badge.kind.title))
        }
      }
    }
    .padding(padding)
  }
}

// MARK: - MarkerBadge

private struct MarkerBadge: View {

  // MARK: Internal

  let color: Color
  let size: CGFloat
  var symbol: String?

  var body: some View {
    Circle()
      .fill(color)
      .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.75))
      .overlay {
        if let symbol {
          Image(systemName: symbol)
            .font(.system(size: size * 0.58, weight: .semibold))
            .foregroundStyle(foreground)
        }
      }
      .frame(width: size, height: size)
      .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
  }

  // MARK: Private

  private var foreground: Color {
    let rgb = NSColor(color).usingColorSpace(.sRGB)
    func linear(_ value: CGFloat) -> Double {
      let value = Double(value)
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    guard let rgb else { return .primary }
    let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
    return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) ? .black : .white
  }

}

extension Color {

  // MARK: Lifecycle

  /// Parse `#RRGGBB` or `#RRGGBBAA`. Returns nil on malformed input.
  public init?(hex: String) {
    var raw = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if raw.hasPrefix("#") {
      raw.removeFirst()
    }
    guard raw.count == 6 || raw.count == 8 else { return nil }
    var value: UInt64 = 0
    guard Scanner(string: raw).scanHexInt64(&value) else { return nil }
    let r: Double
    let g: Double
    let b: Double
    let a: Double
    if raw.count == 6 {
      r = Double((value >> 16) & 0xFF) / 255
      g = Double((value >> 8) & 0xFF) / 255
      b = Double(value & 0xFF) / 255
      a = 1
    } else {
      r = Double((value >> 24) & 0xFF) / 255
      g = Double((value >> 16) & 0xFF) / 255
      b = Double((value >> 8) & 0xFF) / 255
      a = Double(value & 0xFF) / 255
    }
    self = Color(.sRGB, red: r, green: g, blue: b, opacity: a)
  }

  // MARK: Public

  /// Serialize back to `#RRGGBB`. Returns nil if the color isn't in an
  /// RGB-convertible color space (e.g. dynamic system colors).
  public func toHex() -> String? {
    guard
      let cg = NSColor(self).usingColorSpace(.sRGB)?.cgColor,
      let components = cg.components,
      components.count >= 3
    else { return nil }
    let r = Int((components[0] * 255).rounded())
    let g = Int((components[1] * 255).rounded())
    let b = Int((components[2] * 255).rounded())
    return String(format: "#%02X%02X%02X", r, g, b)
  }

}
