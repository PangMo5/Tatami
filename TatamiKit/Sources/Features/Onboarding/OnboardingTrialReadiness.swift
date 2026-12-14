// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation

extension OnboardingFeature.State {

  // MARK: Public

  public var hasExistingLiveStack: Bool {
    liveTrial?.latest?.layout.flatMap(OnboardingLiveTrial.firstStackedLeafWindows) != nil
  }

  /// Live trials use the actual block's geometry. A synthetic layout is
  /// suitable for the preview only and must never authorize a window change.
  public var liveLayoutLesson: OnboardingLayoutLesson<WindowKey>? {
    guard
      let trial = liveTrial,
      let sample = trial.latest,
      let tree = sample.layout,
      let area = sample.layoutWorkArea,
      sample.zoomed.isEmpty,
      sample.tiledFrames.count >= 2
    else { return nil }
    return trial.exercise.layoutLesson(for: tree, in: area, settings: draft.settings.layout, observed: sample.tiledFrames)
  }

  public var hasReadyScratchpad: Bool {
    scratchpads.contains { scratchpad in
      scratchpad.apps.contains { $0.layout == .tiled }
    }
  }

  public var hasConfiguredAlwaysOnTop: Bool {
    activeWorkspaces.contains { workspace in
      workspace.apps.contains { $0.layout == .floating }
    }
  }

  public var hasVisibleSharedApp: Bool {
    !(liveTrial?.latest?.sharedWindows.isEmpty ?? true)
  }

  /// User-configured or hardware-dependent features: when not configured in the
  /// user's workspaces (or hardware/permissions are unavailable), demonstrate
  /// how the feature works with an animated preview and let the user continue
  /// without mutating their configuration.
  public var isGuidedOverviewOnly: Bool {
    guard let trial = liveTrial else { return false }
    let displayCount = trial.latest?.displays.count ?? displays.count
    switch trial.exercise {
    case .stackGroups:
      return trial.latest != nil && !hasExistingLiveStack
    case .scratchpad:
      return !hasReadyScratchpad
    case .alwaysOnTop:
      return !hasConfiguredAlwaysOnTop || !hasScreenRecording
    case .sharedApps:
      return trial.latest != nil && !hasVisibleSharedApp
    case .workspaceChain:
      return displayCount < 2 || validChains.isEmpty
    case .focusDisplay:
      return displayCount < 2
    case .switchProfile:
      return draft.profiles.count < 2
    case .automaticProfile:
      return true
    case .shortcut,
         .gesture:
      return switchableWorkspaces.count < 2
    default:
      return false
    }
  }

  /// True only when external hardware (such as a second monitor or physically
  /// connecting/disconnecting a display) prevents running this exercise live.
  public var isEnvironmentBlocked: Bool {
    guard let trial = liveTrial else { return false }
    let displayCount = trial.latest?.displays.count ?? displays.count
    switch trial.exercise {
    case .focusDisplay,
         .workspaceChain:
      return displayCount < 2
    case .automaticProfile:
      return true
    default:
      return false
    }
  }

  public var canStartLiveTrial: Bool {
    guard canRunLiveCommands, let trial = liveTrial, let sample = trial.latest else { return false }
    let twoWindows = sample.tiledFrames.count >= 2
    switch trial.exercise {
    case .stackGroups:
      return sample.layout.flatMap(OnboardingLiveTrial.firstStackedLeafWindows) != nil
        || (twoWindows && sample.layout.map(OnboardingLiveTrial.leafCount) ?? 0 >= 2)

    case .swap,
         .resize:
      return twoWindows && sample.layout.flatMap { trial.exercise.layoutEdit(in: $0) } != nil

    case .drag:
      return twoWindows

    case .balance,
         .resetLayout:
      guard let lesson = liveLayoutLesson else { return false }
      return lesson.preparation == nil

    case .zoom:
      return sample.focused.map {
        sample.tiledFrames[$0.windowID] != nil && !sample.zoomed.contains($0)
      } == true

    case .unzoom:
      return !sample.zoomed.isEmpty

    case .mouseFollowsFocus:
      return twoWindows && draft.settings.focus.mouseFollowsFocus

    case .focusFollowsMouse:
      return draft.settings.focus.focusFollowsMouse
        && OnboardingDiagramWindow.visibleWindows(frontToBack: sample.windowStack, frames: sample.tiledFrames).count >= 2

    case .borrow,
         .scratchpad:
      return sample.borrowed == nil && sample.workspace != nil && !trialBorrowTargets(in: sample, for: trial.exercise).isEmpty

    case .returnBorrow:
      return !sample.borrowedWindows.isEmpty

    case .alwaysOnTop,
         .keepPosition:
      return (trial.exercise != .alwaysOnTop || hasScreenRecording)
        && sample.focused.map { sample.tiledFrames[$0.windowID] != nil && isTrialRuleTarget($0, in: sample) } == true

    case .sharedApps:
      return !sample.sharedWindows.isEmpty && switchableWorkspaces.count >= 2

    case .focusDisplay:
      return sample.displays.count >= 2 && sample.activeWorkspaces.count >= 2

    case .workspaceChain:
      return sample.displays.count >= 2 && !validChains.isEmpty

    case .switchProfile:
      return draft.profiles.count >= 2

    case .automaticProfile:
      return draft.profiles.count(where: { $0.autoActivation?.hasConditions == true }) >= 2

    case .shortcut:
      return switchableWorkspaces.count >= 2 && shortcut(for: .switchToNextWorkspace) != nil

    case .gesture:
      return switchableWorkspaces.count >= 2
        && OnboardingLiveExercise.trialGesture(in: draft.settings.gestures) != nil

    case .commandLine,
         .hook:
      return sample.workspace != nil && switchableWorkspaces.count >= 2

    case .feedback:
      return switchableWorkspaces.count >= 2 && draft.settings.hud.enabled && draft.settings.hud.workspaceSwitch
    }
  }

  public var validChains: [WorkspaceChain] {
    activeProfile?.validateWorkspaceChains().validChains ?? []
  }

  public var switchableWorkspaces: [Workspace] {
    normalWorkspaces.filter { !$0.apps.isEmpty && !$0.excludeFromCycle }
  }

  public var trialCommandTarget: Workspace? {
    guard let before = liveTrial?.before else { return nil }
    return normalWorkspaces.first { $0.id != before.workspace && !$0.apps.isEmpty }
  }

  public var trialBorrowTarget: Workspace.ID? {
    guard let trial = liveTrial, let before = trial.before else { return nil }
    let targets = trialBorrowTargets(in: before, for: trial.exercise)
    if let selected = trial.selectedBorrowWorkspace, targets.contains(where: { $0.id == selected }) {
      return selected
    }
    return targets.first?.id
  }

  public func trialBorrowTargets(in sample: OnboardingExerciseSnapshot, for exercise: OnboardingLiveExercise) -> [Workspace] {
    activeWorkspaces.filter { workspace in
      workspace.id != sample.workspace
        && workspace.kind == (exercise == .scratchpad ? .scratchpad : .normal)
        && workspace.apps.contains { $0.layout == .tiled }
        && !sample.activeWorkspaces.values.contains(workspace.id)
    }
  }

  public func trialBorrowShortcut(for id: Workspace.ID, exercise: OnboardingLiveExercise) -> HotKeyAction {
    exercise == .scratchpad && shortcut(for: .activateWorkspace(id)) != nil ? .activateWorkspace(id) : .borrowWorkspace(id)
  }

  // MARK: Private

  private func isTrialRuleTarget(_ key: WindowKey, in sample: OnboardingExerciseSnapshot) -> Bool {
    sample.workspace.flatMap { draft.workspace(id: $0) }?.apps
      .contains { $0.bundleIdentifier == key.bundleId } == true
  }

}

extension Store where State == OnboardingFeature.State, Action == OnboardingFeature.Action {
  /// Each tick needs the parent reducer's current activation state. Await its
  /// complete read before starting the next interval, without making the
  /// lifetime of every read a child of the long-lived observation effect.
  public func observeLiveTrial(_ id: UUID) async {
    await send(.liveTrialObservationStarted(id) { [weak store = self] in
      guard let store, !Task.isCancelled, store.liveTrial?.id == id, store.liveTrial?.completed != true else { return false }
      await store.send(.liveTrialReadRequested(id)).finish()
      return store.liveTrial?.id == id && store.liveTrial?.completed != true
    }).finish()
  }
}
