// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import TatamiKit

// MARK: - OnboardingPracticeTopic

enum OnboardingPracticeTopic: Equatable {
  case layout
  case focus
  case switchWorkspace
  case borrow
  case returnBorrow
  case resumeWorkspace

  // MARK: Internal

  var symbol: String {
    switch self {
    case .layout: "rectangle.split.2x1"
    case .focus: "cursorarrow"
    case .switchWorkspace: "square.on.square"
    case .borrow: "rectangle.righthalf.inset.filled"
    case .returnBorrow: "arrow.uturn.backward"
    case .resumeWorkspace: "arrow.clockwise"
    }
  }

  var title: LocalizedStringResource {
    switch self {
    case .layout: "Arrange Your Windows"
    case .focus: "Change Window Focus"
    case .switchWorkspace: "Switch Workspaces"
    case .borrow: "Borrow"
    case .returnBorrow: "Return Borrowed Workspace"
    case .resumeWorkspace: "Resume Your Work"
    }
  }

  var action: LocalizedStringResource {
    switch self {
    case .layout: "Flip split"
    case .focus: "Next window"
    case .switchWorkspace: "Open Workspace"
    case .borrow: "Borrow"
    case .returnBorrow: "Return Borrowed Workspace"
    case .resumeWorkspace: "Open Workspace"
    }
  }

  var confirmation: LocalizedStringResource {
    switch self {
    case .layout: "Your windows changed layout."
    case .focus: "You changed the focused window."
    case .switchWorkspace: "You switched to another workspace."
    case .borrow: "Both workspaces are on screen."
    case .returnBorrow: "You returned the borrowed workspace."
    case .resumeWorkspace: "Your workspace and its layout are back."
    }
  }
}

// MARK: - OnboardingPracticeWorkspace

struct OnboardingPracticeWorkspace {
  let workspace: Workspace
  let tree: BSPNode<WindowKey>?

  var name: String {
    workspace.name
  }
}

// MARK: - OnboardingPracticeDisplays

struct OnboardingPracticeDisplays {
  let currentFrame: CGRect
  let targetFrame: CGRect
  let targetName: String
}

// MARK: - OnboardingPracticeDemonstration

struct OnboardingPracticeDemonstration: View {

  // MARK: Internal

  let topic: OnboardingPracticeTopic
  let replayCount: Int
  let host: OnboardingPracticeWorkspace?
  let target: OnboardingPracticeWorkspace?
  let focusedWindow: WindowKey?
  let actionLabel: LocalizedStringResource
  let shortcut: String?
  let borrowEdge: BorrowEdge
  let borrowFraction: Double
  let asksForBorrowEdge: Bool
  let displays: OnboardingPracticeDisplays?
  let targetIsVisible: Bool
  let canTry: Bool
  let onTry: () -> Void

  var body: some View {
    let showsResult = reduceMotion || phase == .after
    let showsDirectionChooser = !reduceMotion && (phase == .promptDirection || phase == .chooseDirection)
    let directionChosen = phase == .chooseDirection
    let activeCue: OnboardingInputCue =
      if directionChosen {
        .keyboard(borrowEdgeArrowSymbol)
      } else {
        shortcut.map(OnboardingInputCue.keyboard) ?? .click
      }
    let keyPressed = phase == .command || directionChosen

    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Label(
          showsDirectionChooser ? "Choose a side" : actionLabel,
          systemImage: showsDirectionChooser ? "arrow.left.and.right.square" : "cursorarrow.click",
        )
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
          Color.accentColor.opacity(keyPressed ? 0.20 : 0.08),
          in: .rect(cornerRadius: 7),
        )

        OnboardingInputDesk(cue: activeCue, pressed: keyPressed, compact: true)

        Spacer(minLength: 4)
      }

      HStack(alignment: .center, spacing: 9) {
        comparison("Before", after: false, directionChooser: nil)
        Image(systemName: "arrow.forward")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
          .padding(.bottom, 20)
        comparison(
          "After",
          after: showsResult,
          directionChooser: showsDirectionChooser ? (edge: borrowEdge, confirmed: directionChosen) : nil,
        )
      }
      .accessibilityElement(children: .combine)
      .accessibilityHint(Text(result))

      if topic == .focus {
        Text("You can cycle windows or jump directly in any direction (← ↑ ↓ →).")
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Button(action: onTry) {
        Text("Try on My Mac")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(OnboardingPracticePrimaryButtonStyle())
      .disabled(!canTry)
    }
    .task(id: Playback(replayCount: replayCount, reduceMotion: reduceMotion)) {
      guard !reduceMotion else { return }
      phase = .before
      do {
        try await Task.sleep(for: .milliseconds(600))
        withAnimation(OnboardingMotion.interaction) { phase = .command }
        if topic == .borrow, asksForBorrowEdge {
          try await Task.sleep(for: .milliseconds(500))
          withAnimation(OnboardingMotion.interaction) { phase = .promptDirection }
          try await Task.sleep(for: .milliseconds(650))
          withAnimation(OnboardingMotion.interaction) { phase = .chooseDirection }
          try await Task.sleep(for: .milliseconds(550))
        } else {
          try await Task.sleep(for: .milliseconds(390))
        }
        withAnimation(OnboardingMotion.transition) { phase = .after }
      } catch is CancellationError {
        return
      } catch {
        phase = .after
      }
    }
  }

  // MARK: Private

  private enum Phase {
    case before
    case command
    case promptDirection
    case chooseDirection
    case after
  }

  private struct Playback: Equatable {
    let replayCount: Int
    let reduceMotion: Bool
  }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var phase = Phase.before

  private var borrowEdgeArrowSymbol: String {
    switch borrowEdge {
    case .left: "←"
    case .right: "→"
    case .top: "↑"
    case .bottom: "↓"
    }
  }

  private var result: LocalizedStringResource {
    switch topic {
    case .layout:
      if case .branch(let branch)? = host?.tree, branch.split == .horizontal {
        "The windows move from one above the other to side by side."
      } else {
        "The windows move from side by side to one above the other."
      }

    case .focus: "Keyboard input goes to the highlighted window."

    case .switchWorkspace:
      displays == nil
        ? "The other workspace brings its apps and layout into view."
        : "The other workspace opens on its assigned display."

    case .borrow: "Both workspaces stay open, each with its own layout."

    case .returnBorrow: "The current workspace fills the display again."

    case .resumeWorkspace: "Your workspace and its layout are back."
    }
  }

  private func comparison(
    _ label: LocalizedStringResource,
    after: Bool,
    directionChooser: (edge: BorrowEdge, confirmed: Bool)?,
  ) -> some View {
    let showsTarget = after && (topic == .switchWorkspace || topic == .resumeWorkspace)
    let showsBorrowed = (topic == .borrow && after) || (topic == .returnBorrow && !after)
    let name = showsTarget ? target?.name : host?.name
    return VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .font(.callout.weight(.semibold))
        .foregroundStyle(.secondary)
      OnboardingPracticeDiagram(
        topic: topic,
        host: host,
        target: target,
        focusedWindow: focusedWindow,
        borrowEdge: borrowEdge,
        borrowFraction: borrowFraction,
        displays: displays,
        targetIsVisible: targetIsVisible,
        after: after,
        directionChooser: directionChooser,
      )
      .frame(height: 206)
      .accessibilityHidden(true)
      if let name {
        HStack(spacing: 4) {
          Text(name)
          if showsBorrowed, let target {
            Image(systemName: "plus")
              .foregroundStyle(.secondary)
            Text(target.name)
              .foregroundStyle(.teal)
          }
          if showsTarget, let displays {
            Label(displays.targetName, systemImage: "display")
              .foregroundStyle(.secondary)
          }
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

}

// MARK: - OnboardingPracticeDiagram

private struct OnboardingPracticeDiagram: View {

  // MARK: Internal

  let topic: OnboardingPracticeTopic
  let host: OnboardingPracticeWorkspace?
  let target: OnboardingPracticeWorkspace?
  let focusedWindow: WindowKey?
  let borrowEdge: BorrowEdge
  let borrowFraction: Double
  let displays: OnboardingPracticeDisplays?
  let targetIsVisible: Bool
  let after: Bool
  let directionChooser: (edge: BorrowEdge, confirmed: Bool)?

  var body: some View {
    GeometryReader { geometry in
      let area = CGRect(x: 9, y: 8, width: max(1, geometry.size.width - 18), height: max(1, geometry.size.height - 24))
      let (first, second) = monitorFrames(in: area)

      ZStack(alignment: .topLeading) {
        OnboardingMonitorShell(screen: first, focused: !after || !showsTwoDisplays, compact: true)
        if showsTwoDisplays {
          OnboardingMonitorShell(screen: second, focused: after, compact: true)
        }
        ForEach(tiles(first: first, second: second)) { tile in
          window(tile)
        }
        if let directionChooser {
          let firstContent = first.insetBy(dx: 4, dy: 4)
          let previewRegion = borrowedBlocks(in: firstContent).visitor
          if directionChooser.confirmed {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(Color.teal.opacity(0.18))
              .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                  .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                  .foregroundStyle(Color.teal.opacity(0.9))
              }
              .frame(width: previewRegion.width, height: previewRegion.height)
              .position(x: previewRegion.midX, y: previewRegion.midY)
              .transition(.opacity)
          }
          borrowDirectionOverlay(selectedEdge: directionChooser.confirmed ? directionChooser.edge : nil)
            .position(x: first.midX, y: first.midY)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
      }
    }
    .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 10))
  }

  // MARK: Private

  private struct Tile: Identifiable {
    let id: String
    let app: MacApp?
    let tint: Color
    let frame: CGRect
    var focused = false
    var visible = true
    var stackCount = 1
  }

  private var showsTwoDisplays: Bool {
    displays != nil
  }

  private func monitorFrames(in area: CGRect) -> (CGRect, CGRect) {
    guard let displays else { return (area, .zero) }
    let arrangement = displays.currentFrame.union(displays.targetFrame)
    let scale = min(area.width / arrangement.width, area.height / arrangement.height)
    func previewFrame(_ frame: CGRect) -> CGRect {
      // NSScreen grows upward while the preview grows downward.
      CGRect(
        x: area.midX + (frame.minX - arrangement.midX) * scale,
        y: area.midY + (arrangement.midY - frame.maxY) * scale,
        width: frame.width * scale,
        height: frame.height * scale,
      )
      .insetBy(dx: 2, dy: 2)
    }
    return (previewFrame(displays.currentFrame), previewFrame(displays.targetFrame))
  }

  private func tiles(first area: CGRect, second: CGRect) -> [Tile] {
    let firstContent = area.insetBy(dx: 4, dy: 4)
    let secondContent = second.insetBy(dx: 4, dy: 4)
    switch topic {
    case .layout,
         .focus:
      return workspaceTiles(host, in: firstContent, tint: .accentColor, fallbackCount: 2)

    case .switchWorkspace,
         .resumeWorkspace:
      return workspaceTiles(host, in: firstContent, tint: .accentColor, visible: showsTwoDisplays || !after)
        + workspaceTiles(
          target,
          in: showsTwoDisplays ? secondContent : firstContent,
          tint: .teal,
          visible: after || (showsTwoDisplays && targetIsVisible),
          isTarget: true,
        )

    case .borrow,
         .returnBorrow:
      let isBorrowed = (topic == .borrow) == after
      let blocks = borrowedBlocks(in: firstContent)
      return workspaceTiles(host, in: isBorrowed ? blocks.host : firstContent, tint: .accentColor)
        + workspaceTiles(target, in: blocks.visitor, tint: .teal, visible: isBorrowed, isTarget: true)
    }
  }

  private func leafSlots(in node: BSPNode<WindowKey>) -> [BSPLeaf<WindowKey>] {
    switch node {
    case .leaf(let leaf):
      [leaf]
    case .branch(let branch):
      leafSlots(in: branch.left) + leafSlots(in: branch.right)
    }
  }

  private func workspaceTiles(
    _ workspace: OnboardingPracticeWorkspace?,
    in area: CGRect,
    tint: Color,
    visible: Bool = true,
    isTarget: Bool = false,
    fallbackCount: Int = 1,
  ) -> [Tile] {
    let assignments = workspace?.workspace.apps ?? []
    let prefix = isTarget ? "target" : "host"
    if let tree = workspace?.tree {
      let layout = topic == .layout && after ? tree.applying(.toggleOrientation(branchPath: [])) : tree
      let leaves = leafSlots(in: layout)
      let visibleKeys = leaves.compactMap(\.topWindow)
      let before = visibleKeys.first { $0 == focusedWindow }
        ?? leaves.first { focusedWindow.map($0.contains) == true }?.topWindow
        ?? visibleKeys.first
      let selected = after ? visibleKeys.first { $0 != before } ?? before : before
      let frames = layout.frames(in: area, gap: 4)
      return leaves.compactMap { leaf in
        let activeKey: WindowKey? =
          if let selected, topic == .focus, leaf.contains(selected) {
            selected
          } else if let focusedWindow, leaf.contains(focusedWindow) {
            focusedWindow
          } else {
            leaf.topWindow
          }
        guard let key = activeKey, let frame = frames[key], frame.width > 1, frame.height > 1 else {
          return nil
        }
        return Tile(
          id: "\(prefix)-\(key.pid)-\(key.windowID)",
          app: assignments.first { $0.bundleIdentifier == key.bundleId }?.app,
          tint: tint,
          frame: frame,
          focused: topic == .focus && key == selected,
          visible: visible,
          stackCount: leaf.windowList.count,
        )
      }
    }

    let apps = Array(assignments.filter { $0.layout == .tiled }.prefix(3))
    let count = max(apps.count, fallbackCount)
    let stacked = topic == .layout && after
    let length = max(0, ((stacked ? area.height : area.width) - CGFloat(count - 1) * 4) / CGFloat(count))
    return (0 ..< count).map { index in
      let offset = CGFloat(index) * (length + 4)
      return Tile(
        id: "\(prefix)-\(index)",
        app: apps.indices.contains(index) ? apps[index].app : nil,
        tint: tint,
        frame: stacked
          ? CGRect(x: area.minX, y: area.minY + offset, width: area.width, height: length)
          : CGRect(x: area.minX + offset, y: area.minY, width: length, height: area.height),
        focused: topic == .focus && index == (after ? 1 : 0),
        visible: visible,
      )
    }
  }

  private func borrowDirectionOverlay(selectedEdge: BorrowEdge?) -> some View {
    VStack(spacing: 4) {
      if let targetName = target?.name {
        Text("Borrow “\(targetName)”")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)
      }
      VStack(spacing: 3) {
        directionBadge(.top, symbol: "arrow.up", selected: selectedEdge == .top)
        HStack(spacing: 3) {
          directionBadge(.left, symbol: "arrow.left", selected: selectedEdge == .left)
          directionBadge(.bottom, symbol: "arrow.down", selected: selectedEdge == .bottom)
          directionBadge(.right, symbol: "arrow.right", selected: selectedEdge == .right)
        }
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(.regularMaterial, in: .rect(cornerRadius: 10, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
    }
    .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
  }

  private func directionBadge(_: BorrowEdge, symbol: String, selected: Bool) -> some View {
    Image(systemName: symbol)
      .font(.system(size: 9.5, weight: .bold))
      .foregroundStyle(selected ? .white : .secondary)
      .frame(width: 22, height: 18)
      .background(
        selected ? Color.teal : Color.primary.opacity(0.08),
        in: .rect(cornerRadius: 5, style: .continuous),
      )
      .overlay {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
          .strokeBorder(selected ? Color.teal : Color.primary.opacity(0.12), lineWidth: 0.8)
      }
  }

  private func borrowedBlocks(in area: CGRect) -> (host: CGRect, visitor: CGRect) {
    let regions = borrowEdge.regions(in: area, fraction: min(0.9, max(0.1, borrowFraction)), gap: 5)
    return (regions.host, regions.borrower)
  }

  private func window(_ tile: Tile) -> some View {
    let shape = RoundedRectangle(cornerRadius: 6)
    return ViewThatFits {
      HStack(spacing: 4) {
        icon(tile.app)
        if let app = tile.app {
          Text(app.name)
            .font(.caption.weight(.medium))
            .lineLimit(1)
        }
      }
      .padding(.horizontal, 5)
      icon(tile.app)
      Color.clear
    }
    .foregroundStyle(.primary)
    .frame(width: tile.frame.width, height: tile.frame.height)
    .background(tile.tint.opacity(tile.focused ? 0.24 : 0.10), in: shape)
    .overlay {
      shape.strokeBorder(tile.tint.opacity(tile.focused ? 0.9 : 0.25), lineWidth: tile.focused ? 2 : 1)
    }
    .overlay(alignment: .topLeading) {
      if tile.stackCount > 1, tile.frame.width >= 54, tile.frame.height >= 36 {
        HStack(spacing: 2.5) {
          Image(systemName: "rectangle.stack.fill")
            .font(.system(size: 8.5, weight: .semibold))
          Text(verbatim: "\(tile.stackCount)")
            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(tile.tint)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(tile.tint.opacity(0.14), in: .capsule)
        .padding(4)
      }
    }
    .overlay(alignment: .topTrailing) {
      if tile.focused, tile.frame.width >= 58, tile.frame.height >= 38 {
        Image(systemName: "keyboard")
          .font(.caption2.weight(.semibold))
          .foregroundStyle(tile.tint)
          .padding(4)
      }
    }
    .position(x: tile.frame.midX, y: tile.frame.midY)
    .opacity(tile.visible ? 1 : 0)
  }

  @ContentBuilder
  private func icon(_ app: MacApp?) -> some View {
    if let app {
      AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
        .frame(width: 16, height: 16)
    } else {
      Image(systemName: "macwindow")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }

}

// MARK: - OnboardingPracticePrimaryButtonStyle

/// The HUD stays above other apps without becoming their key window. Paint the
/// primary action using the control accent so AppKit's inactive window tint
/// doesn't make an available action look disabled.
struct OnboardingPracticePrimaryButtonStyle: ButtonStyle {

  // MARK: Internal

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
    configuration.label
      .font(.callout.weight(.semibold))
      .foregroundStyle(isEnabled ? Color(nsColor: .alternateSelectedControlTextColor) : .secondary)
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .frame(minHeight: 34)
      .background {
        if isEnabled {
          shape.fill(Color(nsColor: .controlAccentColor).opacity(configuration.isPressed ? 0.76 : 1))
        } else {
          shape.fill(Color.primary.opacity(0.08))
        }
      }
      .overlay {
        if isFocused {
          shape.inset(by: -2).strokeBorder(Color.accentColor, lineWidth: 1.5)
        }
      }
      .contentShape(shape)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.955 : 1)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: configuration.isPressed)
  }

  // MARK: Private

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.isFocused) private var isFocused
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - OnboardingHUDHeader

struct OnboardingHUDHeader: View {
  let title: LocalizedStringResource
  let symbol: String
  let presentation: PracticePanelPresentation
  let replay: (() -> Void)?
  let dismiss: () -> Void

  var body: some View {
    let expanded = presentation != .practice
    HStack(spacing: expanded ? 12 : 9) {
      Image(systemName: symbol)
        .font((expanded ? Font.title3 : .callout).weight(.semibold))
        .foregroundStyle(Color.accentColor)
        .frame(width: expanded ? 46 : 32, height: expanded ? 46 : 32)
        .background(Color.accentColor.opacity(0.11), in: .rect(cornerRadius: expanded ? 14 : 10))
        .accessibilityHidden(true)
      Text(title)
        .font((expanded ? Font.title : .title3).weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 4)
      if let replay {
        OnboardingHUDIconButton("Replay Preview", symbol: "arrow.counterclockwise", action: replay)
      }
      OnboardingHUDIconButton("Dismiss", symbol: "xmark", action: dismiss)
    }
  }
}

// MARK: - OnboardingHUDIconButton

struct OnboardingHUDIconButton: View {

  // MARK: Lifecycle

  init(_ title: LocalizedStringResource, symbol: String, action: @escaping () -> Void) {
    self.title = title
    self.symbol = symbol
    self.action = action
  }

  // MARK: Internal

  var body: some View {
    Button(action: action) {
      Label(title, systemImage: symbol)
        .labelStyle(.iconOnly)
        .font(.caption.weight(.semibold))
        .foregroundStyle(hovered ? .primary : .secondary)
        .frame(width: 28, height: 28)
        .background(Color.primary.opacity(hovered ? 0.11 : 0.06), in: .circle)
        .contentShape(.circle)
    }
    .buttonStyle(.borderless)
    .help(Text(title))
    .onHover { hovered = $0 }
    .scaleEffect(hovered && !reduceMotion ? 1.04 : 1)
    .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: hovered)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovered = false

  private let title: LocalizedStringResource
  private let symbol: String
  private let action: () -> Void

}

// MARK: - OnboardingHUDConfirmation

struct OnboardingHUDConfirmation: View {
  let title: LocalizedStringResource

  var body: some View {
    Label {
      Text(title).font(.callout.weight(.medium))
    } icon: {
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(.green)
    }
    .fixedSize(horizontal: false, vertical: true)
  }
}
