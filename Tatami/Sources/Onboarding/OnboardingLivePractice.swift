// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ComposableArchitecture
import QuartzCore
import SwiftUI
import TatamiKit

// MARK: - PracticePanelPresentation

enum PracticePanelPresentation: Equatable, Sendable {
  case demonstration
  case practice
  case result

  static let resultRevealDelay = Duration.milliseconds(650)

  var width: CGFloat {
    switch self {
    case .demonstration: 800
    case .practice: 400
    case .result: 620
    }
  }
}

// MARK: - PracticePanelLayout

struct PracticePanelLayout: Equatable, Sendable {
  let presentation: PracticePanelPresentation
  let size: CGSize
}

// MARK: - PracticePanelArrival

@Observable
final class PracticePanelArrival {
  var presentation: PracticePanelPresentation?
}

// MARK: - PracticeResultControls

struct PracticeResultControls: ViewModifier {
  func body(content: Content) -> some View {
    let ready = arrival.presentation == .result
    content
      .opacity(ready ? 1 : 0)
      .allowsHitTesting(ready)
      .accessibilityHidden(!ready)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: ready)
  }

  @Environment(PracticePanelArrival.self) private var arrival
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
}

// MARK: - OnboardingLivePracticeHUD

private struct OnboardingLivePracticeHUD: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>
  let activation: StoreOf<WorkspaceActivationFeature>
  let initialDisplayWidth: CGFloat
  let onDismiss: () -> Void
  let onDisplayChanged: (DisplayName) -> Void
  let onLayoutChanged: (PracticePanelLayout) -> Void

  var body: some View {
    let workspaces = store.normalWorkspaces.filter { !$0.apps.isEmpty }
    let host = workspaces.first { $0.id == activation.primaryActiveWorkspaceID }
    let display = host.flatMap { host in
      activation.activeWorkspacesByDisplay.first { $0.value == host.id }?.key
    }
    let layoutRequest = layoutRequest(for: host?.id)
    let layoutSample = store.liveLayoutSample.flatMap { $0.request == layoutRequest ? $0 : nil }
    let snapshot = PracticeSnapshot(
      host: host?.id,
      layout: layoutSample,
      focused: activation.lastObservedFocusedWindow,
      borrowedWorkspace: display.flatMap { activation.compositionsByDisplay[$0]?.borrowed.first?.workspace },
      isSettling: activation.isActivating || !activation.activeLayoutWriteGenerations.isEmpty
        || host.map { !activation.layoutWorkspaceIDs.contains($0.id) } == true
        || display.map { activation.borrowHydrationsByDisplay[$0] != nil } == true,
    )

    VStack(alignment: .leading, spacing: presentation == .demonstration ? 19 : 14) {
      header

      ZStack(alignment: .topLeading) {
        practiceContent(workspaces: workspaces, host: host, display: display, snapshot: snapshot, layoutRequest: layoutRequest)
      }
      .animation(reduceMotion ? nil : OnboardingMotion.transition, value: completion != nil)

      if !showsResult {
        Divider()
        HStack(spacing: 12) {
          Button {
            store.send(.backButtonTapped)
          } label: {
            Label("Back to Workspaces", systemImage: "chevron.left")
          }
          .buttonStyle(.borderless)

          if canReturnToPreviousLesson {
            Button {
              goToPreviousLesson(host: host, borrowedWorkspace: snapshot.borrowedWorkspace)
            } label: {
              Label("Previous Lesson", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
          }

          Spacer()

          if lesson != .complete {
            Button("Skip Step") {
              showsSkipStepAlert = true
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
          }
        }
      }
    }
    .font(.callout)
    .padding(presentation == .practice ? 20 : 32)
    .frame(width: min(presentation.width, (displayWidth ?? initialDisplayWidth) - 32))
    .fixedSize(horizontal: false, vertical: true)
    .alert("Skip This Step?", isPresented: $showsSkipStepAlert) {
      Button("Keep Practicing", role: .cancel) { }
      Button("Skip Step") {
        skipCurrentLesson(workspaces: workspaces, host: host, borrowedWorkspace: snapshot.borrowedWorkspace)
      }
    } message: {
      Text("Move on to the next lesson without trying this step.")
    }
    .alert("End Live Practice?", isPresented: $showsEndPracticeAlert) {
      Button("Keep Practicing", role: .cancel) { }
      Button("Review Setup") {
        store.send(.guidedPracticeSkipped)
      }
    } message: {
      Text("You will move straight to reviewing your setup. You can return to practice anytime from Guided Setup.")
    }
    .task(id: layoutRequest) {
      if let layoutRequest {
        await store.send(.liveLayoutSampleRequested(layoutRequest)).finish()
      }
    }
    .task(id: completion?.lesson) {
      guard completion != nil else { return }
      do {
        try await Task.sleep(for: PracticePanelPresentation.resultRevealDelay)
        showsResult = true
      } catch { return }
    }
    .onChange(of: snapshot, initial: true) { _, current in
      advance(using: current)
    }
    .onGeometryChange(for: PracticePanelLayout.self) { [presentation] geometry in
      PracticePanelLayout(presentation: presentation, size: geometry.size)
    } action: { layout in
      onLayoutChanged(layout)
    }
    .onChange(of: display, initial: true) { _, current in
      updateDisplay(current)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
      updateDisplay(display)
    }
  }

  // MARK: Private

  @State private var lesson = PracticeLesson.arranging(from: nil)
  @State private var lessonHistory = [PracticeLesson]()
  @State private var tryingTopic: OnboardingPracticeTopic?
  @State private var completion: PracticeCompletion?
  @State private var showsResult = false
  @State private var showsSkipStepAlert = false
  @State private var showsEndPracticeAlert = false
  @State private var attemptStart: PracticeSnapshot?
  @State private var originalWorkspace: Workspace.ID?
  @State private var displayWidth: CGFloat?
  @State private var replayCount = 0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var canReturnToPreviousLesson: Bool {
    !lessonHistory.isEmpty
  }

  private var header: some View {
    let replay: (() -> Void)? =
      if isTrying {
        { showPreviewAgain() }
      } else if presentation == .demonstration, !reduceMotion {
        { replayCount += 1 }
      } else {
        nil
      }
    return VStack(alignment: .leading, spacing: 6) {
      OnboardingHUDHeader(
        title: heading,
        symbol: completion?.lesson.topic?.symbol ?? lesson.topic?.symbol ?? "rectangle.on.rectangle",
        presentation: presentation,
        replay: replay,
        dismiss: {
          if lesson == .complete {
            onDismiss()
          } else {
            showsEndPracticeAlert = true
          }
        },
      )
      if let stepNumber = (completion?.lesson ?? lesson).coreStepNumber {
        let totalLessons = 6 + OnboardingLiveExercise.guidedSequence.count
        HStack(spacing: 6) {
          Text("\(stepNumber) / \(totalLessons)")
            .font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(.secondary)
          Text(verbatim: "·")
            .font(.caption)
            .foregroundStyle(.tertiary)
          Text("Basics")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
      }
    }
  }

  private var heading: LocalizedStringResource {
    completion?.lesson.title ?? lesson.title
  }

  private var presentation: PracticePanelPresentation {
    if completion != nil {
      return showsResult ? .result : .practice
    }
    if lesson.topic != nil, !isTrying {
      return .demonstration
    }
    return .practice
  }

  private var isTrying: Bool {
    guard let current = lesson.topic else { return false }
    return tryingTopic == current
  }

  private func skipCurrentLesson(
    workspaces: [Workspace],
    host: Workspace?,
    borrowedWorkspace: Workspace.ID?,
  ) {
    tryingTopic = nil
    clearResult()
    switch lesson {
    case .arranging:
      store.send(.liveLayoutLessonEnded)
      if let host, let tree = activation.tilingTrees[host.id], tree.windows.count >= 2 {
        transition(to: .focusing(host: host.id, windows: Set(tree.windows), from: activation.lastObservedFocusedWindow))
      } else {
        transition(to: .switching(from: host?.id))
      }

    case .focusing:
      transition(to: .switching(from: host?.id))

    case .switching:
      if let host {
        transition(to: .borrowing(previous: host.id))
      } else {
        store.send(.guidedPracticeStarted)
      }

    case .borrowing:
      if let host, borrowedWorkspace != nil {
        transition(to: .returning(host: host.id))
      } else if let originalWorkspace, originalWorkspace != host?.id {
        transition(to: .resuming(workspace: originalWorkspace))
      } else {
        store.send(.guidedPracticeStarted)
      }

    case .returning(let hostID):
      if borrowedWorkspace != nil {
        store.send(.liveReturnTapped(hostID: hostID))
      }
      if
        let originalWorkspace,
        originalWorkspace != host?.id,
        workspaces.contains(where: { $0.id == originalWorkspace })
      {
        transition(to: .resuming(workspace: originalWorkspace))
      } else {
        store.send(.guidedPracticeStarted)
      }

    case .resuming,
         .complete:
      store.send(.guidedPracticeStarted)
    }
  }

  private func transition(to next: PracticeLesson, recordHistory: Bool = true) {
    if recordHistory, lesson.topic != next.topic {
      lessonHistory.append(lesson)
    }
    lesson = next
  }

  private func goToPreviousLesson(host: Workspace?, borrowedWorkspace: Workspace.ID?) {
    guard let previous = lessonHistory.popLast() else { return }
    tryingTopic = nil
    clearResult()
    if previous.topic == .borrow, borrowedWorkspace != nil, let hostID = host?.id {
      store.send(.liveReturnTapped(hostID: hostID))
    } else if lesson.topic == .layout {
      store.send(.liveLayoutLessonEnded)
    }
    lesson = previous
  }

  @ContentBuilder
  private func practiceContent(
    workspaces: [Workspace],
    host: Workspace?,
    display: DisplayName?,
    snapshot: PracticeSnapshot,
    layoutRequest: OnboardingLiveLayoutRequest?,
  ) -> some View {
    if let completion {
      VStack(alignment: .leading, spacing: 10) {
        OnboardingPracticeResult(completion: completion)
        if showsResult {
          HStack {
            Button("Try Again") { retry(completion) }
            Spacer()
            if lesson == .complete {
              Button("Next Lesson") {
                clearResult()
                store.send(.guidedPracticeStarted)
              }
              .buttonStyle(OnboardingPracticePrimaryButtonStyle())
            } else {
              Button("Next Preview") {
                if completion.lesson.topic == .layout, let hostID = host?.id {
                  store.send(.liveBalanceRestored(hostID))
                }
                clearResult()
              }
              .buttonStyle(OnboardingPracticePrimaryButtonStyle())
            }
          }
          .modifier(PracticeResultControls())
        }
      }
      .transition(.offset(y: 5).combined(with: .opacity))
    } else if let topic = lesson.topic, !isTrying {
      demonstration(topic: topic, host: host, workspaces: workspaces, display: display, canTry: canTry(snapshot)) {
        startTrying(topic, snapshot: snapshot)
      }
      .id(topic)
    } else if
      (layoutRequest != nil && snapshot.layout == nil)
      || (isTrying && lesson.topic == .borrow && snapshot.borrowedWorkspace != nil && snapshot.isSettling)
    {
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Checking your windows…")
          .foregroundStyle(.secondary)
      }
    } else {
      lessonContent(workspaces: workspaces, host: host, layoutSample: snapshot.layout)
        .transition(.opacity)
    }
  }

  private func updateDisplay(_ display: DisplayName?) {
    guard let display, let screen = DisplayResolver.connectedScreen(for: display) else { return }
    displayWidth = screen.visibleFrame.width
    onDisplayChanged(display)
  }

  private func demonstration(
    topic: OnboardingPracticeTopic,
    host: Workspace?,
    workspaces: [Workspace],
    display: DisplayName?,
    canTry: Bool,
    onTry: @escaping () -> Void,
  ) -> some View {
    let previewHost = host ?? workspaces.first
    let borrowed = topic == .returnBorrow
      ? display.flatMap { activation.compositionsByDisplay[$0]?.borrowed.first }
      : nil
    let target: Workspace? =
      switch topic {
      case .switchWorkspace: workspaces.first { $0.id != host?.id }
      case .borrow: borrowTarget(host: host)
      case .returnBorrow: borrowed.flatMap { store.draft.workspace(id: $0.workspace) }
      case .resumeWorkspace: originalWorkspace.flatMap { store.draft.workspace(id: $0) }
      case .layout,
           .focus: nil
      }
    let command: HotKeyAction? =
      switch topic {
      case .layout: .toggleOrientation
      case .focus: .cycleNextWindow
      case .switchWorkspace,
           .resumeWorkspace: target.map { .activateWorkspace($0.id) }
      case .borrow: target.map { .borrowWorkspace($0.id) }
      case .returnBorrow: .dismissBorrow
      }
    let actionLabel: LocalizedStringResource =
      switch (topic, target) {
      case (.switchWorkspace, let workspace?),
           (.resumeWorkspace, let workspace?): "Open “\(workspace.name)”"
      case (.borrow, let workspace?): "Borrow “\(workspace.name)”"
      default: topic.action
      }
    let targetLocation = target.flatMap { activation.state.displayShowing($0.id) }
    let targetDisplay = targetLocation ?? target?.displayHint
    let otherDisplay = display.flatMap { current in
      store.displays.first { candidate in
        targetDisplay.map { candidate.matches($0) && !candidate.matches(current) } ?? false
      }
    }
    let displayPreview: OnboardingPracticeDisplays? =
      if
        topic == .switchWorkspace || topic == .resumeWorkspace,
        let display,
        let otherDisplay,
        let currentScreen = DisplayResolver.connectedScreen(for: display),
        let targetScreen = DisplayResolver.connectedScreen(for: otherDisplay)
      {
        OnboardingPracticeDisplays(
          currentFrame: currentScreen.frame,
          targetFrame: targetScreen.frame,
          targetName: otherDisplay.name,
        )
      } else {
        nil
      }
    return OnboardingPracticeDemonstration(
      topic: topic,
      replayCount: replayCount,
      host: previewHost.map { OnboardingPracticeWorkspace(workspace: $0, tree: activation.tilingTrees[$0.id]) },
      target: target.map { OnboardingPracticeWorkspace(workspace: $0, tree: activation.tilingTrees[$0.id]) },
      focusedWindow: activation.lastObservedFocusedWindow,
      actionLabel: actionLabel,
      shortcut: command.flatMap { store.state.shortcut(for: $0)?.symbols },
      borrowEdge: borrowed?.edge ?? target?.borrowEdge ?? store.draft.settings.switching.borrowDefaultEdge ?? .right,
      borrowFraction: borrowed.map { Double($0.fraction) } ?? target?.borrowFraction ?? store.draft.settings.switching
        .borrowFraction,
      asksForBorrowEdge: topic == .borrow && target?.borrowEdge == nil
        && store.draft.settings.switching.borrowDefaultEdge == nil,
      displays: displayPreview,
      targetIsVisible: targetLocation != nil,
      canTry: canTry,
      onTry: onTry,
    )
  }

  private func startTrying(_ topic: OnboardingPracticeTopic, snapshot: PracticeSnapshot) {
    attemptStart = snapshot
    switch lesson {
    case .arranging:
      lesson = .arranging(from: nil)

    case .focusing(let host, let windows, _):
      let focused = snapshot.focused.flatMap { windows.contains($0) ? $0 : nil }
      lesson = .focusing(host: host, windows: windows, from: focused)

    case .switching:
      lesson = .switching(from: snapshot.host)

    default:
      break
    }
    tryingTopic = topic
    advance(using: snapshot)
  }

  private func showPreviewAgain() {
    tryingTopic = nil
    clearResult()
    if lesson.topic == .layout {
      store.send(.liveLayoutLessonEnded)
    }
  }

  private func layoutRequest(for hostID: Workspace.ID?) -> OnboardingLiveLayoutRequest? {
    guard
      case .arranging = lesson,
      store.canRunLiveCommands,
      !activation.isActivating,
      activation.activeLayoutWriteGenerations.isEmpty,
      let hostID,
      activation.layoutWorkspaceIDs.contains(hostID),
      let tree = activation.tilingTrees[hostID],
      case .branch = tree
    else { return nil }
    return OnboardingLiveLayoutRequest(workspaceID: hostID, tree: tree)
  }

  private func canTry(_ snapshot: PracticeSnapshot) -> Bool {
    guard !snapshot.isSettling else { return false }
    return switch lesson {
    case .arranging: layoutRequest(for: snapshot.host) == nil || snapshot.layout != nil
    case .borrowing: snapshot.borrowedWorkspace == nil
    case .returning: snapshot.borrowedWorkspace != nil
    case .resuming(let workspace): snapshot.host != workspace
    default: true
    }
  }

  private func clearResult() {
    completion = nil
    showsResult = false
  }

  private func retry(_ result: PracticeCompletion) {
    lesson = result.lesson
    clearResult()
    if let preparation = result.repeatPreparation {
      store.send(preparation)
    }
  }

  private func recordSuccess(
    detail: String?,
    addition: String? = nil,
    repeatPreparation: OnboardingFeature.Action? = nil,
  ) {
    completion = PracticeCompletion(lesson: lesson, detail: detail, addition: addition, repeatPreparation: repeatPreparation)
    tryingTopic = nil
  }

  private func lessonContent(
    workspaces: [Workspace],
    host: Workspace?,
    layoutSample: OnboardingLiveLayoutSample?,
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      switch lesson {
      case .arranging:
        if let host, let layoutSample, layoutSample.frames.count >= 2 {
          HStack {
            Button("Flip split") { store.send(.liveSplitTapped(host.id)) }
              .buttonStyle(OnboardingPracticePrimaryButtonStyle())
            Spacer()
            practiceShortcut(.toggleOrientation, label: "Flip split")
          }
        } else if let candidate = workspaces.first(where: {
          $0.id != host?.id && (host == nil || $0.apps.count(where: { $0.layout == .tiled }) >= 2)
        }) {
          Text("Open a workspace to practice with its windows.")
            .foregroundStyle(.secondary)
          openWorkspace(candidate)
        } else {
          Text("Open two tiled windows in the same workspace to try the layout.")
            .foregroundStyle(.secondary)
          Button("Edit Workspaces") { store.send(.stepSelected(.workspaces)) }
        }

      case .focusing(let hostID, _, let focused):
        if focused == nil {
          Text("Click one of your windows first to give it keyboard focus.")
            .foregroundStyle(.secondary)
        }
        HStack(spacing: 8) {
          Button("Next window") { store.send(.liveNextWindowTapped(hostID)) }
            .buttonStyle(OnboardingPracticePrimaryButtonStyle())
            .disabled(!store.canRunLiveCommands || host?.id != hostID)
          practiceShortcut(.cycleNextWindow, label: "Next window")
          Spacer(minLength: 4)
        }

      case .switching:
        if workspaces.count < 2 {
          Text("Add apps to two workspaces to see how they switch and fit together.")
            .foregroundStyle(.secondary)
          HStack(spacing: 10) {
            Button("Edit Workspaces") { store.send(.stepSelected(.workspaces)) }
            if
              let host,
              store.activeWorkspaces.contains(where: {
                $0.id != host.id
                  && $0.apps.contains(where: { $0.layout == .tiled })
                  && activation.state.displayShowing($0.id) == nil
              })
            {
              Button("Skip to Borrow") {
                transition(to: .borrowing(previous: host.id))
                completion = nil
              }
              .buttonStyle(.borderless)
            }
          }
        } else if let target = workspaces.first(where: { $0.id != host?.id }) {
          openWorkspace(target)
        }

      case .borrowing:
        if let host, let target = borrowTarget(host: host) {
          OnboardingPracticeAction(
            workspace: target,
            title: "Borrow",
            accessibilityTitle: "Borrow “\(target.name)”",
            action: { store.send(.liveBorrowTapped(workspaceID: target.id, hostID: host.id)) },
          )
          .disabled(!store.canRunLiveCommands)
          practiceShortcut(.borrowWorkspace(target.id), label: "Borrow “\(target.name)”")
          if target.borrowEdge == nil, store.draft.settings.switching.borrowDefaultEdge == nil {
            Text("With the shortcut, use an arrow key to choose a side.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        } else {
          Text("Workspaces already visible on another display stay there. To try Borrow, add a workspace with tiled apps.")
            .foregroundStyle(.secondary)
          Button("Edit Workspaces") { store.send(.stepSelected(.workspaces)) }
          if let originalWorkspace, originalWorkspace != host?.id {
            Button("Resume Your Work") {
              transition(to: .resuming(workspace: originalWorkspace))
              completion = nil
            }
            .buttonStyle(.borderless)
          }
        }

      case .returning(let hostID):
        HStack {
          Button("Return Borrowed Workspace") { store.send(.liveReturnTapped(hostID: hostID)) }
            .buttonStyle(OnboardingPracticePrimaryButtonStyle())
            .disabled(!store.canRunLiveCommands || host?.id != hostID)
          Spacer()
          practiceShortcut(.dismissBorrow, label: "Return Borrowed Workspace")
        }

      case .resuming(let workspaceID):
        if let target = workspaces.first(where: { $0.id == workspaceID }) {
          openWorkspace(target)
        }

      case .complete:
        EmptyView()
      }
      if let cue = inputCue(in: lesson, workspaces: workspaces, host: host) {
        OnboardingInputDesk(cue: cue, compact: true)
      }
    }
  }

  private func borrowTarget(host: Workspace?) -> Workspace? {
    guard let host, case .borrowing(let previous) = lesson else { return nil }
    let candidates = store.activeWorkspaces.filter { workspace in
      workspace.id != host.id
        && workspace.apps.contains(where: { $0.layout == .tiled })
        && activation.state.displayShowing(workspace.id) == nil
    }
    return candidates.first { $0.id == previous } ?? candidates.first
  }

  private func openWorkspace(_ workspace: Workspace) -> some View {
    let label: LocalizedStringResource = "Open “\(workspace.name)”"
    return VStack(alignment: .leading, spacing: 6) {
      OnboardingPracticeAction(
        workspace: workspace,
        title: "Open",
        accessibilityTitle: label,
        action: { store.send(.liveWorkspaceSelected(workspace.id)) },
      )
      practiceShortcut(.activateWorkspace(workspace.id), label: label)
    }
    .disabled(!store.canRunLiveCommands)
  }

  private func practiceShortcut(_ action: HotKeyAction, label: LocalizedStringResource) -> some View {
    OnboardingPracticeShortcut(store: store, action: action, label: label)
      .id(action)
  }

  private func inputCue(in lesson: PracticeLesson, workspaces: [Workspace], host: Workspace?) -> OnboardingInputCue? {
    let action: HotKeyAction?
    switch lesson {
    case .arranging: action = .toggleOrientation

    case .focusing: action = .cycleNextWindow

    case .switching:
      if
        store.draft.settings.gestures.enabled,
        let gesture = store.draft.settings.gestures.binding(for: .nextWorkspace)
      {
        return .trackpad(gesture)
      }
      action = workspaces.first { $0.id != host?.id }.map { .activateWorkspace($0.id) }

    case .borrowing: action = borrowTarget(host: host).map { .borrowWorkspace($0.id) }

    case .returning: action = .dismissBorrow

    case .resuming(let workspace): action = .activateWorkspace(workspace)

    case .complete: return nil
    }
    return action.flatMap { store.state.shortcut(for: $0) }.map { .keyboard($0.symbols) } ?? .click
  }

  private func advance(using snapshot: PracticeSnapshot) {
    guard isTrying, completion == nil, !snapshot.isSettling, let host = snapshot.host else { return }
    switch lesson {
    case .arranging(let before):
      guard let current = snapshot.layout, current.frames.count >= 2 else { return }
      if
        let before,
        case .branch(let previous) = before.request.tree,
        case .branch(let updated) = current.request.tree,
        previous.split != updated.split,
        current.showsChangedFrames(from: before)
      {
        let windows = Set(current.frames.keys)
        let focused = snapshot.focused.flatMap { windows.contains($0) ? $0 : nil }
        let orientation: LocalizedStringResource = updated.split == .vertical ? "Side by Side" : "One Above the Other"
        recordSuccess(detail: String(localized: orientation))
        transition(to: .focusing(host: host, windows: windows, from: focused))
        store.send(.liveLayoutLessonEnded)
      } else if
        before?.request.workspaceID != current.request.workspaceID
        || before?.frames.keys != current.frames.keys
      {
        lesson = .arranging(from: current)
      }

    case .focusing(let original, let windows, let before):
      guard host == original else {
        completion = nil
        transition(to: .switching(from: host))
        return
      }
      guard let focused = snapshot.focused, windows.contains(focused), focused != before else { return }
      if before == nil {
        lesson = .focusing(host: host, windows: windows, from: focused)
      } else {
        recordSuccess(detail: store.allKnownApps.first { $0.bundleIdentifier == focused.bundleId }?.name)
        transition(to: .switching(from: host))
      }

    case .switching(from: nil):
      lesson = .switching(from: host)

    case .switching(from: let previous?):
      guard host != previous else { return }
      originalWorkspace = originalWorkspace ?? previous
      recordSuccess(detail: store.state.workspaceName(host))
      transition(to: snapshot.borrowedWorkspace != nil ? .returning(host: host) : .borrowing(previous: previous))

    case .borrowing:
      if let borrowed = snapshot.borrowedWorkspace {
        recordSuccess(
          detail: store.state.workspaceName(host),
          addition: store.state.workspaceName(borrowed),
          repeatPreparation: .liveReturnTapped(hostID: host),
        )
        transition(to: .returning(host: host))
      }

    case .returning(let borrowedInto):
      if host != borrowedInto {
        completion = nil
        transition(to: snapshot.borrowedWorkspace != nil ? .returning(host: host) : .borrowing(previous: borrowedInto))
      } else if snapshot.borrowedWorkspace == nil {
        recordSuccess(
          detail: store.state.workspaceName(host),
          repeatPreparation: attemptStart?.borrowedWorkspace.map { .liveBorrowTapped(workspaceID: $0, hostID: host) },
        )
        if
          let originalWorkspace,
          originalWorkspace != host,
          store.normalWorkspaces.contains(where: { $0.id == originalWorkspace && !$0.apps.isEmpty })
        {
          transition(to: .resuming(workspace: originalWorkspace))
        } else {
          transition(to: .complete)
        }
      }

    case .resuming(let workspace):
      if host == workspace {
        recordSuccess(
          detail: store.state.workspaceName(workspace),
          repeatPreparation: attemptStart?.host.map { .liveWorkspaceSelected($0) },
        )
        transition(to: .complete)
      }

    case .complete:
      break
    }
  }

}

// MARK: - PracticeSnapshot

private struct PracticeSnapshot: Equatable {
  let host: Workspace.ID?
  let layout: OnboardingLiveLayoutSample?
  let focused: WindowKey?
  let borrowedWorkspace: Workspace.ID?
  let isSettling: Bool
}

// MARK: - PracticeLesson

private enum PracticeLesson: Equatable {
  case arranging(from: OnboardingLiveLayoutSample?)
  case focusing(host: Workspace.ID, windows: Set<WindowKey>, from: WindowKey?)
  case switching(from: Workspace.ID?)
  case borrowing(previous: Workspace.ID)
  case returning(host: Workspace.ID)
  case resuming(workspace: Workspace.ID)
  case complete

  // MARK: Internal

  var coreStepNumber: Int? {
    switch self {
    case .arranging: 1
    case .focusing: 2
    case .switching: 3
    case .borrowing: 4
    case .returning: 5
    case .resuming: 6
    case .complete: nil
    }
  }

  var topic: OnboardingPracticeTopic? {
    switch self {
    case .arranging: .layout
    case .focusing: .focus
    case .switching: .switchWorkspace
    case .borrowing: .borrow
    case .returning: .returnBorrow
    case .resuming: .resumeWorkspace
    case .complete: nil
    }
  }

  var title: LocalizedStringResource {
    topic?.title ?? "Practice Complete"
  }
}

// MARK: - PracticeCompletion

private struct PracticeCompletion {
  let lesson: PracticeLesson
  let detail: String?
  let addition: String?
  let repeatPreparation: OnboardingFeature.Action?
}

// MARK: - OnboardingPracticeResult

private struct OnboardingPracticeResult: View {
  let completion: PracticeCompletion

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let topic = completion.lesson.topic {
        OnboardingHUDConfirmation(title: topic.confirmation)
      }
      if let detail = completion.detail {
        HStack(spacing: 6) {
          Text(detail)
            .lineLimit(1)
          if let addition = completion.addition {
            Image(systemName: "plus")
              .foregroundStyle(.secondary)
            Text(addition)
              .lineLimit(1)
          }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.accentColor.opacity(0.09), in: .rect(cornerRadius: 6))
        .accessibilityElement(children: .combine)
      }
    }
  }
}

// MARK: - OnboardingPracticeAction

private struct OnboardingPracticeAction: View {
  let workspace: Workspace
  let title: LocalizedStringResource
  let accessibilityTitle: LocalizedStringResource
  let action: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: workspace.symbolIconName ?? "square.stack.3d.up")
        .foregroundStyle(.tint)
        .frame(width: 18)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(workspace.name)
          .fontWeight(.semibold)
          .lineLimit(1)
        Text(workspace.apps.map(\.name).formatted(.list(type: .and)))
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 5)
      Button(title, action: action)
        .buttonStyle(OnboardingPracticePrimaryButtonStyle())
        .accessibilityLabel(Text(accessibilityTitle))
    }
  }
}

// MARK: - OnboardingPracticeShortcut

struct OnboardingPracticeShortcut: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>
  let action: HotKeyAction
  let label: LocalizedStringResource

  var body: some View {
    let shortcut = store.state.shortcut(for: action)
    Button {
      showsRecorder.toggle()
    } label: {
      if let shortcut {
        Label(shortcut.symbols, systemImage: "keyboard")
          .font(.caption.monospaced())
      } else {
        Label("Set Shortcut", systemImage: "keyboard")
          .font(.caption)
      }
    }
    .buttonStyle(.borderless)
    .foregroundStyle(.secondary)
    .help("Change Shortcut")
    .accessibilityLabel(Text("Shortcut for \(String(localized: label))"))
    .accessibilityValue(shortcut?.symbols ?? String(localized: "None"))
    .popover(isPresented: $showsRecorder, arrowEdge: .bottom) {
      VStack(alignment: .leading, spacing: 8) {
        Text(label)
          .font(.headline)
        Text("After saving, press your shortcut again to try the action.")
          .font(.caption)
          .foregroundStyle(.secondary)
        ShortcutRecorder(
          hotKey: store.state.shortcut(for: action),
          accessibilityLabel: label,
          conflict: { store.draft.shortcutConflict(for: $0, excluding: action) },
          onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
          onChange: {
            store.send(.shortcutChanged(action, $0))
            showsRecorder = false
          },
        )
      }
      .padding(12)
    }
  }

  // MARK: Private

  @State private var showsRecorder = false

}

// MARK: - OnboardingPracticeHost

private struct OnboardingPracticeHost: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>
  let activation: StoreOf<WorkspaceActivationFeature>
  let arrival: PracticePanelArrival
  let initialDisplayWidth: CGFloat
  let onDismiss: () -> Void
  let onDisplayChanged: (DisplayName) -> Void
  let onLayoutChanged: (PracticePanelLayout) -> Void

  var body: some View {
    content.environment(arrival)
  }

  // MARK: Private

  @ContentBuilder
  private var content: some View {
    if let trial = store.liveTrial {
      OnboardingLiveExerciseHUD(
        store: store,
        trial: trial,
        initialDisplayWidth: initialDisplayWidth,
        onDisplayChanged: onDisplayChanged,
        onLayoutChanged: onLayoutChanged,
      )
      .id(trial.id)
    } else if store.step == .switching {
      OnboardingLivePracticeHUD(
        store: store,
        activation: activation,
        initialDisplayWidth: initialDisplayWidth,
        onDismiss: onDismiss,
        onDisplayChanged: onDisplayChanged,
        onLayoutChanged: onLayoutChanged,
      )
    }
  }

}

// MARK: - OnboardingPracticePanel

struct OnboardingPracticePanel: NSViewRepresentable {
  final class AnchorView: NSView {

    // MARK: Lifecycle

    init(store: StoreOf<OnboardingFeature>, activation: StoreOf<WorkspaceActivationFeature>) {
      self.store = store
      self.activation = activation
      super.init(frame: .zero)
    }

    required init?(coder _: NSCoder) {
      nil
    }

    // MARK: Internal

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window == nil {
        dismiss(restoreWindow: false)
      } else {
        updateGuideWindowLevel()
        updatePresentation()
      }
    }

    func update(isPresented value: Bool, keepsGuideAboveWindows: Bool?) {
      if let keepsGuideAboveWindows, self.keepsGuideAboveWindows != keepsGuideAboveWindows {
        self.keepsGuideAboveWindows = keepsGuideAboveWindows
        updateGuideWindowLevel()
      }
      guard isPresented != value else { return }
      isPresented = value
      Task { @MainActor [weak self] in self?.updatePresentation() }
    }

    func dismiss(restoreWindow: Bool) {
      if !restoreWindow {
        for fade in fades.values where fade.closesAtEnd { finishFadeOut(fade.window) }
        fades.removeAll()
        stopDisplayLink()
      }
      guard let panel else { return }
      self.panel = nil
      hostingView = nil
      card = nil
      visibleCardFrame = nil
      layout = nil
      frameMotion = nil
      arrival.presentation = nil
      store.send(.practiceHUDCenteredChanged(false))
      let animate = restoreWindow && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      dismissBackdrop(animated: animate)
      fadeOut(panel, animated: animate)
      if restoreWindow, let window {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
      }
    }

    // MARK: Private

    private typealias FrameComponents = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>

    private struct WindowFade {
      let window: NSPanel
      let spring: OnboardingSpring<CGFloat>
      let closesAtEnd: Bool
    }

    private static let cornerRadius: CGFloat = 28
    private static let backdropMask: NSImage = {
      let radius = cornerRadius
      let size = NSSize(width: 2 * radius + 1, height: 2 * radius + 1)
      let mask = NSImage(size: size, flipped: false) { frame in
        NSColor.black.setFill()
        NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
        return true
      }
      mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
      mask.resizingMode = .stretch
      return mask
    }()

    private let store: StoreOf<OnboardingFeature>
    private let activation: StoreOf<WorkspaceActivationFeature>
    private let arrival = PracticePanelArrival()
    private var isPresented = false
    private var keepsGuideAboveWindows = false
    private var panel: PracticeHUDPanel?
    private var backdrop: NSPanel?
    private weak var hostingView: PracticeHUDHostingView<OnboardingPracticeHost>?
    private weak var card: NSVisualEffectView?
    private var visibleCardFrame: NSRect?
    private var layout: PracticePanelLayout?
    private var activeDisplay: DisplayName?
    private var displayLink: CADisplayLink?
    private var displayLinkScreenNumber: NSNumber?
    private var frameMotion: OnboardingSpring<FrameComponents>?
    private var motionBounds: NSRect?
    private var fades = [ObjectIdentifier: WindowFade]()
    private let margin: CGFloat = 16

    private func updateGuideWindowLevel() {
      // Live setup can bring the managed apps forward as soon as an edit is applied.
      window?.level = keepsGuideAboveWindows ? .floating : .normal
    }

    private func updatePresentation() {
      guard isPresented else {
        dismiss(restoreWindow: store.isPresented)
        return
      }
      guard panel == nil, let window else { return }

      activeDisplay = activation.primaryActiveWorkspaceID.flatMap { workspace in
        activation.activeWorkspacesByDisplay.first { $0.value == workspace }?.key
      }
      guard let screen = activeDisplay.flatMap(DisplayResolver.connectedScreen(for:)) ?? window.screen else { return }

      let hud = OnboardingPracticeHost(
        store: store,
        activation: activation,
        arrival: arrival,
        initialDisplayWidth: screen.visibleFrame.width,
        onDismiss: { [weak self] in
          self?.store.send(.stepSelected(.finish))
        },
        onDisplayChanged: { [weak self] display in
          self?.activeDisplay = display
          self?.placePanel()
        },
        onLayoutChanged: { [weak self] layout in
          self?.updateLayout(layout)
        },
      )
      let hostingView = PracticeHUDHostingView(rootView: hud)
      hostingView.sizingOptions = [.intrinsicContentSize]
      let material = NSVisualEffectView()
      material.material = .popover
      material.blendingMode = .behindWindow
      material.state = .active
      material.maskImage = Self.backdropMask
      material.wantsLayer = true
      material.layer?.cornerRadius = Self.cornerRadius
      material.layer?.masksToBounds = true
      material.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.25).cgColor
      material.layer?.borderWidth = 1
      let tint = PracticeHUDTintView(frame: material.bounds)
      tint.wantsLayer = true
      tint.autoresizingMask = [.width, .height]
      material.addSubview(tint)
      material.addSubview(hostingView)
      let surface = NSView(frame: .zero)
      surface.wantsLayer = true
      surface.addSubview(material)
      let panel = PracticeHUDPanel(
        contentRect: .zero,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false,
      )
      panel.isReleasedWhenClosed = false
      panel.backgroundColor = .clear
      panel.isOpaque = false
      panel.hasShadow = true
      panel.isFloatingPanel = true
      panel.level = .floating
      panel.hidesOnDeactivate = false
      panel.becomesKeyOnlyIfNeeded = true
      panel.collectionBehavior = [.moveToActiveSpace, .ignoresCycle, .stationary]
      panel.contentView = surface
      self.hostingView = hostingView
      card = material
      self.panel = panel
      layout = PracticePanelLayout(presentation: .demonstration, size: hostingView.fittingSize)
      store.send(.practiceHUDCenteredChanged(true))
      placePanel()
      window.orderOut(nil)
      let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      panel.alphaValue = reduceMotion ? 1 : 0
      panel.orderFrontRegardless()
      placePanel()
      if !reduceMotion {
        fade(panel, to: 1, on: screen)
      }
    }

    private func updateLayout(_ newLayout: PracticePanelLayout) {
      let changedPresentation = layout?.presentation != newLayout.presentation
      layout = newLayout
      store.send(.practiceHUDCenteredChanged(newLayout.presentation != .practice))
      placePanel(animated: changedPresentation)
    }

    private func placePanel(animated: Bool = false) {
      guard
        let panel,
        let layout,
        let screen = activeDisplay.flatMap(DisplayResolver.connectedScreen(for:)) ?? window?.screen
      else { return }
      let bounds = screen.visibleFrame
      updateBackdrop(for: layout.presentation, on: screen, below: panel)
      let size = layout.size
      guard size.width > 0, size.height > 0 else { return }
      let origin =
        switch layout.presentation {
        case .demonstration,
             .result:
          NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
        case .practice:
          NSPoint(x: bounds.minX + margin, y: bounds.maxY - size.height - margin)
        }
      let frame = NSRect(origin: origin, size: size).integral
      let current = visibleCardFrame ?? panel.frame
      let target = components(of: frame)
      if
        animated || frameMotion != nil,
        panel.isVisible,
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      {
        if frameMotion?.target == target {
          driveMotions(on: screen)
          return
        }
        if frameMotion != nil || frame != current {
          let start = CACurrentMediaTime()
          // Geometry can change during the trip. Keep the visible frame and its momentum.
          frameMotion = OnboardingSpring(
            OnboardingMotion.panel,
            from: components(of: current),
            to: target,
            velocity: frameMotion?.velocity(at: start) ?? .zero,
            start: start,
            tolerance: 0.25,
          )
          motionBounds = bounds.contains(current) && bounds.contains(frame) ? bounds : nil
          let backingFrame = current.union(frame).insetBy(dx: -24, dy: -24).integral
          let frameDuringMotion = panel.ignoresMouseEvents ? backingFrame.union(panel.frame) : backingFrame
          // Resize the native backing surface once. Moving the card within it
          // avoids reallocating a WindowServer surface on every animation frame.
          arrival.presentation = nil
          setCardFrame(current, in: panel, backingFrame: frameDuringMotion, moving: true)
          driveMotions(on: screen)
          return
        }
      }

      frameMotion = nil
      setCardFrame(frame, in: panel, backingFrame: frame, moving: false)
      arrival.presentation = layout.presentation
      panel.invalidateShadow()
      if !fades.isEmpty {
        driveMotions(on: screen)
      }
    }

    @objc
    private func stepMotion(_ link: CADisplayLink) {
      let time = link.targetTimestamp
      if let panel, let frameMotion {
        let frame = rect(from: frameMotion.value(at: time))
        if time >= frameMotion.end {
          self.frameMotion = nil
          setCardFrame(frame, in: panel, backingFrame: frame, moving: false)
          arrival.presentation = layout?.presentation
          panel.invalidateShadow()
        } else if visibleCardFrame != frame {
          setCardFrame(frame, in: panel, backingFrame: panel.frame, moving: true)
        }
      }
      for (id, fade) in fades {
        fade.window.alphaValue = min(max(fade.spring.value(at: time), 0), 1)
        if time >= fade.spring.end {
          fades[id] = nil
          if fade.closesAtEnd {
            finishFadeOut(fade.window)
          }
        }
      }
      if frameMotion == nil, fades.isEmpty {
        stopDisplayLink()
      }
    }

    private func setCardFrame(_ frame: NSRect, in panel: NSPanel, backingFrame: NSRect, moving: Bool) {
      guard let card, let hostingView, let layout else { return }
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      defer { CATransaction.commit() }

      if panel.frame != backingFrame {
        panel.setFrame(backingFrame, display: false)
      }
      let newCardFrame = frame.offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY)
      if card.frame != newCardFrame {
        card.frame = newCardFrame
      }
      let content = layout.size
      let contentFrame = NSRect(
        x: (frame.width - content.width) / 2,
        y: (frame.height - content.height) / 2,
        width: content.width,
        height: content.height,
      )
      if hostingView.frame != contentFrame {
        hostingView.frame = contentFrame
      }
      if panel.ignoresMouseEvents != moving {
        panel.ignoresMouseEvents = moving
      }
      visibleCardFrame = frame
    }

    private func driveMotions(on screen: NSScreen) {
      let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      if displayLink != nil, displayLinkScreenNumber == screenNumber {
        return
      }
      stopDisplayLink()
      let link = screen.displayLink(target: self, selector: #selector(stepMotion(_:)))
      displayLink = link
      displayLinkScreenNumber = screenNumber
      link.add(to: .main, forMode: .common)
    }

    private func stopDisplayLink() {
      displayLink?.invalidate()
      displayLink = nil
      displayLinkScreenNumber = nil
    }

    private func components(of frame: NSRect) -> FrameComponents {
      FrameComponents(.init(frame.midX, frame.midY), .init(frame.width, frame.height))
    }

    private func rect(from components: FrameComponents) -> NSRect {
      let center = components.first
      let size = components.second
      let width = max(1, min(size.first, motionBounds?.width ?? .greatestFiniteMagnitude))
      let height = max(1, min(size.second, motionBounds?.height ?? .greatestFiniteMagnitude))
      let frame = NSRect(x: center.first - width / 2, y: center.second - height / 2, width: width, height: height)
      guard let motionBounds else { return frame }
      return NSRect(
        x: min(max(frame.minX, motionBounds.minX), motionBounds.maxX - width),
        y: min(max(frame.minY, motionBounds.minY), motionBounds.maxY - height),
        width: width,
        height: height,
      )
    }

    private func updateBackdrop(for presentation: PracticePanelPresentation, on screen: NSScreen, below panel: NSPanel) {
      guard panel.isVisible else { return }
      let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      guard presentation == .demonstration else {
        dismissBackdrop(animated: animate)
        return
      }
      if let backdrop {
        if backdrop.frame != screen.frame {
          backdrop.setFrame(screen.frame, display: true)
        }
        let id = ObjectIdentifier(backdrop)
        if fades[id]?.closesAtEnd == true {
          backdrop.order(.below, relativeTo: panel.windowNumber)
          if animate {
            fade(backdrop, to: 1, on: screen)
          } else {
            fades[id] = nil
            backdrop.alphaValue = 1
          }
        }
        return
      }

      let shade = NSPanel(
        contentRect: screen.frame,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false,
      )
      shade.setFrame(screen.frame, display: false)
      shade.isReleasedWhenClosed = false
      shade.isOpaque = false
      shade.backgroundColor = NSColor.black.withAlphaComponent(0.32)
      shade.hasShadow = false
      shade.ignoresMouseEvents = true
      shade.hidesOnDeactivate = false
      shade.level = panel.level
      shade.collectionBehavior = panel.collectionBehavior
      shade.alphaValue = animate ? 0 : 1
      shade.order(.below, relativeTo: panel.windowNumber)
      backdrop = shade
      if animate {
        fade(shade, to: 1, on: screen)
      }
    }

    private func dismissBackdrop(animated: Bool) {
      guard let shade = backdrop else { return }
      if animated, fades[ObjectIdentifier(shade)]?.closesAtEnd == true {
        return
      }
      fadeOut(shade, animated: animated)
    }

    private func fadeOut(_ window: NSPanel, animated: Bool) {
      guard animated, window.isVisible, let screen = window.screen else {
        fades[ObjectIdentifier(window)] = nil
        finishFadeOut(window)
        return
      }
      window.ignoresMouseEvents = true
      fade(window, to: 0, on: screen, closesAtEnd: true)
    }

    private func finishFadeOut(_ window: NSPanel) {
      if backdrop === window {
        backdrop = nil
      }
      window.close()
    }

    private func fade(_ window: NSPanel, to alpha: CGFloat, on screen: NSScreen, closesAtEnd: Bool = false) {
      let id = ObjectIdentifier(window)
      let start = CACurrentMediaTime()
      let spring = OnboardingSpring(
        OnboardingMotion.opacity,
        from: window.alphaValue,
        to: alpha,
        velocity: fades[id]?.spring.velocity(at: start) ?? 0,
        start: start,
        tolerance: 0.002,
      )
      fades[id] = WindowFade(window: window, spring: spring, closesAtEnd: closesAtEnd)
      driveMotions(on: screen)
    }

  }

  let isPresented: Bool
  let keepsGuideAboveWindows: Bool?
  let store: StoreOf<OnboardingFeature>
  let activation: StoreOf<WorkspaceActivationFeature>

  static func dismantleNSView(_ view: AnchorView, coordinator _: ()) {
    view.dismiss(restoreWindow: false)
  }

  func makeNSView(context _: Context) -> AnchorView {
    AnchorView(store: store, activation: activation)
  }

  func updateNSView(_ view: AnchorView, context _: Context) {
    view.update(isPresented: isPresented, keepsGuideAboveWindows: keepsGuideAboveWindows)
  }
}

// MARK: - PracticeHUDPanel

private final class PracticeHUDPanel: NSPanel {
  override var canBecomeKey: Bool {
    true
  }

  override var canBecomeMain: Bool {
    false
  }
}

// MARK: - PracticeHUDTintView

private final class PracticeHUDTintView: NSView {
  override var wantsUpdateLayer: Bool {
    true
  }

  override func updateLayer() {
    layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.82).cgColor
  }

  override func hitTest(_: NSPoint) -> NSView? {
    nil
  }
}

// MARK: - PracticeHUDHostingView

private final class PracticeHUDHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
    true
  }
}
