// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import Foundation
import OSLog

// MARK: - EventTapAccess

/// Owns the lifetime of input capture and replay. A denied Accessibility check
/// closes input immediately, but deleting the permission record can leave all
/// in-process permission APIs cached as allowed. While taps exist, independently
/// verify that WindowServer still admits a new active keyboard tap.
///
/// A closed session stays closed until relaunch. Owners cancel their work on
/// their own run loops, and callbacks already in progress pass physical input
/// through as soon as this gate closes.
final class EventTapAccess: @unchecked Sendable {

  // MARK: Lifecycle

  init(
    isTrusted: @escaping @Sendable () -> Bool,
    canCaptureInput: @escaping @Sendable () -> Bool,
    startMonitoring: @escaping @Sendable (@escaping @Sendable () -> Void) -> Cancellation,
    notificationCenter: NotificationCenter = .default,
  ) {
    self.isTrusted = isTrusted
    self.canCaptureInput = canCaptureInput
    self.startMonitoring = startMonitoring
    self.notificationCenter = notificationCenter
  }

  deinit {
    stopMonitoring?()
  }

  // MARK: Internal

  typealias Cancellation = @Sendable () -> Void

  static let didCloseNotification = Notification.Name("dev.PangMo5.Tatami.inputAccessDidClose")

  static let shared = EventTapAccess(
    isTrusted: { AXIsProcessTrusted() },
    canCaptureInput: {
      // Unlike cached permission APIs, creation checks the current server-side
      // permission, including a deleted TCC record.
      guard
        let tap = CGEvent.tapCreate(
          tap: .cgSessionEventTap,
          place: .tailAppendEventTap,
          options: .defaultTap,
          eventsOfInterest: 1 << CGEventType.keyDown.rawValue,
          callback: { _, _, event, _ in Unmanaged.passUnretained(event) },
          userInfo: nil,
        )
      else { return false }
      // A new tap is active on creation. WindowServer can already be waiting
      // for our reply when we disable it. Invalidating the port immediately
      // drops that keystroke, even when no mirror is currently handling input.
      CGEvent.tapEnable(tap: tap, enable: false)
      defer { CFMachPortInvalidate(tap) }
      guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return false }
      drainDisabledProbe(source)
      return true
    },
    startMonitoring: { check in
      let monitor = EventTapAccessMonitor(check: check)
      return { monitor.cancel() }
    },
  )

  /// A cheap session snapshot for UI admission; never queries TCC or WindowServer.
  var isClosed: Bool {
    lock.withLock { revoked }
  }

  /// Callbacks must never wait for TCC or WindowServer. Installation uses
  /// `permitsInput()`; the active session's monitor owns revalidation.
  var permitsCallbackInput: Bool {
    !isClosed
  }

  /// Deliver any already queued packets through the pass-through callback.
  /// Use a private mode on the probe worker, with no waiting or reentrancy
  /// into other sources. The disabled tap cannot accept further input.
  static func drainDisabledProbe(_ source: CFRunLoopSource) {
    let loop = CFRunLoopGetCurrent()
    let mode = CFRunLoopMode(rawValue: "dev.PangMo5.Tatami.input-access.drain" as CFString)
    CFRunLoopAddSource(loop, source, mode)
    defer { CFRunLoopRemoveSource(loop, source, mode) }
    while CFRunLoopRunInMode(mode, 0, true) == .handledSource { }
  }

  /// A system interruption can disable several taps at once. Coalesce their
  /// requests before entering the same serial worker as the deletion probe.
  func revalidateCaptureAccess() {
    let generation = lock.withLock { () -> UInt64? in
      guard monitoring, !revoked, pendingProbeGeneration != monitorGeneration else { return nil }
      pendingProbeGeneration = monitorGeneration
      return monitorGeneration
    }
    guard let generation else { return }
    EventTapAccessMonitor.queue.async { [weak self] in
      guard let self else { return }
      lock.withLock {
        if pendingProbeGeneration == generation {
          pendingProbeGeneration = nil
        }
      }
      checkCaptureAccess(generation: generation)
    }
  }

  /// Warm the initial TCC query off-main before installing AppKit gesture taps.
  func prepare() async -> Bool {
    await withCheckedContinuation { continuation in
      EventTapAccessMonitor.queue.async { [self] in
        continuation.resume(returning: permitsInput())
      }
    }
  }

  func permitsInput() -> Bool {
    guard lock.withLock({ !revoked }) else { return false }
    // Never hold a lock needed by an input callback across a system query.
    if !isTrusted() {
      revoke(reason: "Accessibility access lost")
    }
    return lock.withLock { !revoked }
  }

  /// Only installed tap owners keep the monitor alive. A registration racing
  /// with revocation is rejected and must be torn down by the caller.
  func register(_ onRevoked: @escaping @Sendable () -> Void) -> UUID? {
    let registration = lock.withLock { () -> (UUID, UInt64?)? in
      guard !revoked else { return nil }
      let id = UUID()
      observers[id] = onRevoked
      guard !monitoring else { return (id, nil) }
      monitoring = true
      monitorGeneration &+= 1
      return (id, monitorGeneration)
    }
    guard let (id, generation) = registration else { return nil }
    if let generation {
      let stop = startMonitoring { [weak self] in
        self?.checkCaptureAccess(generation: generation)
      }
      let keep = lock.withLock {
        guard !revoked, monitoring, monitorGeneration == generation else { return false }
        stopMonitoring = stop
        return true
      }
      if !keep {
        stop()
      }
    }
    return lock.withLock { observers[id] == nil ? nil : id }
  }

  func unregister(_ id: UUID?) {
    guard let id else { return }
    let stop = lock.withLock { () -> Cancellation? in
      observers.removeValue(forKey: id)
      guard observers.isEmpty, monitoring else { return nil }
      monitoring = false
      monitorGeneration &+= 1
      defer { stopMonitoring = nil }
      return stopMonitoring
    }
    stop?()
  }

  // MARK: Private

  private let isTrusted: @Sendable () -> Bool
  private let canCaptureInput: @Sendable () -> Bool
  private let startMonitoring: @Sendable (@escaping @Sendable () -> Void) -> Cancellation
  private let notificationCenter: NotificationCenter
  private let lock = NSLock()
  private var revoked = false
  private var observers = [UUID: @Sendable () -> Void]()
  private var monitoring = false
  private var monitorGeneration: UInt64 = 0
  private var pendingProbeGeneration: UInt64?
  private var stopMonitoring: Cancellation?

  private func checkCaptureAccess(generation: UInt64) {
    guard lock.withLock({ !revoked && monitoring && monitorGeneration == generation }) else { return }
    guard isTrusted(), canCaptureInput() else {
      revoke(reason: "WindowServer input capture unavailable", generation: generation)
      return
    }
  }

  private func revoke(reason: String, generation: UInt64? = nil) {
    let cleanup = lock.withLock { () -> ([Cancellation], Cancellation?)? in
      guard !revoked else { return nil }
      if let generation {
        guard monitoring, monitorGeneration == generation else { return nil }
      }
      revoked = true
      monitoring = false
      monitorGeneration &+= 1
      defer {
        observers.removeAll()
        stopMonitoring = nil
      }
      return (Array(observers.values), stopMonitoring)
    }
    guard let (callbacks, stop) = cleanup else { return }
    stop?()
    Logger(subsystem: "dev.PangMo5.Tatami", category: "Accessibility")
      .notice("\(reason, privacy: .public); stopping all event taps")
    for callback in callbacks { callback() }
    notificationCenter.post(name: Self.didCloseNotification, object: nil)
  }

}

// MARK: - EventTapAccessMonitor

/// Recheck immediately on permission and session transitions. A silent TCC
/// record deletion can stop delivery without sending any notification, so
/// keep the existing 250 ms bound while at least one tap is installed. Each
/// signal advances the next probe, replacing its pending timer wake.
final class EventTapAccessMonitor: @unchecked Sendable {

  // MARK: Lifecycle

  init(
    check: @escaping @Sendable () -> Void,
    local: NotificationCenter = .default,
    distributed: NotificationCenter = DistributedNotificationCenter.default(),
    workspace: NotificationCenter = NSWorkspace.shared.notificationCenter,
  ) {
    timer = DispatchSource.makeTimerSource(queue: Self.queue)
    timer.setEventHandler(handler: check)
    timer.schedule(deadline: .now() + Self.interval, repeating: Self.interval)
    timer.resume()
    for (center, name) in [
      (local, NSApplication.didBecomeActiveNotification),
      (distributed, Self.accessibilityChanged),
      (workspace, NSWorkspace.didWakeNotification),
      (workspace, NSWorkspace.sessionDidBecomeActiveNotification),
    ] {
      let token = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
        self?.timer.schedule(deadline: .now(), repeating: Self.interval)
      }
      registrations.append((center, token))
    }
  }

  deinit {
    cancel()
    for (center, token) in registrations { center.removeObserver(token) }
  }

  // MARK: Internal

  static let accessibilityChanged = Notification.Name("com.apple.accessibility.api")
  static let queue = DispatchQueue(label: "dev.PangMo5.Tatami.input-access", qos: .utility)

  func cancel() {
    timer.cancel()
  }

  // MARK: Private

  private static let interval = DispatchTimeInterval.milliseconds(250)

  private let timer: any DispatchSourceTimer
  /// Tokens are installed only during initialization and removed on deinit.
  /// All later callbacks touch only the thread-safe dispatch source.
  private var registrations = [(NotificationCenter, any NSObjectProtocol)]()

}
