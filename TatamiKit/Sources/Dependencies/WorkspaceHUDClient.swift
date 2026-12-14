// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import Dependencies
import DependenciesMacros
import Observation
import SwiftUI

// MARK: - WindowSwitcherInteraction

public enum WindowSwitcherInteraction: Equatable, Sendable {
  case move(CycleDirection)
  case select(WindowKey)
  case commitSelected
  case commit(WindowKey)
  case cancel
}

// MARK: - WindowSwitcherIndicators

public struct WindowSwitcherIndicators: Equatable, Sendable {

  // MARK: Lifecycle

  public init(
    isFloating: Bool = false,
    isShared: Bool = false,
    isBorrowed: Bool = false,
    isFocused: Bool = false,
    isFullscreen: Bool = false,
    stackColorHex: String? = nil,
  ) {
    self.isFloating = isFloating
    self.isShared = isShared
    self.isBorrowed = isBorrowed
    self.isFocused = isFocused
    self.isFullscreen = isFullscreen
    self.stackColorHex = stackColorHex
  }

  // MARK: Public

  public var isFloating: Bool
  public var isShared: Bool
  public var isBorrowed: Bool
  public var isFocused: Bool
  public var isFullscreen: Bool
  public var stackColorHex: String?

  public var isStacked: Bool {
    stackColorHex != nil
  }

}

// MARK: - ActionHUDRequest

/// One compact action-feedback presentation. Carrying placement with the
/// content keeps the reducer's current settings snapshot authoritative and
/// avoids a separate controller configuration lifecycle.
struct ActionHUDRequest: Equatable, Sendable {

  // MARK: Lifecycle

  init(
    name: String,
    symbolIconName: String?,
    subtitle: String?,
    subtitleSymbolIconName: String? = nil,
    subtitleExtendsDuration: Bool = true,
    durationMs: Int,
    position: HUDPosition,
    size: HUDSize,
    display: DisplayName? = nil,
    emitsHookEvent: Bool = true,
    priority: ActionHUDPriority = .navigation,
    contextID: UUID? = nil,
    contextName: String? = nil,
    replacingConfirmationID: UUID? = nil,
    warningDomain: String? = nil,
  ) {
    self.name = name
    self.symbolIconName = symbolIconName
    self.subtitle = subtitle
    self.subtitleSymbolIconName = subtitleSymbolIconName
    self.subtitleExtendsDuration = subtitleExtendsDuration
    self.durationMs = durationMs
    self.position = position
    self.size = size
    self.display = display
    self.emitsHookEvent = emitsHookEvent
    self.priority = priority
    self.contextID = contextID
    self.contextName = contextName
    self.replacingConfirmationID = replacingConfirmationID
    self.warningDomain = warningDomain
  }

  // MARK: Internal

  let name: String
  let symbolIconName: String?
  let subtitle: String?
  let subtitleSymbolIconName: String?
  let subtitleExtendsDuration: Bool
  let durationMs: Int
  let position: HUDPosition
  let size: HUDSize
  let display: DisplayName?
  let emitsHookEvent: Bool
  let priority: ActionHUDPriority
  let contextID: UUID?
  let contextName: String?
  let replacingConfirmationID: UUID?
  let warningDomain: String?

}

// MARK: - ActionHUDPriority

/// Errors and input prompts remain authoritative. A completed mutation is the
/// headline when navigation metadata belongs to that same workspace.
enum ActionHUDPriority: Int, Comparable, Hashable, Sendable {
  case status
  case navigation
  case completion
  case warning
  case instruction

  static func <(lhs: Self, rhs: Self) -> Bool {
    lhs.rawValue < rhs.rawValue
  }
}

// MARK: - ActionHUDContentPolicy

enum ActionHUDContentPolicy {
  static func merge(current: ActionHUDRequest, incoming: ActionHUDRequest) -> ActionHUDRequest? {
    if
      current.priority == .warning && incoming.priority < .warning,
      incoming.warningDomain == nil || incoming.warningDomain != current.warningDomain
    {
      return nil
    }
    if current.priority == .instruction && incoming.priority < .warning {
      guard incoming.priority == .completion, let id = current.contextID, id == incoming.contextID else { return nil }
    }
    guard
      let contextID = current.contextID,
      contextID == incoming.contextID,
      Set([current.priority, incoming.priority]) == Set([.navigation, .completion])
    else { return incoming }
    let result = current.priority == .completion ? current : incoming
    let navigation = current.priority == .navigation ? current : incoming
    var lines = navigation.subtitle.map { $0.components(separatedBy: "\n") } ?? []
    if navigation.subtitleSymbolIconName == nil {
      lines.removeAll { $0 == result.contextName }
    }
    if navigation.name != result.contextName {
      lines.append(navigation.name)
    }
    if let subtitle = result.subtitle, !lines.contains(subtitle) {
      lines.append(subtitle)
    }
    var unique = [String]()
    for line in lines where !line.isEmpty && !unique.contains(line) { unique.append(line) }
    // Preserve chain identity on the first line so its link glyph stays valid;
    // secondary facts share the second line instead of replacing the result.
    let subtitle = unique.isEmpty
      ? nil
      : [unique[0], unique.dropFirst().joined(separator: " · ")]
        .filter { !$0.isEmpty }.joined(separator: "\n")
    if incoming.priority == .navigation, subtitle == current.subtitle {
      return nil
    }
    return ActionHUDRequest(
      name: result.name,
      symbolIconName: result.symbolIconName,
      subtitle: subtitle,
      subtitleSymbolIconName: navigation.subtitleSymbolIconName,
      subtitleExtendsDuration: true,
      durationMs: max(result.durationMs, navigation.durationMs),
      position: incoming.position,
      size: incoming.size,
      display: incoming.display,
      emitsHookEvent: incoming.emitsHookEvent,
      priority: .completion,
      contextID: contextID,
      contextName: result.contextName,
    )
  }
}

// MARK: - ActionHUDPresentation

/// The effective, successfully presented action HUD bridged to external hooks.
/// Unlike the request, its duration includes the readable-subtitle extension
/// and its display is the screen Tatami actually resolved.
public struct ActionHUDPresentation: Equatable, Sendable {

  // MARK: Lifecycle

  init(
    title: String,
    symbolIconName: String?,
    subtitle: String?,
    subtitleSymbolIconName: String? = nil,
    durationMs: Int,
    position: HUDPosition,
    size: HUDSize,
    display: DisplayName?,
  ) {
    self.title = title
    self.symbolIconName = symbolIconName
    self.subtitle = subtitle
    self.subtitleSymbolIconName = subtitleSymbolIconName
    self.durationMs = durationMs
    self.position = position
    self.size = size
    self.display = display
  }

  init(request: ActionHUDRequest, display: DisplayName?) {
    self.init(
      title: request.name,
      symbolIconName: request.symbolIconName,
      subtitle: request.subtitle,
      subtitleSymbolIconName: request.subtitleSymbolIconName,
      durationMs: max(
        100,
        request.subtitle == nil || !request.subtitleExtendsDuration
          ? request.durationMs
          : request.durationMs * 2,
      ),
      position: request.position,
      size: request.size,
      display: display,
    )
  }

  // MARK: Public

  public let title: String
  public let symbolIconName: String?
  public let subtitle: String?
  public let subtitleSymbolIconName: String?
  public let durationMs: Int
  public let position: HUDPosition
  public let size: HUDSize
  public let display: DisplayName?

}

// MARK: - ActionHUDPresentationBridge

/// Couples the one presentation side effect to its buffered event stream.
/// A request still presents when hook emission is suppressed; only a
/// successfully resolved presentation is eligible for publication.
struct ActionHUDPresentationBridge: Sendable {

  // MARK: Lifecycle

  init(
    present: @escaping @Sendable (ActionHUDRequest) async -> ActionHUDPresentation?
  ) {
    let (presentations, continuation) =
      AsyncStream<ActionHUDPresentation>.makeStream()
    self.presentations = presentations
    show = { request in
      let presentation = await present(request)
      guard request.emitsHookEvent, let presentation else { return }
      continuation.yield(presentation)
    }
    finish = { continuation.finish() }
  }

  // MARK: Internal

  let presentations: AsyncStream<ActionHUDPresentation>
  let show: @Sendable (ActionHUDRequest) async -> Void
  let finish: @Sendable () -> Void

}

// MARK: - WorkspaceHUDClient

/// Shows a brief, positionable overlay with a title and icon — visual feedback
/// for hotkey/menu actions. An optional subtitle carries a follow-up hint
/// (e.g. the shortcut that removes a just-unfloated app from Shared Apps);
/// HUDs with a subtitle linger a little longer so the hint is readable.
/// Auto-dismisses; re-showing resets the timer.
@DependencyClient
struct WorkspaceHUDClient: Sendable {
  /// Every compact action-feedback publication, carrying the exact localized
  /// values rendered by the HUD. AppFeature bridges this stream to `hud` hooks.
  var actionPresentations: @Sendable () -> AsyncStream<ActionHUDPresentation> = {
    .finished
  }

  /// Arrow/Return/Escape and pointer selections from an active held-modifier
  /// switcher. The activation reducer remains the owner of selection + commit.
  var windowSwitcherEvents: @Sendable () -> AsyncStream<WindowSwitcherInteraction> = {
    .finished
  }

  /// Compact action feedback. `display == nil` targets the cursor's screen;
  /// an explicit display pins cross-monitor feedback to that screen.
  var showAction: @Sendable (_ request: ActionHUDRequest) async -> Void
  /// A deliberate confirmation, independent of optional action-feedback HUDs.
  /// Cancellation never saves a suppression preference.
  var dismissConfirmation: @Sendable (_ id: UUID) async -> Void = { _ in }
  var confirmAssignment: @Sendable (_ request: AssignmentConfirmationRequest) async -> ActionConfirmationResult = { _ in
    .cancelled
  }

  /// Native Cmd-Tab-style switcher for Tatami's app/window cycle. App-level
  /// mode highlights by bundle id; window-level mode highlights the exact
  /// `WindowKey`, so multiple windows from one app remain distinguishable.
  var showWindowSwitcher: @Sendable (
    _ windows: [WindowKey],
    _ selected: WindowKey,
    _ byWindow: Bool,
    _ indicators: [WindowKey: WindowSwitcherIndicators],
    _ autoDismissAfterMs: Int?,
    _ display: DisplayName?,
  ) async -> Void
  /// Commit a native-style switcher session: begin its fade immediately on
  /// the display it occupied. Other HUD kinds on that screen are untouched.
  var dismissWindowSwitcher: @Sendable (_ display: DisplayName?) async -> Void
  /// Fade out the current HUD immediately (e.g. cancelling borrow mode).
  var dismiss: @Sendable () async -> Void
}

// MARK: DependencyKey

extension WorkspaceHUDClient: DependencyKey {
  static let liveValue: WorkspaceHUDClient = {
    @Dependency(\.debugLog) var debugLog
    let (windowSwitcherEvents, continuation) =
      AsyncStream<WindowSwitcherInteraction>.makeStream()
    let controller = WorkspaceHUDController(
      debugLog: debugLog,
      emitWindowSwitcherInteraction: { continuation.yield($0) },
    )
    let actionBridge = ActionHUDPresentationBridge { request in
      await controller.showAction(request)
    }
    return WorkspaceHUDClient(
      actionPresentations: { actionBridge.presentations },
      windowSwitcherEvents: { windowSwitcherEvents },
      showAction: actionBridge.show,
      dismissConfirmation: { await controller.dismissConfirmation($0) },
      confirmAssignment: { await controller.confirm($0) },
      showWindowSwitcher: { windows, selected, byWindow, indicators, autoDismissAfterMs, display in
        await controller.showWindowSwitcher(
          windows: windows,
          selected: selected,
          byWindow: byWindow,
          indicators: indicators,
          autoDismissAfterMs: autoDismissAfterMs,
          display: display,
        )
      },
      dismissWindowSwitcher: { display in
        await controller.dismissWindowSwitcher(display: display)
      },
      dismiss: {
        await controller.dismiss()
      },
    )
  }()

  static let testValue = WorkspaceHUDClient(
    actionPresentations: { .finished },
    windowSwitcherEvents: { .finished },
    showAction: { _ in },
    dismissConfirmation: { _ in },
    confirmAssignment: { _ in .cancelled },
    showWindowSwitcher: { _, _, _, _, _, _ in },
    dismissWindowSwitcher: { _ in },
    dismiss: { },
  )
  static let previewValue = testValue
}

extension DependencyValues {
  var workspaceHUD: WorkspaceHUDClient {
    get { self[WorkspaceHUDClient.self] }
    set { self[WorkspaceHUDClient.self] = newValue }
  }
}

// MARK: - HUDLayout

enum HUDLayout {

  // MARK: Internal

  /// Covers the 12pt shadow + 6pt y offset and the entrance spring's small
  /// overshoot without letting `NSHostingView` clip either one.
  static let actionShadowPadding: CGFloat = 22
  /// Outset reserved for the largest position-directed entrance/exit offset.
  /// It stays outside the animated view so a visible edge or shadow cannot be
  /// clipped while the HUD grows in from off-edge.
  static let actionMotionPadding: CGFloat = 16
  /// Combined with both transparent outsets, preserves the established 34pt
  /// visual distance from the visible screen edge.
  static let actionVisualEdgeInset: CGFloat = 34
  static let windowSwitcherShadowRadius: CGFloat = 8
  static let windowSwitcherShadowYOffset: CGFloat = 4
  static let maximumActionSurfaceSize = NSSize(width: 404, height: 70)

  /// `NSHostingView` clips drawing outside its panel. Keep the transparent
  /// panel outset coupled to the widest shadow extent so a future style tweak
  /// cannot reintroduce a hard rectangular cutoff.
  static var windowSwitcherShadowPadding: CGFloat {
    windowSwitcherShadowRadius + abs(windowSwitcherShadowYOffset)
  }

  static func actionPanelSize(for size: HUDSize) -> NSSize {
    let scale = size.actionScale
    let basePadding = actionShadowPadding + actionMotionPadding
    return NSSize(
      width: (maximumActionSurfaceSize.width + basePadding * 2) * scale,
      height: (maximumActionSurfaceSize.height + basePadding * 2) * scale,
    )
  }

  /// Fixed-canvas panel frame for one action HUD. `visibleFrame` is already
  /// inset around the menu bar and Dock and may have a negative origin on a
  /// secondary display, so all placement is relative to that exact rectangle.
  static func actionPanelFrame(
    in visibleFrame: CGRect,
    position: HUDPosition,
    size hudSize: HUDSize,
    panelSize: NSSize? = nil,
  ) -> CGRect {
    let size = panelSize ?? actionPanelSize(for: hudSize)
    // The panel includes transparent shadow padding, which scales with the
    // HUD. Compensate its origin so the visible capsule remains 34pt from a
    // chosen screen edge at every size.
    let panelEdgeInset = actionVisualEdgeInset
      - (actionShadowPadding + actionMotionPadding) * hudSize.actionScale
    let x: CGFloat =
      switch position {
      case .topLeading,
           .leading,
           .bottomLeading:
        visibleFrame.minX + panelEdgeInset

      case .top,
           .center,
           .bottom:
        visibleFrame.midX - size.width / 2

      case .topTrailing,
           .trailing,
           .bottomTrailing:
        visibleFrame.maxX - size.width - panelEdgeInset
      }
    let y: CGFloat =
      switch position {
      case .bottomLeading,
           .bottom,
           .bottomTrailing:
        visibleFrame.minY + panelEdgeInset

      case .leading,
           .center,
           .trailing:
        visibleFrame.midY - size.height / 2

      case .topLeading,
           .top,
           .topTrailing:
        visibleFrame.maxY - size.height - panelEdgeInset
      }
    return CGRect(origin: CGPoint(x: x, y: y), size: size)
  }

  static func actionSurfaceSize(
    name: String,
    subtitle: String?,
    subtitleSymbolIconName: String? = nil,
  ) -> NSSize {
    let titleWidth = textWidth(
      name,
      font: .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold),
    )
    let contentSpacing: CGFloat = 28 + 32 + 11
    let width: CGFloat
    if let subtitle {
      let subtitleWidth = subtitle.components(separatedBy: "\n")
        .enumerated()
        .lazy.map { index, line in
          textWidth(
            line,
            font: .systemFont(ofSize: NSFont.smallSystemFontSize),
          ) + (index == 0 && subtitleSymbolIconName != nil ? 14 : 0)
        }
        .max() ?? 0
      width = min(
        max(max(titleWidth, subtitleWidth) + contentSpacing, 240),
        404,
      )
    } else {
      width = min(max(titleWidth + contentSpacing, 142), 300)
    }
    return NSSize(
      width: width.rounded(.up),
      height: subtitle == nil ? 52 : 70,
    )
  }

  static func windowSwitcherPanelSize(
    itemCount: Int,
    byWindow: Bool,
    visibleWidth: CGFloat,
  ) -> NSSize {
    let idealSurfaceWidth = CGFloat(itemCount) * 82
      + CGFloat(max(0, itemCount - 1)) * 8
      + 28
    let maximumSurfaceWidth = max(
      280,
      visibleWidth - 96 - windowSwitcherShadowPadding * 2,
    )
    // A two-item cycle is common and should read as one compact island rather
    // than two cards followed by an empty third-card slot.
    let minimumSurfaceWidth: CGFloat = itemCount <= 2 ? 164 : 280
    let surfaceWidth = min(max(minimumSurfaceWidth, idealSurfaceWidth), maximumSurfaceWidth)
    let surfaceHeight: CGFloat = byWindow ? 160 : 140
    return NSSize(
      width: surfaceWidth + windowSwitcherShadowPadding * 2,
      height: surfaceHeight + windowSwitcherShadowPadding * 2,
    )
  }

  // MARK: Private

  private static func textWidth(_ text: String, font: NSFont) -> CGFloat {
    (text as NSString).size(withAttributes: [.font: font]).width
  }

}

// MARK: - ActionHUDContent

private struct ActionHUDContent: Equatable {
  let revision: Int
  let name: String
  let symbolIconName: String?
  let subtitle: String?
  let subtitleSymbolIconName: String?
  var confirmation: AssignmentConfirmationRequest?
}

// MARK: - ActionHUDContentModel

@MainActor
@Observable
private final class ActionHUDContentModel {

  // MARK: Lifecycle

  init(
    name: String,
    symbolIconName: String?,
    subtitle: String?,
    subtitleSymbolIconName: String?,
  ) {
    value = ActionHUDContent(
      revision: 0,
      name: name,
      symbolIconName: symbolIconName,
      subtitle: subtitle,
      subtitleSymbolIconName: subtitleSymbolIconName,
    )
  }

  // MARK: Internal

  private(set) var value: ActionHUDContent
  var suppressFuture = false
  var confirmationSize = NSSize(width: 440, height: 300)
  var canvasSize = NSSize(width: 440, height: 360)
  var confirm: () -> Void = { }
  var cancel: () -> Void = { }

  func updateConfirmation(_ request: AssignmentConfirmationRequest, width: CGFloat) {
    suppressFuture = false
    let measurement = NSHostingView(rootView: AssignmentConfirmationControls(
      request: request,
      suppressFuture: .constant(false),
      confirm: { },
      cancel: { },
    ).frame(width: width))
    confirmationSize = measurement.fittingSize
    canvasSize = NSSize(width: max(canvasSize.width, width), height: max(canvasSize.height, confirmationSize.height))
    value = ActionHUDContent(
      revision: value.revision &+ 1,
      name: request.appName,
      symbolIconName: request.symbol,
      subtitle: nil,
      subtitleSymbolIconName: nil,
      confirmation: request,
    )
  }

  func update(
    name: String,
    symbolIconName: String?,
    subtitle: String?,
    subtitleSymbolIconName: String?,
  ) {
    let current = value
    guard
      current.confirmation != nil
      || current.name != name
      || current.symbolIconName != symbolIconName
      || current.subtitle != subtitle
      || current.subtitleSymbolIconName != subtitleSymbolIconName
    else { return }
    value = ActionHUDContent(
      revision: current.revision &+ 1,
      name: name,
      symbolIconName: symbolIconName,
      subtitle: subtitle,
      subtitleSymbolIconName: subtitleSymbolIconName,
    )
  }

}

// MARK: - HUDPresentationPhase

enum HUDPresentationPhase: Equatable, Sendable {
  /// Fully transparent and visually collapsed at the starting position.
  case hidden
  /// Full-size, readable action feedback (and the switcher's visible state).
  case expanded
  /// Critically damped spring collapse to a fully transparent point.
  case collapsing
}

// MARK: - HUDPresentationTransition

struct HUDPresentationTransition: Equatable, Sendable {
  let revision: UInt
  let phase: HUDPresentationPhase
}

// MARK: - HUDPresentationTransitionHandle

struct HUDPresentationTransitionHandle: Sendable {
  let transition: HUDPresentationTransition
  let completion: AsyncStream<Void>
}

// MARK: - HUDPresentationTiming

enum HUDPresentationTiming {
  static let actionEntryDurationMs = 400
  static let actionOpacityEntryDurationMs = 300
  static let actionExitDurationMs = 300
  static let actionExitOpacityDelayMs = 200
  static let actionExitOpacityDurationMs = 240
  static let reducedMotionDurationMs = 120
  static let windowSwitcherFadeDurationMs = 140

  static func seconds(_ milliseconds: Int) -> TimeInterval {
    TimeInterval(milliseconds) / 1_000
  }
}

// MARK: - HUDPresentationModel

@MainActor
@Observable
final class HUDPresentationModel {

  // MARK: Lifecycle

  init() { }

  // MARK: Internal

  private(set) var transition = HUDPresentationTransition(
    revision: 0,
    phase: .hidden,
  )

  var phase: HUDPresentationPhase {
    transition.phase
  }

  @discardableResult
  func setPhase(_ phase: HUDPresentationPhase) -> HUDPresentationTransitionHandle {
    finishPendingTransitions()
    let transition = HUDPresentationTransition(
      revision: transition.revision &+ 1,
      phase: phase,
    )
    let (completion, continuation) = AsyncStream<Void>.makeStream(
      bufferingPolicy: .bufferingNewest(1)
    )
    completionContinuations[transition.revision] = continuation
    self.transition = transition
    return HUDPresentationTransitionHandle(
      transition: transition,
      completion: completion,
    )
  }

  func animationDidComplete(_ transition: HUDPresentationTransition) {
    guard
      let continuation = completionContinuations.removeValue(
        forKey: transition.revision
      )
    else { return }
    continuation.yield(())
    continuation.finish()
  }

  func finishPendingTransitions() {
    for continuation in completionContinuations.values {
      continuation.finish()
    }
    completionContinuations.removeAll()
  }

  // MARK: Private

  @ObservationIgnored private var completionContinuations = [
    UInt: AsyncStream<Void>.Continuation
  ]()

}

// MARK: - WindowSwitcherContent

private struct WindowSwitcherContent {
  let items: [WindowSwitcherItem]
  let selected: WindowKey
  let byWindow: Bool
  let surfaceSize: NSSize
}

// MARK: - WindowSwitcherContentModel

@MainActor
@Observable
private final class WindowSwitcherContentModel {

  // MARK: Lifecycle

  init(
    items: [WindowSwitcherItem],
    selected: WindowKey,
    byWindow: Bool,
    surfaceSize: NSSize,
  ) {
    value = WindowSwitcherContent(
      items: items,
      selected: selected,
      byWindow: byWindow,
      surfaceSize: surfaceSize,
    )
  }

  // MARK: Internal

  private(set) var value: WindowSwitcherContent

  func update(
    items: [WindowSwitcherItem],
    selected: WindowKey,
    byWindow: Bool,
    surfaceSize: NSSize,
  ) {
    value = WindowSwitcherContent(
      items: items,
      selected: selected,
      byWindow: byWindow,
      surfaceSize: surfaceSize,
    )
  }

}

// MARK: - WorkspaceHUDController

@MainActor
private final class WorkspaceHUDController {

  // MARK: Lifecycle

  init(
    debugLog: DebugLogClient,
    emitWindowSwitcherInteraction: @escaping @Sendable (WindowSwitcherInteraction) -> Void,
  ) {
    self.debugLog = debugLog
    self.emitWindowSwitcherInteraction = emitWindowSwitcherInteraction
    windowSwitcherInputTap = WindowSwitcherInputTap(
      debugLog: debugLog,
      emit: emitWindowSwitcherInteraction,
    )
  }

  // MARK: Internal

  func showAction(_ incoming: ActionHUDRequest) -> ActionHUDPresentation? {
    var request = incoming
    debugLog.log(
      "HUDDiag",
      "show title=\(request.name) hint=\(request.subtitle != nil) "
        + "durationMs=\(request.durationMs) position=\(request.position.rawValue) "
        + "size=\(request.size.rawValue) "
        + "display=\(request.display?.name ?? "cursor")",
    )
    guard
      let screen = resolveScreen(request.display),
      let screenID = screen.displayID
    else { return nil }
    if
      let confirmationID = incoming.replacingConfirmationID,
      entries[screenID]?.awaitingResultID != confirmationID
    {
      return nil
    }
    if let current = entries[screenID], current.isPresented {
      if
        current.confirmation != nil,
        incoming.replacingConfirmationID == nil,
        incoming.priority < .warning
      {
        return nil
      }
      if
        current.awaitingResultID != nil,
        incoming.replacingConfirmationID == nil,
        incoming.priority < .completion
      {
        return nil
      }
      if current.actionContent?.value.confirmation == nil, let previous = current.lastRequest {
        guard let merged = ActionHUDContentPolicy.merge(current: previous, incoming: incoming) else { return nil }
        request = merged
      }
    }
    let entry: Entry
    if
      let current = entries[screenID],
      current.kind == .action(request.position, request.size),
      let currentContent = current.actionContent
    {
      resolveConfirmation(current, result: .cancelled)
      current.hideTask?.cancel()
      current.hideRevision &+= 1
      current.dismissTask?.cancel()
      current.dismissRevision &+= 1
      current.dismissTask = nil
      currentContent.update(
        name: request.name,
        symbolIconName: request.symbolIconName,
        subtitle: request.subtitle,
        subtitleSymbolIconName: request.subtitleSymbolIconName,
      )
      entry = current
    } else {
      retireEntry(on: screenID)
      let panel = makePanel(acceptsMouseEvents: false)
      let content = ActionHUDContentModel(
        name: request.name,
        symbolIconName: request.symbolIconName,
        subtitle: request.subtitle,
        subtitleSymbolIconName: request.subtitleSymbolIconName,
      )
      let presentation = HUDPresentationModel()
      layoutActionHUD(panel, position: request.position, size: request.size, on: screen)
      let hostingView = makeHostingView(
        rootView: WorkspaceHUDView(
          content: content,
          presentation: presentation,
          position: request.position,
          size: request.size,
        )
      )
      panel.contentView = hostingView
      entry = Entry(
        panel: panel,
        kind: .action(request.position, request.size),
        presentation: presentation,
        actionContent: content,
        windowSwitcherContent: nil,
      )
      entries[screenID] = entry
    }
    entry.awaitingResultID = nil
    entry.lastRequest = request
    layoutActionHUD(
      entry.panel,
      position: request.position,
      size: request.size,
      on: screen,
      canvasSize: entry.actionContent?.canvasSize,
    )
    entry.panel.title = request.name
    entry.panel.identifier = NSUserInterfaceItemIdentifier("workspace-action-hud")
    entry.panel.alphaValue = 1
    entry.panel.orderFrontRegardless()
    let wasPresented = entry.isPresented
    debugLog.log(
      "HUDDiag",
      "action panel=\(entry.panel.windowNumber) reusedVisible=\(wasPresented) phase=\(entry.presentation.phase)",
    )
    if !wasPresented {
      entry.isPresented = true
    }

    let effectivePresentation = ActionHUDPresentation(
      request: request,
      display: screen.displayName ?? request.display,
    )
    if !wasPresented {
      presentAction(entry, on: screenID)
    }
    let presentationTask = entry.presentationTask
    entry.hideRevision &+= 1
    let hideRevision = entry.hideRevision
    entry.hideTask = Task { @MainActor [weak self, weak entry] in
      await presentationTask?.value
      guard
        !Task.isCancelled,
        let self,
        let entry,
        entries[screenID] === entry,
        entry.hideRevision == hideRevision,
        entry.isPresented
      else { return }
      do {
        try await Task.sleep(for: .milliseconds(effectivePresentation.durationMs))
      } catch {
        return
      }
      guard
        !Task.isCancelled,
        entries[screenID] === entry,
        entry.hideRevision == hideRevision,
        entry.isPresented
      else { return }
      fadeOut(screenID)
    }
    return effectivePresentation
  }

  func confirm(_ request: AssignmentConfirmationRequest) async -> ActionConfirmationResult {
    await withTaskCancellationHandler {
      guard !Task.isCancelled else { return .cancelled }
      return await withCheckedContinuation { continuation in
        guard !Task.isCancelled, let screen = resolveScreen(request.display), let screenID = screen.displayID else {
          continuation.resume(returning: .cancelled)
          return
        }
        // Reuse the same content model and presentation phase as ordinary HUDs.
        _ = showAction(ActionHUDRequest(
          name: request.appName,
          symbolIconName: request.symbol,
          subtitle: nil,
          durationMs: 0,
          position: request.position,
          size: request.size,
          display: request.display,
          priority: .instruction,
        ))
        guard let entry = entries[screenID], let content = entry.actionContent else {
          continuation.resume(returning: .cancelled)
          return
        }
        entry.hideTask?.cancel()
        entry.hideTask = nil
        entry.hideRevision &+= 1
        content.updateConfirmation(request, width: min(440, screen.visibleFrame.width / request.size.actionScale - 76))
        entry.confirmation = (request, continuation)
        content.confirm = { [weak self] in self?.finishConfirmation(request.id, confirmed: true) }
        content.cancel = { [weak self] in self?.finishConfirmation(request.id, confirmed: false) }
        entry.panel.title = String(localized: request.operation.title)
        entry.panel.onCancel = content.cancel
        entry.panel.acceptsConfirmation = true
        entry.panel.ignoresMouseEvents = false
        layoutActionHUD(entry.panel, position: request.position, size: request.size, on: screen, canvasSize: content.canvasSize)
        entry.panel.makeKeyAndOrderFront(nil)
        guard entry.panel.isKeyWindow else {
          finishConfirmation(request.id, confirmed: false)
          return
        }
        entry.screenObservation = NotificationCenter.default.addObserver(
          forName: NSApplication.didChangeScreenParametersNotification,
          object: nil,
          queue: .main,
        ) { [weak self] _ in Task { @MainActor in self?.finishConfirmation(request.id, confirmed: false) } }
        entry.terminationObservation = NSWorkspace.shared.notificationCenter.addObserver(
          forName: NSWorkspace.didTerminateApplicationNotification,
          object: nil,
          queue: .main,
        ) { [weak self] notification in
          guard
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
            app.processIdentifier == request.sourcePID
          else { return }
          Task { @MainActor in self?.finishConfirmation(request.id, confirmed: false) }
        }
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.finishConfirmation(request.id, confirmed: false) }
    }
  }

  func showWindowSwitcher(
    windows: [WindowKey],
    selected: WindowKey,
    byWindow: Bool,
    indicators: [WindowKey: WindowSwitcherIndicators],
    autoDismissAfterMs: Int?,
    display: DisplayName?,
  ) async {
    guard
      !windows.isEmpty,
      let screen = resolveScreen(display),
      let screenID = screen.displayID
    else { return }
    debugLog.log(
      "HUDDiag",
      "window switcher count=\(windows.count) byWindow=\(byWindow) "
        + "selected=\(selected.bundleId)#\(selected.windowID) "
        + "display=\(display?.name ?? "cursor")",
    )
    windowSwitcherRequestGeneration &+= 1
    let requestGeneration = windowSwitcherRequestGeneration
    if byWindow {
      let now = Date()
      let hasNewWindow = windows.contains { !resolvedWindowTitleKeys.contains($0) }
      if hasNewWindow || now.timeIntervalSince(windowTitlesUpdatedAt) >= 0.5 {
        let snapshot = await windowServerWindows([.optionOnScreenOnly, .excludeDesktopElements])
        guard !Task.isCancelled, windowSwitcherRequestGeneration == requestGeneration else { return }
        let wanted = Dictionary(uniqueKeysWithValues: windows.map { ($0.windowID, $0) })
        windowTitlesByKey = Dictionary(uniqueKeysWithValues: snapshot.compactMap { window in
          guard let key = wanted[window.id], let title = window.title, !title.isEmpty else { return nil }
          return (key, title)
        })
        resolvedWindowTitleKeys = Set(windows)
        windowTitlesUpdatedAt = now
      }
    }
    let items = windowSwitcherItems(
      windows,
      byWindow: byWindow,
      indicators: indicators,
    )
    let panelSize = HUDLayout.windowSwitcherPanelSize(
      itemCount: items.count,
      byWindow: byWindow,
      visibleWidth: screen.visibleFrame.width,
    )
    let surfaceSize = NSSize(
      width: panelSize.width - HUDLayout.windowSwitcherShadowPadding * 2,
      height: panelSize.height - HUDLayout.windowSwitcherShadowPadding * 2,
    )
    let entry: Entry
    if
      let current = entries[screenID],
      current.kind == .windowSwitcher,
      let content = current.windowSwitcherContent
    {
      current.hideTask?.cancel()
      current.hideRevision &+= 1
      current.dismissTask?.cancel()
      current.dismissRevision &+= 1
      current.dismissTask = nil
      content.update(
        items: items,
        selected: selected,
        byWindow: byWindow,
        surfaceSize: surfaceSize,
      )
      entry = current
    } else {
      retireEntry(on: screenID)
      let panel = makePanel(acceptsMouseEvents: autoDismissAfterMs == nil)
      let content = WindowSwitcherContentModel(
        items: items,
        selected: selected,
        byWindow: byWindow,
        surfaceSize: surfaceSize,
      )
      let presentation = HUDPresentationModel()
      layoutWindowSwitcher(panel, size: panelSize, on: screen)
      let hostingView = makeHostingView(
        rootView: WindowSwitcherHUDView(
          content: content,
          presentation: presentation,
          onSelect: emitWindowSwitcherInteraction,
        )
      )
      panel.contentView = hostingView
      entry = Entry(
        panel: panel,
        kind: .windowSwitcher,
        presentation: presentation,
        actionContent: nil,
        windowSwitcherContent: content,
      )
      entries[screenID] = entry
    }

    let isInteractive = autoDismissAfterMs == nil
    entry.panel.ignoresMouseEvents = !isInteractive
    entry.panel.acceptsMouseMovedEvents = isInteractive
    setWindowSwitcherInputEnabled(isInteractive, on: screenID)
    layoutWindowSwitcher(entry.panel, size: panelSize, on: screen)
    entry.panel.alphaValue = 1
    entry.panel.orderFrontRegardless()
    let wasPresented = entry.isPresented
    if !wasPresented {
      entry.isPresented = true
      presentWindowSwitcher(entry, on: screenID)
    }

    entry.hideTask = autoDismissAfterMs.map { durationMs in
      let dwellDurationMs = max(300, durationMs)
      let presentationTask = entry.presentationTask
      entry.hideRevision &+= 1
      let hideRevision = entry.hideRevision
      return Task { @MainActor [weak self, weak entry] in
        await presentationTask?.value
        guard
          !Task.isCancelled,
          let self,
          let entry,
          entries[screenID] === entry,
          entry.hideRevision == hideRevision,
          entry.isPresented
        else { return }
        do {
          try await Task.sleep(for: .milliseconds(dwellDurationMs))
        } catch {
          return
        }
        guard
          !Task.isCancelled,
          entries[screenID] === entry,
          entry.hideRevision == hideRevision,
          entry.isPresented
        else { return }
        fadeOut(screenID)
      }
    }
  }

  func dismissWindowSwitcher(display: DisplayName?) {
    windowSwitcherRequestGeneration &+= 1
    guard
      let screenID = resolveScreen(display)?.displayID,
      entries[screenID]?.kind == .windowSwitcher
    else { return }
    fadeOut(screenID)
  }

  func dismiss() {
    windowSwitcherRequestGeneration &+= 1
    for screenID in Array(entries.keys) { fadeOut(screenID) }
  }

  func dismissConfirmation(_ id: UUID) {
    if let (screenID, entry) = entries.first(where: { $0.value.awaitingResultID == id }) {
      entry.awaitingResultID = nil
      fadeOut(screenID)
    } else {
      finishConfirmation(id, confirmed: false)
    }
  }

  // MARK: Private

  /// One live HUD per screen, keyed by display id — a cross-monitor switch
  /// shows two at once (the workspace name on the focused monitor, a
  /// "focus moved" note on the one being left), so a single shared panel
  /// would clobber one of them.
  private final class Entry {

    // MARK: Lifecycle

    init(
      panel: InteractiveHUDPanel,
      kind: Kind,
      presentation: HUDPresentationModel,
      actionContent: ActionHUDContentModel?,
      windowSwitcherContent: WindowSwitcherContentModel?,
    ) {
      self.panel = panel
      self.kind = kind
      self.presentation = presentation
      self.actionContent = actionContent
      self.windowSwitcherContent = windowSwitcherContent
    }

    // MARK: Internal

    enum Kind: Equatable {
      case action(HUDPosition, HUDSize)
      case windowSwitcher
    }

    let panel: InteractiveHUDPanel
    var awaitingResultID: UUID?
    var lastRequest: ActionHUDRequest?
    var confirmation: (
      request: AssignmentConfirmationRequest,
      continuation: CheckedContinuation<ActionConfirmationResult, Never>,
    )?
    var terminationObservation: NSObjectProtocol?
    var screenObservation: NSObjectProtocol?
    var hideTask: Task<Void, Never>?
    var hideRevision: UInt = 0
    var presentationTask: Task<Void, Never>?
    var presentationRevision: UInt = 0
    var dismissTask: Task<Void, Never>?
    var dismissRevision: UInt = 0
    var isPresented = false
    let kind: Kind
    let presentation: HUDPresentationModel
    let actionContent: ActionHUDContentModel?
    let windowSwitcherContent: WindowSwitcherContentModel?

  }

  private var entries = [CGDirectDisplayID: Entry]()
  private var interactiveWindowSwitcherScreenID: CGDirectDisplayID?
  private var appMetadataByBundleID = [String: (name: String, icon: NSImage)]()
  private var windowSwitcherRequestGeneration: UInt64 = 0
  private var windowTitlesByKey = [WindowKey: String]()
  private var resolvedWindowTitleKeys = Set<WindowKey>()
  private var windowTitlesUpdatedAt = Date.distantPast
  private let debugLog: DebugLogClient
  private let emitWindowSwitcherInteraction: @Sendable (WindowSwitcherInteraction) -> Void
  private let windowSwitcherInputTap: WindowSwitcherInputTap

  private func finishConfirmation(_ id: UUID, confirmed: Bool) {
    if !confirmed, let (screenID, entry) = entries.first(where: { $0.value.awaitingResultID == id }) {
      entry.awaitingResultID = nil
      fadeOut(screenID)
      return
    }
    guard let (screenID, entry) = entries.first(where: { $0.value.confirmation?.request.id == id }) else { return }
    entry.awaitingResultID = confirmed ? id : nil
    resolveConfirmation(entry, result: ActionConfirmationResult(
      confirmed: confirmed,
      suppressFuture: confirmed && entry.actionContent?.suppressFuture == true,
    ))
    if !confirmed {
      fadeOut(screenID)
    }
  }

  private func resolveConfirmation(_ entry: Entry, result: ActionConfirmationResult) {
    guard let pending = entry.confirmation else { return }
    entry.confirmation = nil
    entry.panel.onCancel = nil
    entry.panel.acceptsConfirmation = false
    entry.panel.ignoresMouseEvents = true
    if let observer = entry.screenObservation {
      NotificationCenter.default.removeObserver(observer)
    }
    if let observer = entry.terminationObservation {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    entry.screenObservation = nil
    entry.terminationObservation = nil
    if entry.panel.isKeyWindow {
      // Return native keyboard ownership immediately, retaining this hosting
      // view and its current animation phase for the next content update.
      entry.panel.orderOut(nil)
      entry.panel.orderFrontRegardless()
    }
    pending.continuation.resume(returning: result)
  }

  private func fadeOut(_ screenID: CGDirectDisplayID) {
    guard let entry = entries[screenID], entry.isPresented else { return }
    entry.awaitingResultID = nil
    resolveConfirmation(entry, result: .cancelled)
    entry.hideTask?.cancel()
    entry.hideRevision &+= 1
    entry.hideTask = nil
    entry.presentationTask?.cancel()
    entry.presentationRevision &+= 1
    entry.presentationTask = nil
    entry.dismissTask?.cancel()
    entry.dismissRevision &+= 1
    let dismissRevision = entry.dismissRevision
    if entry.kind == .windowSwitcher {
      setWindowSwitcherInputEnabled(false, on: screenID)
    }
    debugLog.log("HUDDiag", "dismiss animation start")
    entry.isPresented = false
    let transition = entry.presentation.setPhase(
      entry.kind == .windowSwitcher ? .hidden : .collapsing
    )
    entry.dismissTask = Task { @MainActor [weak self, weak entry] in
      for await _ in transition.completion { break }
      guard
        let self,
        let entry,
        !Task.isCancelled,
        entries[screenID] === entry,
        entry.dismissRevision == dismissRevision,
        !entry.isPresented
      else { return }
      debugLog.log("HUDDiag", "dismiss animation done")
      entry.presentation.setPhase(.hidden)
      entry.panel.orderOut(nil)
      entry.dismissTask = nil
      if entry.kind == .windowSwitcher {
        entries.removeValue(forKey: screenID)
      }
    }
  }

  private func retireEntry(on screenID: CGDirectDisplayID) {
    guard let entry = entries.removeValue(forKey: screenID) else { return }
    resolveConfirmation(entry, result: .cancelled)
    entry.hideTask?.cancel()
    entry.hideRevision &+= 1
    entry.presentationTask?.cancel()
    entry.presentationRevision &+= 1
    entry.dismissTask?.cancel()
    entry.dismissRevision &+= 1
    entry.presentation.finishPendingTransitions()
    if entry.kind == .windowSwitcher {
      setWindowSwitcherInputEnabled(false, on: screenID)
    }
    entry.panel.orderOut(nil)
  }

  private func presentAction(_ entry: Entry, on screenID: CGDirectDisplayID) {
    // Let the hosting view commit its initial hidden state before toggling the
    // observable phase. Updating it in the construction pass can make SwiftUI
    // render only the final state, which drops the entrance motion entirely.
    entry.panel.contentView?.layoutSubtreeIfNeeded()
    entry.presentationTask?.cancel()
    entry.presentationRevision &+= 1
    let presentationRevision = entry.presentationRevision
    entry.presentationTask = Task { @MainActor [weak self, weak entry] in
      await Task.yield()
      guard
        let self,
        let entry,
        entries[screenID] === entry,
        entry.presentationRevision == presentationRevision,
        entry.isPresented
      else { return }
      // Keep this task alive until SwiftUI reports the entrance animation as
      // removed, so the configured dwell interval starts on settled content.
      let transition = entry.presentation.setPhase(.expanded)
      for await _ in transition.completion { break }
      guard
        entries[screenID] === entry,
        entry.presentationRevision == presentationRevision,
        entry.isPresented
      else { return }
      entry.presentationTask = nil
    }
  }

  private func presentWindowSwitcher(_ entry: Entry, on screenID: CGDirectDisplayID) {
    // Preserve the switcher's existing one-beat fade and delayed initial-state
    // commit; only compact action feedback uses the phased edge motion.
    entry.panel.contentView?.layoutSubtreeIfNeeded()
    entry.presentationTask?.cancel()
    entry.presentationRevision &+= 1
    let presentationRevision = entry.presentationRevision
    entry.presentationTask = Task { @MainActor [weak self, weak entry] in
      await Task.yield()
      guard
        let self,
        let entry,
        entries[screenID] === entry,
        entry.presentationRevision == presentationRevision,
        entry.isPresented
      else { return }
      let transition = entry.presentation.setPhase(.expanded)
      for await _ in transition.completion { break }
      guard
        entries[screenID] === entry,
        entry.presentationRevision == presentationRevision,
        entry.isPresented
      else { return }
      entry.presentationTask = nil
    }
  }

  private func setWindowSwitcherInputEnabled(
    _ enabled: Bool,
    on screenID: CGDirectDisplayID,
  ) {
    if enabled {
      interactiveWindowSwitcherScreenID = screenID
      windowSwitcherInputTap.setEnabled(true)
    } else if interactiveWindowSwitcherScreenID == screenID {
      interactiveWindowSwitcherScreenID = nil
      windowSwitcherInputTap.setEnabled(false)
    }
  }

  /// The screen a HUD targets: a named display (pinned), else the screen the
  /// cursor is on — `NSScreen.main` follows the key window, which after a
  /// workspace switch can be a different display than the user is looking at.
  private func resolveScreen(_ display: DisplayName?) -> NSScreen? {
    if let display {
      return DisplayResolver.screenOrPrimary(for: display)
    }
    let mouse = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
  }

  private func makePanel(acceptsMouseEvents: Bool) -> InteractiveHUDPanel {
    let panel = InteractiveHUDPanel(
      contentRect: .zero,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false,
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .screenSaver
    panel.ignoresMouseEvents = !acceptsMouseEvents
    panel.acceptsMouseMovedEvents = acceptsMouseEvents
    panel.becomesKeyOnlyIfNeeded = false
    panel.hidesOnDeactivate = false
    panel.hasShadow = false
    panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]
    return panel
  }

  private func makeHostingView<Content: View>(rootView: Content) -> NSHostingView<Content> {
    NSHostingView(rootView: rootView)
  }

  private func layoutActionHUD(
    _ panel: NSPanel,
    position: HUDPosition,
    size: HUDSize,
    on screen: NSScreen,
    canvasSize: NSSize? = nil,
  ) {
    let canvas = canvasSize ?? NSSize(width: 440, height: 360)
    let padding = (HUDLayout.actionShadowPadding + HUDLayout.actionMotionPadding) * 2
    panel.setFrame(
      HUDLayout.actionPanelFrame(
        in: screen.visibleFrame,
        position: position,
        size: size,
        panelSize: NSSize(
          width: (canvas.width + padding) * size.actionScale,
          height: (canvas.height + padding) * size.actionScale,
        ),
      ),
      display: false,
    )
  }

  private func layoutWindowSwitcher(
    _ panel: NSPanel,
    size: NSSize,
    on screen: NSScreen,
  ) {
    let visible = screen.visibleFrame
    // A switcher is an expanded selection island and follows native Cmd-Tab
    // at screen center rather than competing with the glanceable top HUD.
    panel.setFrame(
      NSRect(
        origin: NSPoint(
          x: visible.midX - size.width / 2,
          y: visible.midY - size.height / 2,
        ),
        size: size,
      ),
      display: false,
    )
  }

  private func windowSwitcherItems(
    _ windows: [WindowKey],
    byWindow _: Bool,
    indicators: [WindowKey: WindowSwitcherIndicators],
  ) -> [WindowSwitcherItem] {
    windows.map { key in
      let appMetadata: (name: String, icon: NSImage)
      if let cached = appMetadataByBundleID[key.bundleId] {
        appMetadata = cached
      } else {
        let app = NSRunningApplication(processIdentifier: key.pid)
        let name = app?.localizedName
          ?? key.bundleId.split(separator: ".").last.map(String.init)
          ?? key.bundleId
        appMetadata = (
          name,
          app?.icon
            ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: name)
            ?? NSImage(),
        )
        appMetadataByBundleID[key.bundleId] = appMetadata
      }
      return WindowSwitcherItem(
        key: key,
        appName: appMetadata.name,
        windowTitle: windowTitlesByKey[key],
        icon: appMetadata.icon,
        indicators: indicators[key] ?? WindowSwitcherIndicators(),
      )
    }
  }

}

// MARK: - WindowSwitcherInputTap

/// Active only while a held-modifier switcher session is visible. Recognized
/// navigation keys are consumed so they do not leak into the focused app.
private final class WindowSwitcherInputTap: @unchecked Sendable {

  // MARK: Lifecycle

  init(
    debugLog: DebugLogClient,
    emit: @escaping @Sendable (WindowSwitcherInteraction) -> Void,
  ) {
    self.debugLog = debugLog
    self.emit = emit
  }

  // MARK: Internal

  func setEnabled(_ enabled: Bool) {
    EventTapThread.shared.perform { [self] in
      if enabled, eventTap == nil {
        install()
      } else if !enabled, eventTap != nil {
        teardown()
      }
    }
  }

  // MARK: Fileprivate

  fileprivate func reEnable() {
    EventTapAccess.shared.revalidateCaptureAccess()
    guard EventTapAccess.shared.permitsCallbackInput else { return }
    if let eventTap {
      CGEvent.tapEnable(tap: eventTap, enable: true)
    }
  }

  /// Returns `true` when the keystroke belongs to the switcher and must not
  /// reach the previously focused application.
  fileprivate func handle(keyCode: Int) -> Bool {
    switch keyCode {
    case 123,
         126:
      emit(.move(.previous))
    case 124,
         125:
      emit(.move(.next))
    case 36,
         76:
      emit(.commitSelected)
    case 53:
      emit(.cancel)
    default:
      return false
    }
    return true
  }

  // MARK: Private

  private var eventTap: CFMachPort?
  private var accessRegistration: UUID?
  private var runLoopSource: CFRunLoopSource?
  private let debugLog: DebugLogClient
  private let emit: @Sendable (WindowSwitcherInteraction) -> Void

  /// Runs on the event-tap thread.
  private func install() {
    guard EventTapAccess.shared.permitsInput() else {
      emit(.cancel)
      return
    }
    let mask =
      (1 << CGEventType.keyDown.rawValue)
        | (1 << CGEventType.tapDisabledByTimeout.rawValue)
        | (1 << CGEventType.tapDisabledByUserInput.rawValue)
    let info = Unmanaged.passUnretained(self).toOpaque()
    guard
      let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: CGEventMask(mask),
        callback: windowSwitcherInputTapCallback,
        userInfo: info,
      )
    else {
      debugLog.log("HUDDiag", "window switcher input tap create FAILED")
      return
    }
    guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
      CFMachPortInvalidate(tap)
      debugLog.log("HUDDiag", "window switcher input source create FAILED")
      return
    }
    EventTapThread.shared.addSource(source)
    CGEvent.tapEnable(tap: tap, enable: true)
    eventTap = tap
    runLoopSource = source
    accessRegistration = EventTapAccess.shared.register { [weak self] in
      EventTapThread.shared.perform { [weak self] in
        self?.teardown()
        self?.emit(.cancel)
      }
    }
    guard accessRegistration != nil else {
      teardown()
      emit(.cancel)
      return
    }
    debugLog.log("HUDDiag", "window switcher input armed")
  }

  private func teardown() {
    EventTapAccess.shared.unregister(accessRegistration)
    accessRegistration = nil
    if let eventTap {
      CGEvent.tapEnable(tap: eventTap, enable: false)
      CFMachPortInvalidate(eventTap)
    }
    if let runLoopSource {
      EventTapThread.shared.removeSource(runLoopSource)
    }
    eventTap = nil
    runLoopSource = nil
    debugLog.log("HUDDiag", "window switcher input disarmed")
  }

}

private func windowSwitcherInputTapCallback(
  proxy _: CGEventTapProxy,
  type: CGEventType,
  event: CGEvent,
  refcon: UnsafeMutableRawPointer?,
) -> Unmanaged<CGEvent>? {
  guard EventTapAccess.shared.permitsCallbackInput else { return Unmanaged.passUnretained(event) }
  guard let refcon else { return Unmanaged.passUnretained(event) }
  let tap = Unmanaged<WindowSwitcherInputTap>.fromOpaque(refcon).takeUnretainedValue()
  switch type {
  case .keyDown:
    let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
    return tap.handle(keyCode: keyCode) ? nil : Unmanaged.passUnretained(event)

  case .tapDisabledByTimeout,
       .tapDisabledByUserInput:
    tap.reEnable()
    return Unmanaged.passUnretained(event)

  default:
    return Unmanaged.passUnretained(event)
  }
}

// MARK: - HUDPosition + Action Presentation

extension HUDPosition {
  fileprivate var actionContentAlignment: Alignment {
    switch self {
    case .topLeading: .topLeading
    case .top: .top
    case .topTrailing: .topTrailing
    case .leading: .leading
    case .center: .center
    case .trailing: .trailing
    case .bottomLeading: .bottomLeading
    case .bottom: .bottom
    case .bottomTrailing: .bottomTrailing
    }
  }

  fileprivate var actionMotionAnchor: UnitPoint {
    switch self {
    case .topLeading: .topLeading
    case .top: .top
    case .topTrailing: .topTrailing
    case .leading: .leading
    case .center: .center
    case .trailing: .trailing
    case .bottomLeading: .bottomLeading
    case .bottom: .bottom
    case .bottomTrailing: .bottomTrailing
    }
  }

  /// Edge positions begin just outside the chosen edge; the center stays put.
  /// Corners use a diagonal vector with the same perceived travel as the
  /// 16-point cardinal motion.
  fileprivate var actionHiddenOffset: CGSize {
    switch self {
    case .topLeading: CGSize(width: -12, height: -12)
    case .top: CGSize(width: 0, height: -16)
    case .topTrailing: CGSize(width: 12, height: -12)
    case .leading: CGSize(width: -16, height: 0)
    case .center: .zero
    case .trailing: CGSize(width: 16, height: 0)
    case .bottomLeading: CGSize(width: -12, height: 12)
    case .bottom: CGSize(width: 0, height: 16)
    case .bottomTrailing: CGSize(width: 12, height: 12)
    }
  }
}

extension HUDSize {
  fileprivate var actionScale: CGFloat {
    switch self {
    case .small: 0.84
    case .standard: 1
    case .large: 1.18
    }
  }
}

// MARK: - WorkspaceHUDSubtitleView

@MainActor
private struct WorkspaceHUDSubtitleView: View {

  // MARK: Internal

  let subtitle: String
  let symbolIconName: String?

  var body: some View {
    Group {
      if let symbolIconName {
        let lines = subtitle.split(
          separator: "\n",
          maxSplits: 1,
          omittingEmptySubsequences: false,
        )
        if lines.count == 2 {
          VStack(alignment: .leading, spacing: 0) {
            symbolLine(String(lines[0]), symbolIconName: symbolIconName)
              .lineLimit(1)
            Text(String(lines[1]))
              .lineLimit(1)
          }
        } else {
          symbolLine(subtitle, symbolIconName: symbolIconName)
            .lineLimit(2)
        }
      } else {
        Text(subtitle)
          .lineLimit(2)
      }
    }
    .font(.caption2)
    .foregroundStyle(.secondary)
    .multilineTextAlignment(.leading)
  }

  // MARK: Private

  private func symbolLine(
    _ text: String,
    symbolIconName: String,
  ) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Image(systemName: symbolIconName)
        .font(.caption2.weight(.semibold))
        .accessibilityLabel("Workspace Chain")
        .accessibilityHidden(symbolIconName != "link")
      Text(text)
    }
  }

}

// MARK: - WorkspaceHUDView

@MainActor
private struct WorkspaceHUDView: View {

  // MARK: Internal

  let content: ActionHUDContentModel
  let presentation: HUDPresentationModel
  let position: HUDPosition
  let size: HUDSize

  var body: some View {
    let value = content.value
    let transition = presentation.transition
    let surfaceSize = value.confirmation != nil
      ? content.confirmationSize
      : HUDLayout.actionSurfaceSize(
        name: value.name,
        subtitle: value.subtitle,
        subtitleSymbolIconName: value.subtitleSymbolIconName,
      )
    ZStack(alignment: .top) {
      HUDGlassSurface(surface: RoundedRectangle(cornerRadius: value.confirmation == nil ? surfaceSize.height / 2 : 22)) {
        Color.clear
          .frame(width: surfaceSize.width, height: surfaceSize.height)
      }
      .animation(
        reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.78),
        value: surfaceSize,
      )
      .shadow(color: .black.opacity(0.24), radius: 12, y: 6)

      ZStack(alignment: .leading) {
        if let request = value.confirmation {
          AssignmentConfirmationControls(
            request: request,
            suppressFuture: Binding(
              get: { content.suppressFuture },
              set: { content.suppressFuture = $0 },
            ),
            confirm: content.confirm,
            cancel: content.cancel,
          )
          .id(request.id)
          .transition(.opacity)
        } else {
          HStack(spacing: 11) {
            ZStack {
              Circle()
                .fill(Color.accentColor.opacity(0.16))
              Circle()
                .strokeBorder(Color.accentColor.opacity(0.30), lineWidth: 1)
              Image(systemName: value.symbolIconName ?? "square.stack.3d.up.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
              Text(value.name)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
              if let subtitle = value.subtitle {
                WorkspaceHUDSubtitleView(
                  subtitle: subtitle,
                  symbolIconName: value.subtitleSymbolIconName,
                )
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .id(value.revision)
          .transition(.opacity)
          .padding(.horizontal, 14)
          .padding(.vertical, 9)
        }
      }
      .frame(
        width: surfaceSize.width,
        height: surfaceSize.height,
        alignment: .leading,
      )
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.14),
        value: value.revision,
      )
    }
    .frame(
      width: content.canvasSize.width,
      height: content.canvasSize.height,
      alignment: position.actionContentAlignment,
    )
    .padding(HUDLayout.actionShadowPadding)
    .frame(
      width: content.canvasSize.width + HUDLayout.actionShadowPadding * 2,
      height: content.canvasSize.height + HUDLayout.actionShadowPadding * 2,
    )
    .modifier(
      ActionHUDPresentationModifier(
        phase: transition.phase,
        position: position,
      )
    )
    .padding(HUDLayout.actionMotionPadding)
    .scaleEffect(size.actionScale)
    .frame(
      width: (content.canvasSize.width + (HUDLayout.actionShadowPadding + HUDLayout.actionMotionPadding) * 2) * size.actionScale,
      height: (content.canvasSize.height + (HUDLayout.actionShadowPadding + HUDLayout.actionMotionPadding) * 2) * size
        .actionScale,
    )
    .accessibilityElement(children: .contain)
    .transaction(value: transition) { [weak presentation] transaction in
      transaction.addAnimationCompletion(criteria: .removed) { [weak presentation] in
        Task { @MainActor [weak presentation] in
          presentation?.animationDidComplete(transition)
        }
      }
    }
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - ActionHUDPresentationModifier

struct ActionHUDPresentationModifier: ViewModifier {

  // MARK: Internal

  let phase: HUDPresentationPhase
  let position: HUDPosition

  func body(content: Content) -> some View {
    let transform = transform
    content
      .offset(transform.offset)
      .scaleEffect(
        transform.scale,
        anchor: position.actionMotionAnchor,
      )
      .animation(
        transformAnimation,
        value: phase,
      )
      .opacity(transform.opacity)
      .animation(
        opacityAnimation,
        value: phase,
      )
  }

  // MARK: Private

  private struct Transform {
    let opacity: Double
    let scale: CGFloat
    let offset: CGSize
  }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var transform: Transform {
    if reduceMotion {
      return Transform(
        opacity: phase == .expanded ? 1 : 0,
        scale: 1,
        offset: .zero,
      )
    }
    return switch phase {
    case .hidden:
      Transform(opacity: 0, scale: 0, offset: position.actionHiddenOffset)
    case .expanded:
      Transform(opacity: 1, scale: 1, offset: .zero)
    case .collapsing:
      Transform(opacity: 0, scale: 0, offset: position.actionHiddenOffset)
    }
  }

  private var transformAnimation: Animation {
    if reduceMotion {
      return .easeOut(
        duration: HUDPresentationTiming.seconds(
          HUDPresentationTiming.reducedMotionDurationMs
        )
      )
    }
    return switch phase {
    case .hidden:
      .linear(duration: 0)

    case .expanded:
      .spring(
        response: HUDPresentationTiming.seconds(
          HUDPresentationTiming.actionEntryDurationMs
        ),
        dampingFraction: 0.78,
        blendDuration: 0.06,
      )

    case .collapsing:
      // The reference animation contracts with a monotonic spring tail. A
      // critically damped exit keeps that shape without crossing through zero
      // and exposing a tiny mirrored rebound.
      .spring(
        response: HUDPresentationTiming.seconds(
          HUDPresentationTiming.actionExitDurationMs
        ),
        dampingFraction: 1,
        blendDuration: 0.06,
      )
    }
  }

  private var opacityAnimation: Animation {
    if reduceMotion {
      return .easeOut(
        duration: HUDPresentationTiming.seconds(
          HUDPresentationTiming.reducedMotionDurationMs
        )
      )
    }
    return switch phase {
    case .hidden:
      .linear(duration: 0)

    case .expanded:
      // Beta 6 keeps filling the surface while geometry grows. A longer,
      // continuous reveal avoids the previous 150ms jump to full opacity.
      .easeOut(
        duration: HUDPresentationTiming.seconds(
          HUDPresentationTiming.actionOpacityEntryDurationMs
        )
      )

    case .collapsing:
      // Keep the notification solid through the first half of its contraction,
      // then finish the fade alongside the spring's final visible tail.
      .easeIn(
        duration: HUDPresentationTiming.seconds(
          HUDPresentationTiming.actionExitOpacityDurationMs
        )
      )
      .delay(
        HUDPresentationTiming.seconds(
          HUDPresentationTiming.actionExitOpacityDelayMs
        )
      )
    }
  }

}

// MARK: - WindowSwitcherPresentationModifier

private struct WindowSwitcherPresentationModifier: ViewModifier {

  // MARK: Internal

  let phase: HUDPresentationPhase

  func body(content: Content) -> some View {
    content
      .opacity(phase == .hidden ? 0 : 1)
      .animation(
        reduceMotion
          ? nil
          : .easeInOut(
            duration: HUDPresentationTiming.seconds(
              HUDPresentationTiming.windowSwitcherFadeDurationMs
            )
          ),
        value: phase,
      )
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - HUDGlassSurface

struct HUDGlassSurface<Content: View, Surface: InsettableShape>: View {
  let surface: Surface
  @ContentBuilder let content: Content

  var body: some View {
    if #available(macOS 26.0, *) {
      content
        .glassEffect(.regular, in: surface)
    } else {
      content
        .background(.regularMaterial, in: surface)
        .overlay(
          surface
            .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
    }
  }
}

// MARK: - WindowSwitcherItem

private struct WindowSwitcherItem: Identifiable {
  let key: WindowKey
  let appName: String
  let windowTitle: String?
  let icon: NSImage
  let indicators: WindowSwitcherIndicators

  var id: WindowKey {
    key
  }
}

// MARK: - WindowSwitcherHUDView

@MainActor
private struct WindowSwitcherHUDView: View {
  let content: WindowSwitcherContentModel
  let presentation: HUDPresentationModel
  let onSelect: @Sendable (WindowSwitcherInteraction) -> Void

  var body: some View {
    let value = content.value
    let transition = presentation.transition
    let selectedItem = value.items.first {
      value.byWindow
        ? $0.key == value.selected
        : $0.key.bundleId == value.selected.bundleId
    }?.key

    HUDGlassSurface(surface: RoundedRectangle(cornerRadius: 24, style: .continuous)) {
      VStack(spacing: 0) {
        WindowSwitcherHeader(
          byWindow: value.byWindow,
          isCompact: value.surfaceSize.width < 240,
        )

        ScrollViewReader { proxy in
          ScrollView(.horizontal) {
            HStack(spacing: 6) {
              ForEach(value.items) { item in
                WindowSwitcherItemView(
                  item: item,
                  isSelected: item.key == selectedItem,
                  showsWindowTitle: value.byWindow,
                  onHighlight: { onSelect(.select(item.key)) },
                  onSelect: { onSelect(.commit(item.key)) },
                )
              }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
          }
          .scrollIndicators(.hidden)
          .onAppear {
            if let selectedItem {
              proxy.scrollTo(selectedItem, anchor: .center)
            }
          }
          .onChange(of: selectedItem) { _, item in
            if let item {
              proxy.scrollTo(item, anchor: .center)
            }
          }
        }
      }
      .frame(width: value.surfaceSize.width, height: value.surfaceSize.height)
    }
    .shadow(
      color: .black.opacity(0.32),
      radius: HUDLayout.windowSwitcherShadowRadius,
      y: HUDLayout.windowSwitcherShadowYOffset,
    )
    .padding(HUDLayout.windowSwitcherShadowPadding)
    .modifier(
      WindowSwitcherPresentationModifier(phase: transition.phase)
    )
    .transaction(value: transition) { [weak presentation] transaction in
      transaction.addAnimationCompletion(criteria: .removed) { [weak presentation] in
        Task { @MainActor [weak presentation] in
          presentation?.animationDidComplete(transition)
        }
      }
    }
  }
}

// MARK: - WindowSwitcherHeader

@MainActor
private struct WindowSwitcherHeader: View {
  let byWindow: Bool
  let isCompact: Bool

  var body: some View {
    HStack(spacing: 6) {
      Image(
        systemName: byWindow
          ? "macwindow.on.rectangle"
          : "square.stack.3d.up"
      )
      .font(.system(size: 11, weight: .semibold))
      .foregroundStyle(.tint)
      .symbolRenderingMode(.hierarchical)
      .accessibilityHidden(true)

      Text(byWindow ? "Window cycle" : "App cycle")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)

      Spacer(minLength: 12)

      HStack(spacing: 5) {
        if !isCompact {
          WindowSwitcherKeyCap("←  →")
        }
        WindowSwitcherKeyCap("↩")
      }
      .accessibilityHidden(true)
    }
    .padding(.horizontal, 14)
    .frame(height: 32)
  }
}

// MARK: - WindowSwitcherKeyCap

@MainActor
private struct WindowSwitcherKeyCap: View {
  init(_ label: String) {
    self.label = label
  }

  let label: String

  var body: some View {
    Text(label)
      .font(.caption2.monospaced().weight(.medium))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 5)
      .frame(height: 18)
      .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
      .overlay {
        RoundedRectangle(cornerRadius: 5)
          .strokeBorder(.white.opacity(0.1), lineWidth: 0.5)
      }
  }
}

// MARK: - WindowSwitcherItemView

@MainActor
private struct WindowSwitcherItemView: View {

  // MARK: Internal

  let item: WindowSwitcherItem
  let isSelected: Bool
  let showsWindowTitle: Bool
  let onHighlight: @MainActor () -> Void
  let onSelect: @MainActor () -> Void

  var body: some View {
    Button(action: onSelect) {
      VStack(spacing: 5) {
        WindowSwitcherAppIcon(
          icon: item.icon,
          indicators: item.indicators,
        )
        Text(item.appName)
          .font(.caption.weight(.medium))
          .foregroundStyle(isSelected ? .primary : .secondary)
          .lineLimit(1)
        if showsWindowTitle {
          Group {
            if let windowTitle = item.windowTitle {
              Text(windowTitle)
            } else {
              Text("Window")
            }
          }
          .font(.caption2)
          .foregroundStyle(isSelected ? .secondary : .tertiary)
          .lineLimit(1)
        }
      }
      .frame(width: 84, height: showsWindowTitle ? 110 : 90)
      .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .background(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(backgroundStyle)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(
            borderStyle,
            lineWidth: 1,
          )
      )
      .shadow(
        color: isSelected ? Color.accentColor.opacity(0.2) : .clear,
        radius: 10,
        y: 3,
      )
      .scaleEffect(isSelected ? 1.025 : (isHovering ? 1.012 : 1))
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      isHovering = hovering
      if hovering {
        onHighlight()
      }
    }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: isHovering)
    .animation(
      reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.86),
      value: isSelected,
    )
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityLabel(item.appName)
    .accessibilityValue(indicatorAccessibilityValue)
    .accessibilityHint("Select")
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovering = false

  private var backgroundStyle: Color {
    if isSelected {
      return Color.accentColor.opacity(0.13)
    }
    if isHovering {
      return Color.white.opacity(0.06)
    }
    return .clear
  }

  private var borderStyle: Color {
    if isSelected {
      return Color.accentColor.opacity(0.48)
    }
    if isHovering {
      return Color.white.opacity(0.16)
    }
    return .clear
  }

  private var indicatorAccessibilityValue: String {
    var values = [String]()
    if item.indicators.isFloating {
      values.append(String(localized: "Floating"))
    }
    if item.indicators.isShared {
      values.append(String(localized: "Shared Apps"))
    }
    if item.indicators.isBorrowed {
      values.append(String(localized: "Borrow"))
    }
    if item.indicators.isFocused {
      values.append(String(localized: "Focused"))
    }
    if item.indicators.isFullscreen {
      values.append(String(localized: "Fullscreen"))
    }
    if item.indicators.isStacked {
      values.append(String(localized: "Stacked"))
    }
    return values.formatted()
  }

}

// MARK: - WindowSwitcherAppIcon

@MainActor
private struct WindowSwitcherAppIcon: View {
  let icon: NSImage
  let indicators: WindowSwitcherIndicators

  var body: some View {
    Image(nsImage: icon)
      .resizable()
      .scaledToFit()
      .frame(width: 54, height: 54)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 2)
      .overlay(alignment: .topLeading) {
        if let hex = indicators.stackColorHex {
          WindowSwitcherIndicatorGroup {
            WindowSwitcherIndicatorSymbol(symbol: "rectangle.stack.fill", color: Color(hex: hex) ?? .green)
          }
          .offset(x: -3, y: -2)
          .accessibilityHidden(true)
        }
      }
      .overlay(alignment: .topTrailing) {
        if indicators.isFocused {
          Circle()
            .fill(Color.accentColor)
            .stroke(.white.opacity(0.9), lineWidth: 1.5)
            .frame(width: 8, height: 8)
            .shadow(color: Color.accentColor.opacity(0.55), radius: 3)
            .offset(x: 2, y: -2)
            .accessibilityHidden(true)
        }
      }
      .overlay(alignment: .bottomLeading) {
        if indicators.isShared || indicators.isBorrowed {
          WindowSwitcherIndicatorGroup {
            if indicators.isShared {
              WindowSwitcherIndicatorSymbol(
                symbol: "person.2.fill",
                color: .blue,
              )
            }
            if indicators.isBorrowed {
              WindowSwitcherIndicatorSymbol(
                symbol: "rectangle.righthalf.inset.filled",
                color: .purple,
              )
            }
          }
          .offset(x: -3, y: 2)
        }
      }
      .overlay(alignment: .bottomTrailing) {
        if indicators.isFloating || indicators.isFullscreen {
          WindowSwitcherIndicatorGroup {
            if indicators.isFloating {
              WindowSwitcherIndicatorSymbol(
                symbol: "rectangle.on.rectangle",
                color: .orange,
              )
            }
            if indicators.isFullscreen {
              WindowSwitcherIndicatorSymbol(
                symbol: "arrow.up.left.and.arrow.down.right",
                color: .cyan,
              )
            }
          }
          .offset(x: 3, y: 2)
        }
      }
  }
}

// MARK: - WindowSwitcherIndicatorGroup

@MainActor
private struct WindowSwitcherIndicatorGroup<Content: View>: View {
  @ContentBuilder let content: Content

  var body: some View {
    HStack(spacing: 2) {
      content
    }
    .padding(.horizontal, 3)
    .frame(height: 14)
    .background(.black.opacity(0.68), in: Capsule())
    .overlay {
      Capsule()
        .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
    }
    .shadow(color: .black.opacity(0.32), radius: 3, y: 1)
    .accessibilityHidden(true)
  }
}

// MARK: - WindowSwitcherIndicatorSymbol

@MainActor
private struct WindowSwitcherIndicatorSymbol: View {
  let symbol: String
  let color: Color

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: 7.5, weight: .bold))
      .foregroundStyle(color)
      .frame(width: 8, height: 8)
  }
}

// MARK: - InteractiveHUDPanel

@MainActor
private final class InteractiveHUDPanel: NSPanel {
  var acceptsConfirmation = false
  var onCancel: (() -> Void)?

  override var canBecomeKey: Bool {
    acceptsConfirmation
  }

  override var canBecomeMain: Bool {
    false
  }

  override func resignKey() {
    super.resignKey()
    onCancel?()
  }

  override func cancelOperation(_: Any?) {
    onCancel?()
  }
}
