// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import DequeModule
import Foundation

// MARK: - BSPLayoutConstraints

/// Shared layout constraint constants for minimum-size-aware BSP subdivision.
public enum BSPLayoutConstraints {
  /// Per-leaf axis floor reserved for unconstrained sibling subtrees only when
  /// another sibling along the same split axis carries a minimum size.
  public static let unconstrainedLeafFloor: CGFloat = 120
}

// MARK: - BSPNode

/// Pure value-typed Binary Space Partitioning tree.
///
/// Value-typed so the TCA reducer can own the tree without aliasing.
/// Shape:
///
///   * each **leaf** carries a stack of window ids (`windowList` =
///     in-place order, `windowOrder` = focus recency) plus the user's
///     intended insertion settings on this leaf (`insertDirection`,
///     `preferredChild`, `preferredSplit`) and a parent-zoom flag.
///   * each **branch** carries a split axis, a ratio, an optional child
///     override, and its two children.
///   * insertion picks the **shallowest** leaf (BFS) when no explicit
///     `insertionPoint` is set. No spiral/deepest-leaf fallback.
///   * removing a window collapses the surviving sibling into the
///     parent's slot.
///   * **parent-zoom** is per-leaf: the leaf renders at its parent
///     branch's full area, hiding its sibling but keeping the tree
///     intact. Only one window's parent-zoom is meaningful per
///     subtree.
///   * **fullscreen-zoom** is *not* part of the tree; the activation
///     reducer keeps a separate `Set<WindowKey>` per workspace and
///     trims those windows out of the tree before layout. Several
///     fullscreen-zoomed windows can coexist, each filling the work
///     area, and the rest of the tree lays out as if those windows
///     weren't present.
public indirect enum BSPNode<WindowID: Hashable & Sendable>: Hashable, Sendable {
  case leaf(BSPLeaf<WindowID>)
  case branch(BSPBranch<WindowID>)

  // The metadata enums live at the top level (below) — nesting them in
  // the generic made `BSPNode<String>.SplitAxis` and
  // `BSPNode<WindowKey>.SplitAxis` distinct types, forcing rawValue
  // bridges (with fake `?? .vertical` fallbacks) through `hydrate` and
  // `mapWindows`. The aliases keep the familiar qualified spelling.
  public typealias SplitAxis = BSPSplitAxis
  public typealias Side = BSPSide
  public typealias Child = BSPChild
  public typealias InsertDirection = BSPInsertDirection
}

// MARK: - BSPSplitAxis

/// Axis along which a branch divides its rectangle.
public enum BSPSplitAxis: String, Sendable, Hashable, Codable {
  /// Cut horizontally — children stack top/bottom.
  case horizontal
  /// Cut vertically — children sit side-by-side.
  case vertical
}

// MARK: - BSPSide

/// Which side of a branch a child sits on. Path component used by
/// the recursive update helpers.
public enum BSPSide: Sendable, Hashable { case left, right }

// MARK: - BSPChild

/// `first` = the existing window stays in the left/top slot and the
/// new window goes right/bottom. `second` reverses it.
public enum BSPChild: String, Sendable, Hashable, Codable {
  case first
  case second
}

// MARK: - BSPInsertDirection

/// Pre-set intent on a leaf: "the next window I insert should split
/// this leaf in this direction (or stack on top of it)". `.stack`
/// means: don't split, push the new window onto this leaf's stack.
public enum BSPInsertDirection: String, Sendable, Hashable, Codable {
  case north
  case east
  case south
  case west
  case stack
}

// MARK: - BSPLeaf

/// One BSP leaf — the value payload at the tree's terminals.
public struct BSPLeaf<WindowID: Hashable & Sendable>: Hashable, Sendable {

  // MARK: Lifecycle

  public init(
    windowList: [WindowID],
    windowOrder: [WindowID]? = nil,
    insertDirection: BSPNode<WindowID>.InsertDirection? = nil,
    preferredChild: BSPNode<WindowID>.Child? = nil,
    preferredSplit: BSPNode<WindowID>.SplitAxis? = nil,
    parentZoom: Bool = false,
    automaticStackGroups: [[WindowID]]? = nil,
  ) {
    self.windowList = windowList
    self.windowOrder = windowOrder ?? windowList
    self.insertDirection = insertDirection
    self.preferredChild = preferredChild
    self.preferredSplit = preferredSplit
    self.parentZoom = parentZoom
    self.automaticStackGroups = automaticStackGroups
  }

  // MARK: Public

  /// Geometric/visual order of the stack (windowList[0] is the bottom
  /// of the stack, .last is the most recently inserted). Length 1
  /// for the common, non-stacked case.
  public var windowList: [WindowID]
  /// Focus order — `windowOrder[0]` is the most recently focused.
  /// Used for swap/warp tiebreaks and stack navigation.
  public var windowOrder: [WindowID]
  /// Original tile memberships merged by automatic grouping, in layout order.
  /// Manually stacked windows remain together in their original membership.
  public var automaticStackGroups: [[WindowID]]?
  /// User-set insertion intent on this leaf. nil = no override.
  public var insertDirection: BSPNode<WindowID>.InsertDirection?
  /// Child-side override consumed on the next split of this leaf.
  public var preferredChild: BSPNode<WindowID>.Child?
  /// Split-axis override consumed on the next split of this leaf.
  public var preferredSplit: BSPNode<WindowID>.SplitAxis?
  /// When true, this leaf renders at its parent branch's full area
  /// (single-tile parent-zoom). Caller resets it when the sibling
  /// structure changes.
  public var parentZoom: Bool

  /// True when this leaf participates in a stack (more than one window
  /// occupies the same area).
  public var isStack: Bool {
    windowList.count > 1
  }

  /// Top-of-focus window — `windowOrder[0]` if present, else the first
  /// element of `windowList`.
  public var topWindow: WindowID? {
    windowOrder.first ?? windowList.first
  }

  public func contains(_ id: WindowID) -> Bool {
    windowList.contains(id)
  }

}

// MARK: - BSPBranch

/// One BSP branch — the internal node holding a split + two children.
public struct BSPBranch<WindowID: Hashable & Sendable>: Hashable, Sendable {

  // MARK: Lifecycle

  public init(
    split: BSPNode<WindowID>.SplitAxis,
    ratio: CGFloat,
    preferredChild: BSPNode<WindowID>.Child? = nil,
    left: BSPNode<WindowID>,
    right: BSPNode<WindowID>,
  ) {
    self.split = split
    self.ratio = ratio
    self.preferredChild = preferredChild
    self.left = left
    self.right = right
  }

  // MARK: Public

  public var split: BSPNode<WindowID>.SplitAxis
  public var ratio: CGFloat
  /// Child-side override consumed on the next split rooted at this
  /// branch. Rarely used — typically only set when warp/stack ops
  /// rewrite the parent.
  public var preferredChild: BSPNode<WindowID>.Child?
  public var left: BSPNode<WindowID>
  public var right: BSPNode<WindowID>

}

// MARK: - BSPLeaf + Codable

extension BSPLeaf: Codable where WindowID: Codable { }

// MARK: - BSPBranch + Codable

extension BSPBranch: Codable where WindowID: Codable { }

// MARK: - BSPNode + Codable

extension BSPNode: Codable where WindowID: Codable { }

extension BSPBranch {
  /// Copy with selected fields replaced. Every tree transform rebuilds a
  /// branch around one or two changed fields — spelling out all five at
  /// each site buried the actual change in boilerplate.
  func with(
    split: BSPSplitAxis? = nil,
    ratio: CGFloat? = nil,
    left: BSPNode<WindowID>? = nil,
    right: BSPNode<WindowID>? = nil,
  ) -> BSPBranch {
    BSPBranch(
      split: split ?? self.split,
      ratio: ratio ?? self.ratio,
      preferredChild: preferredChild,
      left: left ?? self.left,
      right: right ?? self.right,
    )
  }
}

// MARK: - Convenience constructors

extension BSPNode {
  /// Single-window leaf shorthand for tests / one-shot tree builds.
  public static func leaf(_ id: WindowID) -> BSPNode {
    .leaf(BSPLeaf(windowList: [id]))
  }
}

// MARK: - Hydrate (persistent → live)

extension BSPNode where WindowID == WindowKey {
  /// Rebuild a live tree from a persisted `SlotID` `template`, matching each
  /// slot against the live window that holds it — the Nth window of that app by
  /// `windowID` ascending (see `slotToKey`). Leaves whose slot has no matching
  /// live window collapse (sibling promotes), so a saved layout gracefully
  /// degrades when an app isn't running. Leaf metadata (insertDirection,
  /// preferredChild, preferredSplit, parentZoom) is preserved. Windows present
  /// in `keys` but absent from the template are NOT added here — the caller
  /// folds those in via the normal merge/insert path afterward.
  ///
  /// Unlike the old bundle-id template, matching is by `SlotID` (windowID rank),
  /// not a positional FIFO queue, so two windows of one app land in the exact
  /// slots the layout recorded rather than in Accessibility-enumeration order.
  public static func hydrate(
    template: BSPNode<SlotID>,
    keys: [WindowKey],
  ) -> BSPNode<WindowKey>? {
    hydrate(template: template, keyForSlot: slotToKey(keys))
  }

  /// Hydrate with retained slot bindings so surviving windows do not change
  /// occurrence when another window closes during restoration.
  public static func hydrate(
    template: BSPNode<SlotID>,
    keyForSlot: [SlotID: WindowKey],
  ) -> BSPNode<WindowKey>? {
    func build(_ node: BSPNode<SlotID>) -> BSPNode<WindowKey>? {
      switch node {
      case .leaf(let slotLeaf):
        var hydratedList = [WindowKey]()
        for slot in slotLeaf.windowList {
          guard let key = keyForSlot[slot] else { continue }
          hydratedList.append(key)
        }
        guard !hydratedList.isEmpty else { return nil }
        var hydratedOrder = [WindowKey]()
        for slot in slotLeaf.windowOrder {
          if let key = keyForSlot[slot], !hydratedOrder.contains(key) {
            hydratedOrder.append(key)
          }
        }
        for key in hydratedList where !hydratedOrder.contains(key) {
          hydratedOrder.append(key)
        }
        let leaf = BSPLeaf<WindowKey>(
          windowList: hydratedList,
          windowOrder: hydratedOrder,
          insertDirection: slotLeaf.insertDirection,
          preferredChild: slotLeaf.preferredChild,
          preferredSplit: slotLeaf.preferredSplit,
          parentZoom: slotLeaf.parentZoom,
          automaticStackGroups: Self.nontrivialStackGroups(
            slotLeaf.automaticStackGroups?.map { $0.compactMap { keyForSlot[$0] } }
          ),
        )
        return .leaf(leaf)

      case .branch(let slotBranch):
        let l = build(slotBranch.left)
        let r = build(slotBranch.right)
        switch (l, r) {
        case (nil, nil): return nil
        case (let l?, nil): return l
        case (nil, let r?): return r
        case (let l?, let r?):
          return .branch(BSPBranch(
            split: slotBranch.split,
            ratio: slotBranch.ratio,
            preferredChild: slotBranch.preferredChild,
            left: l,
            right: r,
          ))
        }
      }
    }
    return build(template)
  }
}

extension BSPNode {
  /// Rebuild the tree with each leaf's window ids transformed by `f`,
  /// preserving every leaf-stack, split axis, ratio, and leaf metadata.
  /// Used to convert a live `BSPNode<WindowKey>` into a serializable
  /// `BSPNode<String>` for persistent layout snapshots.
  public func mapWindows<T: Hashable & Sendable>(
    _ f: (WindowID) -> T
  ) -> BSPNode<T> {
    switch self {
    case .leaf(let leaf):
      .leaf(BSPLeaf<T>(
        windowList: leaf.windowList.map(f),
        windowOrder: leaf.windowOrder.map(f),
        insertDirection: leaf.insertDirection,
        preferredChild: leaf.preferredChild,
        preferredSplit: leaf.preferredSplit,
        parentZoom: leaf.parentZoom,
        automaticStackGroups: leaf.automaticStackGroups?.map { $0.map(f) },
      ))

    case .branch(let branch):
      .branch(BSPBranch<T>(
        split: branch.split,
        ratio: branch.ratio,
        preferredChild: branch.preferredChild,
        left: branch.left.mapWindows(f),
        right: branch.right.mapWindows(f),
      ))
    }
  }
}

// MARK: - Inspection

extension BSPNode {

  // MARK: Public

  /// All window ids in tree order. Stacks expand by `windowList` order.
  public var windows: [WindowID] {
    var out = [WindowID]()
    appendWindows(into: &out)
    return out
  }

  /// Number of tiles in the tree. Each stack counts as one tile.
  public var leafCount: Int {
    switch self {
    case .leaf: 1
    case .branch(let b): b.left.leafCount + b.right.leafCount
    }
  }

  /// Path of left/right turns from the root to the leaf containing
  /// `window`, or `nil` if it isn't in the tree.
  public func pathTo(window: WindowID) -> [Side]? {
    var path = [Side]()
    func visit(_ node: BSPNode) -> Bool {
      switch node {
      case .leaf(let leaf): return leaf.contains(window)
      case .branch(let branch):
        path.append(.left)
        if visit(branch.left) {
          return true
        }
        path[path.count - 1] = .right
        if visit(branch.right) {
          return true
        }
        path.removeLast()
        return false
      }
    }
    return visit(self) ? path : nil
  }

  /// Subtree at the given path. Returns `self` if the path runs past
  /// a leaf.
  public func subtree(at path: [Side]) -> BSPNode {
    var current = self
    for side in path {
      guard case .branch(let b) = current else { return current }
      current = side == .left ? b.left : b.right
    }
    return current
  }

  /// Rect of the subtree at `path` after subdividing `workArea` along
  /// the same splits that `frames(in:gap:minimumSize:overflowPriority:)` walks.
  /// Used by the resize sync to translate an AX frame back into a parent split's ratio.
  public func rect(
    at path: [Side],
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize = { _ in .zero },
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> CGRect {
    walk(path, in: workArea, gap: gap, minimumSize: minimumSize, overflowPriority: overflowPriority) { _, _, _ in }
  }

  /// Minimum bounding size required by this subtree along both axes after
  /// accounting for inner gaps and configured per-window minimums.
  /// Returns `.zero` along any axis where no window in the subtree has a minimum.
  public func minimumSize(
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
  ) -> CGSize {
    measuredMinimumSizes(
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: { _ in 0 },
    ).measure.minSize
  }

  // MARK: Private

  private func walk(
    _ path: [Side],
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
    overflowPriority: (WindowID) -> UInt64,
    visitAncestor: (Int, SplitAxis, CGRect) -> Void,
  ) -> CGRect {
    let measured = measuredMinimumSizes(
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
    var rect = workArea
    var node = self
    var measureNode = measured
    for (depth, side) in path.enumerated() {
      guard
        case .branch(let b) = node,
        case .branch(_, let leftMeasure, let rightMeasure) = measureNode
      else { return rect }
      visitAncestor(depth, b.split, rect)
      let (l, r) = Self.subdivideBranch(
        b,
        in: rect,
        gap: gap,
        leftMeasure: leftMeasure,
        rightMeasure: rightMeasure,
      )
      rect = side == .left ? l : r
      node = side == .left ? b.left : b.right
      measureNode = side == .left ? leftMeasure : rightMeasure
    }
    return rect
  }

  /// Append tree-order window ids into a shared buffer — avoids the
  /// per-branch `left.windows + right.windows` concatenation that
  /// reallocated a fresh array at every node on a full walk.
  private func appendWindows(into out: inout [WindowID]) {
    switch self {
    case .leaf(let leaf): out.append(contentsOf: leaf.windowList)
    case .branch(let b):
      b.left.appendWindows(into: &out)
      b.right.appendWindows(into: &out)
    }
  }

}

// MARK: - Build

extension BSPNode {
  /// Build a tree from a sequence of windows in order. Uses the same
  /// insertion policy as live edits so the tree shape stays
  /// deterministic across runs.
  public static func build(
    _ windows: [WindowID],
    in rect: CGRect,
    defaultRatio: CGFloat = 0.5,
  ) -> BSPNode? {
    guard let first = windows.first else { return nil }
    // Shallowest-first insertion splits branches in breadth-first order.
    // At branch i the left leaf keeps its occupant and the right starts
    // with windows[i]. Construct each branch once, including a partial row.
    func buildBranch(_ index: Int, occupant: WindowID, area: CGRect) -> BSPNode {
      guard index < windows.count else { return .leaf(occupant) }
      let split: SplitAxis = area.width >= area.height ? .vertical : .horizontal
      let (left, right) = split.subdivide(area, ratio: defaultRatio, gap: 0)
      return .branch(BSPBranch(
        split: split,
        ratio: defaultRatio,
        left: buildBranch(index * 2, occupant: occupant, area: left),
        right: buildBranch(index * 2 + 1, occupant: windows[index], area: right),
      ))
    }
    return buildBranch(1, occupant: first, area: rect)
  }
}

// MARK: - Insertion

extension BSPNode {
  /// Insert `window` into the tree. Selection rule:
  ///
  ///   1. an explicit `near` window — if it resolves to a leaf, that
  ///      leaf is the target (the sticky workspace insertion point).
  ///   2. otherwise the shallowest leaf (BFS).
  ///
  /// If the target leaf carries `insertDirection == .stack`, the new
  /// window joins that leaf's stack instead of splitting. Otherwise the
  /// leaf is split: axis chosen from `preferredSplit ?? viewSplitType
  /// ?? aspect`, and child placement from `preferredChild ??
  /// globalPlacement`.
  public func inserting(
    _ window: WindowID,
    near anchor: WindowID? = nil,
    in rect: CGRect,
    defaultRatio: CGFloat = 0.5,
    viewSplitType: SplitAxis? = nil,
    globalPlacement: Child = .second,
  ) -> BSPNode {
    let target = insertionTarget(near: anchor, in: rect)
    return replacing(path: target.path) { node in
      guard case .leaf(var leaf) = node else { return node }
      if leaf.insertDirection == .stack {
        leaf.windowList.append(window)
        leaf.windowOrder.insert(window, at: 0)
        if let index = leaf.automaticStackGroups?.firstIndex(where: { group in
          anchor.map(group.contains) ?? false
        }) {
          leaf.automaticStackGroups?[index].append(window)
        } else {
          leaf.automaticStackGroups?[0].append(window)
        }
        leaf.insertDirection = nil
        leaf.preferredChild = nil
        leaf.preferredSplit = nil
        return .leaf(leaf)
      }
      let axis: SplitAxis = {
        if let s = leaf.preferredSplit {
          return s
        }
        if let s = viewSplitType {
          return s
        }
        return target.rect.width >= target.rect.height ? .vertical : .horizontal
      }()
      let placement: Child = leaf.preferredChild ?? globalPlacement
      // `placement = .first` → new window on the left/top, existing
      // leaf on the right/bottom.
      var oldLeaf = leaf
      oldLeaf.insertDirection = nil
      oldLeaf.preferredChild = nil
      oldLeaf.preferredSplit = nil
      // Parent-zoom is *per-leaf*; on a split it stays with the old
      // leaf only — the new leaf starts un-zoomed.
      let newLeaf = BSPLeaf<WindowID>(windowList: [window])
      let (l, r): (BSPNode, BSPNode) = placement == .first
        ? (.leaf(newLeaf), .leaf(oldLeaf))
        : (.leaf(oldLeaf), .leaf(newLeaf))
      return .branch(BSPBranch(
        split: axis,
        ratio: defaultRatio,
        preferredChild: nil,
        left: l,
        right: r,
      ))
    }
  }
}

// MARK: - Removal

extension BSPNode {
  /// Remove `window`. If it was part of a stacked leaf, only that entry
  /// is dropped (leaf survives). If it was the sole occupant of a leaf,
  /// the leaf collapses and its sibling promotes into the parent's slot.
  /// Returns nil only when removing the very last window in the tree.
  public func removing(_ window: WindowID) -> BSPNode? {
    switch self {
    case .leaf(var leaf):
      guard leaf.contains(window) else { return self }
      leaf.windowList.removeAll { $0 == window }
      leaf.windowOrder.removeAll { $0 == window }
      leaf.automaticStackGroups = Self.nontrivialStackGroups(
        leaf.automaticStackGroups?.map { $0.filter { $0 != window } }
      )
      return leaf.windowList.isEmpty ? nil : .leaf(leaf)

    case .branch(let b):
      let newLeft = b.left.removing(window)
      let newRight = b.right.removing(window)
      switch (newLeft, newRight) {
      case (nil, let r?): return r
      case (let l?, nil): return l
      case (let l?, let r?):
        return .branch(b.with(left: l, right: r))
      case (nil, nil):
        return nil
      }
    }
  }

  /// Remove a set of windows in one tree walk.
  ///
  /// Repeatedly calling `removing(_:)` is quadratic when many windows are
  /// fullscreen-zoomed. Filtering each leaf once preserves the same sibling-
  /// promotion semantics while keeping frame computation linear in tree size.
  public func removingAll(_ windows: Set<WindowID>) -> BSPNode? {
    guard !windows.isEmpty else { return self }
    switch self {
    case .leaf(var leaf):
      leaf.windowList.removeAll(where: windows.contains)
      leaf.windowOrder.removeAll(where: windows.contains)
      leaf.automaticStackGroups = Self.nontrivialStackGroups(
        leaf.automaticStackGroups?.map { $0.filter { !windows.contains($0) } }
      )
      return leaf.windowList.isEmpty ? nil : .leaf(leaf)

    case .branch(let branch):
      let newLeft = branch.left.removingAll(windows)
      let newRight = branch.right.removingAll(windows)
      switch (newLeft, newRight) {
      case (nil, let right?):
        return right
      case (let left?, nil):
        return left
      case (let left?, let right?):
        return .branch(branch.with(left: left, right: right))
      case (nil, nil):
        return nil
      }
    }
  }
}

// MARK: - Swap / warp / split toggle

extension BSPNode {
  /// Swap positions of two windows. If they live in the same leaf,
  /// only their stack indices change. Otherwise the leaf payloads are
  /// exchanged wholesale (stacks travel together).
  public func swapping(_ a: WindowID, _ b: WindowID) -> BSPNode {
    guard a != b else { return self }
    switch self {
    case .leaf(var leaf):
      guard leaf.contains(a) || leaf.contains(b) else { return self }
      func swap(in xs: inout [WindowID]) {
        guard let ia = xs.firstIndex(of: a), let ib = xs.firstIndex(of: b) else { return }
        xs.swapAt(ia, ib)
      }
      swap(in: &leaf.windowList)
      swap(in: &leaf.windowOrder)
      return .leaf(leaf)

    case .branch(let br):
      // Find a's and b's enclosing leaves.
      guard let pa = pathTo(window: a), let pb = pathTo(window: b) else { return self }
      if pa == pb {
        return replacing(path: pa) { $0.swapping(a, b) }
      }
      // Different leaves: exchange their windowList + windowOrder
      // wholesale. Stacks travel together.
      guard
        case .leaf(let leafA) = subtree(at: pa),
        case .leaf(let leafB) = subtree(at: pb)
      else { return self }
      var newA = leafA
      newA.windowList = leafB.windowList
      newA.windowOrder = leafB.windowOrder
      newA.automaticStackGroups = leafB.automaticStackGroups
      var newB = leafB
      newB.windowList = leafA.windowList
      newB.windowOrder = leafA.windowOrder
      newB.automaticStackGroups = leafA.automaticStackGroups
      // Parent-zoom is locality-specific (it refers to the *position*
      // in the tree, not the window itself) — clear on the moved leaves
      // so a swap doesn't accidentally fullscreen the destination tile.
      newA.parentZoom = false
      newB.parentZoom = false
      _ = br
      let withA = replacing(path: pa) { _ in .leaf(newA) }
      return withA.replacing(path: pb) { _ in .leaf(newB) }
    }
  }

  /// Reorient `window`'s parent split so the window moves in
  /// `direction` (no neighbor existed to swap with). Two side-by-side
  /// windows + warp-down become stacked with the moved window on the
  /// bottom. No-op if `window` is the root leaf.
  public func warping(_ window: WindowID, direction: BSPDirection) -> BSPNode {
    guard let path = pathTo(window: window), let side = path.last else { return self }
    let parentPath = Array(path.dropLast())
    let desiredAxis: SplitAxis =
      (direction == .east || direction == .west) ? .vertical : .horizontal
    let desiredSide: Side = (direction == .west || direction == .north) ? .left : .right
    return replacing(path: parentPath) { node in
      guard case .branch(let b) = node else { return node }
      let windowChild = side == .left ? b.left : b.right
      let siblingChild = side == .left ? b.right : b.left
      let newLeft = desiredSide == .left ? windowChild : siblingChild
      let newRight = desiredSide == .left ? siblingChild : windowChild
      let newRatio = (desiredSide == side) ? b.ratio : 1 - b.ratio
      return .branch(b.with(split: desiredAxis, ratio: newRatio, left: newLeft, right: newRight))
    }
  }

  /// Apply Tatami's directional swap contract: exchange with a geometric
  /// neighbour when one exists; at an outer edge, rotate/reorder the focused
  /// window's parent split toward the requested direction instead. The live
  /// reducer and safe previews share this entry point so edge warps cannot
  /// drift into a preview-only swap rule.
  public func applyingDirectionalSwap(
    window: WindowID,
    direction: BSPDirection,
    in workArea: CGRect,
    gap: CGFloat,
    focusOrder: [WindowID] = [],
    minimumSize: (WindowID) -> CGSize = { _ in .zero },
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> BSPNode {
    if
      let target = directionalNeighbor(
        of: window,
        direction: direction,
        in: workArea,
        gap: gap,
        focusOrder: focusOrder,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )
    {
      return swapping(window, target)
    }
    return warping(window, direction: direction)
  }

  /// Flip the nearest split that still separates visible tiles. Fullscreen
  /// windows retain their saved positions but do not create visible splits.
  public func togglingSplit(at window: WindowID, excluding excluded: Set<WindowID> = []) -> BSPNode {
    guard !excluded.contains(window), let path = pathTo(window: window) else { return self }
    for depth in path.indices.reversed() {
      let parentPath = Array(path.prefix(depth))
      guard case .branch(let branch) = subtree(at: parentPath) else { continue }
      let sibling = path[depth] == .left ? branch.right : branch.left
      guard sibling.windows.contains(where: { !excluded.contains($0) }) else { continue }
      return togglingSplit(atBranchPath: parentPath)
    }
    return self
  }
}

// MARK: - Resize / fence

extension BSPNode {
  /// Grow or shrink the focused tile at its parent split, following the
  /// layout's orientation rather than assuming a left/right arrangement.
  public func resizing(window: WindowID, delta: CGFloat) -> BSPNode {
    guard
      let path = pathTo(window: window),
      !path.isEmpty,
      case .branch(let parent) = subtree(at: Array(path.dropLast()))
    else { return self }
    return resizing(window: window, axis: parent.split, delta: delta)
  }

  /// Adjust the ratio at the nearest ancestor of `window` whose split
  /// axis matches `axis`. Positive `delta` always means "grow the
  /// focused window": the sign is flipped when the focused leaf sits on
  /// the right/bottom side of the ancestor split. Result clamped to
  /// `[0.1, 0.9]`.
  public func resizing(
    window: WindowID,
    axis: SplitAxis,
    delta: CGFloat,
  ) -> BSPNode {
    guard let path = pathTo(window: window) else { return self }
    guard let ancestorPath = nearestAncestor(matching: axis, on: path) else { return self }
    let sideIntoAncestor = path[ancestorPath.count]
    let signedDelta = sideIntoAncestor == .left ? delta : -delta
    return replacing(path: ancestorPath) { node in
      guard case .branch(let b) = node else { return node }
      let newRatio = max(0.1, min(0.9, b.ratio + signedDelta))
      return .branch(b.with(ratio: newRatio))
    }
  }

  /// Grow or shrink the focused window along the axis implied by a compass
  /// direction. Positive deltas always grow the focused side; negative deltas
  /// shrink it, regardless of which child owns the window.
  public func resizing(
    window: WindowID,
    direction: BSPDirection,
    delta: CGFloat,
  ) -> BSPNode {
    let axis: SplitAxis =
      (direction == .east || direction == .west) ? .vertical : .horizontal
    return resizing(window: window, axis: axis, delta: delta)
  }

  /// Grow or shrink the focused tile at its parent split, starting from the
  /// effective clamped ratio in `workArea` when minimum-size constraints shift
  /// the visible divider away from the stored ratio.
  public func resizing(
    window: WindowID,
    delta: CGFloat,
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> BSPNode {
    guard
      let path = pathTo(window: window),
      !path.isEmpty,
      case .branch(let parent) = subtree(at: Array(path.dropLast()))
    else { return self }
    return resizing(
      window: window,
      axis: parent.split,
      delta: delta,
      in: workArea,
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
  }

  /// Adjust the ratio at the nearest ancestor of `window` matching `axis`,
  /// starting from the effective divider ratio when minimum-size constraints
  /// clamp the rendered split (avoiding a dead-zone on the first keypresses).
  public func resizing(
    window: WindowID,
    axis: SplitAxis,
    delta: CGFloat,
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> BSPNode {
    guard let path = pathTo(window: window) else { return self }
    guard let ancestorPath = nearestAncestor(matching: axis, on: path) else { return self }
    let sideIntoAncestor = path[ancestorPath.count]
    let signedDelta = sideIntoAncestor == .left ? delta : -delta
    let baseRatio = effectiveRatio(
      at: ancestorPath,
      in: workArea,
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
    return replacing(path: ancestorPath) { node in
      guard case .branch(let b) = node else { return node }
      let startRatio = baseRatio ?? b.ratio
      let newRatio = max(0.1, min(0.9, startRatio + signedDelta))
      return .branch(b.with(ratio: newRatio))
    }
  }

  /// Grow or shrink the focused window along `direction`, starting from the
  /// effective ratio in `workArea` when minimum-size constraints clamp the split.
  public func resizing(
    window: WindowID,
    direction: BSPDirection,
    delta: CGFloat,
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> BSPNode {
    let axis: SplitAxis =
      (direction == .east || direction == .west) ? .vertical : .horizontal
    return resizing(
      window: window,
      axis: axis,
      delta: delta,
      in: workArea,
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
  }

  /// Update the split ratio at `path`. Clamps to `[0.1, 0.9]`. No-op if
  /// the path lands on a leaf.
  public func updatingRatio(at path: [Side], ratio: CGFloat) -> BSPNode {
    replacing(path: path) { node in
      guard case .branch(let b) = node else { return node }
      return .branch(b.with(ratio: max(0.1, min(0.9, ratio))))
    }
  }

  /// Path to the nearest ancestor of `window` whose split axis matches
  /// `direction`'s axis and which actually extends past `window` in
  /// that direction. Returns nil when no such ancestor exists (the
  /// window is already at the workspace edge). Used by resize so we
  /// nudge the right join rather than the immediate parent.
  public func fence(
    of window: WindowID,
    direction: BSPDirection,
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize = { _ in .zero },
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> [Side]? {
    guard let path = pathTo(window: window) else { return nil }
    let targetAxis: SplitAxis = (direction == .east || direction == .west) ? .vertical : .horizontal
    var ancestors = [(depth: Int, rect: CGRect)]()
    let windowRect = walk(
      path,
      in: workArea,
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    ) { depth, split, rect in
      if split == targetAxis {
        ancestors.append((depth, rect))
      }
    }
    for ancestor in ancestors.reversed() {
      let extendsPast: Bool =
        switch direction {
        case .north: ancestor.rect.minY < windowRect.minY
        case .south: ancestor.rect.maxY > windowRect.maxY
        case .west: ancestor.rect.minX < windowRect.minX
        case .east: ancestor.rect.maxX > windowRect.maxX
        }
      if extendsPast {
        return Array(path.prefix(ancestor.depth))
      }
    }
    return nil
  }
}

// MARK: - Balance / rotate / mirror

extension BSPNode {
  /// Rebuild into a master-and-remainder BSP: the first leaf occupies half of
  /// the current region, then each following leaf takes half of the remaining
  /// region. Existing leaf payload and stack metadata stay intact.
  public func bspBalanced(
    in rect: CGRect,
    gap: CGFloat = 0,
    splitAxis: SplitAxis? = nil,
  ) -> BSPNode {
    var leaves = [BSPLeaf<WindowID>]()
    func appendLeaves(_ node: BSPNode) {
      switch node {
      case .leaf(let leaf):
        leaves.append(leaf)
      case .branch(let branch):
        appendLeaves(branch.left)
        appendLeaves(branch.right)
      }
    }
    appendLeaves(self)

    func build(_ index: Int, in remainingRect: CGRect) -> BSPNode {
      guard index < leaves.count - 1 else {
        return .leaf(leaves[index])
      }
      let axis = splitAxis
        ?? (remainingRect.width >= remainingRect.height ? .vertical : .horizontal)
      let (_, nextRect) = axis.subdivide(remainingRect, ratio: 0.5, gap: gap)
      return .branch(BSPBranch(
        split: axis,
        ratio: 0.5,
        left: .leaf(leaves[index]),
        right: build(index + 1, in: nextRect),
      ))
    }
    return build(0, in: rect)
  }

  /// Each divider creates one more share on its own axis. Two rows in a
  /// column still occupy just one column. A stack counts as one tile.
  /// Temporarily hidden leaves keep their place and their private ratios.
  public func balanced(
    axis: AutoBalanceMode = .both,
    excluding hidden: Set<WindowID> = [],
    in area: CGRect? = nil,
    gap: CGFloat = 0,
  ) -> BSPNode {
    guard axis != .none else { return self }

    // Measure bottom-up. Keep one pair per branch in traversal order so
    // laying out the result never has to recount a subtree or copy paths.
    var shares = [(first: Int, second: Int)]()
    func measure(_ node: BSPNode) -> (columns: Int, rows: Int) {
      switch node {
      case .leaf(let tile):
        return !hidden.isEmpty && tile.windowList.allSatisfy(hidden.contains) ? (0, 0) : (1, 1)
      case .branch(let branch):
        let index = shares.count
        shares.append((0, 0))
        let left = measure(branch.left)
        let right = measure(branch.right)
        let vertical = branch.split == .vertical
        shares[index] = vertical ? (left.columns, right.columns) : (left.rows, right.rows)
        if left.columns == 0 {
          return right
        }
        if right.columns == 0 {
          return left
        }
        return (
          left.columns + right.columns - (vertical ? 0 : 1),
          left.rows + right.rows - (vertical ? 1 : 0),
        )
      }
    }
    _ = measure(self)

    var index = 0
    func apply(_ node: BSPNode, in rect: CGRect?) -> BSPNode {
      guard case .branch(let branch) = node else { return node }
      let (first, second) = shares[index]
      index += 1
      let visible = first > 0 && second > 0
      let vertical = branch.split == .vertical
      var ratio = branch.ratio
      if visible, axis == .both || axis == (vertical ? .vertical : .horizontal) {
        let count = CGFloat(first + second)
        ratio = CGFloat(first) / count
        // A child with N columns also needs room for N-1 inner gaps.
        // Without this, three adjacent columns have different pixel widths.
        if first != second, let rect {
          let span = vertical ? rect.width : rect.height
          let available = span - gap * (count - 1)
          if available > 0 {
            ratio = (ratio * available + CGFloat(first - 1) * gap) / (span - gap)
          }
        }
      }
      let children = visible ? rect.map { branch.split.subdivide($0, ratio: ratio, gap: gap) } : nil
      let left = apply(branch.left, in: children?.0 ?? rect)
      let right = apply(branch.right, in: children?.1 ?? rect)
      return .branch(branch.with(ratio: ratio, left: left, right: right))
    }
    return apply(self, in: gap > 0 ? area : nil)
  }

  /// Rotate the entire tree clockwise by 90 / 180 / 270 degrees.
  public func rotated(by degrees: Int) -> BSPNode {
    let d = ((degrees % 360) + 360) % 360
    switch self {
    case .leaf:
      return self
    case .branch(let b):
      let shouldSwap =
        (d == 90 && b.split == .vertical)
          || (d == 270 && b.split == .horizontal)
          || d == 180
      let newLeft = shouldSwap ? b.right : b.left
      let newRight = shouldSwap ? b.left : b.right
      let newRatio = shouldSwap ? 1 - b.ratio : b.ratio
      let newSplit: SplitAxis = d == 180
        ? b.split
        : (b.split == .horizontal ? .vertical : .horizontal)
      return .branch(b.with(
        split: newSplit,
        ratio: newRatio,
        left: newLeft.rotated(by: d),
        right: newRight.rotated(by: d),
      ))
    }
  }

  /// Mirror the tree along `axis`. Splits matching `axis` swap children
  /// and invert their ratio; splits on the orthogonal axis are
  /// unchanged.
  public func mirrored(axis: SplitAxis) -> BSPNode {
    switch self {
    case .leaf:
      self
    case .branch(let b):
      if b.split == axis {
        .branch(b.with(
          ratio: 1 - b.ratio,
          left: b.right.mirrored(axis: axis),
          right: b.left.mirrored(axis: axis),
        ))
      } else {
        .branch(b.with(
          left: b.left.mirrored(axis: axis),
          right: b.right.mirrored(axis: axis),
        ))
      }
    }
  }
}

// MARK: - Frames

extension BSPNode {

  // MARK: Public

  /// Resolve every window's frame given the work-area rect, inner gap, and
  /// optional per-window minimum sizes. Parent-zoom leaves render at their
  /// parent branch's rect (filling the sibling slot as well). Stack leaves
  /// emit the same rect for every stacked window.
  public func frames(
    in rect: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize = { _ in .zero },
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> [WindowID: CGRect] {
    var out = [WindowID: CGRect]()
    let measured = measuredMinimumSizes(
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
    layout(into: &out, rect: rect, parentRect: rect, gap: gap, measured: measured)
    return out
  }

  /// Tatami's fullscreen zoom leaves the saved split tree intact. Unzoomed
  /// windows tile in the reduced tree behind windows that fill the work area.
  public func presentationFrames(
    in area: CGRect,
    gap: CGFloat,
    fullscreenZoomed: Set<WindowID>,
    minimumSize: (WindowID) -> CGSize = { _ in .zero },
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> [WindowID: CGRect] {
    let zoomed = fullscreenZoomed.intersection(windows)
    guard !zoomed.isEmpty else {
      return frames(
        in: area,
        gap: gap,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )
    }
    var result = removingAll(zoomed)?.frames(
      in: area,
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    ) ?? [:]
    for window in zoomed { result[window] = area }
    return result
  }

  // MARK: Private

  private func layout(
    into out: inout [WindowID: CGRect],
    rect: CGRect,
    parentRect: CGRect,
    gap: CGFloat,
    measured: MeasuredMinimumNode,
  ) {
    switch (self, measured) {
    case (.leaf(let leaf), _):
      let area = leaf.parentZoom ? parentRect : rect
      for id in leaf.windowList {
        out[id] = area.integral
      }

    case (.branch(let b), .branch(_, let leftMeasure, let rightMeasure)):
      let (lRect, rRect) = Self.subdivideBranch(
        b,
        in: rect,
        gap: gap,
        leftMeasure: leftMeasure,
        rightMeasure: rightMeasure,
      )
      b.left.layout(into: &out, rect: lRect, parentRect: rect, gap: gap, measured: leftMeasure)
      b.right.layout(into: &out, rect: rRect, parentRect: rect, gap: gap, measured: rightMeasure)

    case (.branch(let b), .leaf):
      let (lRect, rRect) = b.split.subdivide(rect, ratio: b.ratio, gap: gap)
      b.left.layout(into: &out, rect: lRect, parentRect: rect, gap: gap, measured: measured)
      b.right.layout(into: &out, rect: rRect, parentRect: rect, gap: gap, measured: measured)
    }
  }

}

// MARK: - Leaf metadata mutation

extension BSPNode {
  /// Set `direction` on the leaf containing `window`. Pass nil to clear.
  /// Also derives `preferredChild` + `preferredSplit` from the direction:
  ///   * north → horizontal split, child .first
  ///   * south → horizontal split, child .second
  ///   * east  → vertical split,   child .second
  ///   * west  → vertical split,   child .first
  ///   * stack → no axis/child preference
  public func settingInsertDirection(
    at window: WindowID,
    direction: InsertDirection?,
  ) -> BSPNode {
    guard let path = pathTo(window: window) else { return self }
    return replacing(path: path) { node in
      guard case .leaf(var leaf) = node else { return node }
      leaf.insertDirection = direction
      switch direction {
      case .north:
        leaf.preferredSplit = .horizontal
        leaf.preferredChild = .first

      case .south:
        leaf.preferredSplit = .horizontal
        leaf.preferredChild = .second

      case .east:
        leaf.preferredSplit = .vertical
        leaf.preferredChild = .second

      case .west:
        leaf.preferredSplit = .vertical
        leaf.preferredChild = .first

      case .stack,
           .none:
        leaf.preferredSplit = nil
        leaf.preferredChild = nil
      }
      return .leaf(leaf)
    }
  }

  /// Toggle parent-zoom on the leaf containing `window`. Clears the
  /// flag on every other leaf so at most one node is parent-zoomed at
  /// a time.
  public func togglingParentZoom(at window: WindowID) -> BSPNode {
    guard let path = pathTo(window: window) else { return self }
    let cleared = clearingParentZoom(except: path)
    guard case .leaf(let leaf) = cleared.subtree(at: path) else { return cleared }
    return cleared.replacing(path: path) { _ in
      var l = leaf
      l.parentZoom.toggle()
      return .leaf(l)
    }
  }

  /// Clear `parentZoom` on every leaf except the one at `keepPath`.
  public func clearingParentZoom(except keepPath: [Side]) -> BSPNode {
    /// Single bottom-up rebuild clearing every leaf but `keepPath`, instead
    /// of one full root→leaf `replacing(path:)` rebuild per leaf (which made
    /// this O(leaves²) tree reconstructions).
    func walk(_ node: BSPNode, _ path: [Side]) -> BSPNode {
      switch node {
      case .leaf(var leaf):
        if path != keepPath {
          leaf.parentZoom = false
        }
        return .leaf(leaf)

      case .branch(var b):
        b.left = walk(b.left, path + [.left])
        b.right = walk(b.right, path + [.right])
        return .branch(b)
      }
    }
    return walk(self, [])
  }
}

// MARK: - BSPDirection

/// Compass directions for geometric neighbor lookups (swap/focus/
/// resize/warp). North = up, South = down in AX top-origin
/// coordinates.
public enum BSPDirection: String, Sendable, Hashable, Codable {
  case west
  case east
  case north
  case south
}

// MARK: - Directional neighbor

extension BSPNode {

  // MARK: Public

  /// Closest leaf adjacent to `key` in `direction`. Score every other
  /// leaf by axis-aligned distance, tiebreak by recency in the focus
  /// order (front-to-back), reject candidates that don't actually lie
  /// in `direction`.
  public func directionalNeighbor(
    of key: WindowID,
    direction: BSPDirection,
    in workArea: CGRect,
    gap: CGFloat,
    focusOrder: [WindowID] = [],
    minimumSize: (WindowID) -> CGSize = { _ in .zero },
    overflowPriority: (WindowID) -> UInt64 = { _ in 0 },
  ) -> WindowID? {
    let frames = frames(
      in: workArea,
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
    guard let mine = frames[key] else { return nil }
    // Precompute the focus-order rank (first index per id) once so the
    // recency tiebreak is an O(1) lookup, not a fresh O(n) `firstIndex`
    // scan per candidate (was O(candidates × focusOrder)).
    var rankByID = [WindowID: Int]()
    for (i, id) in focusOrder.enumerated() where rankByID[id] == nil { rankByID[id] = i }
    var best: (id: WindowID, distance: CGFloat, rank: Int)?
    for (other, rect) in frames where other != key {
      guard inDirection(from: mine, to: rect, direction: direction) else { continue }
      let dist = distance(from: mine, to: rect, direction: direction)
      let rank = rankByID[other] ?? Int.max
      if let b = best {
        if dist < b.distance || (dist == b.distance && rank < b.rank) {
          best = (other, dist, rank)
        }
      } else {
        best = (other, dist, rank)
      }
    }
    return best?.id
  }

  // MARK: Private

  /// Does `to` actually extend past `from` along `direction`?
  private func inDirection(from a: CGRect, to b: CGRect, direction: BSPDirection) -> Bool {
    switch direction {
    case .north:
      guard b.maxY <= a.minY + 0.5 else { return false }
      return overlaps1D(a.minX, a.maxX, b.minX, b.maxX)

    case .south:
      guard b.minY >= a.maxY - 0.5 else { return false }
      return overlaps1D(a.minX, a.maxX, b.minX, b.maxX)

    case .west:
      guard b.maxX <= a.minX + 0.5 else { return false }
      return overlaps1D(a.minY, a.maxY, b.minY, b.maxY)

    case .east:
      guard b.minX >= a.maxX - 0.5 else { return false }
      return overlaps1D(a.minY, a.maxY, b.minY, b.maxY)
    }
  }

  private func overlaps1D(_ a0: CGFloat, _ a1: CGFloat, _ b0: CGFloat, _ b1: CGFloat) -> Bool {
    !(b1 <= a0 || b0 >= a1)
  }

  private func distance(from a: CGRect, to b: CGRect, direction: BSPDirection) -> CGFloat {
    switch direction {
    case .north: a.minY - b.maxY
    case .south: b.minY - a.maxY
    case .west: a.minX - b.maxX
    case .east: b.minX - a.maxX
    }
  }

}

// MARK: - Private helpers

extension BSPNode {

  // MARK: Internal

  /// Rebuild the tree with the subtree at `path` replaced by
  /// `transform`'s result. Internal (not public) so the framework
  /// surface stays terse — the activation reducer uses it to patch leaf
  /// metadata for drag-warp.
  func replacing(
    path: [Side],
    with transform: (BSPNode) -> BSPNode,
  ) -> BSPNode {
    func replace(_ node: BSPNode, depth: Int) -> BSPNode {
      guard depth < path.count, case .branch(let branch) = node else { return transform(node) }
      switch path[depth] {
      case .left: return .branch(branch.with(left: replace(branch.left, depth: depth + 1)))
      case .right: return .branch(branch.with(right: replace(branch.right, depth: depth + 1)))
      }
    }
    return replace(self, depth: 0)
  }

  // MARK: Fileprivate

  fileprivate struct NodeMinimumMeasure {
    var minSize: CGSize
    var unconstrainedSpan: CGSize
    var maxPriority: UInt64
  }

  fileprivate indirect enum MeasuredMinimumNode {
    case leaf(NodeMinimumMeasure)
    case branch(NodeMinimumMeasure, left: MeasuredMinimumNode, right: MeasuredMinimumNode)

    var measure: NodeMinimumMeasure {
      switch self {
      case .leaf(let m): m
      case .branch(let m, _, _): m
      }
    }
  }

  fileprivate static func subdivideBranch(
    _ branch: BSPBranch<WindowID>,
    in rect: CGRect,
    gap: CGFloat,
    leftMeasure: MeasuredMinimumNode,
    rightMeasure: MeasuredMinimumNode,
  ) -> (CGRect, CGRect) {
    let leftMin: CGFloat = branch.split == .vertical
      ? leftMeasure.measure.minSize.width
      : leftMeasure.measure.minSize.height
    let rightMin: CGFloat = branch.split == .vertical
      ? rightMeasure.measure.minSize.width
      : rightMeasure.measure.minSize.height
    let overflowPriority: BSPSide? =
      if leftMeasure.measure.maxPriority > rightMeasure.measure.maxPriority {
        .left
      } else if rightMeasure.measure.maxPriority > leftMeasure.measure.maxPriority {
        .right
      } else {
        nil
      }
    return branch.split.subdivide(
      rect,
      ratio: branch.ratio,
      gap: gap,
      leftMinimum: leftMin,
      rightMinimum: rightMin,
      overflowPriority: overflowPriority,
    )
  }

  // MARK: Private

  private func measuredMinimumSizes(
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
    overflowPriority: (WindowID) -> UInt64,
  ) -> MeasuredMinimumNode {
    let floor = BSPLayoutConstraints.unconstrainedLeafFloor
    switch self {
    case .leaf(let leaf):
      var minWidth: CGFloat = 0
      var minHeight: CGFloat = 0
      var maxPriority: UInt64 = 0
      for id in leaf.windowList {
        let size = minimumSize(id)
        minWidth = max(minWidth, max(0, size.width))
        minHeight = max(minHeight, max(0, size.height))
        maxPriority = max(maxPriority, overflowPriority(id))
      }
      return .leaf(NodeMinimumMeasure(
        minSize: CGSize(width: minWidth, height: minHeight),
        unconstrainedSpan: CGSize(width: floor, height: floor),
        maxPriority: maxPriority,
      ))

    case .branch(let branch):
      let leftMeasured = branch.left.measuredMinimumSizes(
        gap: gap,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )
      let rightMeasured = branch.right.measuredMinimumSizes(
        gap: gap,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )
      if case .leaf(let leftLeaf) = branch.left, leftLeaf.parentZoom {
        return .branch(leftMeasured.measure, left: leftMeasured, right: rightMeasured)
      }
      if case .leaf(let rightLeaf) = branch.right, rightLeaf.parentZoom {
        return .branch(rightMeasured.measure, left: leftMeasured, right: rightMeasured)
      }
      let lm = leftMeasured.measure
      let rm = rightMeasured.measure
      let maxPriority = max(lm.maxPriority, rm.maxPriority)
      let measure: NodeMinimumMeasure
      switch branch.split {
      case .vertical:
        let unconstrainedW = lm.unconstrainedSpan.width + gap + rm.unconstrainedSpan.width
        let unconstrainedH = max(lm.unconstrainedSpan.height, rm.unconstrainedSpan.height)
        let minW: CGFloat
        if lm.minSize.width == 0, rm.minSize.width == 0 {
          minW = 0
        } else {
          let lw = lm.minSize.width > 0 ? lm.minSize.width : lm.unconstrainedSpan.width
          let rw = rm.minSize.width > 0 ? rm.minSize.width : rm.unconstrainedSpan.width
          minW = lw + gap + rw
        }
        let minH = max(lm.minSize.height, rm.minSize.height)
        measure = NodeMinimumMeasure(
          minSize: CGSize(width: minW, height: minH),
          unconstrainedSpan: CGSize(width: unconstrainedW, height: unconstrainedH),
          maxPriority: maxPriority,
        )

      case .horizontal:
        let unconstrainedW = max(lm.unconstrainedSpan.width, rm.unconstrainedSpan.width)
        let unconstrainedH = lm.unconstrainedSpan.height + gap + rm.unconstrainedSpan.height
        let minW = max(lm.minSize.width, rm.minSize.width)
        let minH: CGFloat
        if lm.minSize.height == 0, rm.minSize.height == 0 {
          minH = 0
        } else {
          let lh = lm.minSize.height > 0 ? lm.minSize.height : lm.unconstrainedSpan.height
          let rh = rm.minSize.height > 0 ? rm.minSize.height : rm.unconstrainedSpan.height
          minH = lh + gap + rh
        }
        measure = NodeMinimumMeasure(
          minSize: CGSize(width: minW, height: minH),
          unconstrainedSpan: CGSize(width: unconstrainedW, height: unconstrainedH),
          maxPriority: maxPriority,
        )
      }
      return .branch(measure, left: leftMeasured, right: rightMeasured)
    }
  }

  private func effectiveRatio(
    at branchPath: [Side],
    in workArea: CGRect,
    gap: CGFloat,
    minimumSize: (WindowID) -> CGSize,
    overflowPriority: (WindowID) -> UInt64,
  ) -> CGFloat? {
    let measured = measuredMinimumSizes(
      gap: gap,
      minimumSize: minimumSize,
      overflowPriority: overflowPriority,
    )
    var rect = workArea
    var node = self
    var measureNode = measured
    for side in branchPath {
      guard
        case .branch(let b) = node,
        case .branch(_, let leftMeasure, let rightMeasure) = measureNode
      else { return nil }
      let (l, r) = Self.subdivideBranch(
        b,
        in: rect,
        gap: gap,
        leftMeasure: leftMeasure,
        rightMeasure: rightMeasure,
      )
      rect = side == .left ? l : r
      node = side == .left ? b.left : b.right
      measureNode = side == .left ? leftMeasure : rightMeasure
    }
    guard
      case .branch(let branch) = node,
      case .branch(_, let leftMeasure, let rightMeasure) = measureNode
    else { return nil }
    let usable = (branch.split == .vertical ? rect.width : rect.height) - gap
    guard usable > 0 else { return branch.ratio }
    let (lRect, _) = Self.subdivideBranch(
      branch,
      in: rect,
      gap: gap,
      leftMeasure: leftMeasure,
      rightMeasure: rightMeasure,
    )
    let effectiveFirst = branch.split == .vertical ? lRect.width : lRect.height
    let unconstrainedFirst = (usable * branch.ratio).rounded()
    if effectiveFirst == unconstrainedFirst {
      return branch.ratio
    }
    return effectiveFirst / usable
  }

  private func insertionTarget(near anchor: WindowID?, in area: CGRect) -> (path: [Side], rect: CGRect) {
    var path = [Side]()
    var best: (path: [Side], rect: CGRect)?
    // Left-to-right traversal preserves the first shallowest leaf on a
    // tie. Stop as soon as the explicit anchor (including a stack) wins.
    func visit(_ node: BSPNode, _ rect: CGRect) -> Bool {
      if anchor == nil, let best, path.count >= best.path.count {
        return false
      }
      switch node {
      case .leaf(let leaf):
        let anchored = anchor.map(leaf.contains) ?? false
        if anchored || path.count < (best?.path.count ?? Int.max) {
          best = (path, rect)
        }
        return anchored

      case .branch(let branch):
        let (left, right) = branch.split.subdivide(rect, ratio: branch.ratio, gap: 0)
        path.append(.left)
        if visit(branch.left, left) {
          return true
        }
        path[path.count - 1] = .right
        if visit(branch.right, right) {
          return true
        }
        path.removeLast()
        return false
      }
    }
    _ = visit(self, area)
    guard let best else { preconditionFailure("A BSP tree must have a leaf") }
    return best
  }

  private func nearestAncestor(matching axis: SplitAxis, on path: [Side]) -> [Side]? {
    var current = self
    var traveled = [Side]()
    var best: [Side]?
    for side in path {
      guard case .branch(let b) = current else { break }
      if b.split == axis {
        best = traveled
      }
      current = side == .left ? b.left : b.right
      traveled.append(side)
    }
    return best
  }

}

// MARK: - Geometry

extension BSPNode.SplitAxis {
  /// Subdivide `rect` into left/right children, applying a single
  /// `gap` between them.
  func subdivide(
    _ rect: CGRect,
    ratio: CGFloat,
    gap: CGFloat,
  ) -> (CGRect, CGRect) {
    switch self {
    case .vertical:
      let usable = rect.width - gap
      let leftW = (usable * ratio).rounded()
      let rightW = usable - leftW
      let left = CGRect(x: rect.minX, y: rect.minY, width: leftW, height: rect.height)
      let right = CGRect(
        x: rect.minX + leftW + gap,
        y: rect.minY,
        width: rightW,
        height: rect.height,
      )
      return (left, right)

    case .horizontal:
      let usable = rect.height - gap
      let topH = (usable * ratio).rounded()
      let bottomH = usable - topH
      let top = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: topH)
      let bottom = CGRect(
        x: rect.minX,
        y: rect.minY + topH + gap,
        width: rect.width,
        height: bottomH,
      )
      return (top, bottom)
    }
  }

  /// Subdivide `rect` while respecting minimum spans on both sides along this
  /// axis. When both minimums are `<= 0`, this is identical to
  /// `subdivide(_:ratio:gap:)`. When only one side is constrained, reserves a
  /// small floor (`min(unconstrainedFloor, 10% of usable)`) for the
  /// unconstrained side; on overflow (`leftBound + rightBound > usable`),
  /// honors `overflowPriority` when set (giving that side up to
  /// `usable - fallbackFloor`) or falls back to proportional allocation so
  /// neither side collapses to zero.
  func subdivide(
    _ rect: CGRect,
    ratio: CGFloat,
    gap: CGFloat,
    leftMinimum: CGFloat,
    rightMinimum: CGFloat,
    unconstrainedFloor: CGFloat = BSPLayoutConstraints.unconstrainedLeafFloor,
    overflowPriority: BSPSide? = nil,
  ) -> (CGRect, CGRect) {
    let clampedLeftMin = max(0, leftMinimum)
    let clampedRightMin = max(0, rightMinimum)
    guard clampedLeftMin > 0 || clampedRightMin > 0 else {
      return subdivide(rect, ratio: ratio, gap: gap)
    }
    let axisLength = self == .vertical ? rect.width : rect.height
    let usable = axisLength - gap
    guard usable > 0 else {
      return subdivide(rect, ratio: ratio, gap: gap)
    }
    let fallbackFloor = min(unconstrainedFloor, (usable * 0.1).rounded())
    let leftNeed = clampedLeftMin > 0 ? clampedLeftMin : fallbackFloor
    let rightNeed = clampedRightMin > 0 ? clampedRightMin : fallbackFloor
    let leftBound = leftNeed.rounded(.up)
    let rightBound = rightNeed.rounded(.up)
    let firstSpan: CGFloat
    if leftBound + rightBound <= usable {
      let rawFirst = (usable * ratio).rounded()
      firstSpan = min(max(rawFirst, leftBound), usable - rightBound)
    } else {
      func clampSpan(_ span: CGFloat) -> CGFloat {
        usable >= 2 ? min(max(1, span), usable - 1) : span
      }
      switch overflowPriority {
      case .left:
        firstSpan = clampSpan(min(leftBound, usable - fallbackFloor))

      case .right:
        let secondSpan = clampSpan(min(rightBound, usable - fallbackFloor))
        firstSpan = usable - secondSpan

      case nil:
        let totalNeed = leftNeed + rightNeed
        let proportional = totalNeed > 0
          ? (usable * (leftNeed / totalNeed)).rounded()
          : (usable * ratio).rounded()
        firstSpan = clampSpan(proportional)
      }
    }
    let secondSpan = usable - firstSpan
    switch self {
    case .vertical:
      let left = CGRect(x: rect.minX, y: rect.minY, width: firstSpan, height: rect.height)
      let right = CGRect(
        x: rect.minX + firstSpan + gap,
        y: rect.minY,
        width: secondSpan,
        height: rect.height,
      )
      return (left, right)

    case .horizontal:
      let top = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: firstSpan)
      let bottom = CGRect(
        x: rect.minX,
        y: rect.minY + firstSpan + gap,
        width: rect.width,
        height: secondSpan,
      )
      return (top, bottom)
    }
  }
}
