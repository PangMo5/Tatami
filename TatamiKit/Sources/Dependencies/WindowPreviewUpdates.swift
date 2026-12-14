// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import os

// MARK: - WindowPreviewUpdates

/// One pull consumer per visible layout preview. Coalesce while AX is busy,
/// retaining all affected bundles. A membership refresh includes titles.
final class WindowPreviewUpdates: Sendable {

  // MARK: Lifecycle

  init(
    bundleIDs: Set<String>,
    appEvents: AsyncStream<AppLaunchEvent>,
    demand: WindowTitleDemand,
    demandChanged: @escaping @Sendable () -> Void,
  ) {
    let pending = pending
    let wake = signals.continuation
    cancelDemand = demand.subscribe(bundleIDs, demandChanged: demandChanged) { bundleID, change in
      pending.withLock { $0.record(change, for: bundleID) }
      wake.yield()
    }
    appTask = Task {
      for await event in appEvents {
        let affected: Set<String>
        switch event {
        case .launched(let id, _, _),
             .activated(let id, _),
             .unhidden(let id, _),
             .terminated(let id, _):
          guard bundleIDs.contains(id) else { continue }
          affected = [id]

        case .activeSpaceChanged,
             .didWake,
             .sessionDidBecomeActive,
             .screenDidUnlock:
          affected = bundleIDs

        case .willSleep,
             .willPowerOff,
             .sessionWillResign,
             .screenWillLock:
          continue
        }
        pending.withLock { $0.membership.formUnion(affected) }
        wake.yield()
      }
    }
  }

  deinit {
    appTask.cancel()
    cancelDemand()
    signals.continuation.finish()
  }

  // MARK: Internal

  struct Changes: Equatable, Sendable {
    var membership = Set<String>()
    var titles = Set<String>()
    var identities = [String: WindowKey]()

    /// Keep one identity per bundle. A new tab followed by a late event for
    /// its predecessor must still force discovery, in either order.
    mutating func record(_ change: WindowTitleDemand.Change, for bundleID: String) {
      guard !membership.contains(bundleID) else { return }
      switch change {
      case .membership,
           .title(nil),
           .focus(nil):
        membership.insert(bundleID)
      case .title(.some(let key)),
           .focus(.some(let key)):
        guard key.bundleId == bundleID, identities[bundleID].map({ $0 == key }) ?? true else {
          membership.insert(bundleID)
          return
        }
        identities[bundleID] = key
        if case .title = change {
          titles.insert(bundleID)
        }
      }
    }
  }

  func next() async -> Changes? {
    var iterator = signals.stream.makeAsyncIterator()
    while await iterator.next() != nil {
      var batch = pending.withLock { current in
        defer { current = Changes() }
        return current
      }
      batch.titles.subtract(batch.membership)
      if !batch.membership.isEmpty || !batch.identities.isEmpty {
        return batch
      }
    }
    return nil
  }

  // MARK: Private

  private let pending = OSAllocatedUnfairLock(initialState: Changes())
  private let signals = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
  private let appTask: Task<Void, Never>
  private let cancelDemand: @Sendable () -> Void

}

// MARK: - WindowTitleDemand

/// AX callbacks only touch the synchronous subscription table. Reconciliation
/// reads the latest union on the observer registry, so detach/reattach cannot
/// reorder two stale demand snapshots.
final class WindowTitleDemand: Sendable {

  // MARK: Internal

  enum Change: Sendable {
    case membership
    case title(WindowKey?)
    case focus(WindowKey?)
  }

  typealias Notify = @Sendable (_ bundleID: String, _ change: Change) -> Void

  var requested: Set<String> {
    subscriptions.withLock { Set($0.keys) }
  }

  func subscribe(
    _ bundleIDs: Set<String>,
    demandChanged: @escaping @Sendable () -> Void,
    notify: @escaping Notify,
  ) -> @Sendable () -> Void {
    let id = UUID()
    let changed = subscriptions.withLock { state in
      let count = state.count
      for bundleID in bundleIDs { state[bundleID, default: [:]][id] = notify }
      return state.count != count
    }
    if changed {
      demandChanged()
    }
    return { [self] in
      let changed = subscriptions.withLock { state in
        let count = state.count
        for bundleID in bundleIDs {
          state[bundleID]?[id] = nil
          if state[bundleID]?.isEmpty == true {
            state[bundleID] = nil
          }
        }
        return count != state.count
      }
      if changed {
        demandChanged()
      }
    }
  }

  func notify(_ bundleID: String, _ change: @autoclosure () -> Change) {
    let listeners = subscriptions.withLock { $0[bundleID] }
    guard let listeners else { return }
    // A queued callback can outlive the final subscriber. Resolve its AX
    // identity once, outside the subscription lock, only if still needed.
    let event = change()
    for listener in listeners.values { listener(bundleID, event) }
  }

  // MARK: Private

  private let subscriptions = OSAllocatedUnfairLock(initialState: [String: [UUID: Notify]]())

}
