// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

// MARK: - OnboardingMotion

enum OnboardingMotion {
  static let panel = Spring(duration: 0.38, bounce: 0.23)
  static let opacity = Spring(duration: 0.24, bounce: 0)
  static let transition = Animation.spring(duration: 0.36, bounce: 0.20)
  static let interaction = Animation.interactiveSpring(duration: 0.22, extraBounce: 0.17, blendDuration: 0.08)
}

// MARK: - OnboardingSpring

/// Samples the same spring model as SwiftUI for values owned by AppKit.
struct OnboardingSpring<Value: VectorArithmetic> {

  // MARK: Lifecycle

  init(
    _ spring: Spring,
    from initialValue: Value,
    to target: Value,
    velocity: Value = .zero,
    start: TimeInterval,
    tolerance: Double,
  ) {
    self.spring = spring
    self.initialValue = initialValue
    self.target = target
    initialVelocity = velocity
    self.start = start
    end = start + spring.settlingDuration(target: target - initialValue, initialVelocity: velocity, epsilon: tolerance)
  }

  // MARK: Internal

  let target: Value
  let end: TimeInterval

  func value(at time: TimeInterval) -> Value {
    guard time < end else { return target }
    return initialValue + spring.value(
      target: target - initialValue,
      initialVelocity: initialVelocity,
      time: max(0, time - start),
    )
  }

  func velocity(at time: TimeInterval) -> Value {
    guard time < end else { return .zero }
    return spring.velocity(target: target - initialValue, initialVelocity: initialVelocity, time: max(0, time - start))
  }

  // MARK: Private

  private let spring: Spring
  private let initialValue: Value
  private let initialVelocity: Value
  private let start: TimeInterval

}
