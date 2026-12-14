// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import TatamiKit

/// BSP tree tests cover the value-typed surface of the tiling engine:
/// insertion picks the shallowest leaf (no spiral fallback), removal
/// collapses to the surviving sibling, parent-zoom flips a leaf to its
/// parent's area, fence/resize updates the right ancestor ratio.
@Suite("BSPTree")
struct BSPTreeTests {
  @Test
  func `single window fills the rect`() {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = BSPNode.build([1], in: display)
    let frames = tree?.frames(in: display, gap: 0) ?? [:]
    #expect(frames[1] == display)
  }

  @Test
  func `two windows split the wider axis first`() {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = BSPNode.build([1, 2], in: display)
    let frames = tree?.frames(in: display, gap: 0) ?? [:]
    // Wider-than-tall → vertical split (side-by-side).
    #expect(frames[1] == CGRect(x: 0, y: 0, width: 500, height: 600))
    #expect(frames[2] == CGRect(x: 500, y: 0, width: 500, height: 600))
  }

  @Test
  func `tall display splits horizontally first`() {
    let display = CGRect(x: 0, y: 0, width: 600, height: 1000)
    let tree = BSPNode.build([1, 2], in: display)
    let frames = tree?.frames(in: display, gap: 0) ?? [:]
    #expect(frames[1] == CGRect(x: 0, y: 0, width: 600, height: 500))
    #expect(frames[2] == CGRect(x: 0, y: 500, width: 600, height: 500))
  }

  @Test
  func `gap is applied once between siblings`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = BSPNode.build([1, 2], in: display)
    let frames = tree?.frames(in: display, gap: 10) ?? [:]
    #expect(frames[1]?.maxX == 495)
    #expect(frames[2]?.minX == 505)
    #expect(try #require(frames[2]?.minX) - #require(frames[1]?.maxX) == 10)
  }

  @Test
  func `min depth insertion balances across siblings`() {
    // After three windows on a wide display, the shallowest-leaf
    // (BFS) rule picks the same depth each time. Inserting 1 → root.
    // 2 → splits root (left=1, right=2).
    // 3 → both leaves are depth 1, the BFS picks the first encountered
    // (left). So the tree becomes (((1,3)|2)).
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = BSPNode.build([1, 2, 3], in: display)
    let frames = tree?.frames(in: display, gap: 0) ?? [:]
    #expect(frames.count == 3)
    // The right half stays whole, the left half splits horizontally.
    #expect(frames[2] == CGRect(x: 500, y: 0, width: 500, height: 600))
  }

  @Test
  func `removing A window collapses the sibling`() {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    var tree = BSPNode.build([1, 2, 3], in: display)
    tree = tree?.removing(2)
    #expect(Set(tree?.windows ?? []) == [1, 3])
  }

  @Test
  func `removing the only window returns nil`() {
    let tree = BSPNode<Int>.leaf(1)
    #expect(tree.removing(1) == nil)
  }

  @Test
  func `removing many windows walks the tree once and promotes survivors`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2, 3, 4, 5, 6], in: display))

    let survivors = tree.removingAll([2, 4, 6])

    #expect(Set(survivors?.windows ?? []) == [1, 3, 5])
    #expect(tree.removingAll(Set(tree.windows)) == nil)
  }

  @Test
  func `swapping two windows transposes frames`() {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = BSPNode.build([1, 2], in: display)
    let frames = tree?.swapping(1, 2).frames(in: display, gap: 0) ?? [:]
    #expect(frames[2] == CGRect(x: 0, y: 0, width: 500, height: 600))
    #expect(frames[1] == CGRect(x: 500, y: 0, width: 500, height: 600))
  }

  @Test
  func `directional swap uses A neighbor then warps at the outer edge`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2], in: display))

    let swapped = tree.applyingDirectionalSwap(
      window: 1,
      direction: .east,
      in: display,
      gap: 0,
    )
    #expect(swapped == tree.swapping(1, 2))

    let warped = tree.applyingDirectionalSwap(
      window: 1,
      direction: .south,
      in: display,
      gap: 0,
    )
    let frames = warped.frames(in: display, gap: 0)
    #expect(frames[2] == CGRect(x: 0, y: 0, width: 1000, height: 300))
    #expect(frames[1] == CGRect(x: 0, y: 300, width: 1000, height: 300))
  }

  @Test
  func `toggling split flips parent axis`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2], in: display))
    let toggled = tree.togglingSplit(at: 2)
    let frames = toggled.frames(in: display, gap: 0)
    // After flip the children stack top/bottom rather than side-by-side.
    #expect(frames[1] == CGRect(x: 0, y: 0, width: 1000, height: 300))
    #expect(frames[2] == CGRect(x: 0, y: 300, width: 1000, height: 300))
  }

  @Test
  func `orientation skips multiple fullscreen only ancestors and preserves their metadata`() {
    let hidden = BSPNode.branch(BSPBranch(
      split: .horizontal,
      ratio: 0.3,
      left: .leaf(1),
      right: .branch(BSPBranch(split: .vertical, ratio: 0.7, left: .leaf(2), right: .leaf(3))),
    ))
    let tree = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.6, left: hidden, right: .leaf(4)))
    let flipped = tree.togglingSplit(at: 3, excluding: [1, 2])
    #expect(flipped == tree.togglingSplit(at: 4, excluding: [1, 2]))
    guard case .branch(let root) = flipped else {
      Issue.record("Expected a root split")
      return
    }
    #expect(root.split == .horizontal)
    #expect(root.ratio == 0.6)
    #expect(root.left == hidden)
    #expect(flipped.togglingSplit(at: 3, excluding: [1, 2]) == tree)
  }

  @Test(arguments: [1, 2, 3, 99])
  func `orientation is unchanged when focus has no visible sibling`(focused: Int) throws {
    let tree = try #require(BSPNode.build([1, 2, 3], in: CGRect(x: 0, y: 0, width: 1000, height: 800)))
    #expect(tree.togglingSplit(at: focused, excluding: [1, 2]) == tree)
  }

  @Test
  func `resizing nudges nearest axis ancestor`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2], in: display)) // vertical split, ratio 0.5
    let grown = tree.resizing(window: 1, axis: .vertical, delta: 0.2)
    let frames = grown.frames(in: display, gap: 0)
    #expect(frames[1] == CGRect(x: 0, y: 0, width: 700, height: 600))
    #expect(frames[2] == CGRect(x: 700, y: 0, width: 300, height: 600))
  }

  @Test
  func `directional resize always grows the focused side`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2], in: display))
    let grown = tree.resizing(window: 2, direction: .east, delta: 0.2)
    let frames = grown.frames(in: display, gap: 0)
    #expect(frames[1]?.width == 300)
    #expect(frames[2]?.width == 700)
  }

  @Test(arguments: [BSPSplitAxis.horizontal, .vertical], [1, 2])
  func `focused resize follows its parent split on either side`(
    axis: BSPSplitAxis,
    window: Int,
  ) {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = BSPNode.branch(BSPBranch(split: axis, ratio: 0.5, left: .leaf(1), right: .leaf(2)))
    let grown = tree.resizing(window: window, delta: 0.2)
    let frame = grown.frames(in: display, gap: 0)[window]
    if axis == .horizontal {
      #expect(frame?.height == 420)
      #expect(frame?.width == 1000)
    } else {
      #expect(frame?.width == 700)
      #expect(frame?.height == 600)
    }
    #expect(grown.resizing(window: window, delta: -0.2).frames(in: display, gap: 0) == tree.frames(in: display, gap: 0))
  }

  @Test
  func `focused resize adjusts nested parent without widening its ancestor`() {
    let tree = BSPNode.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf(1),
      right: .branch(BSPBranch(split: .horizontal, ratio: 0.5, left: .leaf(2), right: .leaf(3))),
    ))
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let frames = tree.resizing(window: 3, delta: 0.2).frames(in: display, gap: 0)
    #expect(frames[1] == CGRect(x: 0, y: 0, width: 500, height: 600))
    #expect(frames[3] == CGRect(x: 500, y: 180, width: 500, height: 420))
    #expect(BSPNode.leaf(1).resizing(window: 1, delta: 0.2) == .leaf(1))
    #expect(tree.resizing(window: 99, delta: 0.2) == tree)
  }

  @Test
  func `path to finds the leaf`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2, 3], in: display))
    #expect(tree.pathTo(window: 2) == [.right])
  }

  @Test
  func `parent zoom fills the parent branch`() throws {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tree = try #require(BSPNode.build([1, 2], in: display))
    let zoomed = tree.togglingParentZoom(at: 2)
    let frames = zoomed.frames(in: display, gap: 0)
    // Parent of 2 is the root branch — its area is the whole display.
    // Window 1 stays in its left half (the layout walk still visits
    // it), but window 2 now renders at the parent's full area.
    #expect(frames[2] == display)
  }

  @Test
  func `stack insert pushes onto leaf`() {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
    var tree: BSPNode<Int>? = .leaf(1)
    tree = tree?.settingInsertDirection(at: 1, direction: .stack)
    tree = tree?.inserting(2, near: 1, in: display)
    // Both windows occupy the same leaf, so both get the full area.
    let frames = tree?.frames(in: display, gap: 0) ?? [:]
    #expect(frames[1] == display)
    #expect(frames[2] == display)
  }

  @Test(arguments: [BSPSplitAxis.vertical, .horizontal])
  func `three parallel tiles get three equal shares without changing their order`(axis: BSPSplitAxis) {
    let tree = BSPNode.branch(BSPBranch(
      split: axis,
      ratio: 0.2,
      left: .leaf(1),
      right: .branch(.init(split: axis, ratio: 0.35, left: .leaf(2), right: .leaf(3))),
    ))
    let balanced = tree.balanced()
    let area = CGRect(x: 0, y: 0, width: 1200, height: 900)
    let frames = balanced.frames(in: area, gap: 0)
    #expect(balanced.windows == [1, 2, 3])
    #expect(balanced.balanced() == balanced)
    for index in 1...3 {
      let expected = axis == .vertical
        ? CGRect(x: (index - 1) * 400, y: 0, width: 400, height: 900)
        : CGRect(x: 0, y: (index - 1) * 300, width: 1200, height: 300)
      #expect(frames[index] == expected)
    }
  }

  @Test
  func `manual balance shares usable space equally after subtracting inner gaps`() {
    let display = CGRect(x: 0, y: 0, width: 1_024, height: 800)
    let tree = BSPNode.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf(1),
      right: .branch(.init(split: .vertical, ratio: 0.65, left: .leaf(2), right: .leaf(3))),
    ))
    let result = tree.applying(.balance, in: display, gap: 8)
    let frames = result.frames(in: display, gap: 8)
    #expect(result.applying(.balance, in: display, gap: 8) == result)
    #expect(frames[1] == CGRect(x: 0, y: 0, width: 336, height: 800))
    #expect(frames[2] == CGRect(x: 344, y: 0, width: 336, height: 800))
    #expect(frames[3] == CGRect(x: 688, y: 0, width: 336, height: 800))
  }

  @Test
  func `row splits do not give their column extra width and stacks count once`() {
    let stack = BSPLeaf(windowList: [1, 2], windowOrder: [2, 1], preferredChild: .second, automaticStackGroups: [[1, 2]])
    func layout(_ column: CGFloat, _ row: CGFloat) -> BSPNode<Int> {
      .branch(.init(
        split: .vertical,
        ratio: column,
        preferredChild: .first,
        left: .branch(.init(split: .horizontal, ratio: row, left: .leaf(stack), right: .leaf(3))),
        right: .leaf(4),
      ))
    }
    let tree = layout(0.2, 0.7)
    #expect(tree.balanced(axis: .none) == tree)
    #expect(tree.balanced(axis: .horizontal) == layout(0.2, 0.5))
    #expect(tree.balanced(axis: .vertical) == layout(0.5, 0.7))
    #expect(tree.balanced() == layout(0.5, 0.5))
    #expect(tree.applying(.balance) == layout(0.5, 0.5))
    #expect(tree.balanced(excluding: [1, 2]) == layout(0.5, 0.7))
    #expect(tree.balanced(excluding: [2]) == layout(0.5, 0.5))
    #expect(tree.balanced(excluding: [4]) == layout(0.2, 0.5))

    let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let reset = tree.applying(.resetLayout, in: area, gap: 8)
    let expected = BSPNode.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf(stack),
      right: .branch(.init(split: .horizontal, ratio: 0.5, left: .leaf(3), right: .leaf(4))),
    ))
    #expect(reset == expected)
    #expect(reset.bspBalanced(in: area, gap: 8) == reset)
  }

  @Test
  func `an excluded tile cannot skew an adjacent column or lose its saved split`() {
    let hidden = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.75, left: .leaf(1), right: .leaf(2)))
    let tree = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.9, left: hidden, right: .leaf(3)))
    let expected = BSPNode.branch(BSPBranch(split: .vertical, ratio: 0.5, left: hidden, right: .leaf(3)))
    #expect(tree.balanced(excluding: [2]) == expected)
  }
}
