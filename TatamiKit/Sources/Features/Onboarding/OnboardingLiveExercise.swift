// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import Foundation

extension AppSettings.Gestures {
  /// Practice only advertises a gesture when it can actually dispatch the
  /// requested command. Use the same mapping as the live input dispatcher.
  public func practiceGesture(for command: HotKeyAction) -> TrackpadGesture? {
    guard enabled else { return nil }
    for count in [3, 4] {
      for direction in GestureDirection.allCases {
        let gesture = TrackpadGesture(fingerCount: count, direction: direction)
        if action(for: gesture).hotKeyAction == command {
          return gesture
        }
      }
    }
    return nil
  }
}

// MARK: - OnboardingLiveExercise

public enum OnboardingLiveExercise: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case stackGroups
  case swap
  case resize
  case drag
  case zoom
  case unzoom
  case balance
  case resetLayout
  case mouseFollowsFocus
  case focusFollowsMouse
  case borrow
  case scratchpad
  case returnBorrow
  case alwaysOnTop
  case keepPosition
  case sharedApps
  case focusDisplay
  case workspaceChain
  case switchProfile
  case automaticProfile
  case shortcut
  case gesture
  case commandLine
  case hook
  case feedback

  // MARK: Public

  public static let guidedSequence: [Self] = [
    .stackGroups,
    .swap,
    .resize,
    .drag,
    .zoom,
    .unzoom,
    .balance,
    .resetLayout,
    .mouseFollowsFocus,
    .focusFollowsMouse,
    .scratchpad,
    .alwaysOnTop,
    .sharedApps,
    .workspaceChain,
    .focusDisplay,
    .switchProfile,
    .automaticProfile,
    .gesture,
  ]

  public var id: Self {
    self
  }

  public var title: LocalizedStringResource {
    switch self {
    case .stackGroups: "Stack Groups"
    case .swap: "Swap Windows"
    case .resize: "Resize Window"
    case .drag: "Drag a Window"
    case .zoom: "Zoom"
    case .unzoom: "Restore Split Layout"
    case .balance: "Balance Layout"
    case .resetLayout: "Reset Layout"
    case .mouseFollowsFocus: "Mouse follows focus (MFF)"
    case .focusFollowsMouse: "Focus follows mouse (FFM)"
    case .borrow: "Borrow"
    case .scratchpad: "Scratchpad"
    case .returnBorrow: "Return Borrowed Workspace"
    case .alwaysOnTop: "Always on Top"
    case .keepPosition: "Left untouched"
    case .sharedApps: "Shared Apps"
    case .focusDisplay: "Focus Next Display"
    case .workspaceChain: "Workspace Chains"
    case .switchProfile: "Switch Profile"
    case .automaticProfile: "Automatic Profile Switching"
    case .shortcut: "Keyboard Shortcuts"
    case .gesture: "Gestures"
    case .commandLine: "CLI Reference"
    case .hook: "Hooks"
    case .feedback: "Overlay"
    }
  }

  public var symbol: String {
    switch self {
    case .stackGroups: "rectangle.stack"
    case .swap,
         .drag: "arrow.left.arrow.right"
    case .resize,
         .zoom,
         .balance: "rectangle.split.2x1"
    case .unzoom: "arrow.down.right.and.arrow.up.left"
    case .resetLayout: "arrow.counterclockwise"
    case .mouseFollowsFocus,
         .focusFollowsMouse: "cursorarrow.motionlines"
    case .borrow,
         .scratchpad,
         .returnBorrow: "rectangle.righthalf.inset.filled"
    case .alwaysOnTop,
         .keepPosition,
         .sharedApps: "rectangle.on.rectangle"
    case .focusDisplay,
         .workspaceChain: "display.2"
    case .switchProfile,
         .automaticProfile: "square.stack.3d.up"
    case .shortcut: "keyboard"
    case .gesture: "hand.draw"
    case .commandLine: "terminal"
    case .hook: "bolt.circle"
    case .feedback: "rectangle.bottomthird.inset.filled"
    }
  }

  public var guidedCategoryTitle: LocalizedStringResource {
    switch self {
    case .stackGroups,
         .swap,
         .resize,
         .drag,
         .zoom,
         .unzoom,
         .balance,
         .resetLayout:
      "Tiling"
    case .mouseFollowsFocus,
         .focusFollowsMouse:
      "Focus & Mouse"
    case .borrow,
         .scratchpad,
         .returnBorrow:
      "Borrow"
    case .alwaysOnTop,
         .keepPosition,
         .sharedApps:
      "Window Rules"
    case .workspaceChain,
         .focusDisplay,
         .switchProfile,
         .automaticProfile:
      "Displays & Profiles"
    case .shortcut,
         .gesture,
         .commandLine,
         .hook,
         .feedback:
      "Controls & Automation"
    }
  }

  public static func exercises(for step: OnboardingStep) -> [Self] {
    switch step {
    case .tiling: [.stackGroups, .swap, .resize, .drag, .zoom, .balance, .resetLayout]
    case .focusAndCycling: [.mouseFollowsFocus, .focusFollowsMouse]
    case .borrow: [.borrow, .scratchpad, .returnBorrow]
    case .floating: [.keepPosition, .alwaysOnTop, .sharedApps]
    case .environment: [.switchProfile, .automaticProfile, .workspaceChain, .focusDisplay]
    case .controlsAndAutomation: [.shortcut, .gesture, .commandLine, .hook, .feedback]
    default: []
    }
  }

  public static func trialGesture(in gestures: AppSettings.Gestures) -> TrackpadGesture? {
    guard gestures.enabled else { return nil }
    return [3, 4].lazy.flatMap { count in
      GestureDirection.allCases.map { TrackpadGesture(fingerCount: count, direction: $0) }
    }.first { gesture in
      switch gestures.action(for: gesture) {
      case .nextWorkspace,
           .previousWorkspace,
           .recentWorkspace,
           .activateWorkspace: true
      default: false
      }
    }
  }

  public func layoutEdit<Window>(in tree: BSPNode<Window>) -> LayoutEditOp? {
    switch self {
    case .swap:
      guard
        let first = tree.windows.first,
        let a = tree.pathTo(window: first),
        let second = tree.windows.dropFirst().first(where: { tree.pathTo(window: $0) != a }),
        let b = tree.pathTo(window: second)
      else { return nil }
      return .swap(a: a, b: b)

    case .resize:
      guard case .branch(let branch) = tree else { return nil }
      return .setRatio(path: [], ratio: branch.ratio < 0.7 ? branch.ratio + 0.08 : branch.ratio - 0.08)

    case .balance:
      return .balance

    case .resetLayout:
      return .resetLayout

    default:
      return nil
    }
  }

  public func layoutLesson(
    for tree: BSPNode<WindowKey>,
    in area: CGRect,
    settings: AppSettings.Layout,
    excluding zoomed: Set<WindowKey> = [],
    observed: [CGWindowID: CGRect]? = nil,
  ) -> OnboardingLayoutLesson<WindowKey>? {
    let native = observed.map { frames in
      Dictionary(uniqueKeysWithValues: tree.windows.compactMap { key in
        frames[key.windowID].map { (key, $0) }
      })
    }
    return OnboardingLayoutLesson(
      exercise: self,
      tree: tree,
      area: area,
      settings: settings,
      bundleID: \.bundleId,
      zoomed: zoomed,
      observed: native,
    )
  }
}

// MARK: - OnboardingLayoutLesson

/// Preview, readiness, and the sandbox must all agree on which edits are
/// visible. A ratio change alone can round away or hit a window's minimum.
public struct OnboardingLayoutLesson<Window: Hashable & Sendable>: Equatable, Sendable {

  // MARK: Lifecycle

  init?(
    exercise: OnboardingLiveExercise,
    tree: BSPNode<Window>,
    area: CGRect,
    settings: AppSettings.Layout,
    bundleID: KeyPath<Window, String>,
    zoomed: Set<Window> = [],
    observed: [Window: CGRect]? = nil,
  ) {
    guard case .branch(let root) = tree, !area.isEmpty, let command = exercise.layoutEdit(in: tree) else { return nil }
    let examples: [LayoutEditOp]
    switch exercise {
    case .balance:
      // If growing one side is clamped, try the other side.
      let ratios = root.ratio >= 0.5 ? [0.34, 0.66] : [0.66, 0.34]
      examples = ratios.map { .setRatio(path: [], ratio: CGFloat($0)) }

    case .resetLayout:
      examples = [.toggleOrientation(branchPath: [])]

    default:
      return nil
    }
    let gap = CGFloat(settings.gapInner)
    let minimums = settings.minimumSizeByBundleId()
    func frames(_ input: BSPNode<Window>) -> [Window: CGRect] {
      let rendered = input.presentationFrames(
        in: area,
        gap: gap,
        fullscreenZoomed: zoomed,
        minimumSize: { minimums[$0[keyPath: bundleID]] ?? .zero },
      )
      guard let observed else { return rendered }
      return rendered.filter { observed[$0.key] != nil }
    }
    let original = frames(tree)
    for edit in [nil] + examples.map(Optional.some) {
      let start = edit.map { tree.applying($0) } ?? tree
      let startFrames = edit == nil ? original : frames(start)
      if edit != nil {
        guard visiblyChanged(original, startFrames), visiblyChanged(observed ?? original, startFrames) else { continue }
      }
      let result = start.applying(command, in: area, gap: gap, splitAxis: settings.splitType.bspSplitAxis(), excluding: zoomed)
      guard result != start else { continue }
      let resultFrames = frames(result)
      let actual = edit == nil ? (observed ?? original) : startFrames
      guard visiblyChanged(startFrames, resultFrames), visiblyChanged(actual, resultFrames) else { continue }
      before = start
      after = result
      beforeFrames = actual
      afterFrames = resultFrames
      preparation = edit
      return
    }
    return nil
  }

  // MARK: Public

  public let before: BSPNode<Window>
  public let after: BSPNode<Window>
  public let beforeFrames: [Window: CGRect]
  public let afterFrames: [Window: CGRect]
  public let preparation: LayoutEditOp?

}

private func visiblyChanged<ID>(_ before: [ID: CGRect], _ after: [ID: CGRect]) -> Bool {
  before.contains { id, old in
    guard let frame = after[id] else { return false }
    return abs(old.width - frame.width) > 2 || abs(old.height - frame.height) > 2
      || abs(old.minX - frame.minX) > 2 || abs(old.minY - frame.minY) > 2
  }
}

// MARK: - OnboardingExerciseSnapshot

public struct OnboardingExerciseSnapshot: Equatable, Sendable {
  public var workspace: Workspace.ID?
  public var profile: Profile.ID?
  public var display: DisplayName?
  public var displays: [DisplayName]
  public var activeWorkspaces: [DisplayName: Workspace.ID]
  public var layout: BSPNode<WindowKey>?
  public var layoutWorkArea: CGRect?
  public var zoomed: Set<WindowKey>
  public var windows: [CGWindowID: CGRect]
  public var windowStack = [CGWindowID]()
  public var windowNames = [CGWindowID: String]()
  public var windowAppIDs = [CGWindowID: String]()
  public var activeTileIDs = Set<CGWindowID>()
  public var displaysWithVisibleTiles = Set<DisplayName>()
  public var displayWorkAreas = [DisplayName: CGRect]()
  public var focused: WindowKey?
  public var pointer: CGPoint
  public var pointerDrivenFocusRevision: UInt64
  public var borrowed: Workspace.ID?
  public var borrowedWindows: Set<CGWindowID>
  public var sharedWindows: Set<CGWindowID>
  public var mirroredWindows: Set<CGWindowID>
  public var stackedWindows = Set<CGWindowID>()
  public var visibleWorkspaceWindows: Set<CGWindowID>
  public var chainMembers: Set<Workspace.ID>

  public var tiledFrames: [CGWindowID: CGRect] {
    Dictionary(uniqueKeysWithValues: (layout?.windows ?? []).compactMap { key in
      windows[key.windowID].map { (key.windowID, $0) }
    })
  }
}

// MARK: - OnboardingDiagramWindow

public struct OnboardingDiagramWindow: Identifiable, Equatable, Sendable {

  // MARK: Public

  public let id: CGWindowID
  public let frame: CGRect
  /// Uncovered rectangles available for the title. Geometry is in screen coordinates.
  public let labelRegions: [CGRect]

  /// Returns rendered window frames with hidden back-members of multi-window BSP
  /// leaves removed and every frame clamped inside its display's work area so
  /// minimum-height or occluded stacked windows never bleed past the monitor bezel.
  public static func normalizedFrames(
    for snapshot: OnboardingExerciseSnapshot,
    ids: Set<CGWindowID>,
  ) -> [CGWindowID: CGRect] {
    var frames = snapshot.windows.filter { ids.contains($0.key) }

    // Deduplicate stacked BSP leaves: each leaf represents one visual tile, so
    // only the frontmost non-mirrored member renders for that leaf.
    if let layout = snapshot.layout {
      var stackOrder = [CGWindowID: Int]()
      for (index, id) in snapshot.windowStack.enumerated() where stackOrder[id] == nil {
        stackOrder[id] = index
      }
      for leafWindows in stackedLeafGroups(in: layout) {
        let candidates = leafWindows.map(\.windowID).filter {
          frames[$0] != nil && !snapshot.mirroredWindows.contains($0)
        }
        guard candidates.count >= 2 else { continue }
        let frontID = candidates.min { lhs, rhs in
          let leftRank = stackOrder[lhs] ?? (snapshot.focused?.windowID == lhs ? -1 : Int.max)
          let rightRank = stackOrder[rhs] ?? (snapshot.focused?.windowID == rhs ? -1 : Int.max)
          return leftRank < rightRank
        }
        for id in candidates where id != frontID {
          frames[id] = nil
        }
      }
    }

    // Clamp rendered frames to their owning display work area so windows with
    // large macOS minimum dimensions never overflow the monitor bezel or stand.
    let screenFrames = snapshot.displayWorkAreas.values.filter { !$0.isEmpty && !$0.isInfinite }
    if !screenFrames.isEmpty {
      for (id, frame) in frames {
        guard !frame.isEmpty, !frame.isInfinite else { continue }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let owningScreen = screenFrames.max { lhs, rhs in
          let lhsArea = intersectionArea(frame, lhs)
          let rhsArea = intersectionArea(frame, rhs)
          if lhsArea != rhsArea {
            return lhsArea < rhsArea
          }
          return squaredDistance(center, CGPoint(x: lhs.midX, y: lhs.midY))
            > squaredDistance(center, CGPoint(x: rhs.midX, y: rhs.midY))
        }
        if let owningScreen {
          let clipped = frame.intersection(owningScreen)
          if !clipped.isEmpty {
            frames[id] = clipped
          }
        }
      }
    }

    return frames
  }

  /// Receives the ordered census, removes fully covered windows, and retains
  /// exposed regions for partially covered windows. Returns drawing order.
  public static func visibleWindows(
    frontToBack: [CGWindowID],
    frames: [CGWindowID: CGRect],
  ) -> [Self] {
    var foreground = [CGRect]()
    var visible = [Self]()
    for id in frontToBack {
      guard let frame = frames[id], !frame.isEmpty, !frame.isInfinite else { continue }
      let exposed = foreground.reduce([frame]) { regions, cover in
        regions.flatMap { exposedRegions(in: $0, behind: cover) }
      }
      if !exposed.isEmpty {
        visible.append(Self(id: id, frame: frame, labelRegions: exposed))
        foreground.append(frame)
      }
    }
    return visible.reversed()
  }

  // MARK: Private

  private static func stackedLeafGroups(in node: BSPNode<WindowKey>) -> [[WindowKey]] {
    switch node {
    case .leaf(let leaf):
      leaf.windowList.count >= 2 ? [leaf.windowList] : []
    case .branch(let branch):
      stackedLeafGroups(in: branch.left) + stackedLeafGroups(in: branch.right)
    }
  }

  private static func intersectionArea(_ a: CGRect, _ b: CGRect) -> CGFloat {
    let overlap = a.intersection(b)
    return overlap.isEmpty ? 0 : overlap.width * overlap.height
  }

  private static func squaredDistance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
    let dx = a.x - b.x
    let dy = a.y - b.y
    return dx * dx + dy * dy
  }

  private static func exposedRegions(in frame: CGRect, behind cover: CGRect) -> [CGRect] {
    let overlap = frame.intersection(cover)
    guard !overlap.isEmpty else { return [frame] }

    return [
      CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: overlap.minY - frame.minY),
      CGRect(x: frame.minX, y: overlap.maxY, width: frame.width, height: frame.maxY - overlap.maxY),
      CGRect(x: frame.minX, y: overlap.minY, width: overlap.minX - frame.minX, height: overlap.height),
      CGRect(x: overlap.maxX, y: overlap.minY, width: frame.maxX - overlap.maxX, height: overlap.height),
    ].filter { !$0.isEmpty }
  }

}

// MARK: - OnboardingLiveTrial

public struct OnboardingLiveTrial: Equatable, Identifiable, Sendable {

  // MARK: Lifecycle

  public init(id: UUID, exercise: OnboardingLiveExercise) {
    self.id = id
    self.exercise = exercise
  }

  // MARK: Public

  public let id: UUID
  public let exercise: OnboardingLiveExercise
  public var latest: OnboardingExerciseSnapshot?
  public var before: OnboardingExerciseSnapshot?
  public var observedInput = false
  public var hookSucceeded = false
  public var hookFailed = false
  public var pending = false
  public var permissionRequested = false
  public var didAutoPrepareLayout = false
  public var autoPrepareAttempts = 0
  public var createdStackGroupID: UUID?
  public var selectedBorrowWorkspace: Workspace.ID?
  public var copiedCommand = false

  public var completed: Bool {
    guard let before, let after = latest else { return false }
    let focusChanged = before.focused != after.focused
    let workspaceChanged = before.workspace != after.workspace && after.workspace != nil
      && !after.visibleWorkspaceWindows.isEmpty
    let changedSameLayout = before.workspace == after.workspace && before.tiledFrames.count >= 2
      && before.tiledFrames.keys == after.tiledFrames.keys
    switch exercise {
    case .stackGroups:
      if before.stackedWindows.count >= 2 {
        let touchedStack = before.focused.map { before.stackedWindows.contains($0.windowID) } == true
          || after.focused.map { after.stackedWindows.contains($0.windowID) } == true
        return observedInput && before.workspace == after.workspace && focusChanged && touchedStack
      }
      let reducedLeaves = before.layout.flatMap { beforeTree in
        after.layout.map { Self.leafCount(in: $0) < Self.leafCount(in: beforeTree) }
      } ?? false
      let grewStack = after.stackedWindows.count > before.stackedWindows.count || reducedLeaves
      return observedInput && changedSameLayout && before.layout != after.layout
        && after.layout?.hasAutomaticStacks == true && after.stackedWindows.count >= 2 && grewStack

    case .swap,
         .drag:
      return (exercise == .drag || observedInput)
        && changedSameLayout
        && Self.hasStructuralTileChange(before: before.layout, after: after.layout)
        && before.tiledFrames.contains { id, old in
          after.tiledFrames[id].map { !Self.near(old.origin, $0.origin) } == true
        }

    case .resize:
      return observedInput && changedSameLayout && before.tiledFrames.contains { id, old in
        after.tiledFrames[id].map { abs(old.width - $0.width) > 2 || abs(old.height - $0.height) > 2 } == true
      }

    case .balance,
         .resetLayout:
      guard let expectedLayout, after.layout == expectedLayout, before.layout != expectedLayout else { return false }
      return observedInput && changedSameLayout && visiblyChanged(before.tiledFrames, after.tiledFrames)

    case .zoom:
      return observedInput && before.workspace == after.workspace
        && after.zoomed.count > before.zoomed.count
        && before.tiledFrames != after.tiledFrames

    case .unzoom:
      return observedInput && before.workspace == after.workspace
        && after.zoomed.count < before.zoomed.count
        && (before.tiledFrames != after.tiledFrames || before.tiledFrames.count <= 1)

    case .mouseFollowsFocus:
      guard let focused = after.focused, let frame = after.windows[focused.windowID] else { return false }
      return focusChanged && observedInput && !Self.near(before.pointer, after.pointer)
        && Self.near(after.pointer, CGPoint(x: frame.midX, y: frame.midY))

    case .focusFollowsMouse:
      guard let focused = after.focused, let frame = after.windows[focused.windowID] else { return false }
      return focusChanged && before.pointerDrivenFocusRevision != after.pointerDrivenFocusRevision
        && !Self.near(before.pointer, after.pointer) && frame.contains(after.pointer)

    case .borrow:
      return before.borrowed != after.borrowed && after.borrowed != nil && !after.borrowedWindows.isEmpty

    case .scratchpad:
      return before.borrowed != after.borrowed && after.borrowed != nil
        && (!after.borrowedWindows.isEmpty || before.tiledFrames != after.tiledFrames)

    case .returnBorrow:
      return before.borrowed != nil && after.borrowed == nil
        && before.borrowedWindows.isDisjoint(with: after.windows.keys)

    case .alwaysOnTop:
      guard let id = before.focused?.windowID else { return false }
      return after.mirroredWindows.contains(id)

    case .keepPosition:
      guard let id = before.focused?.windowID, let original = before.tiledFrames[id], let current = after.windows[id]
      else { return false }
      return before.workspace == after.workspace && after.tiledFrames[id] == nil
        && Self.near(original.origin, current.origin)
        && abs(original.width - current.width) <= 2 && abs(original.height - current.height) <= 2

    case .sharedApps:
      return workspaceChanged && !before.sharedWindows.intersection(after.sharedWindows).isEmpty

    case .focusDisplay:
      guard
        let display = after.display,
        before.display?.matches(display) != true,
        let focus = after.focused,
        let frame = after.windows[focus.windowID],
        let targetArea = after.displayWorkAreas.first(where: { $0.key.matches(display) })?.value
      else { return false }
      return after.displays.count > 1 && focusChanged && targetArea.contains(CGPoint(x: frame.midX, y: frame.midY))

    case .workspaceChain:
      return workspaceChanged && after.displays.count > 1
        && after.activeWorkspaces
        .count(where: { after.displaysWithVisibleTiles.contains($0.key) && after.chainMembers.contains($0.value) }) >= 2

    case .switchProfile:
      return before.profile != after.profile && after.profile != nil && after.workspace != nil

    case .automaticProfile:
      return before.displays.count != after.displays.count && before.profile != after.profile && after.workspace != nil

    case .shortcut,
         .gesture,
         .commandLine,
         .feedback:
      return observedInput && workspaceChanged

    case .hook:
      return hookSucceeded && workspaceChanged
    }
  }

  public static func activationCommandPreview(_ name: String) -> String {
    "tatami workspace activate " + shellQuoted(name)
  }

  /// Returns the window list of the first automatically stacked leaf (2+ windows),
  /// if any exists in `node`.
  public static func firstStackedLeafWindows(in node: BSPNode<WindowKey>) -> [WindowKey]? {
    switch node {
    case .leaf(let leaf):
      leaf.windowList.count >= 2 ? leaf.windowList : nil
    case .branch(let branch):
      firstStackedLeafWindows(in: branch.left)
        ?? firstStackedLeafWindows(in: branch.right)
    }
  }

  public static func leafCount(in node: BSPNode<WindowKey>) -> Int {
    switch node {
    case .leaf:
      1
    case .branch(let branch):
      leafCount(in: branch.left) + leafCount(in: branch.right)
    }
  }

  /// Picks two windows from two distinct leaves (preferring unstacked leaves first)
  /// so stacking them always merges two separate tiles into one shared stack tile.
  public static func distinctLeafWindowPair(
    in node: BSPNode<WindowKey>,
    preferredBundles: Set<String>? = nil,
  ) -> [WindowKey] {
    var unstacked = [WindowKey]()
    var stacked = [WindowKey]()
    func visit(_ current: BSPNode<WindowKey>) {
      switch current {
      case .leaf(let leaf):
        let candidates = leaf.windowList.filter { key in
          preferredBundles.map { $0.contains(key.bundleId) } ?? true
        }
        guard let representative = candidates.first else { return }
        if leaf.windowList.count == 1 {
          unstacked.append(representative)
        } else {
          stacked.append(representative)
        }

      case .branch(let branch):
        visit(branch.left)
        visit(branch.right)
      }
    }
    visit(node)
    let ordered = unstacked + stacked
    var pair = [WindowKey]()
    for key in ordered {
      if !pair.contains(where: { $0.bundleId == key.bundleId }) {
        pair.append(key)
      }
      if pair.count == 2 {
        return pair
      }
    }
    for key in ordered where !pair.contains(key) {
      pair.append(key)
      if pair.count == 2 {
        return pair
      }
    }
    return pair
  }

  // MARK: Internal

  /// Captured when the user arms the lesson. An unrelated edit to the same
  /// windows cannot complete a Balance or Reset exercise.
  var expectedLayout: BSPNode<WindowKey>?

  // MARK: Private

  private enum StructuralNode: Equatable {
    indirect case branch(BSPNode<WindowKey>.SplitAxis, Self, Self)
    case leaf(Set<WindowKey>)
  }

  /// Returns true only when windows actually changed BSP tree positions, split
  /// orientation, or stack membership, ignoring split-ratio resizes and focus-order changes.
  private static func hasStructuralTileChange(
    before: BSPNode<WindowKey>?,
    after: BSPNode<WindowKey>?,
  ) -> Bool {
    guard let before, let after else { return false }
    guard Set(before.windows) == Set(after.windows) else { return false }
    return structuralNode(of: before) != structuralNode(of: after)
  }

  private static func structuralNode(of node: BSPNode<WindowKey>) -> StructuralNode {
    switch node {
    case .leaf(let leaf):
      .leaf(Set(leaf.windowList))
    case .branch(let branch):
      .branch(branch.split, structuralNode(of: branch.left), structuralNode(of: branch.right))
    }
  }

  private static func near(_ a: CGPoint, _ b: CGPoint) -> Bool {
    abs(a.x - b.x) <= 3 && abs(a.y - b.y) <= 3
  }

}

// MARK: - OnboardingPracticeHook

public enum OnboardingPracticeHook {
  public static let stdout = "Tatami"
  public static let command = ["/usr/bin/printf", "%s", stdout]

  public static var displayCommand: String {
    command.joined(separator: " ")
  }
}
