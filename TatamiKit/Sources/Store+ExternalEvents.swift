// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture

extension Store {
  /// Each external input starts its own effect tree. TCA keeps the tasks
  /// spawned by an effect's Send until the parent finishes, which for a
  /// process-lifetime subscription would retain the entire session.
  ///
  /// The subscription still owns cancellation and delivery order. Send
  /// checks cancellation on MainActor before synchronously entering the
  /// store. Finite operations keep using their effect's own Send.
  public var externalEvents: Send<Action> {
    Send { [weak self] action in
      self?.send(action)
    }
  }
}
