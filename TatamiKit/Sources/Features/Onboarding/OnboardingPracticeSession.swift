// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation

// MARK: - OnboardingPracticeTopic

public enum OnboardingPracticeTopic: Equatable, Sendable {
  case layout
  case focus
  case switchWorkspace
  case borrow
  case returnBorrow
  case resumeWorkspace
}

// MARK: - PracticeLesson

public enum PracticeLesson: Equatable, Sendable {
  case arranging(from: OnboardingLiveLayoutSample?)
  case focusing(host: Workspace.ID, windows: Set<WindowKey>, from: WindowKey?)
  case switching(from: Workspace.ID?)
  case borrowing(previous: Workspace.ID)
  case returning(host: Workspace.ID)
  case resuming(workspace: Workspace.ID)
  case complete

  // MARK: Public

  public var coreStepNumber: Int? {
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

  public var topic: OnboardingPracticeTopic? {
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
}

// MARK: - PracticeCompletion

public struct PracticeCompletion: Equatable, Sendable {
  public let lesson: PracticeLesson
  public let detail: String?
  public let addition: String?

  fileprivate enum Preparation: Equatable, Sendable {
    case returnBorrow(Workspace.ID)
    case borrow(Workspace.ID, host: Workspace.ID)
    case open(Workspace.ID)
  }

  fileprivate let preparation: Preparation?
}

// MARK: - PracticeSnapshot

public struct PracticeSnapshot: Equatable, Sendable {
  public var host: Workspace.ID?
  public var display: DisplayName?
  public var layoutRequest: OnboardingLiveLayoutRequest?
  public var layout: OnboardingLiveLayoutSample?
  public var focused: WindowKey?
  public var borrowedWorkspace: Workspace.ID?
  public var isSettling = false

  var windows = Set<WindowKey>()
}

extension OnboardingFeature.State {
  public var practiceWorkspaces: [Workspace] {
    normalWorkspaces.filter { !$0.apps.isEmpty }
  }

  public func practiceBorrowTarget(host: Workspace.ID?, activation: WorkspaceActivationFeature.State) -> Workspace? {
    guard let host else { return nil }
    let candidates = activeWorkspaces.filter { workspace in
      workspace.id != host
        && workspace.apps.contains(where: { $0.layout == .tiled })
        && activation.displayShowing(workspace.id) == nil
    }
    if case .borrowing(let previous) = practice.lesson, let target = candidates.first(where: { $0.id == previous }) {
      return target
    }
    return candidates.first
  }

  public func practiceSnapshot(activation: WorkspaceActivationFeature.State) -> PracticeSnapshot {
    let host = practiceWorkspaces.first { $0.id == activation.primaryActiveWorkspaceID }?.id
    let display = host.flatMap { host in activation.activeWorkspacesByDisplay.first { $0.value == host }?.key }
    let tree = host.flatMap { activation.tilingTrees[$0] }
    let isWriting = activation.isActivating || !activation.activeLayoutWriteGenerations.isEmpty
    let managed = host.map { activation.layoutWorkspaceIDs.contains($0) }
    var request: OnboardingLiveLayoutRequest?
    if
      case .arranging = practice.lesson,
      canRunLiveCommands,
      !isWriting,
      let host,
      managed == true,
      let tree,
      case .branch = tree
    {
      request = OnboardingLiveLayoutRequest(workspaceID: host, tree: tree)
    }
    return PracticeSnapshot(
      host: host,
      display: display,
      layoutRequest: request,
      layout: liveLayoutSample.flatMap { $0.request == request ? $0 : nil },
      focused: activation.lastObservedFocusedWindow,
      borrowedWorkspace: display.flatMap { activation.compositionsByDisplay[$0]?.borrowed.first?.workspace },
      isSettling: isWriting || managed == false || display.map { activation.borrowHydrationsByDisplay[$0] != nil } == true,
      windows: Set(tree?.windows ?? []),
    )
  }
}

// MARK: - OnboardingPracticeSession

/// The basic lessons observe live window state only after the user has
/// entered practice. View recreation must not advance a lesson or replace
/// the snapshot against which an attempt is evaluated.
public struct OnboardingPracticeSession: Equatable, Sendable {

  // MARK: Public

  public enum Action: Sendable {
    case snapshotChanged(PracticeSnapshot)
    case tryButtonTapped(PracticeSnapshot)
    case previewButtonTapped
    case retryButtonTapped
    case continueButtonTapped
    case skipButtonTapped(PracticeSnapshot)
    case previousButtonTapped(PracticeSnapshot)
    case skipToBorrowTapped(Workspace.ID)
    case resumeButtonTapped
  }

  public private(set) var lesson = PracticeLesson.arranging(from: nil)
  public private(set) var completion: PracticeCompletion?
  public private(set) var originalWorkspace: Workspace.ID?

  public var canGoBack: Bool {
    !lessonHistory.isEmpty
  }

  public var isTrying: Bool {
    guard let current = lesson.topic else { return false }
    return attempt?.topic == current
  }

  public func canTry(_ snapshot: PracticeSnapshot) -> Bool {
    guard !snapshot.isSettling, completion == nil else { return false }
    return switch lesson {
    case .arranging: snapshot.layoutRequest == nil || snapshot.layout != nil
    case .borrowing: snapshot.borrowedWorkspace == nil
    case .returning: snapshot.borrowedWorkspace != nil
    case .resuming(let workspace): snapshot.host != workspace
    case .complete: false
    default: true
    }
  }

  // MARK: Internal

  mutating func handle(
    _ action: Action,
    onboarding: OnboardingFeature.State,
  ) -> Effect<OnboardingFeature.Action> {
    switch action {
    case .snapshotChanged(let snapshot):
      return advance(using: snapshot, onboarding: onboarding)

    case .tryButtonTapped(let snapshot):
      guard canTry(snapshot), let topic = lesson.topic else { return .none }
      startTrying(topic, snapshot: snapshot)
      return advance(using: snapshot, onboarding: onboarding)

    case .previewButtonTapped:
      attempt = nil
      completion = nil
      return lesson.topic == .layout ? .send(.liveLayoutLessonEnded) : .none

    case .retryButtonTapped:
      guard let result = completion else { return .none }
      // Retrying reopens the completed lesson. Do not leave a copy of its
      // baseline frames in history for every attempt.
      if lessonHistory.last == result.lesson {
        lessonHistory.removeLast()
      }
      lesson = result.lesson
      completion = nil
      switch result.preparation {
      case .returnBorrow(let host): return .send(.liveReturnTapped(hostID: host))
      case .borrow(let id, let host): return .send(.liveBorrowTapped(workspaceID: id, hostID: host))
      case .open(let id): return .send(.liveWorkspaceSelected(id))
      case nil: return .none
      }

    case .continueButtonTapped:
      guard completion != nil else { return .none }
      completion = nil
      // Advancing to the next preview must preserve the user's live split.
      return lesson == .complete ? .send(.guidedPracticeStarted) : .none

    case .previousButtonTapped(let snapshot):
      guard let previous = lessonHistory.popLast() else { return .none }
      attempt = nil
      completion = nil
      defer { lesson = previous }
      if previous.topic == .borrow, snapshot.borrowedWorkspace != nil, let host = snapshot.host {
        return .send(.liveReturnTapped(hostID: host))
      }
      return lesson.topic == .layout ? .send(.liveLayoutLessonEnded) : .none

    case .skipButtonTapped(let snapshot):
      return skip(snapshot, workspaces: onboarding.practiceWorkspaces)

    case .skipToBorrowTapped(let host):
      guard case .switching = lesson else { return .none }
      transition(to: .borrowing(previous: host))
      completion = nil
      return .none

    case .resumeButtonTapped:
      guard case .borrowing = lesson, let originalWorkspace else { return .none }
      transition(to: .resuming(workspace: originalWorkspace))
      completion = nil
      return .none
    }
  }

  // MARK: Private

  private struct Attempt: Equatable, Sendable {
    let topic: OnboardingPracticeTopic
    let host: Workspace.ID?
    let borrowedWorkspace: Workspace.ID?
  }

  private var lessonHistory = [PracticeLesson]()
  private var attempt: Attempt?

  private mutating func transition(to next: PracticeLesson) {
    if lesson.topic != next.topic {
      attempt = nil
      lessonHistory.append(lesson)
    }
    lesson = next
  }

  private mutating func skip(_ snapshot: PracticeSnapshot, workspaces: [Workspace]) -> Effect<OnboardingFeature.Action> {
    attempt = nil
    completion = nil
    switch lesson {
    case .arranging:
      if let host = snapshot.host, snapshot.windows.count >= 2 {
        transition(to: .focusing(host: host, windows: snapshot.windows, from: snapshot.focused))
      } else {
        transition(to: .switching(from: snapshot.host))
      }
      return .send(.liveLayoutLessonEnded)

    case .focusing:
      transition(to: .switching(from: snapshot.host))

    case .switching:
      guard let host = snapshot.host else { return .send(.guidedPracticeStarted) }
      transition(to: .borrowing(previous: host))

    case .borrowing:
      if let host = snapshot.host, snapshot.borrowedWorkspace != nil {
        transition(to: .returning(host: host))
      } else if let originalWorkspace, originalWorkspace != snapshot.host {
        transition(to: .resuming(workspace: originalWorkspace))
      } else {
        return .send(.guidedPracticeStarted)
      }

    case .returning(let host):
      let restore: Effect<OnboardingFeature.Action> = snapshot.borrowedWorkspace == nil
        ? .none
        : .send(.liveReturnTapped(hostID: host))
      if let originalWorkspace, originalWorkspace != snapshot.host, workspaces.contains(where: { $0.id == originalWorkspace }) {
        transition(to: .resuming(workspace: originalWorkspace))
        return restore
      }
      return .concatenate(restore, .send(.guidedPracticeStarted))

    case .resuming,
         .complete:
      return .send(.guidedPracticeStarted)
    }
    return .none
  }

  private mutating func startTrying(_ topic: OnboardingPracticeTopic, snapshot: PracticeSnapshot) {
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
    attempt = Attempt(topic: topic, host: snapshot.host, borrowedWorkspace: snapshot.borrowedWorkspace)
  }

  private mutating func recordSuccess(
    detail: String?,
    addition: String? = nil,
    preparation: PracticeCompletion.Preparation? = nil,
  ) {
    completion = PracticeCompletion(lesson: lesson, detail: detail, addition: addition, preparation: preparation)
    attempt = nil
  }

  private mutating func advance(
    using snapshot: PracticeSnapshot,
    onboarding: OnboardingFeature.State,
  ) -> Effect<OnboardingFeature.Action> {
    guard isTrying, completion == nil, !snapshot.isSettling, let host = snapshot.host else { return .none }
    switch lesson {
    case .arranging(let before):
      guard let current = snapshot.layout, current.frames.count >= 2 else { return .none }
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
        return .send(.liveLayoutLessonEnded)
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
        return .none
      }
      guard let focused = snapshot.focused, windows.contains(focused), focused != before else { return .none }
      if before == nil {
        lesson = .focusing(host: host, windows: windows, from: focused)
      } else {
        recordSuccess(detail: onboarding.allKnownApps.first { $0.bundleIdentifier == focused.bundleId }?.name)
        transition(to: .switching(from: host))
      }

    case .switching(from: nil):
      lesson = .switching(from: host)

    case .switching(from: let previous?):
      guard host != previous else { return .none }
      originalWorkspace = originalWorkspace ?? previous
      recordSuccess(detail: onboarding.workspaceName(host))
      transition(to: snapshot.borrowedWorkspace != nil ? .returning(host: host) : .borrowing(previous: previous))

    case .borrowing:
      if let borrowed = snapshot.borrowedWorkspace {
        recordSuccess(
          detail: onboarding.workspaceName(host),
          addition: onboarding.workspaceName(borrowed),
          preparation: .returnBorrow(host),
        )
        transition(to: .returning(host: host))
      }

    case .returning(let borrowedInto):
      if host != borrowedInto {
        completion = nil
        transition(to: snapshot.borrowedWorkspace != nil ? .returning(host: host) : .borrowing(previous: borrowedInto))
      } else if snapshot.borrowedWorkspace == nil {
        recordSuccess(
          detail: onboarding.workspaceName(host),
          preparation: attempt?.borrowedWorkspace.map { .borrow($0, host: host) },
        )
        if
          let originalWorkspace,
          originalWorkspace != host,
          onboarding.normalWorkspaces.contains(where: { $0.id == originalWorkspace && !$0.apps.isEmpty })
        {
          transition(to: .resuming(workspace: originalWorkspace))
        } else {
          transition(to: .complete)
        }
      }

    case .resuming(let workspace):
      if host == workspace {
        recordSuccess(
          detail: onboarding.workspaceName(workspace),
          preparation: attempt?.host.map { .open($0) },
        )
        transition(to: .complete)
      }

    case .complete:
      break
    }
    return .none
  }

}
