// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

// MARK: - ProfileActivationEdit

/// Edit against the latest profile rule so rapid independent controls cannot
/// replace each other's changes with an older rendered copy.
public enum ProfileActivationEdit: Sendable {
  case enabled(Bool)
  case countMode(CountMode)
  case count(Int)
  case requirement(DisplayName, DisplayRequirement)

  // MARK: Public

  public enum CountMode: Hashable, Sendable {
    case any
    case exactly
    case atLeast
    case atMost

    func rule(_ count: Int) -> CountRule? {
      switch self {
      case .any: nil
      case .exactly: .exactly(count)
      case .atLeast: .atLeast(count)
      case .atMost: .atMost(count)
      }
    }
  }

  public enum DisplayRequirement: Hashable, Sendable {
    case any
    case required
    case excluded
  }

  // MARK: Internal

  func apply(to rule: inout ProfileActivation?, availableDisplays: Int) {
    if case .enabled(let enabled) = self {
      // An enabled rule without conditions is the catch-all profile.
      rule = enabled ? rule ?? ProfileActivation() : nil
      return
    }
    guard var current = rule else { return }
    switch self {
    case .enabled:
      return

    case .countMode(let mode):
      current.displayCount = mode.rule(current.displayCount?.value ?? max(1, availableDisplays))

    case .count(let count):
      guard (1...8).contains(count) else { return }
      current.displayCount = current.countMode.rule(count)

    case .requirement(let display, let requirement):
      var required = (current.whenConnected?.displays ?? []).filter { !$0.matches(display) }
      current.whenDisconnected.removeAll { $0.matches(display) }
      switch requirement {
      case .any: break
      case .required: required.append(display)
      case .excluded: current.whenDisconnected.append(display)
      }
      current.whenConnected = required.isEmpty ? nil : .contains(required)
    }
    rule = current
  }
}

extension CountRule {
  public var value: Int {
    switch self {
    case .exactly(let count),
         .atLeast(let count),
         .atMost(let count): count
    }
  }
}

extension ProfileActivation {
  public var countMode: ProfileActivationEdit.CountMode {
    switch displayCount {
    case .none: .any
    case .exactly: .exactly
    case .atLeast: .atLeast
    case .atMost: .atMost
    }
  }

  public func requirement(for display: DisplayName) -> ProfileActivationEdit.DisplayRequirement {
    if whenDisconnected.contains(where: { $0.matches(display) }) {
      return .excluded
    }
    if whenConnected?.displays.contains(where: { $0.matches(display) }) == true {
      return .required
    }
    return .any
  }
}
