// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import Foundation

// MARK: - ObservedMinimumSizes

/// Session-only store of runtime minimum window dimensions observed when an app
/// refuses to shrink to its tiled target frame.
///
/// Observed floors are never written back to `config.toml`: turning off
/// `adaptToAppMinimumSizes` discards them, and any later pass where the app
/// shrinks strictly below an observed axis floor relaxes or clears that axis.
public struct ObservedMinimumSizes: Equatable, Sendable {

  // MARK: Lifecycle

  public init(byBundleId: [String: CGSize] = [:]) {
    self.byBundleId = byBundleId
  }

  // MARK: Public

  public struct FrameObservation: Equatable, Sendable {
    public init(
      bundleId: String,
      target: CGRect,
      actual: CGRect,
      workArea: CGRect,
    ) {
      self.bundleId = bundleId
      self.target = target
      self.actual = actual
      self.workArea = workArea
    }

    public var bundleId: String
    public var target: CGRect
    public var actual: CGRect
    public var workArea: CGRect
  }

  /// Minimum overshoot (points) required before treating an acknowledged window
  /// frame as a genuine minimum-size rejection rather than rounding noise.
  public static let defaultTolerance: CGFloat = 4

  public private(set) var byBundleId: [String: CGSize]

  public var isEmpty: Bool {
    byBundleId.isEmpty
  }

  /// Record a single window's post-layout observation. Returns `true` when the
  /// stored minimum map changed (indicating one bounded re-layout pass is owed).
  @discardableResult
  public mutating func record(
    bundleId: String,
    target: CGRect,
    actual: CGRect,
    workArea: CGRect,
    tolerance: CGFloat = defaultTolerance,
  ) -> Bool {
    record(
      [FrameObservation(bundleId: bundleId, target: target, actual: actual, workArea: workArea)],
      tolerance: tolerance,
    )
  }

  /// Record a batch of post-layout observations from one verification pass.
  /// Multi-window apps are evaluated together per bundle identifier so one small
  /// auxiliary window cannot erase another window's active minimum floor within
  /// the same pass. Returns `true` iff any observed minimum changed.
  @discardableResult
  public mutating func record(
    _ observations: [FrameObservation],
    tolerance: CGFloat = defaultTolerance,
  ) -> Bool {
    guard !observations.isEmpty else { return false }
    let grouped = Dictionary(grouping: observations, by: \.bundleId)
    var changed = false

    for (bundleId, entries) in grouped {
      let existing = byBundleId[bundleId] ?? .zero
      let nextWidth = Self.nextAxisFloor(
        existing: existing.width,
        entries: entries,
        axis: \.width,
        tolerance: tolerance,
      )
      let nextHeight = Self.nextAxisFloor(
        existing: existing.height,
        entries: entries,
        axis: \.height,
        tolerance: tolerance,
      )
      let updated = CGSize(width: nextWidth, height: nextHeight)
      if updated == .zero {
        if byBundleId.removeValue(forKey: bundleId) != nil {
          changed = true
        }
      } else if existing != updated {
        byBundleId[bundleId] = updated
        changed = true
      }
    }

    return changed
  }

  public mutating func clear() {
    byBundleId.removeAll()
  }

  public mutating func remove(bundleId: String) {
    byBundleId.removeValue(forKey: bundleId)
  }

  /// Effective minimum size for `bundleId`: `max(manual, observed)` when
  /// automatic adaptation is enabled, otherwise manual only.
  public func minimumSize(
    for bundleId: String,
    layout: AppSettings.Layout,
  ) -> CGSize {
    let manual = layout.minimumSize(for: bundleId)
    guard layout.adaptToAppMinimumSizes, let observed = byBundleId[bundleId] else {
      return manual
    }
    return CGSize(
      width: max(manual.width, observed.width),
      height: max(manual.height, observed.height),
    )
  }

  /// Precomputed per-bundle map combining manual overrides and (when enabled)
  /// session-observed minimums for fast O(1) BSP/Borrow layout passes.
  public func effectiveMinimums(layout: AppSettings.Layout) -> [String: CGSize] {
    var map = layout.minimumSizeByBundleId()
    guard layout.adaptToAppMinimumSizes else { return map }
    for (bundleId, observed) in byBundleId {
      let manual = map[bundleId] ?? .zero
      let merged = CGSize(
        width: max(manual.width, observed.width),
        height: max(manual.height, observed.height),
      )
      if merged.width > 0 || merged.height > 0 {
        map[bundleId] = merged
      }
    }
    return map
  }

  public func minimumSizeLookup(
    layout: AppSettings.Layout
  ) -> @Sendable (WindowKey) -> CGSize {
    let map = effectiveMinimums(layout: layout)
    guard !map.isEmpty else { return { _ in .zero } }
    return { key in map[key.bundleId] ?? .zero }
  }

  // MARK: Private

  private static func nextAxisFloor(
    existing: CGFloat,
    entries: [FrameObservation],
    axis: KeyPath<CGRect, CGFloat>,
    tolerance: CGFloat,
  ) -> CGFloat {
    var observedFloor: CGFloat = 0
    var maxActual: CGFloat = 0

    for entry in entries {
      let targetSpan = entry.target[keyPath: axis]
      let actualSpan = entry.actual[keyPath: axis]
      let workAreaSpan = entry.workArea[keyPath: axis]
      guard targetSpan > 1, actualSpan > 1, workAreaSpan > 1 else { continue }
      maxActual = max(maxActual, actualSpan)

      let overshotTarget = actualSpan > targetSpan + tolerance
      let targetStrictlySmallerThanWorkArea = targetSpan < workAreaSpan - tolerance
      let actualStrictlySmallerThanWorkArea = actualSpan < workAreaSpan - tolerance
      if overshotTarget, targetStrictlySmallerThanWorkArea, actualStrictlySmallerThanWorkArea {
        observedFloor = max(observedFloor, actualSpan.rounded(.up))
      }
    }

    if observedFloor > 0 {
      if existing > 0, maxActual < existing - tolerance {
        // Every window of this app shrank strictly below the previous floor,
        // while still clamping at a lower floor.
        return observedFloor
      }
      return max(existing, observedFloor)
    }

    if existing > 0, maxActual > 0, maxActual < existing - tolerance {
      // Every observed window fit strictly below the previously recorded floor.
      return 0
    }

    return existing
  }

}
