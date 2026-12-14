// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics

/// Coordinates for the Welcome sample. Window positions are projected from a
/// realistic AX work area so split decisions and pixel gaps match native BSP.
public enum OnboardingTourLayout {
  public static let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
  public static let settings = AppSettings.Layout()
  public static let workArea = display.insetBy(dx: CGFloat(settings.gapOuter), dy: CGFloat(settings.gapOuter))
  public static let gap = CGFloat(settings.gapInner)

  /// One continuous sequence makes the distinction visible even with only
  /// two windows. Balance keeps the rows. Reset rebuilds the default columns.
  public static func sizingExample<Window>(
    from columns: BSPNode<Window>,
    at moment: OnboardingTourTimeline.Moment,
  ) -> BSPNode<Window> {
    let rows = columns.applying(.toggleOrientation(branchPath: []))
    let grow = OnboardingLiveExercise.resize.layoutEdit(in: rows)
    let resized = grow.map { rows.applying($0) } ?? rows
    let balanced = resized.balanced()
    switch moment.scene {
    case .exercise(.resize):
      return moment.showsOutcome ? resized : moment.showsInput ? rows : columns

    case .exercise(.balance):
      return moment.showsOutcome ? balanced : resized

    case .exercise(.resetLayout):
      return moment.showsOutcome
        ? balanced.bspBalanced(in: workArea, gap: gap, splitAxis: settings.splitType.bspSplitAxis())
        : balanced

    default:
      return columns
    }
  }

  public static func inserting<Window>(
    _ window: Window,
    near focused: Window?,
    in tree: BSPNode<Window>,
    area: CGRect = workArea,
  ) -> BSPNode<Window> {
    let inserted = tree.inserting(
      window,
      near: focused,
      in: area,
      viewSplitType: settings.splitType.bspSplitAxis(),
      globalPlacement: settings.windowPlacement.bspChild,
    )
    let balance = settings.autoBalance
    return balance == .none ? inserted : inserted.balanced(axis: balance)
  }

  public static func normalized(_ rect: CGRect) -> CGRect {
    CGRect(
      x: rect.minX / display.width,
      y: rect.minY / display.height,
      width: rect.width / display.width,
      height: rect.height / display.height,
    )
  }

  public static func stacking<Window>(_ windows: Set<Window>, in tree: BSPNode<Window>) -> BSPNode<Window> {
    tree.reconcilingAutomaticStacks(
      in: workArea,
      splitAxis: settings.splitType.bspSplitAxis(),
      placement: settings.windowPlacement.bspChild,
      groupForWindow: { windows.contains($0) ? true : nil },
    )
  }

  public static func points(_ rect: CGRect) -> CGRect {
    CGRect(
      x: rect.minX * display.width,
      y: rect.minY * display.height,
      width: rect.width * display.width,
      height: rect.height * display.height,
    )
  }
}
