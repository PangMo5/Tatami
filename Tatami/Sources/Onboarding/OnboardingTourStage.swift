// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import TatamiKit

// MARK: - WorkspaceTourStage

struct WorkspaceTourStage: View {

  // MARK: Internal

  let moment: OnboardingTourTimeline.Moment
  let sceneTime: Double
  let marker: AppSettings.Marker
  let speed: Double
  let isSeeking: Bool
  let input: OnboardingInputCue?
  let followsWindowGesture: Bool

  var body: some View {
    let frame = TourStageFrame(
      moment: moment,
      sceneTime: sceneTime,
      reduceMotion: reduceMotion,
      followsWindowGesture: followsWindowGesture,
    )
    let drag = scene == .exercise(.drag)
      ? TourDragMotion(elapsed: sceneTime, released: moment.showsOutcome, reduceMotion: reduceMotion)
      : nil
    let monitors = frame.displays.isEmpty
      ? [TourStageFrame.Display(id: 0, area: CGRect(x: 0, y: 0, width: 1, height: 1), focused: false)]
      : frame.displays

    GeometryReader { geometry in
      let availableHeight = max(1, geometry.size.height - 34)
      let screenRatio = OnboardingTourLayout.display.width / OnboardingTourLayout.display.height
      let aspect = screenRatio * (monitors.count == 1 ? 1 : 0.87 / 0.46)
      let width = max(1, min(geometry.size.width - 22, availableHeight * aspect))
      let height = width / aspect
      let canvas = CGRect(
        x: (geometry.size.width - width) / 2,
        y: 9 + (availableHeight - height) / 2,
        width: width,
        height: height,
      )

      ZStack {
        ForEach(monitors) { monitor in
          let screen = place(monitor.area, in: canvas)
          OnboardingMonitorShell(screen: screen, focused: monitor.focused)
            .transition(.offset(x: 16).combined(with: .opacity))
            .accessibilityHidden(true)
          if let title = monitor.workspaceTitle {
            let displayTitle: LocalizedStringResource = monitor.id == 0 ? "First Display" : "Second Display"
            VStack(spacing: 3) {
              Text(displayTitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
              Text(title)
                .font(.caption.weight(.semibold))
                .contentTransition(.opacity)
            }
            .lineLimit(1)
            .frame(width: screen.width)
            .position(x: screen.midX, y: screen.maxY + 37)
            .accessibilityElement(children: .combine)
          }
        }
        windowContents(frame: frame, drag: drag, canvas: canvas)
          .frame(width: geometry.size.width, height: geometry.size.height)
          .mask {
            ZStack {
              ForEach(monitors) { monitor in
                let screen = place(monitor.area, in: canvas)
                RoundedRectangle(cornerRadius: 7)
                  .frame(width: screen.width, height: screen.height)
                  .position(x: screen.midX, y: screen.midY)
              }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
          }

        if frame.linked {
          Image(systemName: "link")
            .font(.callout.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .position(x: canvas.midX, y: canvas.midY)
            .transition(.scale(scale: 0.8).combined(with: .opacity))
            .accessibilityHidden(true)
        }
      }
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .animation(transition, value: scene)
    .animation(transition, value: moment.showsInput)
    .animation(transition, value: moment.showsSecondInput)
    .animation(transition, value: moment.showsOutcome)
    .animation(transition, value: moment.hasReturned)
  }

  // MARK: Private

  private enum DockItem {
    case notes
    case safari

    var title: LocalizedStringResource {
      self == .notes ? "Notes" : "Safari"
    }

    var symbol: String {
      self == .notes ? "note.text" : "safari.fill"
    }

    var tint: Color {
      self == .notes ? .yellow : .blue
    }
  }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var scene: OnboardingTourScene {
    moment.scene
  }

  private var transition: Animation? {
    isSeeking || reduceMotion ? nil : OnboardingMotion.transition.speed(speed)
  }

  private var dockItem: DockItem? {
    switch scene {
    case .followAppFocus: moment.showsInput && !moment.showsOutcome ? .safari : nil
    case .exercise(.keepPosition): moment.showsInput ? nil : .notes
    default: nil
    }
  }

  private var menuSelection: LocalizedStringResource? {
    if scene == .exercise(.scratchpad), moment.pressesInput {
      return moment.showsOutcome ? "Close Scratchpad" : "Open Scratchpad"
    }
    guard input == .click, moment.showsInput, !moment.showsOutcome else { return nil }
    switch scene {
    case .planning,
         .recentWorkspace,
         .exercise(.sharedApps): return "Planning"
    case .cyclingRules,
         .continuing: return "Writing"
    case .exercise(.borrow): return "Borrow References"
    case .exercise(.returnBorrow): return "Return References"
    case .exercise(.switchProfile) where moment.showsSecondInput: return "Laptop"
    case .exercise(.workspaceChain): return "Writing"
    default: return nil
    }
  }

  private var showsStackGroupSettingsCue: Bool {
    scene == .exercise(.stackGroups) && moment.showsInput && !moment.showsOutcome
  }

  private var layoutButtonCue: LocalizedStringResource? {
    guard input == .click, moment.pressesInput else { return nil }
    switch scene {
    case .exercise(.resize): return moment.showsSecondInput ? "Grow window" : "Flip split"
    case .exercise(.balance): return "Balance layout"
    case .exercise(.resetLayout): return "Reset layout"
    default: return nil
    }
  }

  private func windowContents(frame: TourStageFrame, drag: TourDragMotion?, canvas: CGRect) -> some View {
    ZStack {
      if let borrowed = frame.borrowed {
        let area = place(borrowed, in: canvas)
        RoundedRectangle(cornerRadius: 9)
          .fill(.teal.opacity(0.13))
          .frame(width: area.width, height: area.height)
          .position(x: area.midX, y: area.midY)
          .transition(.opacity)
          .accessibilityHidden(true)
      }

      ForEach(frame.tiles) { tile in
        let isDragged = drag?.isHolding == true && tile.kind == .draft
        let area = place(tile.area, in: canvas)
        let offset = isDragged ? (drag?.translation ?? .zero) : .zero
        let isStackedFront = frame.stackedOutline && tile.focused && (tile.kind == .outline || tile.kind == .outlineSecond)
        ZStack {
          if isStackedFront {
            RoundedRectangle(cornerRadius: 9)
              .fill(Color.indigo.opacity(0.14))
              .overlay {
                RoundedRectangle(cornerRadius: 9)
                  .strokeBorder(Color.indigo.opacity(0.45), lineWidth: 1)
              }
              .frame(width: max(1, area.width - 12), height: area.height)
              .offset(y: -6)
              .accessibilityHidden(true)
          }
          WelcomeSampleWindow(kind: tile.kind, isFocused: tile.focused)
            .frame(width: area.width, height: area.height)
            .overlay {
              if tile.untouched {
                RoundedRectangle(cornerRadius: 9)
                  .strokeBorder(
                    Color.secondary.opacity(0.65),
                    style: StrokeStyle(lineWidth: 1.4, dash: [5, 3]),
                  )
              }
            }
            .overlay(alignment: .topTrailing) {
              if isStackedFront {
                Label("Outline · 2", systemImage: "rectangle.stack.fill")
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(Color(hex: marker.stackColorHex) ?? .green)
                  .padding(.horizontal, 7)
                  .padding(.vertical, 3)
                  .background(.regularMaterial, in: .capsule)
                  .padding(.trailing, 6)
                  .padding(.top, 4)
              } else if tile.untouched {
                Image(systemName: "rectangle.dashed")
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(.secondary)
                  .padding(5)
                  .background(.regularMaterial, in: .circle)
                  .padding(.trailing, 5)
                  .padding(.top, 4)
              }
            }
            .overlay(alignment: marker.corner.onboardingAlignment) {
              OnboardingWindowMarkers(
                kinds: tile.markers,
                marker: marker,
                scale: canvas.width / OnboardingTourLayout.display.width,
              )
            }
        }
        .opacity(isDragged ? 0.8 : 1)
        .position(x: area.midX + offset.width * canvas.width, y: area.midY + offset.height * canvas.height)
        .zIndex(isDragged || tile.upperLayer ? 2 : tile.focused ? 1 : 0)
        .transition(.opacity)
      }

      if let drag, let zone = drag.zone {
        let outline = OnboardingTourDrag.area(of: .outline, afterDrop: false)
        let area = place(zone.highlightRect(in: outline), in: canvas)
        DragPreviewHighlight(zone: zone)
          .frame(width: area.width, height: area.height)
          .position(x: area.midX, y: area.midY)
          .zIndex(3)
          .accessibilityHidden(true)
      }

      if scene == .cycleWindow, moment.showsInput, !moment.showsOutcome {
        HStack(spacing: 9) {
          switcherIcon("pencil.line", selected: false)
          switcherIcon("list.bullet.indent", selected: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: .rect(cornerRadius: 13))
        .position(x: canvas.midX, y: canvas.midY)
        .zIndex(3)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
        .accessibilityHidden(true)
      }

      if scene == .exercise(.stackGroups), moment.showsOutcome, !moment.hasReturned, moment.pressesInput {
        let stackColor = Color(hex: marker.stackColorHex) ?? .green
        HStack(spacing: 9) {
          switcherIcon("list.bullet.indent", selected: false, stackColor: stackColor)
          switcherIcon("list.bullet.rectangle", selected: true, stackColor: stackColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: .rect(cornerRadius: 13))
        .position(x: canvas.midX, y: canvas.midY)
        .zIndex(3)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
        .accessibilityHidden(true)
      }

      if let dockItem {
        sampleDock(dockItem, canvas: canvas)
          .zIndex(3)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
      if let menuSelection {
        sampleWorkspaceMenu(menuSelection)
          .position(x: canvas.minX + canvas.width * (frame.displays.count > 1 ? 0.23 : 0.50), y: canvas.minY + 46)
          .zIndex(3)
          .transition(.opacity)
      }
      if showsStackGroupSettingsCue {
        sampleSettingsCard(title: "Stack Groups", detail: "Outline")
          .position(x: canvas.midX, y: canvas.midY)
          .zIndex(3)
          .transition(.scale(scale: 0.94).combined(with: .opacity))
      }
      if let layoutButtonCue {
        Label(layoutButtonCue, systemImage: "cursorarrow.click")
          .font(.caption.weight(.semibold))
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(.regularMaterial, in: .capsule)
          .position(x: canvas.midX, y: canvas.midY)
          .zIndex(3)
          .accessibilityHidden(true)
      }

      if let pointer = drag?.pointer ?? frame.pointer {
        Image(systemName: "cursorarrow")
          .font(.callout.weight(.semibold))
          .foregroundStyle(Color.primary)
          .shadow(color: Color(nsColor: .windowBackgroundColor), radius: 1)
          .scaleEffect(drag?.isHolding == true ? 0.92 : 1, anchor: .topLeading)
          .position(x: canvas.minX + pointer.x * canvas.width, y: canvas.minY + pointer.y * canvas.height)
          .zIndex(4)
          .animation(input == .click ? transition : nil, value: pointer)
          .transition(.opacity)
          .accessibilityHidden(true)
      }
    }
  }

  private func sampleDock(_ selected: DockItem, canvas: CGRect) -> some View {
    HStack(spacing: 5) {
      Image(systemName: "folder.fill")
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Color.accentColor)
        .frame(width: 31, height: 27)
        .background(.black.opacity(0.20), in: .rect(cornerRadius: 6))
      ForEach([DockItem.safari, .notes], id: \.self) { item in
        Image(systemName: item.symbol)
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(item.tint)
          .frame(width: 31, height: 27)
          .background(.black.opacity(0.2), in: .rect(cornerRadius: 6))
          .overlay {
            if item == selected {
              RoundedRectangle(cornerRadius: 6).strokeBorder(item.tint.opacity(0.8))
            }
          }
          .overlay(alignment: .top) {
            if item == selected {
              Text(item.title)
                .font(.caption2.weight(.medium)).fixedSize().padding(.horizontal, 7).padding(.vertical, 3)
                .background(.regularMaterial, in: .capsule)
                .offset(y: -19)
            }
          }
          .overlay(alignment: .bottomTrailing) {
            if item == selected {
              Image(systemName: "cursorarrow")
                .font(.caption2.weight(.bold))
                .shadow(color: .black.opacity(0.45), radius: 1)
                .offset(x: 3, y: 4)
            }
          }
      }
    }
    .padding(4)
    .background(.regularMaterial, in: .rect(cornerRadius: 8))
    .position(x: canvas.midX, y: canvas.maxY - 26)
    .accessibilityHidden(true)
  }

  private func sampleWorkspaceMenu(_ selection: LocalizedStringResource) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Label("Tatami", systemImage: "square.3.layers.3d")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
      Label(selection, systemImage: "cursorarrow.click")
        .font(.caption.weight(.medium))
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.24), in: .rect(cornerRadius: 5))
    }
    .padding(7)
    .background(.regularMaterial, in: .rect(cornerRadius: 9))
    .accessibilityHidden(true)
  }

  private func sampleSettingsCard(title: LocalizedStringResource, detail: LocalizedStringResource) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Label(title, systemImage: "rectangle.stack")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
      Label(detail, systemImage: "checkmark.circle.fill")
        .font(.caption.weight(.medium))
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.14), in: .rect(cornerRadius: 6))
    }
    .padding(9)
    .background(.regularMaterial, in: .rect(cornerRadius: 10))
    .overlay {
      RoundedRectangle(cornerRadius: 10)
        .strokeBorder(Color.primary.opacity(0.12))
    }
    .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
    .accessibilityHidden(true)
  }

  private func switcherIcon(_ symbol: String, selected: Bool, stackColor: Color? = nil) -> some View {
    Image(systemName: symbol)
      .font(.system(size: 23, weight: .medium))
      .foregroundStyle(selected ? Color.white : Color.accentColor)
      .frame(width: 47, height: 43)
      .background(selected ? Color.accentColor : Color.primary.opacity(0.06), in: .rect(cornerRadius: 7))
      .overlay(alignment: .bottomTrailing) {
        if let stackColor {
          Circle()
            .fill(stackColor)
            .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 0.6))
            .frame(width: 8, height: 8)
            .padding(4)
        }
      }
  }

  private func place(_ area: CGRect, in canvas: CGRect) -> CGRect {
    CGRect(
      x: canvas.minX + area.minX * canvas.width,
      y: canvas.minY + area.minY * canvas.height,
      width: area.width * canvas.width,
      height: area.height * canvas.height,
    )
  }

}

// MARK: - TourDragMotion

private struct TourDragMotion {

  // MARK: Internal

  let elapsed: Double
  let released: Bool
  let reduceMotion: Bool

  var isHolding: Bool {
    !released && elapsed >= 0.28
  }

  var pointer: CGPoint {
    if released || elapsed >= 1.77 {
      return OnboardingTourDrag.releasePoint
    }
    if reduceMotion {
      if elapsed >= 1.14 {
        return OnboardingTourDrag.releasePoint
      }
      return elapsed >= 0.78 ? OnboardingTourDrag.hoverPoint : OnboardingTourDrag.grabPoint
    }
    if elapsed < 0.28 {
      return travel(from: CGPoint(x: 0.65, y: 0.70), to: OnboardingTourDrag.grabPoint, since: 0, for: 0.28)
    }
    if elapsed < 0.86 {
      return travel(from: OnboardingTourDrag.grabPoint, to: OnboardingTourDrag.hoverPoint, since: 0.28, for: 0.58)
    }
    if elapsed < 1.14 {
      return OnboardingTourDrag.hoverPoint
    }
    return travel(from: OnboardingTourDrag.hoverPoint, to: OnboardingTourDrag.releasePoint, since: 1.14, for: 0.63)
  }

  var translation: CGSize {
    CGSize(width: pointer.x - OnboardingTourDrag.grabPoint.x, height: pointer.y - OnboardingTourDrag.grabPoint.y)
  }

  var zone: DropZone? {
    isHolding ? OnboardingTourDrag.target(at: pointer) : nil
  }

  // MARK: Private

  private func travel(from: CGPoint, to: CGPoint, since start: Double, for duration: Double) -> CGPoint {
    let t = min(max((elapsed - start) / duration, 0), 1)
    let spring = OnboardingMotion.panel
    let settlingTime = spring.settlingDuration(target: 1.0, epsilon: 0.002)
    let progress = t == 1 ? 1 : spring.value(target: 1.0, time: t * settlingTime)
    return CGPoint(x: from.x + (to.x - from.x) * progress, y: from.y + (to.y - from.y) * progress)
  }

}

// MARK: - TourStageFrame

private struct TourStageFrame {

  // MARK: Lifecycle

  init(moment: OnboardingTourTimeline.Moment, sceneTime: Double, reduceMotion: Bool, followsWindowGesture: Bool) {
    followMouseDestination = followsWindowGesture ? .outline : .draft
    let after = moment.showsOutcome
    switch moment.scene {
    case .writing:
      writing()

    case .continuing:
      displayPair(primary: after ? .writing : .planning, secondary: .references, focusRight: false)
      linked = false

    case .planning:
      switchWorkspace(toPlanning: after)

    case .cyclingRules:
      switchWorkspace(toPlanning: !after)

    case .followAppFocus:
      switchFromPlanningToReferences(after: after)

    case .recentWorkspace:
      switchFromPlanningToReferences(after: !after)

    case .autoTile:
      let focus: Window = after ? .outlineSecond : moment.showsInput ? .outline : .draft
      tiles = layout(after ? Self.outlineSecondTree : Self.writingTree, focus: focus)
      if !moment.showsSecondInput, !after {
        pointer = CGPoint(x: 0.71, y: 0.31)
      }

    case .split:
      let tree = after ? Self.flippedTree : moment.showsInput ? Self.writingTree : Self.stackedOutlineTree
      tiles = layout(
        tree,
        focus: moment.showsInput ? .outline : .outlineSecond,
        stacked: moment.showsInput ? [] : [.outline, .outlineSecond],
      )
      stackedOutline = !moment.showsInput
      if !moment.showsInput {
        pointer = closeButton(in: Self.stackedOutlineTree, window: .outlineSecond)
      }

    case .cycleWindow:
      writing(focus: after ? .outline : .draft)

    case .directionalFocus:
      let selected = after
        ? Self.writingTree.directionalNeighbor(
          of: .outline,
          direction: .west,
          in: OnboardingTourLayout.workArea,
          gap: OnboardingTourLayout.gap,
        ) ?? .outline
        : .outline
      writing(focus: selected)

    case .windowGesture:
      writing(focus: after ? .outline : .draft)

    case .borrowFocus:
      showBorrowed(focus: after ? followMouseDestination : .reference)
      if let host = tiles.first(where: { $0.kind == followMouseDestination }) {
        pointer = CGPoint(x: host.area.midX, y: host.area.midY)
      }

    case .exercise(let exercise):
      show(exercise, moment: moment, sceneTime: sceneTime, reduceMotion: reduceMotion)
    }
  }

  // MARK: Internal

  typealias Window = WelcomeSampleWindow.Kind

  struct Tile: Identifiable {
    let kind: Window
    let area: CGRect
    var focused = false
    var upperLayer = false
    var untouched = false
    var markers = [OnboardingWindowMarkerKind]()

    var id: Window {
      kind
    }
  }

  struct Display: Identifiable {
    let id: Int
    let area: CGRect
    let focused: Bool
    var workspaceTitle: LocalizedStringResource?
  }

  var tiles = [Tile]()
  var displays = [Display]()
  var borrowed: CGRect?
  var pointer: CGPoint?
  var linked = false
  var stackedOutline = false

  // MARK: Private

  private enum DesktopWorkspace {
    case writing
    case planning
    case references

    var title: LocalizedStringResource {
      switch self {
      case .writing: "Writing"
      case .planning: "Planning"
      case .references: "References"
      }
    }
  }

  private static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
  private static let leftDisplay = CGRect(x: 0, y: 0.065, width: 0.46, height: 0.87)
  private static let rightDisplay = CGRect(x: 0.54, y: 0.065, width: 0.46, height: 0.87)
  private static let accessory = CGRect(x: 0.64, y: 0.55, width: 0.30, height: 0.36)
  private static let writingTree = BSPNode<Window>.branch(.init(
    split: .vertical,
    ratio: 0.5,
    left: .leaf(.draft),
    right: .leaf(.outline),
  ))
  private static let flippedTree = writingTree.togglingSplit(at: .outline)
  private static let outlineSecondTree = OnboardingTourLayout.inserting(.outlineSecond, near: .outline, in: writingTree)
  private static let stackedOutlineTree = OnboardingTourLayout.stacking([.outline, .outlineSecond], in: outlineSecondTree)

  private let followMouseDestination: Window

  private mutating func show(
    _ exercise: OnboardingLiveExercise,
    moment: OnboardingTourTimeline.Moment,
    sceneTime: Double,
    reduceMotion: Bool,
  ) {
    let after = moment.showsOutcome && !moment.hasReturned
    switch exercise {
    case .stackGroups:
      let stacked = moment.showsOutcome
      let focused: Window =
        if !stacked {
          .outlineSecond
        } else if moment.hasReturned {
          .outlineSecond
        } else {
          .outline
        }
      tiles = layout(
        stacked ? Self.stackedOutlineTree : Self.outlineSecondTree,
        focus: focused,
        stacked: stacked ? [.outline, .outlineSecond] : [],
      )
      stackedOutline = stacked

    case .swap:
      let tree = Self.flippedTree
      let swapped = exercise.layoutEdit(in: tree).map { tree.applying($0) } ?? tree
      tiles = layout(after ? swapped : tree, focus: .outline)

    case .drag:
      let focusDraft = sceneTime >= 0.28 || after
      tiles = [
        Tile(kind: .outline, area: OnboardingTourDrag.area(of: .outline, afterDrop: after), focused: !focusDraft),
        Tile(kind: .draft, area: OnboardingTourDrag.area(of: .draft, afterDrop: after), focused: focusDraft),
      ]

    case .resize,
         .balance,
         .resetLayout:
      tiles = layout(OnboardingTourLayout.sizingExample(from: Self.writingTree, at: moment), focus: .draft)

    case .zoom:
      tiles = layout(Self.writingTree, focus: .draft, zoomed: after ? [.draft] : [])

    case .unzoom:
      tiles = layout(Self.writingTree, focus: .draft, zoomed: after ? [] : [.draft])

    case .mouseFollowsFocus,
         .focusFollowsMouse:
      let mff = exercise == .mouseFollowsFocus
      let otherWindow: Window = followMouseDestination == .outline ? .draft : .outline
      let source = mff ? followMouseDestination : otherWindow
      let target = mff ? otherWindow : followMouseDestination
      let frames = Self.writingTree.frames(in: OnboardingTourLayout.workArea, gap: OnboardingTourLayout.gap)
      if
        let initial = frames[source].map(OnboardingTourLayout.normalized),
        let destination = frames[target].map(OnboardingTourLayout.normalized)
      {
        let from = CGPoint(x: initial.midX, y: initial.midY)
        let to = CGPoint(x: destination.midX, y: destination.midY)
        if mff {
          writing(focus: after ? target : source)
          pointer = after ? to : from
        } else {
          let motion = min(max((sceneTime - moment.scene.inputTime) / (moment.scene.actionTime - moment.scene.inputTime), 0), 1)
          let fraction = reduceMotion ? (after ? 1.0 : 0.0) : motion
          let current = CGPoint(x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction)
          writing(focus: destination.contains(current) ? target : source)
          pointer = current
        }
      }

    case .borrow,
         .scratchpad,
         .returnBorrow:
      if (exercise == .returnBorrow) != after {
        let focus: Window =
          switch exercise {
          case .scratchpad: .researchNotes
          case .borrow: .reference
          default: followMouseDestination
          }
        showBorrowed(scratchpad: exercise == .scratchpad, focus: focus)
      } else {
        writing(focus: followMouseDestination)
      }

    case .keepPosition:
      writing(stacked: after, focus: .draft)
      if moment.showsInput {
        addUntouchedAccessory()
      }

    case .alwaysOnTop:
      writing(stacked: true, focus: after ? .outline : moment.showsInput ? nil : .draft)
      if moment.showsInput {
        addAccessory(focused: !after, markers: [.floating])
      } else {
        addUntouchedAccessory()
      }
      if moment.showsSecondInput, !after {
        pointer = CGPoint(x: 0.32, y: 0.72)
      }

    case .sharedApps:
      if after {
        switchWorkspace(toPlanning: true)
      } else {
        writing(stacked: true, focus: .outline)
      }
      addAccessory(markers: [.shared, .floating])

    case .workspaceChain:
      displayPair(primary: after ? .writing : .references, secondary: after ? .planning : nil)
      linked = after

    case .focusDisplay:
      displayPair(secondary: .planning, focusRight: after)
      linked = true

    case .switchProfile:
      switchWorkspace(toPlanning: !after)
      if !moment.showsInput {
        addAccessory(markers: [.shared, .floating])
        pointer = CGPoint(x: Self.accessory.minX + 0.022, y: Self.accessory.minY + 0.029)
      }

    case .automaticProfile:
      if after {
        displayPair(primary: .references)
      } else {
        writing()
      }

    case .commandLine:
      displayPair(primary: .writing, secondary: after ? .references : .planning, focusRight: true)
      linked = true

    case .hook:
      displayPair(primary: after ? .planning : .writing, secondary: .references, focusRight: false)
      linked = false

    case .shortcut,
         .feedback:
      switchWorkspace(toPlanning: after)

    case .gesture:
      switchFromPlanningToReferences(after: after)
    }
  }

  private mutating func addAccessory(
    focused: Bool = false,
    markers: [OnboardingWindowMarkerKind] = [],
  ) {
    tiles.append(Tile(
      kind: .researchNotes,
      area: Self.accessory,
      focused: focused,
      upperLayer: true,
      markers: markers,
    ))
  }

  private mutating func addUntouchedAccessory() {
    tiles.append(Tile(
      kind: .researchNotes,
      area: Self.accessory,
      focused: false,
      upperLayer: false,
      untouched: true,
    ))
  }

  private func closeButton(in tree: BSPNode<Window>, window: Window) -> CGPoint? {
    tree.frames(in: OnboardingTourLayout.workArea, gap: OnboardingTourLayout.gap)[window].map { frame in
      let area = OnboardingTourLayout.normalized(frame)
      return CGPoint(x: area.minX + 0.016, y: area.minY + 0.027)
    }
  }

  private mutating func writing(ratio: CGFloat = 0.5, stacked: Bool = false, focus: Window? = .draft) {
    tiles = pair(.draft, .outline, ratio: ratio, stacked: stacked, focus: focus)
  }

  private mutating func switchWorkspace(toPlanning: Bool) {
    if toPlanning {
      tiles = pair(.calendar, .reminders, focus: .calendar)
    } else {
      writing()
    }
  }

  private mutating func switchFromPlanningToReferences(after: Bool) {
    tiles = after
      ? pair(.reference, .researchNotes, focus: .reference)
      : pair(.calendar, .reminders, focus: .calendar)
  }

  private mutating func showBorrowed(scratchpad: Bool = false, focus: Window) {
    let split = BorrowEdge.right.regions(
      in: OnboardingTourLayout.workArea,
      fraction: CGFloat(AppSettings.Switching().borrowFraction),
      gap: OnboardingTourLayout.gap,
    )
    let host = OnboardingTourLayout.normalized(split.host)
    let reference = OnboardingTourLayout.normalized(split.borrower)
    borrowed = reference
    tiles = pair(.draft, .outline, in: host, focus: focus)
    if scratchpad {
      tiles.append(Tile(
        kind: .researchNotes,
        area: reference,
        focused: focus == .researchNotes,
        markers: [.borrowed(symbol: "tray.full")],
      ))
    } else {
      tiles += pair(
        .reference,
        .researchNotes,
        in: reference,
        stacked: true,
        focus: focus,
        markers: [.borrowed(symbol: "books.vertical")],
      )
    }
  }

  private mutating func displayPair(
    primary: DesktopWorkspace = .writing,
    secondary: DesktopWorkspace? = nil,
    focusRight: Bool = false,
  ) {
    displays = [
      Display(id: 0, area: Self.leftDisplay, focused: !focusRight, workspaceTitle: primary.title),
      Display(id: 1, area: Self.rightDisplay, focused: focusRight, workspaceTitle: secondary?.title ?? "No Workspace"),
    ]
    tiles = onDisplay(desktopTiles(for: primary, focused: !focusRight), Self.leftDisplay)
    if let secondary {
      tiles += onDisplay(desktopTiles(for: secondary, focused: focusRight), Self.rightDisplay)
    }
  }

  private func desktopTiles(for workspace: DesktopWorkspace, focused: Bool) -> [Tile] {
    switch workspace {
    case .writing:
      layout(Self.writingTree, focus: focused ? .draft : nil)
    case .planning:
      pair(.calendar, .reminders, focus: focused ? .calendar : nil)
    case .references:
      pair(.reference, .researchNotes, focus: focused ? .reference : nil)
    }
  }

  private func onDisplay(_ tiles: [Tile], _ display: CGRect) -> [Tile] {
    tiles.map { tile in
      let local = tile.area
      return Tile(
        kind: tile.kind,
        area: CGRect(
          x: display.minX + local.minX * display.width,
          y: display.minY + local.minY * display.height,
          width: local.width * display.width,
          height: local.height * display.height,
        ),
        focused: tile.focused,
      )
    }
  }

  private func pair(
    _ first: Window,
    _ second: Window,
    in area: CGRect = Self.whole,
    ratio: CGFloat = 0.5,
    stacked: Bool = false,
    focus: Window?,
    markers: [OnboardingWindowMarkerKind] = [],
  ) -> [Tile] {
    let tree = BSPNode<Window>.branch(.init(
      split: stacked ? .horizontal : .vertical,
      ratio: ratio,
      left: .leaf(first),
      right: .leaf(second),
    ))
    return layout(tree, in: area, focus: focus, extraMarkers: markers)
  }

  private func layout(
    _ tree: BSPNode<Window>,
    in area: CGRect = Self.whole,
    focus: Window?,
    zoomed: Set<Window> = [],
    stacked: Set<Window> = [],
    extraMarkers: [OnboardingWindowMarkerKind] = [],
  ) -> [Tile] {
    let points = area == Self.whole ? OnboardingTourLayout.workArea : OnboardingTourLayout.points(area)
    let frames = tree.presentationFrames(in: points, gap: OnboardingTourLayout.gap, fullscreenZoomed: zoomed)
    return tree.windows.compactMap { window in
      frames[window].map {
        var badges = extraMarkers
        if zoomed.contains(window), window == focus {
          badges.append(.fullscreen)
        }
        if stacked.contains(window) {
          badges.append(.stacked)
        }
        return Tile(
          kind: window,
          area: OnboardingTourLayout.normalized($0),
          focused: window == focus,
          upperLayer: zoomed.contains(window),
          markers: badges,
        )
      }
    }
  }

}
