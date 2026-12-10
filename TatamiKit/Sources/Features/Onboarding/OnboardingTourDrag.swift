// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics

/// The Welcome scene uses the same drop decision and BSP edit as a live drag.
public enum OnboardingTourDrag {

  // MARK: Public

  public enum Window: Hashable, Sendable {
    case outline
    case draft
  }

  public static let grabPoint = CGPoint(x: 0.58, y: 0.54)
  public static let hoverPoint = CGPoint(x: 0.51, y: 0.25)
  public static let releasePoint = CGPoint(x: 0.13, y: 0.25)
  public static let releaseTime = 2.05

  public static func target(at point: CGPoint) -> DropZone? {
    DropZone.quadrant(point: point, in: outline)
  }

  public static func area(of window: Window, afterDrop: Bool) -> CGRect {
    let frames = afterDrop ? droppedFrames : initialFrames
    guard let frame = frames[window] else { preconditionFailure("The drag sample requires both windows") }
    return OnboardingTourLayout.normalized(frame)
  }

  // MARK: Private

  private static let workArea = OnboardingTourLayout.workArea
  private static let tree = BSPNode<Window>.branch(.init(
    split: .horizontal,
    ratio: 0.5,
    left: .leaf(.init(windowList: [.outline])),
    right: .leaf(.init(windowList: [.draft])),
  ))

  private static let initialFrames = tree.frames(in: workArea, gap: OnboardingTourLayout.gap)
  private static let outline = area(of: .outline, afterDrop: false)
  private static let droppedFrames: [Window: CGRect] = {
    guard let zone = target(at: releasePoint) else { preconditionFailure("The drag sample must release on the outline") }
    return tree.applying(.relocate(source: [.right], target: [.left], zone: zone)).frames(
      in: workArea,
      gap: OnboardingTourLayout.gap,
    )
  }()

}
