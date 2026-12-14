// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import os

/// A read serves only requests waiting when the worker starts it. Detach the
/// waiters before IPC so a notification arriving during a slow read always
/// observes a newer snapshot. No result is cached, including failures.
final class QueuedSnapshotReader<Key: Hashable & Sendable, Value: Sendable>: Sendable {

  // MARK: Lifecycle

  init(label: String, read: @escaping @Sendable (Key) -> Value) {
    queue = DispatchQueue(label: label, qos: .userInitiated)
    self.read = read
  }

  // MARK: Internal

  func snapshot(for key: Key) async -> Value {
    await withCheckedContinuation { continuation in
      enqueue(key) { continuation.resume(returning: $0) }
    }
  }

  func enqueue(_ key: Key, receive: @escaping @Sendable (Value) -> Void) {
    let shouldSchedule = pending.withLock { batches in
      batches[key, default: []].append(receive)
      return batches[key]?.count == 1
    }
    guard shouldSchedule else { return }
    queue.async { [self] in
      let batch = pending.withLock { $0.removeValue(forKey: key) }
      guard let batch else { return }
      let value = read(key)
      for receive in batch { receive(value) }
    }
  }

  // MARK: Private

  private let queue: DispatchQueue
  private let read: @Sendable (Key) -> Value
  private let pending = OSAllocatedUnfairLock(initialState: [Key: [@Sendable (Value) -> Void]]())

}
