// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Perception
import Sharing

/// Builds the active set of hotkey bindings from the config and pipes
/// fire events back as actions.
@Reducer
public struct HotKeysFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  @ObservableState
  public struct State: Equatable {
    public init() { }

    @Shared(.tatamiConfig) public var config

    /// Derived from the config — see `AppConfig.hotKeyBindings`, shared with
    /// the recorders' conflict detection so the two never disagree.
    public var bindings: [HotKeyBinding] {
      config.hotKeyBindings
    }

    var isPreviewing = false
  }

  public enum Action {
    case onAppear(Send<Action>)
    case refreshBindings
    case bindingsObserved
    case previewChanged([HotKeyBinding]?)
    case actionTriggered(HotKeyAction)
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .onAppear(let events):
        let config = state.$config
        return .merge(
          // Observe the effective ordered bindings, including workspace and
          // profile shortcuts from external edits. The first snapshot installs
          // them after startup profile restoration, with no subscription gap.
          .run { _ in
            var previous: [HotKeyBinding]?
            for await bindings in Perceptions({ @MainActor in config.wrappedValue.hotKeyBindings }) {
              guard previous != bindings else { continue }
              previous = bindings
              await events(.bindingsObserved)
            }
          }
          .cancellable(id: CancelID.bindings, cancelInFlight: true),
          .run { [client = hotKeys] _ in
            for await event in client.events() {
              await events(.actionTriggered(event))
            }
          }
          .cancellable(id: CancelID.events, cancelInFlight: true),
        )

      case .bindingsObserved:
        guard !state.isPreviewing else { return .none }
        return register(state.bindings)

      case .refreshBindings:
        state.isPreviewing = false
        return register(state.bindings)

      case .previewChanged(let preview):
        state.isPreviewing = preview != nil
        return register(preview ?? state.bindings)

      case .actionTriggered:
        return .none
      }
    }
  }

  // MARK: Internal

  @Dependency(\.hotKeys) var hotKeys

  // MARK: Private

  /// `HotKeysCenter.events` is a single-consumer stream; `cancelInFlight`
  /// makes a repeated `.onAppear` replace the subscription instead of
  /// adding a second consumer (which traps in AsyncStream).
  private enum CancelID { case bindings, events, registration }

  private func register(_ bindings: [HotKeyBinding]) -> Effect<Action> {
    .run { [hotKeys] _ in
      guard !Task.isCancelled else { return }
      await hotKeys.register(bindings)
    }
    .cancellable(id: CancelID.registration, cancelInFlight: true)
  }

}
