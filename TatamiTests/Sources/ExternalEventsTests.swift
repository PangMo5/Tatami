// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Testing
@testable import TatamiKit

@MainActor
struct ExternalEventsTests {

  // MARK: Internal

  @Test
  func `ordered inputs own their effects independently of the subscription`() async {
    let inputs = AsyncStream<Int>.makeStream()
    let started = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let completed = AsyncStream<Bool>.makeStream()
    let received = LockIsolated<[Int]>([])
    let values = Array(1...500)
    let store = Store(initialState: 0) {
      Reduce<Int, Action> { state, action in
        switch action {
        case .subscribe(let events):
          return .run { _ in
            for await input in inputs.stream { await events(.input(input)) }
          }

        case .input(let value):
          received.withValue { $0.append(value) }
          return .run { send in await send(.processed) }

        case .processed:
          state += 1
          guard state == values.count else { return .none }
          return .run { _ in
            started.continuation.finish()
            for await _ in release.stream { }
            completed.continuation.yield(!Task.isCancelled)
            completed.continuation.finish()
          }
        }
      }
    }

    let subscription = store.send(.subscribe(store.externalEvents))
    for value in values { inputs.continuation.yield(value) }
    for await _ in started.stream { }
    #expect(received.value == values)

    // The subscription stops receiving inputs, but a previously dispatched
    // finite operation still belongs to its own store.send invocation.
    subscription.cancel()
    await subscription.finish()
    if case .terminated = inputs.continuation.yield(501) { } else {
      Issue.record("Subscription did not release its input stream")
    }
    release.continuation.finish()
    var completion = completed.stream.makeAsyncIterator()
    #expect(await completion.next() == true)
    #expect(received.value == values)
  }

  @Test
  func `cancelled delivery and an expired store both ignore late events`() async throws {
    let received = LockIsolated<[Int]>([])
    var store: Store<Int, Action>? = Store(initialState: 0) {
      Reduce<Int, Action> { _, action in
        if case .input(let value) = action {
          received.withValue { $0.append(value) }
        }
        return .none
      }
    }
    weak let owner = store
    let events = try #require(store?.externalEvents)
    events(.input(1))
    let cancelled = Task { @MainActor in events(.input(2)) }
    cancelled.cancel()
    await cancelled.value
    #expect(received.value == [1])

    store = nil
    #expect(owner == nil)
    events(.input(3))
    #expect(received.value == [1])
  }

  // MARK: Private

  private enum Action: Sendable {
    case subscribe(Send<Action>)
    case input(Int)
    case processed
  }

}
