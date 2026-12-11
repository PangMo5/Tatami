// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import CustomDump
import Foundation
import Testing
import TOML
@testable import TatamiKit

struct BSPMinimumSizeTests {
  @Test
  func `unconstrained tree and borrow regions match default geometry identically`() {
    let workArea = CGRect(x: 8, y: 32, width: 1424, height: 860)
    let tree = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.45,
      left: .leaf("a"),
      right: .branch(BSPBranch(
        split: .horizontal,
        ratio: 0.35,
        left: .leaf("b"),
        right: .leaf("c"),
      )),
    ))

    let baseline = tree.frames(in: workArea, gap: 8)
    let constrained = tree.frames(in: workArea, gap: 8) { _ in .zero }
    expectNoDifference(constrained, baseline)

    for edge in BorrowEdge.allCases {
      let baseBorrow = edge.regions(in: workArea, fraction: 0.4, gap: 8)
      let zeroBorrow = edge.regions(
        in: workArea,
        fraction: 0.4,
        gap: 8,
        hostMinimum: .zero,
        borrowerMinimum: .zero,
      )
      #expect(zeroBorrow.host == baseBorrow.host)
      #expect(zeroBorrow.borrower == baseBorrow.borrower)
    }
  }

  @Test
  func `two pane vertical and horizontal splits expand constrained leaf to its minimum`() {
    let workArea = CGRect(x: 0, y: 0, width: 1424, height: 900)
    let verticalTree = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf("slack"),
      right: .leaf("terminal"),
    ))
    let vFrames = verticalTree.frames(in: workArea, gap: 8) { id in
      id == "slack" ? CGSize(width: 760, height: 0) : .zero
    }
    #expect(vFrames["slack"] == CGRect(x: 0, y: 0, width: 760, height: 900))
    #expect(vFrames["terminal"] == CGRect(x: 768, y: 0, width: 656, height: 900))

    let horizontalTree = BSPNode<String>.branch(BSPBranch(
      split: .horizontal,
      ratio: 0.5,
      left: .leaf("notes"),
      right: .leaf("music"),
    ))
    let hFrames = horizontalTree.frames(in: workArea, gap: 8) { id in
      id == "music" ? CGSize(width: 0, height: 540) : .zero
    }
    #expect(hFrames["notes"] == CGRect(x: 0, y: 0, width: 1424, height: 352))
    #expect(hFrames["music"] == CGRect(x: 0, y: 360, width: 1424, height: 540))
  }

  @Test
  func `nested split propagates constrained width plus unconstrained leaf floor`() {
    // [ [Slack(760) | Term(0)] | Browser(0) ] in 1424pt width (gap 8)
    let workArea = CGRect(x: 0, y: 0, width: 1424, height: 900)
    let tree = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .branch(BSPBranch(
        split: .vertical,
        ratio: 0.5,
        left: .leaf("slack"),
        right: .leaf("term"),
      )),
      right: .leaf("browser"),
    ))

    let frames = tree.frames(in: workArea, gap: 8) { id in
      id == "slack" ? CGSize(width: 760, height: 0) : .zero
    }

    #expect(frames["slack"]?.width == 760)
    #expect(frames["term"]?.width == BSPLayoutConstraints.unconstrainedLeafFloor)
    #expect(frames["browser"]?.width == 528)
    #expect(
      (frames["slack"]?.width ?? 0) + 8
        + (frames["term"]?.width ?? 0) + 8
        + (frames["browser"]?.width ?? 0) == 1424
    )
  }

  @Test
  func `stacked leaf uses maximum minimum size and fullscreen zoomed window does not constrain background`() {
    let workArea = CGRect(x: 0, y: 0, width: 1424, height: 900)
    let stackedTree = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf(BSPLeaf(windowList: ["notes", "slack"])),
      right: .leaf("browser"),
    ))
    let lookup: (String) -> CGSize = { id in
      switch id {
      case "notes": CGSize(width: 400, height: 300)
      case "slack": CGSize(width: 780, height: 500)
      default: .zero
      }
    }

    let frames = stackedTree.frames(in: workArea, gap: 8, minimumSize: lookup)
    #expect(frames["notes"]?.width == 780)
    #expect(frames["slack"]?.width == 780)
    #expect(frames["browser"]?.width == 636)

    // When slack is fullscreen-zoomed, only notes (400) remains in the left leaf,
    // so the 0.5 split (708) satisfies notes without clamping to 780.
    let presentation = stackedTree.presentationFrames(
      in: workArea,
      gap: 8,
      fullscreenZoomed: ["slack"],
      minimumSize: lookup,
    )
    #expect(presentation["slack"] == workArea)
    #expect(presentation["notes"]?.width == 708)
    #expect(presentation["browser"]?.width == 708)
  }

  @Test
  func `overflow and tight unconstrained sibling fall back proportionally without collapsing to zero`() {
    // Both sides constrained beyond usable width: 760 + 800 = 1560 > 1256
    let narrowArea = CGRect(x: 0, y: 0, width: 1264, height: 800)
    let bothConstrained = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf("slack"),
      right: .leaf("music"),
    ))
    let overflowFrames = bothConstrained.frames(in: narrowArea, gap: 8) { id in
      id == "slack" ? CGSize(width: 760, height: 0) : CGSize(width: 800, height: 0)
    }
    let slackW = overflowFrames["slack"]?.width ?? 0
    let musicW = overflowFrames["music"]?.width ?? 0
    #expect(slackW > 0)
    #expect(musicW > 0)
    #expect(musicW > slackW)
    #expect(slackW + 8 + musicW == 1264)

    // Constrained left (760) + unconstrained right in 808pt (usable 800):
    // unconstrained floor is min(120, 10% of 800) = 80 -> 760 + 80 = 840 > 800 -> proportional 724 | 76
    let tightArea = CGRect(x: 0, y: 0, width: 808, height: 600)
    let tightTree = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf("slack"),
      right: .leaf("term"),
    ))
    let tightFrames = tightTree.frames(in: tightArea, gap: 8) { id in
      id == "slack" ? CGSize(width: 760, height: 0) : .zero
    }
    #expect(tightFrames["slack"]?.width == 724)
    #expect(tightFrames["term"]?.width == 76)
  }

  @Test
  func `borrow regions respect borrower minimum, host minimum, and overflow`() {
    let workArea = CGRect(x: 0, y: 0, width: 1424, height: 900)

    // Borrower needs 760 on right (default 40% = 566 -> expands to 760)
    let rightBorrow = BorrowEdge.right.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: .zero,
      borrowerMinimum: CGSize(width: 760, height: 0),
    )
    #expect(rightBorrow.borrower.width == 760)
    #expect(rightBorrow.host.width == 656)
    #expect(rightBorrow.borrower.minX == 664)

    // Borrower needs 760 on left
    let leftBorrow = BorrowEdge.left.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: .zero,
      borrowerMinimum: CGSize(width: 760, height: 0),
    )
    #expect(leftBorrow.borrower.width == 760)
    #expect(leftBorrow.host.width == 656)
    #expect(leftBorrow.host.minX == 768)

    // Host needs 900 while borrower is unconstrained (40% would leave host 850 -> host expands to 900)
    let hostConstrained = BorrowEdge.right.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 900, height: 0),
      borrowerMinimum: .zero,
    )
    #expect(hostConstrained.host.width == 900)
    #expect(hostConstrained.borrower.width == 516)

    // Vertical borrow (bottom) respects minHeight
    let bottomBorrow = BorrowEdge.bottom.regions(
      in: workArea,
      fraction: 0.3,
      gap: 8,
      hostMinimum: .zero,
      borrowerMinimum: CGSize(width: 0, height: 420),
    )
    #expect(bottomBorrow.borrower.height == 420)
    #expect(bottomBorrow.host.height == 472)

    // Overflow (both constrained beyond usable): default prioritizes borrower on overflow
    let overflowBorrow = BorrowEdge.right.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 900, height: 0),
      borrowerMinimum: CGSize(width: 760, height: 0),
    )
    #expect(overflowBorrow.host.width + 8 + overflowBorrow.borrower.width == 1424)
    #expect(overflowBorrow.borrower.width == 760)
    #expect(overflowBorrow.host.width == 656)
    #expect(overflowBorrow.borrower.minX == 664)

    // Left / top / bottom borrow overflow also prioritize borrower while keeping host >= floor
    let leftOverflow = BorrowEdge.left.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 900, height: 0),
      borrowerMinimum: CGSize(width: 760, height: 0),
    )
    #expect(leftOverflow.borrower.width == 760)
    #expect(leftOverflow.host.width == 656)
    #expect(leftOverflow.host.minX == 768)

    let topOverflow = BorrowEdge.top.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 0, height: 600),
      borrowerMinimum: CGSize(width: 0, height: 500),
    )
    #expect(topOverflow.borrower.height == 500)
    #expect(topOverflow.host.height == 392)
    #expect(topOverflow.host.minY == 508)

    let bottomOverflow = BorrowEdge.bottom.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 0, height: 600),
      borrowerMinimum: CGSize(width: 0, height: 500),
    )
    #expect(bottomOverflow.borrower.height == 500)
    #expect(bottomOverflow.host.height == 392)
    #expect(bottomOverflow.borrower.minY == 400)

    // Extreme borrow overflow reserves at least the unconstrained floor for host
    let extremeOverflow = BorrowEdge.right.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 500, height: 0),
      borrowerMinimum: CGSize(width: 1400, height: 0),
    )
    #expect(extremeOverflow.host.width == BSPLayoutConstraints.unconstrainedLeafFloor)
    #expect(extremeOverflow.borrower.width == 1416 - BSPLayoutConstraints.unconstrainedLeafFloor)

    // Opting out of borrower priority preserves proportional fallback
    let proportionalOverflow = BorrowEdge.right.regions(
      in: workArea,
      fraction: 0.4,
      gap: 8,
      hostMinimum: CGSize(width: 900, height: 0),
      borrowerMinimum: CGSize(width: 760, height: 0),
      prioritizeBorrowerOnOverflow: false,
    )
    #expect(proportionalOverflow.host.width + 8 + proportionalOverflow.borrower.width == 1424)
    #expect(proportionalOverflow.host.width > proportionalOverflow.borrower.width)
    #expect(proportionalOverflow.borrower.width > 0)
  }

  @Test
  func `BSP overflow priority awards space to higher priority subtree and leaves non overflow unchanged`() {
    // 2-pane overflow: 760 + 800 = 1560 > usable 1256 (1264 - 8)
    let narrowArea = CGRect(x: 0, y: 0, width: 1264, height: 800)
    let twoPane = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf("slack"),
      right: .leaf("music"),
    ))
    let mins: (String) -> CGSize = { id in
      id == "slack" ? CGSize(width: 760, height: 0) : CGSize(width: 800, height: 0)
    }

    // Right ("music") has higher priority -> gets full 800, left gets 456
    let musicWins = twoPane.frames(
      in: narrowArea,
      gap: 8,
      minimumSize: mins,
      overflowPriority: { $0 == "music" ? 2 : 1 },
    )
    #expect(musicWins["music"]?.width == 800)
    #expect(musicWins["slack"]?.width == 456)
    #expect(musicWins["music"]?.minX == 464)

    // Left ("slack") has higher priority -> gets full 760, right gets 496
    let slackWins = twoPane.frames(
      in: narrowArea,
      gap: 8,
      minimumSize: mins,
      overflowPriority: { $0 == "slack" ? 2 : 1 },
    )
    #expect(slackWins["slack"]?.width == 760)
    #expect(slackWins["music"]?.width == 496)
    #expect(slackWins["music"]?.minX == 768)

    // Equal priority falls back proportionally (identical to default priority 0)
    let equalPriority = twoPane.frames(
      in: narrowArea,
      gap: 8,
      minimumSize: mins,
      overflowPriority: { _ in 5 },
    )
    let defaultPriority = twoPane.frames(in: narrowArea, gap: 8, minimumSize: mins)
    expectNoDifference(equalPriority, defaultPriority)

    // Extreme overflow still preserves the sibling floor (120pt)
    let extremeMins: (String) -> CGSize = { id in
      id == "slack" ? CGSize(width: 760, height: 0) : CGSize(width: 1300, height: 0)
    }
    let extremeFrames = twoPane.frames(
      in: narrowArea,
      gap: 8,
      minimumSize: extremeMins,
      overflowPriority: { $0 == "music" ? 2 : 1 },
    )
    #expect(extremeFrames["slack"]?.width == BSPLayoutConstraints.unconstrainedLeafFloor)
    #expect(extremeFrames["music"]?.width == 1256 - BSPLayoutConstraints.unconstrainedLeafFloor)

    // Nested 3-pane overflow: [[a(500) | b(500)] | c(600)] in 1424pt (usable 1416)
    let nestedArea = CGRect(x: 0, y: 0, width: 1424, height: 800)
    let threePane = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .branch(BSPBranch(
        split: .vertical,
        ratio: 0.5,
        left: .leaf("a"),
        right: .leaf("b"),
      )),
      right: .leaf("c"),
    ))
    let threeMins: (String) -> CGSize = { id in
      switch id {
      case "a",
           "b": CGSize(width: 500, height: 0)
      default: CGSize(width: 600, height: 0)
      }
    }

    // c newest (3), b middle (2), a oldest (1):
    // Root gives c full 600 (left gets 816 -> usable 808); inside left, b beats a (500 vs 308).
    let cNewest = threePane.frames(
      in: nestedArea,
      gap: 8,
      minimumSize: threeMins,
      overflowPriority: { id in
        switch id {
        case "c": 3
        case "b": 2
        default: 1
        }
      },
    )
    #expect(cNewest["c"]?.width == 600)
    #expect(cNewest["b"]?.width == 500)
    #expect(cNewest["a"]?.width == 308)

    // b newest (3), c middle (2), a oldest (1):
    // Root gives left subtree its full minimum 1008 (500 + 8 + 500), c gets 408; a & b both fit at 500.
    let bNewest = threePane.frames(
      in: nestedArea,
      gap: 8,
      minimumSize: threeMins,
      overflowPriority: { id in
        switch id {
        case "b": 3
        case "c": 2
        default: 1
        }
      },
    )
    #expect(bNewest["a"]?.width == 500)
    #expect(bNewest["b"]?.width == 500)
    #expect(bNewest["c"]?.width == 408)

    // Non-overflow: priority has zero effect
    let fitArea = CGRect(x: 0, y: 0, width: 1424, height: 800)
    let fitMins: (String) -> CGSize = { id in
      id == "slack" ? CGSize(width: 760, height: 0) : CGSize(width: 400, height: 0)
    }
    let fitLeftFirst = twoPane.frames(
      in: fitArea,
      gap: 8,
      minimumSize: fitMins,
      overflowPriority: { $0 == "slack" ? 10 : 1 },
    )
    let fitRightFirst = twoPane.frames(
      in: fitArea,
      gap: 8,
      minimumSize: fitMins,
      overflowPriority: { $0 == "music" ? 10 : 1 },
    )
    let fitBaseline = twoPane.frames(in: fitArea, gap: 8, minimumSize: fitMins)
    expectNoDifference(fitLeftFirst, fitBaseline)
    expectNoDifference(fitRightFirst, fitBaseline)
  }

  @Test
  func `effective ratio resize avoids dead zone on clamped split and preserves exact ratio when unconstrained`() {
    let workArea = CGRect(x: 0, y: 0, width: 1008, height: 600) // usable = 1000
    let tree = BSPNode<String>.branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf("slack"),
      right: .leaf("term"),
    ))
    let lookup: (String) -> CGSize = { id in
      id == "slack" ? CGSize(width: 650, height: 0) : .zero
    }

    // Stored ratio is 0.5, effective clamped ratio is 0.65.
    // Growing slack by +0.05 should immediately advance to 0.70 (width 700), not stall at 0.55.
    let grown = tree.resizing(
      window: "slack",
      direction: .east,
      delta: 0.05,
      in: workArea,
      gap: 8,
      minimumSize: lookup,
    )
    let grownFrames = grown.frames(in: workArea, gap: 8, minimumSize: lookup)
    #expect(grownFrames["slack"]?.width == 700)

    // Unconstrained tree with odd usable width keeps exact ratio arithmetic without rounding jitter.
    let oddArea = CGRect(x: 0, y: 0, width: 1009, height: 600) // usable = 1001
    let unconstrainedGrown = tree.resizing(
      window: "slack",
      direction: .east,
      delta: 0.05,
      in: oddArea,
      gap: 8,
    ) { _ in .zero }
    if case .branch(let branch) = unconstrainedGrown {
      #expect(abs(branch.ratio - 0.55) < 0.0001)
    } else {
      Issue.record("Expected branch root")
    }
  }

  @Test
  func `observed minimum sizes records, converges, relaxes, clears, and merges with manual overrides`() {
    let workArea = CGRect(x: 0, y: 0, width: 1440, height: 900)
    var observed = ObservedMinimumSizes()

    // Within tolerance -> ignored
    let noiseChanged = observed.record(
      bundleId: "com.slack",
      target: CGRect(x: 0, y: 0, width: 500, height: 900),
      actual: CGRect(x: 0, y: 0, width: 503, height: 900),
      workArea: workArea,
    )
    #expect(!noiseChanged)
    #expect(observed.isEmpty)

    // Full work-area window -> ignored (not a split minimum rejection)
    let fullAreaChanged = observed.record(
      bundleId: "com.slack",
      target: CGRect(x: 0, y: 0, width: 1440, height: 900),
      actual: CGRect(x: 0, y: 0, width: 1440, height: 900),
      workArea: workArea,
    )
    #expect(!fullAreaChanged)
    #expect(observed.isEmpty)

    // Genuine minimum width rejection (500 -> 760) records floor
    let firstRecorded = observed.record(
      bundleId: "com.slack",
      target: CGRect(x: 0, y: 0, width: 500, height: 900),
      actual: CGRect(x: 0, y: 0, width: 760, height: 900),
      workArea: workArea,
    )
    #expect(firstRecorded)
    #expect(observed.byBundleId["com.slack"] == CGSize(width: 760, height: 0))

    // Second pass after re-layout at target 760 converges cleanly (no change)
    let convergedChanged = observed.record(
      bundleId: "com.slack",
      target: CGRect(x: 0, y: 0, width: 760, height: 900),
      actual: CGRect(x: 0, y: 0, width: 760, height: 900),
      workArea: workArea,
    )
    #expect(!convergedChanged)

    // Multi-window batch: one small auxiliary window does not clear main window's active floor
    let multiWindowChanged = observed.record([
      .init(
        bundleId: "com.slack",
        target: CGRect(x: 0, y: 0, width: 760, height: 900),
        actual: CGRect(x: 0, y: 0, width: 760, height: 900),
        workArea: workArea,
      ),
      .init(
        bundleId: "com.slack",
        target: CGRect(x: 0, y: 0, width: 400, height: 400),
        actual: CGRect(x: 0, y: 0, width: 400, height: 400),
        workArea: workArea,
      ),
    ])
    #expect(!multiWindowChanged)
    #expect(observed.byBundleId["com.slack"] == CGSize(width: 760, height: 0))

    // Merge with manual overrides respects adaptToAppMinimumSizes toggle
    let manualEntry = AppMinimumSize(bundleIdentifier: "com.slack", minWidth: 680, minHeight: 500)
    let enabledLayout = AppSettings.Layout(
      adaptToAppMinimumSizes: true,
      appMinimumSizes: [manualEntry],
    )
    let disabledLayout = AppSettings.Layout(
      adaptToAppMinimumSizes: false,
      appMinimumSizes: [manualEntry],
    )
    #expect(observed.minimumSize(for: "com.slack", layout: enabledLayout) == CGSize(width: 760, height: 500))
    #expect(observed.minimumSize(for: "com.slack", layout: disabledLayout) == CGSize(width: 680, height: 500))

    // App later shrinks strictly below observed width floor -> floor clears
    let relaxedChanged = observed.record(
      bundleId: "com.slack",
      target: CGRect(x: 0, y: 0, width: 520, height: 900),
      actual: CGRect(x: 0, y: 0, width: 520, height: 900),
      workArea: workArea,
    )
    #expect(relaxedChanged)
    #expect(observed.byBundleId["com.slack"] == nil)

    // Clear discards all entries
    _ = observed.record(
      bundleId: "com.apple.Music",
      target: CGRect(x: 0, y: 0, width: 500, height: 900),
      actual: CGRect(x: 0, y: 0, width: 920, height: 900),
      workArea: workArea,
    )
    #expect(!observed.isEmpty)
    observed.clear()
    #expect(observed.isEmpty)
  }

  @Test
  func `layout minimum sizes decode defaults, normalize, omit when empty, and round trip in TOML`() throws {
    let legacy = try TOMLDecoder().decode(AppConfig.self, from: "[settings.layout]\ngapInner = 10\n")
    #expect(!legacy.settings.layout.adaptToAppMinimumSizes)
    #expect(legacy.settings.layout.appMinimumSizes.isEmpty)

    let emptyEncoded = String(decoding: try TOMLEncoder().encode(legacy), as: UTF8.self)
    #expect(!emptyEncoded.contains("appMinimumSizes"))

    let rawTOML = """
      [settings.layout]
      adaptToAppMinimumSizes = true

      [[settings.layout.appMinimumSizes]]
      bundleIdentifier = "  com.tinyspeck.slackmacgap  "
      minWidth = 760

      [[settings.layout.appMinimumSizes]]
      bundleIdentifier = "com.tinyspeck.slackmacgap"
      minWidth = 900

      [[settings.layout.appMinimumSizes]]
      bundleIdentifier = "com.apple.Music"
      minWidth = 880
      minHeight = 0
      """
    let decoded = try TOMLDecoder().decode(AppConfig.self, from: rawTOML)
    #expect(decoded.settings.layout.adaptToAppMinimumSizes)
    expectNoDifference(decoded.settings.layout.appMinimumSizes, [
      AppMinimumSize(bundleIdentifier: "com.tinyspeck.slackmacgap", minWidth: 760, minHeight: nil),
      AppMinimumSize(bundleIdentifier: "com.apple.Music", minWidth: 880, minHeight: nil),
    ])

    let roundTripData = try TOMLEncoder().encode(decoded)
    let restored = try TOMLDecoder().decode(AppConfig.self, from: roundTripData)
    expectNoDifference(restored.settings.layout, decoded.settings.layout)
  }
}
