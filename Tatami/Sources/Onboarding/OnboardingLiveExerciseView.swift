// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - OnboardingLiveExercisePicker

struct OnboardingLiveExercisePicker: View {
  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingSection(title: "Practice With My Apps") {
      if store.isLiveSetup {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 196), spacing: 10)], spacing: 10) {
          ForEach(OnboardingLiveExercise.exercises(for: store.step)) { exercise in
            let completed = store.completedLiveExercises.contains(exercise)
            Button {
              store.send(.liveTrialOpened(exercise))
            } label: {
              HStack(spacing: 10) {
                Image(systemName: exercise.symbol)
                  .font(.callout.weight(.semibold))
                  .foregroundStyle(completed ? Color.green : Color.accentColor)
                  .frame(width: 28, height: 28)
                  .background(
                    (completed ? Color.green : Color.accentColor).opacity(0.11),
                    in: .rect(cornerRadius: 8, style: .continuous),
                  )
                  .accessibilityHidden(true)
                Text(exercise.title)
                  .font(.callout.weight(.medium))
                  .lineLimit(2)
                  .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: completed ? "checkmark.circle.fill" : "chevron.forward")
                  .font(.caption.weight(.semibold))
                  .foregroundStyle(completed ? AnyShapeStyle(Color.green) : AnyShapeStyle(.tertiary))
                  .accessibilityHidden(true)
              }
              .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
              .padding(.horizontal, 11)
              .padding(.vertical, 8)
              .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 10, style: .continuous))
              .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .strokeBorder(
                    completed ? Color.green.opacity(0.28) : Color.primary.opacity(0.07)
                  )
              }
              .contentShape(.rect(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
          }
        }
      } else {
        HStack(spacing: 12) {
          Text("Turn on live practice in Build Workspaces to try these directly on your own windows.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 8)
          Button("Build Workspaces") { store.send(.stepSelected(.workspaces)) }
            .buttonStyle(.borderedProminent)
        }
      }
    }
  }
}

// MARK: - OnboardingLiveExerciseHUD

struct OnboardingLiveExerciseHUD: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  let trial: OnboardingLiveTrial
  let initialDisplayWidth: CGFloat
  let onDisplayChanged: (DisplayName) -> Void
  let onLayoutChanged: (PracticePanelLayout) -> Void

  var body: some View {
    let guidedIndex = store.guidedPracticeExerciseIndex
    let isGuidedMode = guidedIndex != nil
    let isLastGuidedExercise = guidedIndex.map { $0 + 1 >= OnboardingLiveExercise.guidedSequence.count } ?? false

    VStack(alignment: .leading, spacing: presentation == .demonstration ? 20 : 14) {
      OnboardingHUDHeader(
        title: trial.exercise.title,
        symbol: trial.exercise.symbol,
        presentation: presentation,
        replay: nil,
        dismiss: {
          if isGuidedMode {
            showsEndPracticeAlert = true
          } else {
            store.send(.liveTrialClosed)
          }
        },
      )

      if let guidedIndex {
        let totalLessons = 6 + OnboardingLiveExercise.guidedSequence.count
        let currentNumber = 6 + guidedIndex + 1
        HStack(spacing: 6) {
          Text("\(currentNumber) / \(totalLessons)")
            .font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(.secondary)
          Text(verbatim: "·")
            .font(.caption)
            .foregroundStyle(.tertiary)
          Text(trial.exercise.guidedCategoryTitle)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .padding(.top, -8)
      }

      if trial.completed, let before = trial.before, let after = trial.latest {
        OnboardingHUDConfirmation(title: trial.exercise.confirmation(before: before, after: after))
        if showsResult {
          VStack(alignment: .leading, spacing: 14) {
            if let workspace = after.workspace, trial.exercise == .hook || trial.exercise == .commandLine {
              let name = store.state.workspaceName(workspace)
              OnboardingAutomationTrace(
                command: trial.exercise == .hook ? OnboardingPracticeHook.displayCommand : "tatami workspace activate " + name,
                target: name,
                isHook: trial.exercise == .hook,
                completed: true,
              )
            }
            OnboardingLiveFrameComparison(
              exercise: trial.exercise,
              before: before,
              after: after,
              height: 156,
              marker: store.draft.settings.marker,
              feedbackLabel: trial.exercise == .feedback ? after.workspace.map { store.state.workspaceName($0) } : nil,
            )
            if trial.exercise == .mouseFollowsFocus {
              Toggle(
                "Keep Mouse follows focus (MFF) enabled",
                isOn: Binding(
                  get: { store.draft.settings.focus.mouseFollowsFocus && store.temporaryTrialRestore?.mouseFollowsFocus == nil },
                  set: { store.send(.liveTrialKeepTemporarySettingToggled($0)) },
                ),
              )
              .toggleStyle(.switch)
            } else if trial.exercise == .focusFollowsMouse {
              Toggle(
                "Keep Focus follows mouse (FFM) enabled",
                isOn: Binding(
                  get: { store.draft.settings.focus.focusFollowsMouse && store.temporaryTrialRestore?.focusFollowsMouse == nil },
                  set: { store.send(.liveTrialKeepTemporarySettingToggled($0)) },
                ),
              )
              .toggleStyle(.switch)
            } else if trial.exercise == .gesture {
              Toggle(
                "Keep Trackpad Gestures enabled",
                isOn: Binding(
                  get: { store.draft.settings.gestures.enabled && store.temporaryTrialRestore?.gestures == nil },
                  set: { store.send(.liveTrialKeepTemporarySettingToggled($0)) },
                ),
              )
              .toggleStyle(.switch)
            }
            HStack {
              Button("Try Again") { retry(before: before, after: after) }
              Spacer()
              if isGuidedMode {
                Button(isLastGuidedExercise ? "Finish Practice" : "Next Lesson") {
                  store.send(.guidedPracticeNext)
                }
                .buttonStyle(OnboardingPracticePrimaryButtonStyle())
              } else {
                Button("Done") { store.send(.liveTrialClosed) }
                  .buttonStyle(OnboardingPracticePrimaryButtonStyle())
              }
            }
          }
          .modifier(PracticeResultControls())
        }
      } else if let before = trial.before {
        OnboardingLiveExerciseActions(store: store, trial: trial, before: before)
        if let cue = trial.exercise.inputCue(in: store.state, overrideAction: practiceCueAction(before: before)) {
          OnboardingInputDesk(cue: cue, compact: true)
        }
      } else {
        Text(previewExplanation)
          .font(presentation == .demonstration ? .body : .callout)
          .lineSpacing(2)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        let preview = trial.latest.flatMap { previewAfter($0) }
        if let current = trial.latest {
          if let preview {
            OnboardingLiveFrameComparison(
              exercise: trial.exercise,
              before: preview.before,
              after: preview.after,
              midDrag: preview.midDrag,
              dragDropZone: preview.dragDropZone,
              alternateMidDrag: preview.alternateMidDrag,
              alternateDragDropZone: preview.alternateDragDropZone,
              alternateAfter: preview.alternateAfter,
              highlightedWindowIDs: preview.highlightedWindowIDs,
              stackMemberAppIDsByFrontWindow: preview.stackMemberAppIDsByFrontWindow,
              showsStackBadgeOnBefore: preview.showsStackBadgeOnBefore,
              height: 180,
              animatesPreview: true,
              marker: store.draft.settings.marker,
              feedbackLabel: preview.feedbackLabel,
              onAlternatePhaseChanged: { isAlternate in
                showsAlternatePreview = isAlternate
              },
            )
            .id(trial.exercise)
          } else {
            let ids = visibleFrameIDs(current, exercise: trial.exercise)
            if let diagram = OnboardingLiveDiagramState(snapshot: current, ids: ids, showsPointer: false) {
              OnboardingLiveFrameDiagram(
                label: "Before",
                diagram: diagram,
                area: diagram.bounds,
                height: 180,
                marker: store.draft.settings.marker,
              )
            }
          }
        }

        let activePreviewCueAction = showsAlternatePreview
          ? (preview?.alternateCueAction ?? preview?.cueAction)
          : preview?.cueAction
        if let cue = trial.exercise.inputCue(in: store.state, overrideAction: activePreviewCueAction) {
          OnboardingInputDesk(cue: cue, compact: true)
        }
        if !(isGuidedMode && (isGuidedOverviewOnly || isEnvironmentBlocked)) {
          OnboardingLiveExercisePreparation(store: store, trial: trial)
            .toggleStyle(.switch)
        } else if trial.exercise == .alwaysOnTop, hasConfiguredAlwaysOnTop, !store.hasScreenRecording {
          HStack(spacing: 10) {
            Button("Grant Screen Recording") {
              store.send(.grantScreenRecordingButtonTapped)
            }
            if trial.permissionRequested {
              Button("Relaunch Tatami") { store.send(.relaunchButtonTapped) }
            }
          }
        }

        if store.temporaryTrialRestore?.exercise == trial.exercise {
          Label(
            "Temporarily adjusted for this practice. Your settings will be restored when you continue.",
            systemImage: "sparkles",
          )
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        }

        if isGuidedMode, isGuidedOverviewOnly {
          Button { store.send(.guidedPracticeNext) } label: {
            Text(isLastGuidedExercise ? "Finish Practice" : "Continue to Next Lesson")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(OnboardingPracticePrimaryButtonStyle())
        } else if isGuidedMode, isEnvironmentBlocked {
          HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
              .font(.callout)
              .foregroundStyle(.secondary)
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
              Text(readinessHint)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
              Text("This feature needs a different setup to run live. Review how it works and continue when ready.")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 9, style: .continuous))

          Button { store.send(.guidedPracticeNext) } label: {
            Text(isLastGuidedExercise ? "Finish Practice" : "Continue to Next Lesson")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(OnboardingPracticePrimaryButtonStyle())
        } else {
          if !canStart {
            if trial.latest == nil || !trial.didAutoPrepareLayout {
              HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Preparing your windows…")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
            } else {
              Text(readinessHint)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }

          Button { store.send(.liveTrialArmed) } label: {
            Text("Try on My Mac").frame(maxWidth: .infinity)
          }
          .buttonStyle(OnboardingPracticePrimaryButtonStyle())
          .disabled(!canStart)
        }
      }

      if isGuidedMode, !showsResult {
        Divider()
        HStack(spacing: 12) {
          Button {
            store.send(.editWorkspacesFromPracticeTapped)
          } label: {
            Label("Back to Workspaces", systemImage: "chevron.left")
          }
          .buttonStyle(.borderless)

          Button {
            store.send(.guidedPracticePrevious)
          } label: {
            Label("Previous Lesson", systemImage: "arrow.uturn.backward")
          }
          .buttonStyle(.borderless)
          .foregroundStyle(.secondary)

          Spacer()

          Button("Skip Step") {
            showsSkipStepAlert = true
          }
          .buttonStyle(.borderless)
          .foregroundStyle(.secondary)
        }
      }
    }
    .padding(presentation == .practice ? 20 : 32)
    .font(.callout)
    .frame(width: min(presentation.width, (displayWidth ?? initialDisplayWidth) - 32))
    .fixedSize(horizontal: false, vertical: true)
    .alert("Skip This Step?", isPresented: $showsSkipStepAlert) {
      Button("Keep Practicing", role: .cancel) { }
      Button("Skip Step") {
        store.send(.guidedPracticeNext)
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
    .task(id: trial.id) {
      showsAlternatePreview = false
      await observe(trial.id)
    }
    .task(id: trial.completed) {
      guard trial.completed else { return }
      do {
        try await Task.sleep(for: PracticePanelPresentation.resultRevealDelay)
        showsResult = true
      } catch { return }
    }
    .onChange(of: trial.latest?.display, initial: true) { _, display in
      updateDisplay(display)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
      updateDisplay(trial.latest?.display)
    }
    .onGeometryChange(for: PracticePanelLayout.self) { [presentation] geometry in
      PracticePanelLayout(presentation: presentation, size: geometry.size)
    } action: { layout in
      onLayoutChanged(layout)
    }
  }

  // MARK: Private

  private struct ExercisePreview {
    let before: OnboardingExerciseSnapshot
    let after: OnboardingExerciseSnapshot
    var midDrag: OnboardingExerciseSnapshot?
    var dragDropZone: CGRect?
    var alternateMidDrag: OnboardingExerciseSnapshot?
    var alternateDragDropZone: CGRect?
    var alternateAfter: OnboardingExerciseSnapshot?
    var highlightedWindowIDs = Set<CGWindowID>()
    var stackMemberAppIDsByFrontWindow = [CGWindowID: [String]]()
    var showsStackBadgeOnBefore = false
    var cueAction: HotKeyAction?
    var alternateCueAction: HotKeyAction?
    var feedbackLabel: String?
  }

  @State private var displayWidth: CGFloat?
  @State private var showsResult = false
  @State private var showsAlternatePreview = false
  @State private var showsSkipStepAlert = false
  @State private var showsEndPracticeAlert = false

  private var hasExistingLiveStack: Bool {
    trial.latest?.layout.flatMap(OnboardingLiveTrial.firstStackedLeafWindows) != nil
  }

  private var hasReadyScratchpad: Bool {
    store.scratchpads.contains { scratchpad in
      scratchpad.apps.contains { $0.layout == .tiled }
    }
  }

  private var hasConfiguredAlwaysOnTop: Bool {
    store.activeWorkspaces.contains { workspace in
      workspace.apps.contains { $0.layout == .floating }
    }
  }

  private var hasVisibleSharedApp: Bool {
    !(trial.latest?.sharedWindows.isEmpty ?? true)
  }

  /// User-configured or hardware-dependent features: when not configured in the
  /// user's workspaces (or hardware/permissions are unavailable), demonstrate
  /// how the feature works with an animated preview and let the user continue
  /// without mutating their configuration.
  private var isGuidedOverviewOnly: Bool {
    let displayCount = trial.latest?.displays.count ?? store.displays.count
    switch trial.exercise {
    case .stackGroups:
      return trial.latest != nil && !hasExistingLiveStack
    case .scratchpad:
      return !hasReadyScratchpad
    case .alwaysOnTop:
      return !hasConfiguredAlwaysOnTop || !store.hasScreenRecording
    case .sharedApps:
      return trial.latest != nil && !hasVisibleSharedApp
    case .workspaceChain:
      return displayCount < 2 || validChains.isEmpty
    case .focusDisplay:
      return displayCount < 2
    case .switchProfile:
      return store.draft.profiles.count < 2
    case .automaticProfile:
      return true
    case .shortcut,
         .gesture:
      return switchableWorkspaces.count < 2
    default:
      return false
    }
  }

  private var previewExplanation: LocalizedStringResource {
    let displayCount = trial.latest?.displays.count ?? store.displays.count
    switch trial.exercise {
    case .stackGroups:
      if hasExistingLiveStack {
        return "This workspace already uses a Stack Group. Stacked windows share one tile and flip in place with Next Window."
      }
      return "Stack Groups let related apps or multiple windows of one app share a single tile instead of splitting the screen further. You can set them up anytime in Workspace settings."

    case .scratchpad:
      if !hasReadyScratchpad {
        return "A Scratchpad slides a reference app beside whichever workspace you are using, then tucks it away when you are done. You can add one anytime in Workspace settings."
      }
      return trial.exercise.explanation

    case .alwaysOnTop:
      if !hasConfiguredAlwaysOnTop || !store.hasScreenRecording {
        return "When you set an app to Always on Top, it floats above your tiled windows without splitting the layout. You can enable it anytime in Workspace settings after granting Screen Recording."
      }
      return trial.exercise.explanation

    case .sharedApps:
      if trial.latest != nil, !hasVisibleSharedApp {
        return "Shared Apps stay visible on screen while you switch between workspaces. You can assign apps as Shared anytime in Settings."
      }
      return trial.exercise.explanation

    case .workspaceChain:
      if displayCount < 2 {
        return "When you use multiple displays, Workspace Chains let one shortcut open linked workspaces across your screens together. You can set up chains anytime in Settings."
      }
      if validChains.isEmpty {
        return "Workspace Chains link workspaces across displays so opening one brings the others up together. You can create chains anytime in Settings."
      }
      return trial.exercise.explanation

    case .focusDisplay:
      if displayCount < 2 {
        return "With multiple displays connected, this shortcut moves keyboard focus directly between displays without rearranging any workspace."
      }
      return trial.exercise.explanation

    case .switchProfile:
      if store.draft.profiles.count < 2 {
        return "Profiles let you keep separate sets of workspaces and shortcuts for different contexts such as Laptop and Desk. You can add more profiles anytime in Settings."
      }
      return trial.exercise.explanation

    case .automaticProfile:
      return "When you set up multiple profiles, Tatami automatically switches to the matching profile as you connect or disconnect displays."

    case .shortcut:
      if switchableWorkspaces.count < 2 {
        return "Once you have two or more workspaces, a single shortcut switches straight to the next workspace and tiles its apps. You can add another workspace anytime."
      }
      return trial.exercise.explanation

    case .gesture:
      if switchableWorkspaces.count < 2 {
        return "Once you have two or more workspaces, you can swipe on your trackpad to switch between them. Gestures are off by default so they do not overlap with macOS Spaces."
      }
      return trial.exercise.explanation

    default:
      return trial.exercise.explanation
    }
  }

  private var presentation: PracticePanelPresentation {
    if trial.completed {
      return showsResult ? .result : .practice
    }
    if trial.before != nil || trial.permissionRequested {
      return .practice
    }
    return .demonstration
  }

  /// True only when external hardware (such as a second monitor or physically
  /// connecting/disconnecting a display) prevents running this exercise live.
  private var isEnvironmentBlocked: Bool {
    let displayCount = trial.latest?.displays.count ?? store.displays.count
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

  private var canStart: Bool {
    guard store.canRunLiveCommands, let sample = trial.latest else { return false }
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

    case .balance:
      guard twoWindows, let tree = sample.layout else { return false }
      let area = sample.layoutWorkArea
        ?? sample.display.flatMap { d in sample.displayWorkAreas.first { $0.key.matches(d) }?.value }
        ?? sample.displayWorkAreas.values.first
        ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
      let layoutSettings = store.draft.settings.layout
      let balanced = tree.balancedForCommand(
        autoBalance: layoutSettings.autoBalance,
        in: area,
        gap: CGFloat(layoutSettings.gapInner),
        splitAxis: layoutSettings.splitType.bspSplitAxis(),
      )
      return balanced != tree

    case .zoom:
      return sample.focused.map {
        sample.tiledFrames[$0.windowID] != nil && !sample.zoomed.contains($0)
      } == true

    case .unzoom:
      return !sample.zoomed.isEmpty

    case .mouseFollowsFocus:
      return twoWindows && store.draft.settings.focus.mouseFollowsFocus

    case .focusFollowsMouse:
      return store.draft.settings.focus.focusFollowsMouse
        && OnboardingDiagramWindow.visibleWindows(frontToBack: sample.windowStack, frames: sample.tiledFrames).count >= 2

    case .borrow,
         .scratchpad:
      return sample.borrowed == nil && sample.workspace != nil && borrowTarget(in: sample) != nil

    case .returnBorrow:
      return !sample.borrowedWindows.isEmpty

    case .alwaysOnTop,
         .keepPosition:
      return (trial.exercise != .alwaysOnTop || store.hasScreenRecording)
        && sample.focused.map { sample.tiledFrames[$0.windowID] != nil && ruleTarget($0, in: sample) } == true

    case .sharedApps:
      return !sample.sharedWindows.isEmpty && switchableWorkspaces.count >= 2

    case .focusDisplay:
      return sample.displays.count >= 2 && sample.activeWorkspaces.count >= 2

    case .workspaceChain:
      return sample.displays.count >= 2 && !validChains.isEmpty

    case .switchProfile:
      return store.draft.profiles.count >= 2

    case .automaticProfile:
      return store.draft.profiles.count(where: { $0.autoActivation?.hasConditions == true }) >= 2

    case .shortcut:
      return switchableWorkspaces.count >= 2 && store.state.shortcut(for: .switchToNextWorkspace) != nil

    case .gesture:
      return switchableWorkspaces.count >= 2
        && OnboardingLiveExercise.trialGesture(in: store.draft.settings.gestures) != nil

    case .commandLine,
         .hook:
      return sample.workspace != nil && switchableWorkspaces.count >= 2

    case .feedback:
      return switchableWorkspaces.count >= 2 && store.draft.settings.hud.enabled && store.draft.settings.hud.workspaceSwitch
    }
  }

  private var readinessHint: LocalizedStringResource {
    if trial.latest == nil {
      return "Checking your windows…"
    }
    return switch trial.exercise {
    case .stackGroups: "Open two tiled windows in the same workspace to stack them."
    case .zoom: "Click the window you want to zoom."
    case .unzoom: "Zoom a window first to practice restoring the split layout."
    case .mouseFollowsFocus where !store.draft.settings.focus.mouseFollowsFocus,
         .focusFollowsMouse where !store.draft.settings.focus.focusFollowsMouse:
      "Turn on the switch above to try it."
    case .swap,
         .resize,
         .drag,
         .mouseFollowsFocus,
         .focusFollowsMouse:
      "Open two tiled windows in the same workspace to try the layout."
    case .balance: "Resize a tile first, then balance the layout."
    case .alwaysOnTop: "Choose a tiled app and allow screen recording."
    case .keepPosition: "Click the window whose position you want to keep."
    case .borrow,
         .scratchpad: "Choose a workspace with tiled apps to borrow."
    case .returnBorrow: "Borrow a workspace first."
    case .sharedApps: "Keep a shared app open and set up two workspaces."
    case .focusDisplay:
      (trial.latest?.displays.count ?? 0) < 2 ? "Connect Another Display" : "Open one workspace on each display."
    case .workspaceChain:
      (trial.latest?.displays.count ?? 0) < 2 ? "Connect Another Display" : "Add Workspace Chain"
    case .switchProfile,
         .automaticProfile: "Set up another profile first."
    case .shortcut where switchableWorkspaces.count >= 2: "Set a shortcut to try it."
    case .gesture where switchableWorkspaces.count >= 2: "Choose a gesture to try it."
    case .feedback where switchableWorkspaces.count >= 2: "Turn on workspace switching feedback to try it."
    case .shortcut,
         .gesture,
         .commandLine,
         .hook,
         .feedback:
      "Add apps to two workspaces to see how they switch and fit together."
    }
  }

  private var validChains: [WorkspaceChain] {
    store.activeProfile?.validateWorkspaceChains().validChains ?? []
  }

  private var switchableWorkspaces: [Workspace] {
    store.normalWorkspaces.filter { !$0.apps.isEmpty && !$0.excludeFromCycle }
  }

  private func practiceCueAction(before: OnboardingExerciseSnapshot) -> HotKeyAction? {
    switch trial.exercise {
    case .stackGroups:
      return before.stackedWindows.count >= 2 ? .cycleNextWindow : nil

    case .scratchpad:
      guard let target = borrowTarget(in: before) else { return nil }
      return store.state.shortcut(for: .activateWorkspace(target.id)) != nil
        ? .activateWorkspace(target.id)
        : .borrowWorkspace(target.id)

    case .borrow:
      return borrowTarget(in: before).map { .borrowWorkspace($0.id) }

    default:
      return nil
    }
  }

  private func retry(before: OnboardingExerciseSnapshot, after: OnboardingExerciseSnapshot) {
    let createdStackGroupID = trial.createdStackGroupID
    let stackWorkspaceID = before.workspace
    store.send(.liveTrialOpened(trial.exercise))
    switch trial.exercise {
    case .stackGroups:
      if let stackWorkspaceID, let createdStackGroupID {
        store.send(.liveTrialStackGroupReverted(stackWorkspaceID, createdStackGroupID))
      }

    case .borrow,
         .scratchpad:
      if let host = after.workspace {
        store.send(.liveReturnTapped(hostID: host))
      }

    case .returnBorrow:
      if let borrowed = before.borrowed, let host = after.workspace {
        store.send(.liveBorrowTapped(workspaceID: borrowed, hostID: host))
      }

    default:
      break
    }
  }

  private func updateDisplay(_ display: DisplayName?) {
    guard let display, let screen = DisplayResolver.connectedScreen(for: display) else { return }
    displayWidth = screen.visibleFrame.width
    onDisplayChanged(display)
  }

  private func previewAfter(_ current: OnboardingExerciseSnapshot) -> ExercisePreview? {
    let gap = CGFloat(store.draft.settings.layout.gapInner)
    let displayArea = current.display.flatMap { display in
      current.displayWorkAreas.first { $0.key.matches(display) }?.value
    } ?? current.displayWorkAreas.values.first
    let fallbackArea = (trial.exercise == .returnBorrow ? current.layoutWorkArea : nil)
      ?? displayArea
      ?? current.layoutWorkArea
    guard let area = fallbackArea, !area.isEmpty else { return nil }

    var before = current
    var after = current

    switch trial.exercise {
    case .stackGroups:
      if
        let tree = current.layout,
        let stackedLeaf = OnboardingLiveTrial.firstStackedLeafWindows(in: tree),
        stackedLeaf.count >= 2
      {
        // Workspace already has a real Stack Group: show its exact layout without
        // mutating or exploding other tiles, flipping between two stacked windows in place.
        applyFrames(from: tree, in: area, gap: gap, to: &before)
        applyFrames(from: tree, in: area, gap: gap, to: &after)
        let first = stackedLeaf[0]
        let second = stackedLeaf[1]
        let stackedIDs = Set(stackedLeaf.map(\.windowID))
        let appIDs = stackedLeaf.compactMap { current.windowAppIDs[$0.windowID] }
        let stackMembers: [CGWindowID: [String]] = [
          first.windowID: appIDs,
          second.windowID: appIDs,
        ]
        before.stackedWindows = stackedIDs
        before.focused = first
        before.windowStack.removeAll { stackedIDs.contains($0) }
        before.windowStack.insert(first.windowID, at: 0)
        for member in stackedLeaf.dropFirst() {
          before.windowStack.append(member.windowID)
        }

        after.stackedWindows = stackedIDs
        after.focused = second
        after.windowStack.removeAll { stackedIDs.contains($0) }
        after.windowStack.insert(second.windowID, at: 0)
        for member in stackedLeaf where member != second {
          after.windowStack.append(member.windowID)
        }

        return ExercisePreview(
          before: before,
          after: after,
          alternateAfter: before,
          highlightedWindowIDs: stackedIDs,
          stackMemberAppIDsByFrontWindow: stackMembers,
          showsStackBadgeOnBefore: true,
          cueAction: .cycleNextWindow,
        )
      }

      // No active Stack Group yet: render a clean conceptual 3-tile -> 2-tile stacked
      // example so the user immediately sees how companion apps share one tile.
      let sampleApps: [(name: String, bundleID: String)] = {
        var collected = [(String, String)]()
        var seen = Set<String>()
        for workspace in store.normalWorkspaces {
          for assignment in workspace.apps where assignment.layout == .tiled {
            if seen.insert(assignment.bundleIdentifier).inserted {
              collected.append((assignment.name, assignment.bundleIdentifier))
            }
            if collected.count == 3 {
              return collected
            }
          }
        }
        let defaults = [
          (String(localized: "Editor"), ""),
          (String(localized: "Terminal"), ""),
          (String(localized: "Notes"), ""),
        ]
        for fallback in defaults where collected.count < 3 {
          collected.append(fallback)
        }
        return collected
      }()
      let baseID: CGWindowID = 0xFFF8_0000
      let keys = sampleApps.enumerated().map { idx, entry -> WindowKey in
        let id = baseID + CGWindowID(idx)
        before.windowNames[id] = entry.name
        after.windowNames[id] = entry.name
        if !entry.bundleID.isEmpty {
          before.windowAppIDs[id] = entry.bundleID
          after.windowAppIDs[id] = entry.bundleID
        }
        return WindowKey(pid: 0, windowID: id, bundleId: entry.bundleID)
      }
      let unstackedTree = BSPNode<WindowKey>.branch(.init(
        split: .vertical,
        ratio: 0.55,
        left: .leaf(keys[0]),
        right: .branch(.init(split: .horizontal, ratio: 0.5, left: .leaf(keys[1]), right: .leaf(keys[2]))),
      ))
      let stackedLeaf = BSPLeaf<WindowKey>(windowList: [keys[1], keys[2]])
      let stackedTree = BSPNode<WindowKey>.branch(.init(
        split: .vertical,
        ratio: 0.55,
        left: .leaf(keys[0]),
        right: .leaf(stackedLeaf),
      ))
      before.layout = unstackedTree
      before.zoomed = []
      before.stackedWindows = []
      before.windowStack = keys.map(\.windowID)
      before.focused = keys[0]
      applyFrames(from: unstackedTree, in: area, gap: gap, to: &before)

      after.layout = stackedTree
      after.zoomed = []
      after.stackedWindows = [keys[1].windowID, keys[2].windowID]
      after.windowStack = [keys[1].windowID, keys[0].windowID, keys[2].windowID]
      after.focused = keys[1]
      applyFrames(from: stackedTree, in: area, gap: gap, to: &after)

      var alternate = after
      alternate.windowStack = [keys[2].windowID, keys[0].windowID, keys[1].windowID]
      alternate.focused = keys[2]

      let memberBundles = [sampleApps[1].bundleID, sampleApps[2].bundleID].filter { !$0.isEmpty }
      let stackMembers: [CGWindowID: [String]] = [
        keys[1].windowID: memberBundles.count == 2 ? memberBundles : ["", ""],
        keys[2].windowID: memberBundles.count == 2 ? memberBundles : ["", ""],
      ]
      return ExercisePreview(
        before: before,
        after: after,
        alternateAfter: alternate,
        highlightedWindowIDs: [keys[1].windowID, keys[2].windowID],
        stackMemberAppIDsByFrontWindow: stackMembers,
        cueAction: .cycleNextWindow,
      )

    case .resize:
      let tree: BSPNode<WindowKey> =
        if let liveTree = current.layout, case .branch = liveTree {
          liveTree
        } else {
          syntheticTwoTileTree(from: current, ratio: 0.5, before: &before, after: &after)
        }
      guard case .branch(let branch) = tree else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      let growRatio = min(0.76, max(0.58, branch.ratio + 0.14))
      let shrinkRatio = max(0.24, min(0.42, branch.ratio - 0.14))
      let grownTree = tree.applying(.setRatio(path: [], ratio: growRatio))
      let shrunkTree = tree.applying(.setRatio(path: [], ratio: shrinkRatio))
      guard grownTree != tree || shrunkTree != tree else { return nil }
      after.layout = grownTree
      applyFrames(from: grownTree, in: area, gap: gap, to: &after)
      var shrunk = after
      shrunk.layout = shrunkTree
      applyFrames(from: shrunkTree, in: area, gap: gap, to: &shrunk)
      return ExercisePreview(
        before: before,
        after: after,
        alternateAfter: shrunk,
        cueAction: .resizeGrow,
        alternateCueAction: .resizeShrink,
      )

    case .swap:
      let tree: BSPNode<WindowKey> =
        if
          let liveTree = current.layout,
          let edit = trial.exercise.layoutEdit(in: liveTree),
          liveTree.applying(edit) != liveTree
        {
          liveTree
        } else {
          syntheticTwoTileTree(from: current, ratio: 0.5, before: &before, after: &after)
        }
      guard let edit = trial.exercise.layoutEdit(in: tree) else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      let nextTree = tree.applying(edit)
      guard nextTree != tree else { return nil }
      after.layout = nextTree
      applyFrames(from: nextTree, in: area, gap: gap, to: &after)
      var cueAction: HotKeyAction?
      let pair = OnboardingLiveTrial.distinctLeafWindowPair(in: tree)
      if pair.count >= 2 {
        let first = pair[0]
        let second = pair[1]
        let moving = before.focused == second ? second : first
        let target = moving == first ? second : first
        if let fromFrame = before.windows[moving.windowID], let toFrame = before.windows[target.windowID] {
          let dx = toFrame.midX - fromFrame.midX
          let dy = toFrame.midY - fromFrame.midY
          if abs(dx) >= abs(dy) {
            cueAction = dx >= 0 ? .swapRight : .swapLeft
          } else {
            cueAction = dy >= 0 ? .swapDown : .swapUp
          }
        }
      }
      return ExercisePreview(before: before, after: after, cueAction: cueAction)

    case .balance:
      let layoutSettings = store.draft.settings.layout
      let balanceTree: (BSPNode<WindowKey>) -> BSPNode<WindowKey> = { candidate in
        candidate.balancedForCommand(
          autoBalance: layoutSettings.autoBalance,
          in: area,
          gap: gap,
          splitAxis: layoutSettings.splitType.bspSplitAxis(),
        )
      }
      let tree: BSPNode<WindowKey>
      if let liveTree = current.layout, balanceTree(liveTree) != liveTree {
        tree = liveTree
      } else if let liveTree = current.layout, liveTree.windows.count >= 2 {
        let skewed = liveTree.applying(.setRatio(path: [], ratio: 0.34))
        tree = balanceTree(skewed) != skewed
          ? skewed
          : syntheticTwoTileTree(from: current, ratio: 0.34, before: &before, after: &after)
      } else {
        tree = syntheticTwoTileTree(from: current, ratio: 0.34, before: &before, after: &after)
      }
      let nextTree = balanceTree(tree)
      guard nextTree != tree else { return nil }
      before.layout = tree
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      after.layout = nextTree
      applyFrames(from: nextTree, in: area, gap: gap, to: &after)
      return ExercisePreview(before: before, after: after)

    case .drag:
      let tree: BSPNode<WindowKey> =
        if
          let liveTree = current.layout,
          OnboardingLiveTrial.distinctLeafWindowPair(in: liveTree).count >= 2
        {
          liveTree
        } else {
          syntheticTwoTileTree(from: current, ratio: 0.5, before: &before, after: &after)
        }
      let pair = OnboardingLiveTrial.distinctLeafWindowPair(in: tree)
      guard
        pair.count >= 2,
        let first = pair.first,
        let second = pair.dropFirst().first,
        let source = tree.pathTo(window: first),
        let target = tree.pathTo(window: second),
        source != target
      else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      before.focused = first
      if let sourceFrame = before.windows[first.windowID] {
        let titleBarInset = min(max(sourceFrame.height * 0.18, 90), sourceFrame.height * 0.28)
        before.pointer = CGPoint(x: sourceFrame.midX, y: sourceFrame.minY + titleBarInset)
      }
      let targetFrameBefore = before.windows[second.windowID]
      let preferredZones: [DropZone] =
        if case .branch(let branch) = tree, branch.split == .vertical {
          [.top, .left, .right, .bottom]
        } else {
          [.left, .right, .top, .bottom]
        }
      let chosen: (zone: DropZone, tree: BSPNode<WindowKey>)? = preferredZones
        .lazy
        .map { ($0, tree.applying(.relocate(source: source, target: target, zone: $0))) }
        .first { $0.1 != tree }
      let relocatedTree = chosen?.tree ?? tree.applying(.swap(a: source, b: target))
      guard relocatedTree != tree else { return nil }
      after.layout = relocatedTree
      applyFrames(from: relocatedTree, in: area, gap: gap, to: &after)
      after.focused = first
      let dropPoint: CGPoint =
        if let targetFrame = targetFrameBefore, let zone = chosen?.zone {
          switch zone {
          case .left: CGPoint(x: targetFrame.minX + targetFrame.width * 0.26, y: targetFrame.minY + targetFrame.height * 0.72)
          case .right: CGPoint(x: targetFrame.maxX - targetFrame.width * 0.26, y: targetFrame.minY + targetFrame.height * 0.72)
          case .top: CGPoint(x: targetFrame.midX, y: targetFrame.minY + targetFrame.height * 0.24)
          case .bottom: CGPoint(x: targetFrame.midX, y: targetFrame.maxY - targetFrame.height * 0.24)
          default: CGPoint(x: targetFrame.midX, y: targetFrame.minY + targetFrame.height * 0.68)
          }
        } else if let targetFrame = targetFrameBefore {
          CGPoint(x: targetFrame.midX, y: targetFrame.minY + targetFrame.height * 0.68)
        } else {
          before.pointer
        }
      after.pointer = dropPoint
      var midDrag = before
      midDrag.pointer = dropPoint

      // Second cycle: dragging onto the center of the target tile swaps both windows in place.
      var swapMidDrag: OnboardingExerciseSnapshot?
      var swapDropZone: CGRect?
      var swapAfter: OnboardingExerciseSnapshot?
      let swappedTree = tree.applying(.swap(a: source, b: target))
      if let targetFrame = targetFrameBefore, swappedTree != tree, swappedTree != relocatedTree {
        let swapPoint = CGPoint(x: targetFrame.midX, y: targetFrame.minY + targetFrame.height * 0.68)
        var mid = before
        mid.pointer = swapPoint
        swapMidDrag = mid
        swapDropZone = targetFrame
        var swapped = before
        swapped.layout = swappedTree
        applyFrames(from: swappedTree, in: area, gap: gap, to: &swapped)
        swapped.focused = first
        swapped.pointer = swapPoint
        swapAfter = swapped
      }
      return ExercisePreview(
        before: before,
        after: after,
        midDrag: midDrag,
        dragDropZone: after.windows[first.windowID],
        alternateMidDrag: swapMidDrag,
        alternateDragDropZone: swapDropZone,
        alternateAfter: swapAfter,
      )

    case .zoom:
      guard
        let tree = current.layout,
        let focused = current.focused ?? tree.windows.first,
        current.tiledFrames[focused.windowID] != nil
      else { return nil }
      before.zoomed.remove(focused)
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      after.zoomed.insert(focused)
      after.windowStack.removeAll { $0 == focused.windowID }
      after.windowStack.insert(focused.windowID, at: 0)
      applyFrames(from: tree, in: area, gap: gap, to: &after)
      return ExercisePreview(before: before, after: after)

    case .unzoom:
      guard
        let tree = current.layout,
        let target = current.zoomed.first ?? current.focused ?? tree.windows.first
      else { return nil }
      before.zoomed.insert(target)
      before.windowStack.removeAll { $0 == target.windowID }
      before.windowStack.insert(target.windowID, at: 0)
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      after.zoomed.removeAll()
      applyFrames(from: tree, in: area, gap: gap, to: &after)
      return ExercisePreview(before: before, after: after)

    case .mouseFollowsFocus,
         .focusFollowsMouse:
      let tree: BSPNode<WindowKey> =
        if let liveTree = current.layout, liveTree.windows.count >= 2 {
          liveTree
        } else {
          syntheticTwoTileTree(from: current, ratio: 0.5, before: &before, after: &after)
        }
      let keys = tree.windows
      guard keys.count >= 2 else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      applyFrames(from: tree, in: area, gap: gap, to: &after)
      let initial = keys.first { $0 == before.focused } ?? keys[0]
      guard
        let destination = keys.first(where: { $0 != initial }),
        let initialFrame = before.windows[initial.windowID],
        let destinationFrame = before.windows[destination.windowID]
      else { return nil }
      let pointerForTile: (CGRect) -> CGPoint = { frame in
        if frame.width > frame.height * 1.35 {
          CGPoint(x: frame.minX + frame.width * 0.22, y: frame.midY)
        } else {
          CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.76)
        }
      }
      before.focused = initial
      before.pointer = pointerForTile(initialFrame)
      after.focused = destination
      after.pointer = pointerForTile(destinationFrame)
      return ExercisePreview(before: before, after: after, alternateAfter: before)

    case .borrow,
         .scratchpad:
      guard let tree = current.layout, !current.tiledFrames.isEmpty else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      let target = borrowTarget(in: current)
      let edge = target?.borrowEdge ?? store.draft.settings.switching.borrowDefaultEdge ?? .right
      let fraction = CGFloat(target?.borrowFraction ?? store.draft.settings.switching.borrowFraction)
      let split = edge.regions(in: area, fraction: min(0.7, max(0.3, fraction)), gap: gap)
      applyFrames(from: tree, in: split.host, gap: gap, to: &after)
      let visitorApps = target.map { Array($0.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)) } ?? []
      let visitorIDs = injectSyntheticWorkspace(
        apps: visitorApps,
        fallbackName: target?.name ?? String(localized: trial.exercise == .scratchpad ? "Scratchpad" : "Borrow"),
        in: split.borrower,
        gap: gap,
        startingID: 0xFFFE_0000,
        into: &after,
        replaceLayout: false,
      )
      after.borrowed = target?.id
      after.borrowedWindows = Set(visitorIDs)
      if let firstVisitor = visitorIDs.first {
        after.focused = WindowKey(pid: 0, windowID: firstVisitor, bundleId: after.windowAppIDs[firstVisitor] ?? "")
      }
      let cueAction: HotKeyAction? =
        if let target {
          if trial.exercise == .scratchpad {
            store.state.shortcut(for: .activateWorkspace(target.id)) != nil
              ? .activateWorkspace(target.id)
              : .borrowWorkspace(target.id)
          } else {
            .borrowWorkspace(target.id)
          }
        } else {
          nil
        }
      return ExercisePreview(before: before, after: after, cueAction: cueAction)

    case .returnBorrow:
      guard let tree = current.layout, !current.borrowedWindows.isEmpty else { return nil }
      for id in current.borrowedWindows {
        after.windows[id] = nil
        after.windowStack.removeAll { $0 == id }
      }
      after.borrowed = nil
      after.borrowedWindows = []
      applyFrames(from: tree, in: area, gap: gap, to: &after)
      return ExercisePreview(before: before, after: after)

    case .alwaysOnTop:
      guard
        let tree = current.layout,
        let focused = current.focused ?? tree.windows.first
      else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      let remaining = tree.removing(focused)
      if let remaining {
        applyFrames(from: remaining, in: area, gap: gap, to: &after)
        after.layout = remaining
        after.focused = remaining.windows.first
      } else {
        applyFrames(from: tree, in: area, gap: gap, to: &after)
      }
      let floatWidth = min(area.width * 0.42, max(area.width * 0.34, 130))
      let floatHeight = min(area.height * 0.48, max(area.height * 0.38, 96))
      after.windows[focused.windowID] = CGRect(
        x: area.midX - floatWidth * 0.15,
        y: area.minY + max(16, area.height * 0.12),
        width: floatWidth,
        height: floatHeight,
      )
      after.mirroredWindows.insert(focused.windowID)
      after.windowStack.removeAll { $0 == focused.windowID }
      after.windowStack.insert(focused.windowID, at: 0)
      return ExercisePreview(
        before: before,
        after: after,
        cueAction: store.state.shortcut(for: .toggleFloating) != nil ? .toggleFloating : nil,
      )

    case .keepPosition:
      guard
        let tree = current.layout,
        let focused = current.focused ?? tree.windows.first
      else { return nil }
      applyFrames(from: tree, in: area, gap: gap, to: &before)
      guard let originalFrame = before.windows[focused.windowID] else { return nil }
      let remaining = tree.removing(focused)
      if let remaining {
        let flipped: BSPNode<WindowKey> =
          if case .branch = remaining {
            remaining.applying(.toggleOrientation(branchPath: []))
          } else {
            remaining
          }
        applyFrames(from: flipped, in: area, gap: gap, to: &after)
        after.layout = flipped
      }
      after.windows[focused.windowID] = originalFrame
      after.windowStack.removeAll { $0 == focused.windowID }
      after.windowStack.insert(focused.windowID, at: 0)
      return ExercisePreview(before: before, after: after)

    case .sharedApps:
      let nextWorkspace = nextSwitchableWorkspace(from: current.workspace)
      if !current.sharedWindows.isEmpty, let nextWorkspace {
        let sharedIDs = current.sharedWindows
        let newIDs = injectSyntheticWorkspace(
          apps: Array(nextWorkspace.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)),
          fallbackName: nextWorkspace.name,
          in: area,
          gap: gap,
          startingID: 0xFFFD_0000,
          into: &after,
          replaceLayout: true,
        )
        after.workspace = nextWorkspace.id
        after.sharedWindows = sharedIDs
        for id in sharedIDs {
          after.windowStack.removeAll { $0 == id }
          after.windowStack.insert(id, at: 0)
        }
        if let first = newIDs.first {
          after.focused = WindowKey(pid: 0, windowID: first, bundleId: after.windowAppIDs[first] ?? "")
        }
        return ExercisePreview(before: before, after: after)
      }
      // Unconfigured Shared Apps overview: keep one representative app pinned
      // on the left with the Shared badge while the right side switches workspaces.
      let sharedEntry: (name: String, bundleID: String) =
        if let firstTiled = current.layout?.windows.first {
          (
            current.windowNames[firstTiled.windowID] ?? String(localized: "Shared App"),
            current.windowAppIDs[firstTiled.windowID] ?? firstTiled.bundleId,
          )
        } else {
          (String(localized: "Shared App"), "")
        }
      let firstWorkspaceEntry: (name: String, bundleID: String) =
        if let secondTiled = current.layout?.windows.dropFirst().first {
          (
            current.windowNames[secondTiled.windowID] ?? String(localized: "Workspace A"),
            current.windowAppIDs[secondTiled.windowID] ?? secondTiled.bundleId,
          )
        } else {
          (String(localized: "Workspace A"), "")
        }
      let secondWorkspaceEntry: (name: String, bundleID: String) =
        if
          let nextApp = nextWorkspace?.apps
            .first(where: { $0.layout == .tiled && $0.bundleIdentifier != sharedEntry.bundleID })
        {
          (nextApp.name, nextApp.bundleIdentifier)
        } else if let nextWorkspace {
          (nextWorkspace.name, "")
        } else {
          (String(localized: "Workspace B"), "")
        }
      let sharedWinID: CGWindowID = 0xFFFD_0100
      let firstWinID: CGWindowID = 0xFFFD_0101
      let secondWinID: CGWindowID = 0xFFFD_0102
      let sharedKey = WindowKey(pid: 0, windowID: sharedWinID, bundleId: sharedEntry.bundleID)
      let firstKey = WindowKey(pid: 0, windowID: firstWinID, bundleId: firstWorkspaceEntry.bundleID)
      let secondKey = WindowKey(pid: 0, windowID: secondWinID, bundleId: secondWorkspaceEntry.bundleID)

      for (id, entry) in [(sharedWinID, sharedEntry), (firstWinID, firstWorkspaceEntry), (secondWinID, secondWorkspaceEntry)] {
        before.windowNames[id] = entry.name
        after.windowNames[id] = entry.name
        if !entry.bundleID.isEmpty {
          before.windowAppIDs[id] = entry.bundleID
          after.windowAppIDs[id] = entry.bundleID
        }
      }
      let beforeTree = BSPNode<WindowKey>.branch(.init(
        split: .vertical,
        ratio: 0.45,
        left: .leaf(sharedKey),
        right: .leaf(firstKey),
      ))
      let afterTree = BSPNode<WindowKey>.branch(.init(
        split: .vertical,
        ratio: 0.45,
        left: .leaf(sharedKey),
        right: .leaf(secondKey),
      ))
      before.layout = beforeTree
      before.zoomed = []
      before.sharedWindows = [sharedWinID]
      before.windowStack = [firstWinID, sharedWinID]
      before.focused = firstKey
      applyFrames(from: beforeTree, in: area, gap: gap, to: &before)

      after.layout = afterTree
      after.zoomed = []
      after.sharedWindows = [sharedWinID]
      after.windowStack = [secondWinID, sharedWinID]
      after.focused = secondKey
      applyFrames(from: afterTree, in: area, gap: gap, to: &after)
      return ExercisePreview(before: before, after: after)

    case .focusDisplay:
      if current.displays.count >= 2 {
        let currentDisplay = current.display
        if
          let otherDisplay = current.displays.first(where: { d in currentDisplay.map { !d.matches($0) } ?? true }),
          let otherArea = current.displayWorkAreas.first(where: { $0.key.matches(otherDisplay) })?.value,
          let targetID = current.activeTileIDs.first(where: { id in
            current.windows[id].map { otherArea.contains(CGPoint(x: $0.midX, y: $0.midY)) } == true
          })
        {
          after.display = otherDisplay
          after.focused = WindowKey(pid: 0, windowID: targetID, bundleId: current.windowAppIDs[targetID] ?? "")
          return ExercisePreview(before: before, after: after)
        }
      }
      // Single-display overview: render two side-by-side monitors showing focus moving cleanly across displays.
      let secondArea = CGRect(
        x: area.maxX + max(40, area.width * 0.08),
        y: area.minY,
        width: area.width,
        height: area.height,
      )
      let primaryDisplay = current.display ?? current.displayWorkAreas.keys.first ?? DisplayName(
        uuid: nil,
        name: String(localized: "Primary Display"),
      )
      let secondDisplay = DisplayName(uuid: nil, name: String(localized: "Second Display"))
      before.displayWorkAreas = [primaryDisplay: area, secondDisplay: secondArea]
      after.displayWorkAreas = [primaryDisplay: area, secondDisplay: secondArea]
      if let tree = current.layout {
        applyFrames(from: tree, in: area, gap: gap, to: &before)
        applyFrames(from: tree, in: area, gap: gap, to: &after)
      }
      let primaryFocused = current.focused ?? current.layout?.windows.first
      let secondWorkspace = nextSwitchableWorkspace(from: current.workspace)
      let secondApps = secondWorkspace.map { Array($0.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)) } ?? []
      let secondIDsBefore = injectSyntheticWorkspace(
        apps: secondApps,
        fallbackName: secondWorkspace?.name ?? String(localized: "Second Display"),
        in: secondArea,
        gap: gap,
        startingID: 0xFFFC_0200,
        into: &before,
        replaceLayout: false,
      )
      let secondIDsAfter = injectSyntheticWorkspace(
        apps: secondApps,
        fallbackName: secondWorkspace?.name ?? String(localized: "Second Display"),
        in: secondArea,
        gap: gap,
        startingID: 0xFFFC_0200,
        into: &after,
        replaceLayout: false,
      )
      let primaryIDs = Set(current.layout?.windows.map(\.windowID) ?? [])
      before.activeTileIDs = primaryIDs.union(secondIDsBefore)
      after.activeTileIDs = primaryIDs.union(secondIDsAfter)
      before.display = primaryDisplay
      before.focused = primaryFocused
      after.display = secondDisplay
      if let targetID = secondIDsAfter.first {
        after.focused = WindowKey(pid: 0, windowID: targetID, bundleId: after.windowAppIDs[targetID] ?? "")
      }
      return ExercisePreview(before: before, after: after)

    case .workspaceChain:
      let sortedDisplays: [(key: DisplayName, value: CGRect)]
      if current.displayWorkAreas.count >= 2 {
        sortedDisplays = current.displayWorkAreas.sorted { ($0.value.minX, $0.value.minY) < ($1.value.minX, $1.value.minY) }
      } else {
        let primaryDisplay = current.display ?? current.displayWorkAreas.keys.first ?? DisplayName(
          uuid: nil,
          name: String(localized: "Primary Display"),
        )
        let secondDisplay = DisplayName(uuid: nil, name: String(localized: "Second Display"))
        let secondArea = CGRect(
          x: area.maxX + max(40, area.width * 0.08),
          y: area.minY,
          width: area.width,
          height: area.height,
        )
        sortedDisplays = [(primaryDisplay, area), (secondDisplay, secondArea)]
        before.displayWorkAreas = [primaryDisplay: area, secondDisplay: secondArea]
        after.displayWorkAreas = [primaryDisplay: area, secondDisplay: secondArea]
        if let tree = current.layout {
          applyFrames(from: tree, in: area, gap: gap, to: &before)
          before.activeTileIDs = Set(tree.windows.map(\.windowID))
        }
      }
      let chainMembers = validChains.first?.workspaceIDs ?? switchableWorkspaces.prefix(2).map(\.id)
      let firstWorkspace = chainMembers.first.flatMap { store.draft.workspace(id: $0) } ?? switchableWorkspaces.first
      let secondWorkspace = chainMembers.dropFirst().first.flatMap { store.draft.workspace(id: $0) }
        ?? switchableWorkspaces.first { $0.id != firstWorkspace?.id }
      after.activeTileIDs = []
      after.windowStack = []
      let firstIDs = injectSyntheticWorkspace(
        apps: firstWorkspace.map { Array($0.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)) } ?? [],
        fallbackName: firstWorkspace?.name ?? String(localized: "Primary Workspace"),
        in: sortedDisplays[0].value,
        gap: gap,
        startingID: 0xFFFC_0000,
        into: &after,
        replaceLayout: true,
      )
      let secondIDs = injectSyntheticWorkspace(
        apps: secondWorkspace.map { Array($0.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)) } ?? [],
        fallbackName: secondWorkspace?.name ?? String(localized: "Linked Workspace"),
        in: sortedDisplays[1].value,
        gap: gap,
        startingID: 0xFFFC_0100,
        into: &after,
        replaceLayout: false,
      )
      after.activeTileIDs = Set(firstIDs + secondIDs)
      if let first = firstIDs.first {
        after.focused = WindowKey(pid: 0, windowID: first, bundleId: after.windowAppIDs[first] ?? "")
      }
      return ExercisePreview(before: before, after: after)

    case .switchProfile,
         .automaticProfile:
      let otherProfile = store.draft.profiles.first { $0.id != current.profile }
      let otherWorkspace = otherProfile?.workspaces.first { $0.kind == .normal && !$0.apps.isEmpty }
        ?? nextSwitchableWorkspace(from: current.workspace)
      if trial.exercise == .automaticProfile, current.displayWorkAreas.count == 1 {
        let extra = CGRect(
          x: area.maxX + max(40, area.width * 0.08),
          y: area.minY,
          width: area.width,
          height: area.height,
        )
        let secondDisplay = DisplayName(uuid: nil, name: String(localized: "Second Display"))
        after.displayWorkAreas[secondDisplay] = extra
      }
      let newIDs = injectSyntheticWorkspace(
        apps: otherWorkspace.map { Array($0.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)) } ?? [],
        fallbackName: otherWorkspace?.name ?? String(localized: "Desk Profile"),
        in: area,
        gap: gap,
        startingID: 0xFFFB_0000,
        into: &after,
        replaceLayout: true,
      )
      after.activeTileIDs = Set(newIDs)
      if let first = newIDs.first {
        after.focused = WindowKey(pid: 0, windowID: first, bundleId: after.windowAppIDs[first] ?? "")
      }
      return ExercisePreview(before: before, after: after)

    case .shortcut,
         .gesture,
         .commandLine,
         .hook,
         .feedback:
      let nextWorkspace = nextSwitchableWorkspace(from: current.workspace)
      let newIDs = injectSyntheticWorkspace(
        apps: nextWorkspace.map { Array($0.apps.filter { $0.layout == .tiled }.prefix(2).map(\.app)) } ?? [],
        fallbackName: nextWorkspace?.name ?? String(localized: "Workspace B"),
        in: area,
        gap: gap,
        startingID: 0xFFFA_0000,
        into: &after,
        replaceLayout: true,
      )
      after.workspace = nextWorkspace?.id
      if let first = newIDs.first {
        after.focused = WindowKey(pid: 0, windowID: first, bundleId: after.windowAppIDs[first] ?? "")
      }
      return ExercisePreview(
        before: before,
        after: after,
        feedbackLabel: trial.exercise == .feedback ? (nextWorkspace?.name ?? String(localized: "Workspace B")) : nil,
      )
    }
  }

  private func nextSwitchableWorkspace(from currentID: Workspace.ID?) -> Workspace? {
    let list = switchableWorkspaces
    guard let currentID, let idx = list.firstIndex(where: { $0.id == currentID }) else {
      return list.first
    }
    return list.count > 1 ? list[(idx + 1) % list.count] : nil
  }

  private func applyFrames(
    from tree: BSPNode<WindowKey>,
    in area: CGRect,
    gap: CGFloat,
    to snapshot: inout OnboardingExerciseSnapshot,
  ) {
    let visibleFrames = tree.presentationFrames(in: area, gap: gap, fullscreenZoomed: snapshot.zoomed)
    for (key, frame) in visibleFrames {
      snapshot.windows[key.windowID] = frame
    }
  }

  /// Synthesizes a clean two-tile layout when the current workspace only has a
  /// single window open so tiling/focus previews always illustrate Before -> After.
  private func syntheticTwoTileTree(
    from current: OnboardingExerciseSnapshot,
    ratio: CGFloat,
    before: inout OnboardingExerciseSnapshot,
    after: inout OnboardingExerciseSnapshot,
  ) -> BSPNode<WindowKey> {
    let firstEntry: (name: String, bundleID: String) =
      if let live = current.layout?.windows.first {
        (
          current.windowNames[live.windowID] ?? String(localized: "Editor"),
          current.windowAppIDs[live.windowID] ?? live.bundleId,
        )
      } else {
        (String(localized: "Editor"), "")
      }
    let secondEntry: (name: String, bundleID: String) =
      if let otherApp = store.runningApps.first(where: { $0.bundleIdentifier != firstEntry.bundleID }) {
        (otherApp.name, otherApp.bundleIdentifier)
      } else {
        (String(localized: "Notes"), "")
      }
    let idA: CGWindowID = 0xFFF9_0001
    let idB: CGWindowID = 0xFFF9_0002
    let keyA = WindowKey(pid: 0, windowID: idA, bundleId: firstEntry.bundleID)
    let keyB = WindowKey(pid: 0, windowID: idB, bundleId: secondEntry.bundleID)
    for (id, entry) in [(idA, firstEntry), (idB, secondEntry)] {
      before.windowNames[id] = entry.name
      after.windowNames[id] = entry.name
      if !entry.bundleID.isEmpty {
        before.windowAppIDs[id] = entry.bundleID
        after.windowAppIDs[id] = entry.bundleID
      }
    }
    let tree = BSPNode<WindowKey>.branch(.init(split: .vertical, ratio: ratio, left: .leaf(keyA), right: .leaf(keyB)))
    before.layout = tree
    before.zoomed = []
    before.windowStack = [idA, idB]
    before.focused = keyA
    after.layout = tree
    after.zoomed = []
    after.windowStack = [idA, idB]
    after.focused = keyA
    return tree
  }

  @discardableResult
  private func injectSyntheticWorkspace(
    apps: [MacApp],
    fallbackName: String,
    in area: CGRect,
    gap: CGFloat,
    startingID: CGWindowID,
    into snapshot: inout OnboardingExerciseSnapshot,
    replaceLayout: Bool,
  ) -> [CGWindowID] {
    let entries: [(name: String, bundleID: String)] = apps.isEmpty
      ? [(fallbackName, "")]
      : apps.map { ($0.name, $0.bundleIdentifier) }
    var keys = [WindowKey]()
    for (offset, entry) in entries.enumerated() {
      let id = startingID + CGWindowID(offset)
      let key = WindowKey(pid: 0, windowID: id, bundleId: entry.bundleID)
      keys.append(key)
      snapshot.windowNames[id] = entry.name
      if !entry.bundleID.isEmpty {
        snapshot.windowAppIDs[id] = entry.bundleID
      }
    }
    let tree: BSPNode<WindowKey> =
      if keys.count >= 2 {
        .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(keys[0]), right: .leaf(keys[1])))
      } else {
        .leaf(keys[0])
      }
    if replaceLayout {
      snapshot.layout = tree
      snapshot.zoomed = []
    }
    let frames = tree.frames(in: area, gap: gap)
    for key in keys {
      if let frame = frames[key] {
        snapshot.windows[key.windowID] = frame
      }
      snapshot.windowStack.removeAll { $0 == key.windowID }
      snapshot.windowStack.insert(key.windowID, at: 0)
    }
    return keys.map(\.windowID)
  }

  private func ruleTarget(_ key: WindowKey, in sample: OnboardingExerciseSnapshot) -> Bool {
    sample.workspace.flatMap { store.draft.workspace(id: $0) }?.apps
      .contains { $0.bundleIdentifier == key.bundleId } == true
  }

  private func borrowTarget(in sample: OnboardingExerciseSnapshot) -> Workspace? {
    store.activeWorkspaces.first { workspace in
      workspace.id != sample.workspace
        && workspace.kind == (trial.exercise == .scratchpad ? .scratchpad : .normal)
        && workspace.apps.contains { $0.layout == .tiled }
        && !sample.activeWorkspaces.values.contains(workspace.id)
    }
  }

  private func observe(_ id: UUID) async {
    while !Task.isCancelled, store.liveTrial?.id == id, store.liveTrial?.completed != true {
      await store.send(.liveTrialReadRequested(id)).finish()
      do {
        try await Task.sleep(for: .milliseconds(350))
      } catch { return }
    }
  }

}

// MARK: - OnboardingLiveExercisePreparation

private struct OnboardingLiveExercisePreparation: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  let trial: OnboardingLiveTrial

  var body: some View {
    switch trial.exercise {
    case .mouseFollowsFocus:
      VStack(alignment: .leading, spacing: 6) {
        Toggle(
          "Keep Mouse follows focus (MFF) enabled",
          isOn: Binding(
            get: { store.draft.settings.focus.mouseFollowsFocus && store.temporaryTrialRestore?.mouseFollowsFocus == nil },
            set: { store.send(.liveTrialKeepTemporarySettingToggled($0)) },
          ),
        )
        Text("Off by default. Turn it on here to keep it enabled, or change it anytime in Settings.")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      workspacePicker

    case .focusFollowsMouse:
      VStack(alignment: .leading, spacing: 6) {
        Toggle(
          "Keep Focus follows mouse (FFM) enabled",
          isOn: Binding(
            get: { store.draft.settings.focus.focusFollowsMouse && store.temporaryTrialRestore?.focusFollowsMouse == nil },
            set: { store.send(.liveTrialKeepTemporarySettingToggled($0)) },
          ),
        )
        Text("Off by default. Turn it on here to keep it enabled, or change it anytime in Settings.")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      workspacePicker

    case .alwaysOnTop:
      let hasConfigured = store.activeWorkspaces.contains { workspace in
        workspace.apps.contains { $0.layout == .floating }
      }
      if !store.hasScreenRecording {
        HStack(spacing: 10) {
          Button("Grant Screen Recording") {
            store.send(.grantScreenRecordingButtonTapped)
          }
          if trial.permissionRequested {
            Button("Relaunch Tatami") { store.send(.relaunchButtonTapped) }
          }
        }
      } else if hasConfigured {
        Text("Click the window you want to keep above the others.")
        workspacePicker
      }

    case .keepPosition:
      Text("Click the window whose position you want to keep.")
      workspacePicker

    case .borrow,
         .scratchpad,
         .sharedApps:
      workspacePicker
      if !store.isLiveSetup {
        if trial.exercise == .scratchpad, store.scratchpads.isEmpty {
          Button("Add Scratchpad") { store.send(.addScratchpadButtonTapped) }
        }
        Button("Edit Workspaces") { store.send(.editWorkspacesFromPracticeTapped) }
      }

    case .returnBorrow:
      if trial.latest?.borrowed == nil {
        Button("Borrow") { store.send(.liveTrialOpened(.borrow)) }
      }

    case .focusDisplay:
      if let snapshot = trial.latest, snapshot.displays.count >= 2, snapshot.activeWorkspaces.count < 2 {
        otherDisplayWorkspacePicker(snapshot: snapshot)
      }

    case .workspaceChain:
      if (trial.latest?.displays.count ?? 0) < 2 {
        Label("Connect Another Display", systemImage: "display.2")
      } else {
        chainPicker
      }

    case .switchProfile,
         .automaticProfile:
      if store.draft.profiles.count == 1, store.activeProfile?.autoActivation == nil {
        Button("Add Laptop / Desk Profile") { store.send(.addProfileButtonTapped) }
      }

    case .shortcut:
      OnboardingPracticeShortcut(store: store, action: .switchToNextWorkspace, label: "Next workspace")

    case .gesture:
      VStack(alignment: .leading, spacing: 6) {
        Toggle(
          "Keep Trackpad Gestures enabled",
          isOn: Binding(
            get: { store.draft.settings.gestures.enabled && store.temporaryTrialRestore?.gestures == nil },
            set: { store.send(.liveTrialKeepTemporarySettingToggled($0)) },
          ),
        )
        Text(
          "Off by default so it does not overlap with macOS Spaces swipe gestures. Turn it on here to keep it enabled, or change it anytime in Settings."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        if OnboardingLiveExercise.trialGesture(in: store.draft.settings.gestures) == nil {
          Button("Use Four-Finger Swipe Left for Next Workspace") {
            store.draft.settings.gestures.fourFinger.left = AppSettings.Gestures.recommended.fourFinger.left
            store.draft.settings.gestures.enabled = true
          }
        }
      }

    case .feedback:
      Toggle("Show action HUDs", isOn: $store.draft.settings.hud.enabled)
      Toggle("Workspace Switching", isOn: $store.draft.settings.hud.workspaceSwitch)

    case .stackGroups,
         .swap,
         .resize,
         .drag,
         .zoom,
         .unzoom,
         .balance:
      workspacePicker

    case .commandLine,
         .hook:
      workspacePicker
    }
  }

  // MARK: Private

  private var workspacePicker: some View {
    Menu("Open Workspace") {
      ForEach(store.normalWorkspaces.filter { !$0.apps.isEmpty }) { workspace in
        Button(workspace.name) { store.send(.liveWorkspaceSelected(workspace.id)) }
      }
    }
  }

  @ContentBuilder
  private var chainPicker: some View {
    let chains = store.activeProfile?.validateWorkspaceChains().validChains ?? []
    if chains.isEmpty, let source = trial.latest?.workspace {
      Menu("Link a Workspace to \(store.state.workspaceName(source))") {
        ForEach(store.normalWorkspaces.filter { $0.id != source && !$0.apps.isEmpty }) { workspace in
          Button(workspace.name) { store.send(.liveTrialChainCreated(source, workspace.id)) }
        }
      }
    } else {
      ForEach(chains) { chain in
        Label {
          Text(chain.workspaceIDs.map { store.state.workspaceName($0) }.formatted(.list(type: .and)))
        } icon: {
          Image(systemName: "link").foregroundStyle(.tint)
        }
        .font(.callout.weight(.medium))
      }
    }
  }

  @ContentBuilder
  private func otherDisplayWorkspacePicker(snapshot: OnboardingExerciseSnapshot) -> some View {
    let targets = snapshot.displays.filter { display in
      !snapshot.activeWorkspaces.keys.contains { $0.matches(display) }
    }
    let available = store.normalWorkspaces.filter {
      !$0.apps.isEmpty && !snapshot.activeWorkspaces.values.contains($0.id)
    }
    if targets.isEmpty || available.isEmpty {
      Button("Edit Workspaces") { store.send(.editWorkspacesFromPracticeTapped) }
    } else {
      VStack(alignment: .leading, spacing: 6) {
        Menu("Open a Workspace on Another Display") {
          ForEach(targets, id: \.self) { display in
            Section(display.name) {
              ForEach(available) { workspace in
                Button(workspace.name) {
                  store.send(.liveTrialWorkspacePlaced(workspace.id, display))
                }
              }
            }
          }
        }
        Text("This also sets the workspace’s preferred display.")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
  }

}

// MARK: - OnboardingLiveExerciseActions

private struct OnboardingLiveExerciseActions: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>
  let trial: OnboardingLiveTrial
  let before: OnboardingExerciseSnapshot

  var body: some View {
    switch trial.exercise {
    case .stackGroups:
      if before.stackedWindows.count >= 2 {
        HStack(spacing: 10) {
          primaryAction
          Spacer(minLength: 4)
          OnboardingPracticeShortcut(store: store, action: .cycleNextWindow, label: "Next window")
        }
      } else {
        Button("Stack These Windows") { store.send(.liveTrialStackGroupApplied) }
          .buttonStyle(OnboardingPracticePrimaryButtonStyle())
          .disabled(trial.pending)
      }

    case .zoom,
         .unzoom:
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
          let targetWindow = trial.exercise == .unzoom ? (before.zoomed.first ?? before.focused) : before.focused
          if let windowID = targetWindow?.windowID {
            if let app = before.windowAppIDs[windowID] {
              AppIcon(bundleIdentifier: app, iconPath: nil)
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
            }
            if let name = before.windowNames[windowID] {
              Text(name).fontWeight(.medium).lineLimit(1)
            }
          }
          Spacer(minLength: 8)
          primaryAction
        }
        inlineShortcut
      }

    case .borrow,
         .scratchpad:
      Text("Choose Where to Borrow")
      Picker("Workspaces", selection: $selectedBorrowWorkspace) {
        ForEach(borrowTargets) { workspace in
          Text(workspace.name).tag(Optional(workspace.id))
        }
      }
      .onAppear { selectedBorrowWorkspace = borrowTargets.first?.id }
      if let workspace = selectedBorrowWorkspace {
        let action: HotKeyAction =
          if trial.exercise == .scratchpad, store.state.shortcut(for: .activateWorkspace(workspace)) != nil {
            .activateWorkspace(workspace)
          } else {
            .borrowWorkspace(workspace)
          }
        HStack(spacing: 10) {
          HStack {
            direction(.left, workspace: workspace)
            direction(.top, workspace: workspace)
            direction(.bottom, workspace: workspace)
            direction(.right, workspace: workspace)
          }
          Spacer(minLength: 4)
          if let shortcut = store.state.shortcut(for: action) {
            Label(shortcut.symbols, systemImage: "keyboard")
              .font(.caption.monospaced().weight(.semibold))
              .padding(.horizontal, 8)
              .padding(.vertical, 4)
              .background(Color.primary.opacity(0.08), in: .capsule)
          }
        }
      }

    case .alwaysOnTop,
         .keepPosition:
      if activeMode == (trial.exercise == .alwaysOnTop ? .floating : .unmanaged) {
        Text(trial.exercise == .alwaysOnTop
          ? "Focus a different window to see the top layer."
          : "Watch the window keep its position.")
          .foregroundStyle(.secondary)
      } else {
        Button(trial.exercise.title) { store.send(.liveTrialWindowRuleApplied) }
          .buttonStyle(OnboardingPracticePrimaryButtonStyle())
      }

    case .shortcut:
      Label(store.state.shortcut(for: .switchToNextWorkspace)?.symbols ?? "", systemImage: "keyboard")
        .font(.headline.monospaced())
      Text("Press the shortcut to open the next workspace.")

    case .gesture:
      if let gesture = OnboardingLiveExercise.trialGesture(in: store.draft.settings.gestures) {
        Label(gesture.direction.title, systemImage: "hand.draw")
        Text("\(gesture.fingerCount) fingers")
      }

    case .commandLine:
      if let next = store.normalWorkspaces.first(where: { $0.id != before.workspace && !$0.apps.isEmpty }) {
        Text("Run the command in Terminal.")
        OnboardingAutomationTrace(command: "tatami workspace activate " + shellQuoted(next.name), target: next.name)
        Button {
          let executable = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/tatami").path
          let socket = ProcessInfo.processInfo.environment["TATAMI_SOCKET_PATH"]
          let prefix = socket.map { "TATAMI_SOCKET_PATH=\(shellQuoted($0)) " } ?? ""
          let command = "\(prefix)\(shellQuoted(executable)) workspace activate \(next.id.uuidString)"
          NSPasteboard.general.clearContents()
          copiedCommand = NSPasteboard.general.setString(command, forType: .string)
        } label: {
          Label(
            copiedCommand ? "Command Copied" : "Copy Workspace Command",
            systemImage: copiedCommand
              ? "checkmark"
              : "doc.on.doc",
          )
        }
        .buttonStyle(OnboardingPracticePrimaryButtonStyle())
        .accessibilityValue(copiedCommand ? Text("Command Copied") : Text(""))
      }

    case .workspaceChain:
      Menu("Choose One Workspace") {
        let chains = store.activeProfile?.validateWorkspaceChains().validChains ?? []
        let members = Set(chains.flatMap(\.workspaceIDs))
        ForEach(store.normalWorkspaces.filter { $0.id != before.workspace && members.contains($0.id) }) { workspace in
          Button(workspace.name) { store.send(.liveWorkspaceSelected(workspace.id)) }
        }
      }

    case .switchProfile:
      Menu("Switch Profile") {
        ForEach(store.draft.profiles.filter { $0.id != before.profile }) { profile in
          Button(profile.name) { store.send(.liveTrialProfileSelected(profile.id)) }
        }
      }

    case .drag,
         .focusFollowsMouse,
         .automaticProfile:
      Text(trial.exercise.instruction)

    case .hook:
      if store.normalWorkspaces.contains(where: { $0.id != before.workspace && !$0.apps.isEmpty }) {
        OnboardingAutomationTrace(
          command: OnboardingPracticeHook.displayCommand,
          target: String(localized: "Next workspace"),
          isHook: true,
        )
      }
      primaryAction
      if trial.hookFailed {
        Text("The practice hook did not finish.").foregroundStyle(.secondary)
      }

    default:
      HStack(spacing: 10) {
        primaryAction
        Spacer(minLength: 4)
        inlineShortcut
      }
    }
  }

  // MARK: Private

  @State private var selectedBorrowWorkspace: Workspace.ID?
  @State private var copiedCommand = false

  @ContentBuilder
  private var inlineShortcut: some View {
    if let action = trial.exercise.shortcutAction {
      OnboardingPracticeShortcut(store: store, action: action, label: trial.exercise.title)
        .id(action)
    }
  }

  private var primaryAction: some View {
    Button(trial.exercise.actionLabel(before: before)) { store.send(.liveTrialPrimaryTapped) }
      .buttonStyle(OnboardingPracticePrimaryButtonStyle())
      .disabled(trial.pending)
  }

  private var activeMode: LayoutMode? {
    guard let id = before.workspace, let bundle = before.focused?.bundleId else { return nil }
    return store.draft.workspace(id: id)?.apps.first { $0.bundleIdentifier == bundle }?.layout
  }

  private var borrowTargets: [Workspace] {
    store.activeWorkspaces.filter {
      $0.id != before.workspace && $0.kind == (trial.exercise == .scratchpad ? .scratchpad : .normal)
        && $0.apps.contains { $0.layout == .tiled } && !before.activeWorkspaces.values.contains($0.id)
    }
  }

  private func shellQuoted(_ value: String) -> String {
    "'" + value.replacing("'", with: "'\\''") + "'"
  }

  private func direction(_ edge: BorrowEdge, workspace: Workspace.ID) -> some View {
    Button {
      store.send(.liveTrialBorrowTapped(workspace, edge))
    } label: {
      switch edge {
      case .left: Label("Left", systemImage: "arrow.left")
      case .right: Label("Right", systemImage: "arrow.right")
      case .top: Label("Top", systemImage: "arrow.up")
      case .bottom: Label("Bottom", systemImage: "arrow.down")
      }
    }
    .labelStyle(.iconOnly)
  }

}

// MARK: - OnboardingLiveFrameComparison

private struct OnboardingLiveFrameComparison: View {

  // MARK: Internal

  let exercise: OnboardingLiveExercise
  let before: OnboardingExerciseSnapshot
  let after: OnboardingExerciseSnapshot
  var midDrag: OnboardingExerciseSnapshot?
  var dragDropZone: CGRect?
  var alternateMidDrag: OnboardingExerciseSnapshot?
  var alternateDragDropZone: CGRect?
  var alternateAfter: OnboardingExerciseSnapshot?
  var highlightedWindowIDs = Set<CGWindowID>()
  var stackMemberAppIDsByFrontWindow = [CGWindowID: [String]]()
  var showsStackBadgeOnBefore = false
  var height: CGFloat = 112
  var animatesPreview = false
  var marker = AppSettings.Marker()
  var feedbackLabel: String?
  var onAlternatePhaseChanged: ((Bool) -> Void)?

  var body: some View {
    let beforeIDs = visibleFrameIDs(before, exercise: exercise)
    let afterIDs: Set<CGWindowID> =
      switch exercise {
      case .alwaysOnTop,
           .keepPosition: visibleFrameIDs(after, exercise: exercise).union(beforeIDs.intersection(after.windows.keys))
      default: visibleFrameIDs(after, exercise: exercise)
      }
    let showsPointer = animatesPreview
      ? exercise.showsPointer
      : (exercise == .mouseFollowsFocus || exercise == .focusFollowsMouse)
    let initial = OnboardingLiveDiagramState(
      snapshot: before,
      ids: beforeIDs,
      showsPointer: showsPointer,
      highlighted: highlightedWindowIDs,
      stackMembersByFrontWindow: showsStackBadgeOnBefore ? stackMemberAppIDsByFrontWindow : [:],
    )
    let dragging = midDrag.flatMap {
      OnboardingLiveDiagramState(
        snapshot: $0,
        ids: beforeIDs,
        showsPointer: true,
        highlighted: highlightedWindowIDs,
        stackMembersByFrontWindow: showsStackBadgeOnBefore ? stackMemberAppIDsByFrontWindow : [:],
        dropZoneFrame: dragDropZone,
        isPointerDragging: true,
      )
    }
    let alternateDragging = alternateMidDrag.flatMap {
      OnboardingLiveDiagramState(
        snapshot: $0,
        ids: beforeIDs,
        showsPointer: true,
        highlighted: highlightedWindowIDs,
        stackMembersByFrontWindow: showsStackBadgeOnBefore ? stackMemberAppIDsByFrontWindow : [:],
        dropZoneFrame: alternateDragDropZone,
        isPointerDragging: true,
      )
    }
    let result = OnboardingLiveDiagramState(
      snapshot: after,
      ids: afterIDs,
      showsPointer: showsPointer,
      stackMembersByFrontWindow: stackMemberAppIDsByFrontWindow,
    )
    let flippedResult = alternateAfter.flatMap {
      OnboardingLiveDiagramState(
        snapshot: $0,
        ids: visibleFrameIDs($0, exercise: exercise),
        showsPointer: showsPointer,
        stackMembersByFrontWindow: stackMemberAppIDsByFrontWindow,
      )
    }
    let area = (initial?.bounds ?? .null).union(result?.bounds ?? .null)
    let displayedAfter: OnboardingLiveDiagramState? =
      if animatesPreview, !reduceMotion, let dragging {
        switch dragAnimationPhase {
        case 0,
             3: initial
        case 1: dragging
        case 2: result
        case 4: alternateDragging ?? dragging
        case 5: flippedResult ?? result
        default: result
        }
      } else if animatesPreview, !reduceMotion, !showsPreviewResult {
        initial
      } else if showsAlternateResult, let flippedResult {
        flippedResult
      } else {
        result
      }
    let afterSubtitle: LocalizedStringResource? =
      if animatesPreview, !reduceMotion, midDrag != nil, alternateDragging != nil, flippedResult != nil {
        dragAnimationPhase >= 3 ? "Swap positions" : "Place on edge"
      } else {
        nil
      }

    if !area.isEmpty {
      HStack(spacing: 9) {
        OnboardingLiveFrameDiagram(label: "Before", diagram: initial, area: area, height: height, marker: marker)
        Image(systemName: "arrow.right")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .padding(.top, 19)
          .accessibilityHidden(true)
        OnboardingLiveFrameDiagram(
          label: "After",
          subtitle: afterSubtitle,
          diagram: displayedAfter,
          area: area,
          height: height,
          marker: marker,
          feedbackLabel: (!animatesPreview || reduceMotion || showsPreviewResult) ? feedbackLabel : nil,
        )
      }
      .accessibilityElement(children: .contain)
      .task(id: reduceMotion) {
        guard animatesPreview, !reduceMotion else {
          dragAnimationPhase = 2
          onAlternatePhaseChanged?(false)
          return
        }
        showsPreviewResult = false
        showsAlternateResult = false
        dragAnimationPhase = 0
        onAlternatePhaseChanged?(false)
        do {
          if midDrag != nil {
            let hasSwapCycle = alternateMidDrag != nil && alternateAfter != nil
            while !Task.isCancelled {
              dragAnimationPhase = 0
              try await Task.sleep(for: .milliseconds(650))
              withAnimation(.easeInOut(duration: 0.68)) {
                dragAnimationPhase = 1
              }
              try await Task.sleep(for: .milliseconds(900))
              withAnimation(OnboardingMotion.transition) {
                dragAnimationPhase = 2
              }
              try await Task.sleep(for: .milliseconds(1350))
              guard hasSwapCycle else { continue }
              dragAnimationPhase = 3
              try await Task.sleep(for: .milliseconds(650))
              withAnimation(.easeInOut(duration: 0.68)) {
                dragAnimationPhase = 4
              }
              try await Task.sleep(for: .milliseconds(900))
              withAnimation(OnboardingMotion.transition) {
                dragAnimationPhase = 5
              }
              try await Task.sleep(for: .milliseconds(1350))
            }
          } else {
            // Let the eye find the same windows on each side before the preview moves.
            try await Task.sleep(for: .milliseconds(360))
            withAnimation(OnboardingMotion.transition) { showsPreviewResult = true }
            guard alternateAfter != nil else { return }
            while !Task.isCancelled {
              try await Task.sleep(for: .milliseconds(1200))
              withAnimation(OnboardingMotion.interaction) {
                showsAlternateResult.toggle()
                onAlternatePhaseChanged?(showsAlternateResult)
              }
            }
          }
        } catch {
          return
        }
      }
    }
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showsPreviewResult = false
  @State private var showsAlternateResult = false
  @State private var dragAnimationPhase = 0

}

private func visibleFrameIDs(_ snapshot: OnboardingExerciseSnapshot, exercise: OnboardingLiveExercise) -> Set<CGWindowID> {
  switch exercise {
  case .sharedApps: snapshot.sharedWindows.union(snapshot.tiledFrames.keys)
  case .alwaysOnTop,
       .keepPosition:
    Set(snapshot.tiledFrames.keys).union(snapshot.focused.map { [$0.windowID] } ?? [])
  case .focusDisplay,
       .workspaceChain,
       .switchProfile,
       .automaticProfile: snapshot.activeTileIDs
  default: Set(snapshot.tiledFrames.keys).union(snapshot.borrowedWindows)
  }
}

// MARK: - OnboardingLiveDiagramState

private struct OnboardingLiveDiagramState {

  // MARK: Lifecycle

  init?(
    snapshot: OnboardingExerciseSnapshot,
    ids: Set<CGWindowID>,
    showsPointer: Bool,
    highlighted: Set<CGWindowID> = [],
    stackMembersByFrontWindow: [CGWindowID: [String]] = [:],
    dropZoneFrame: CGRect? = nil,
    isPointerDragging: Bool = false,
  ) {
    let frames = OnboardingDiagramWindow.normalizedFrames(for: snapshot, ids: ids)
    windows = OnboardingDiagramWindow.visibleWindows(frontToBack: snapshot.windowStack, frames: frames)
    guard !windows.isEmpty else { return nil }
    screens = snapshot.displayWorkAreas.map { OnboardingLiveDiagramDisplay(id: $0.key, frame: $0.value) }
      .sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
    let screenBounds = screens.reduce(CGRect.null) { $0.union($1.frame) }
    bounds = screenBounds.isEmpty
      ? windows.reduce(CGRect.null) { $0.union($1.frame) }
      : screenBounds
    zoomed = Set(snapshot.zoomed.map(\.windowID))
    mirrored = snapshot.mirroredWindows
    shared = snapshot.sharedWindows
    stacked = snapshot.stackedWindows
    self.highlighted = highlighted
    self.stackMembersByFrontWindow = stackMembersByFrontWindow
    names = snapshot.windowNames
    apps = snapshot.windowAppIDs
    focused = snapshot.focused?.windowID
    borrowed = snapshot.borrowedWindows
    pointer = showsPointer ? snapshot.pointer : nil
    self.dropZoneFrame = dropZoneFrame
    self.isPointerDragging = isPointerDragging
  }

  // MARK: Internal

  let windows: [OnboardingDiagramWindow]
  let bounds: CGRect
  let screens: [OnboardingLiveDiagramDisplay]
  let zoomed: Set<CGWindowID>
  let mirrored: Set<CGWindowID>
  let shared: Set<CGWindowID>
  let stacked: Set<CGWindowID>
  let highlighted: Set<CGWindowID>
  let stackMembersByFrontWindow: [CGWindowID: [String]]
  let names: [CGWindowID: String]
  let apps: [CGWindowID: String]
  let focused: CGWindowID?
  let borrowed: Set<CGWindowID>
  let pointer: CGPoint?
  let dropZoneFrame: CGRect?
  let isPointerDragging: Bool

}

// MARK: - OnboardingLiveDiagramDisplay

private struct OnboardingLiveDiagramDisplay: Identifiable {
  let id: DisplayName?
  let frame: CGRect
}

// MARK: - OnboardingLiveFrameDiagram

private struct OnboardingLiveFrameDiagram: View {

  // MARK: Internal

  let label: LocalizedStringResource
  var subtitle: LocalizedStringResource?
  let diagram: OnboardingLiveDiagramState?
  let area: CGRect
  let height: CGFloat
  var marker = AppSettings.Marker()
  var feedbackLabel: String?
  var onAlternatePhaseChanged: ((Bool) -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text(label)
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
        if let subtitle {
          Text(verbatim: "·")
            .font(.caption)
            .foregroundStyle(.tertiary)
          Text(subtitle)
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.accentColor)
            .lineLimit(1)
        }
      }
      GeometryReader { geometry in
        if let diagram {
          let canvas = CGRect(x: 8, y: 7, width: max(1, geometry.size.width - 16), height: max(1, geometry.size.height - 22))
          let scale = min(canvas.width / area.width, canvas.height / area.height)
          ZStack {
            ForEach(diagram.screens.isEmpty ? [OnboardingLiveDiagramDisplay(id: nil, frame: area)] : diagram.screens) { display in
              let screen = display.frame
              let center = position(CGPoint(x: screen.midX, y: screen.midY), canvas: canvas, scale: scale)
              OnboardingMonitorShell(screen: CGRect(
                x: center.x - screen.width * scale / 2,
                y: center.y - screen.height * scale / 2,
                width: screen.width * scale,
                height: screen.height * scale,
              ), compact: true)
            }
            ForEach(diagram.windows) { window in
              let focused = diagram.focused == window.id
              let highlighted = diagram.highlighted.contains(window.id)
              let isFloating = diagram.mirrored.contains(window.id)
              let stackMembers = diagram.stackMembersByFrontWindow[window.id] ?? []
              let tint: Color =
                if highlighted || !stackMembers.isEmpty {
                  .green
                } else if isFloating {
                  .orange
                } else if diagram.borrowed.contains(window.id) {
                  .teal
                } else {
                  .accentColor
                }
              tile(
                window,
                name: diagram.names[window.id],
                app: diagram.apps[window.id],
                focused: focused || highlighted || isFloating,
                isFloating: isFloating,
                stackMemberApps: stackMembers,
                markers: markers(for: window.id, focused: focused, in: diagram),
                tint: tint,
                canvas: canvas,
                scale: scale,
              )
            }
            if let feedbackLabel {
              Label(feedbackLabel, systemImage: "square.stack.3d.up")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.regularMaterial, in: .capsule)
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.14)))
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                .position(x: geometry.size.width / 2, y: geometry.size.height - 24)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
            if let dropZone = diagram.dropZoneFrame, !dropZone.isEmpty {
              let dropCenter = position(CGPoint(x: dropZone.midX, y: dropZone.midY), canvas: canvas, scale: scale)
              RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(0.20))
                .overlay {
                  RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                .frame(width: max(8, dropZone.width * scale), height: max(8, dropZone.height * scale))
                .position(dropCenter)
                .transition(.opacity)
            }
            if let pointer = diagram.pointer, area.contains(pointer) {
              let pointerSize: CGFloat = 17
              let drawnPoint = clampedPointerPosition(
                pointer,
                pointerSize: pointerSize,
                in: diagram,
                canvas: canvas,
                scale: scale,
              )
              Image(systemName: "cursorarrow")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: pointerSize, height: pointerSize)
                .background(
                  diagram.isPointerDragging ? Color.accentColor : Color.black.opacity(0.82),
                  in: .circle,
                )
                .scaleEffect(diagram.isPointerDragging ? 1.14 : 1.0)
                .shadow(color: .black.opacity(0.35), radius: diagram.isPointerDragging ? 5 : 2, y: 1)
                .position(drawnPoint)
                .id("onboarding-diagram-pointer")
            }
          }
          .frame(width: geometry.size.width, height: geometry.size.height)
        }
      }
      .frame(height: height)
      .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 11))
      .clipShape(.rect(cornerRadius: 11))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text((diagram?.windows.compactMap { diagram?.names[$0.id] } ?? []).formatted(.list(type: .and))))
      .accessibilityHidden(diagram == nil)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  // MARK: Private

  private func tile(
    _ window: OnboardingDiagramWindow,
    name: String?,
    app: String?,
    focused: Bool,
    isFloating: Bool = false,
    stackMemberApps: [String],
    markers: [OnboardingWindowMarkerKind],
    tint: Color,
    canvas: CGRect,
    scale: CGFloat,
  ) -> some View {
    let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    let frame = window.frame
    let labelRegion = window.labelRegions
      .filter { $0.width * scale >= 29 && $0.height * scale >= 15 }
      .max { $0.width * $0.height < $1.width * $1.height }

    let tileWidth = max(1, frame.width * scale)
    let tileHeight = max(1, frame.height * scale)
    let tileCenter = position(CGPoint(x: frame.midX, y: frame.midY), canvas: canvas, scale: scale)

    return ZStack {
      if stackMemberApps.count >= 2 {
        shape
          .fill(Color.green.opacity(0.10))
          .overlay { shape.strokeBorder(Color.green.opacity(0.42), lineWidth: 1) }
          .frame(width: max(8, tileWidth - 6), height: max(8, tileHeight - 3))
          .position(x: tileCenter.x, y: tileCenter.y - 1.5)
      }
      shape
        .fill(Color(nsColor: .windowBackgroundColor))
        .overlay { shape.fill(tint.opacity(focused ? 0.16 : 0.045)) }
        .overlay { shape.strokeBorder(tint.opacity(focused ? 0.78 : 0.22), lineWidth: focused ? 1.5 : 1) }
        .shadow(color: isFloating ? .black.opacity(0.32) : .clear, radius: isFloating ? 7 : 0, y: isFloating ? 3 : 0)
        .frame(width: tileWidth, height: tileHeight)
        .overlay(alignment: .topLeading) {
          if isFloating, tileWidth >= 46, tileHeight >= 32 {
            Image(systemName: "pin.fill")
              .font(.system(size: 8, weight: .semibold))
              .foregroundStyle(.orange)
              .padding(4)
              .background(.regularMaterial, in: .circle)
              .overlay { Circle().strokeBorder(Color.orange.opacity(0.5), lineWidth: 0.75) }
              .padding(4)
          } else if stackMemberApps.count >= 2, tileWidth >= 56, tileHeight >= 40 {
            HStack(spacing: 3) {
              Image(systemName: "rectangle.stack.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.green)
              HStack(spacing: -3) {
                ForEach(Array(stackMemberApps.prefix(3).enumerated()), id: \.offset) { _, bundleID in
                  AppIcon(bundleIdentifier: bundleID, iconPath: nil)
                    .frame(width: 11, height: 11)
                }
              }
              Text(verbatim: "\(stackMemberApps.count)")
                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                .foregroundStyle(.green)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.regularMaterial, in: .capsule)
            .overlay { Capsule().strokeBorder(Color.green.opacity(0.45), lineWidth: 0.75) }
            .padding(4)
          }
        }
        .overlay(alignment: marker.corner.onboardingAlignment) {
          OnboardingWindowMarkers(kinds: markers, marker: marker, scale: scale)
        }
        .position(tileCenter)
      if let name, let labelRegion {
        HStack(spacing: 4) {
          if let app, labelRegion.width * scale >= 58 {
            AppIcon(bundleIdentifier: app, iconPath: nil)
              .frame(width: 12, height: 12)
          }
          Text(name)
            .font(.caption.weight(focused ? .semibold : .medium))
            .lineLimit(1)
            .truncationMode(.tail)
        }
        .padding(.horizontal, 4)
        .frame(width: labelRegion.width * scale, height: labelRegion.height * scale)
        .clipped()
        .position(position(CGPoint(x: labelRegion.midX, y: labelRegion.midY), canvas: canvas, scale: scale))
      }
    }
    .accessibilityHidden(true)
  }

  private func markers(
    for windowID: CGWindowID,
    focused: Bool,
    in diagram: OnboardingLiveDiagramState,
  ) -> [OnboardingWindowMarkerKind] {
    var badges = [OnboardingWindowMarkerKind]()
    if diagram.zoomed.contains(windowID), focused {
      badges.append(.fullscreen)
    }
    if diagram.mirrored.contains(windowID) {
      badges.append(.floating)
    }
    if diagram.borrowed.contains(windowID) {
      badges.append(.borrowed(symbol: "square.stack.3d.up"))
    }
    if diagram.shared.contains(windowID) {
      badges.append(.shared)
    }
    if diagram.stacked.contains(windowID) {
      badges.append(.stacked)
    }
    return badges
  }

  private func clampedPointerPosition(
    _ pointer: CGPoint,
    pointerSize: CGFloat,
    in diagram: OnboardingLiveDiagramState,
    canvas: CGRect,
    scale: CGFloat,
  ) -> CGPoint {
    let raw = position(pointer, canvas: canvas, scale: scale)
    let screenFrame = diagram.screens.first { $0.frame.contains(pointer) }?.frame
      ?? diagram.screens.first?.frame
      ?? area
    let center = position(CGPoint(x: screenFrame.midX, y: screenFrame.midY), canvas: canvas, scale: scale)
    let renderedScreen = CGRect(
      x: center.x - screenFrame.width * scale / 2,
      y: center.y - screenFrame.height * scale / 2,
      width: screenFrame.width * scale,
      height: screenFrame.height * scale,
    )
    let inset = pointerSize / 2 + 2
    guard renderedScreen.width > inset * 2, renderedScreen.height > inset * 2 else { return raw }
    let safe = renderedScreen.insetBy(dx: inset, dy: inset)
    return CGPoint(
      x: min(max(raw.x, safe.minX), safe.maxX),
      y: min(max(raw.y, safe.minY), safe.maxY),
    )
  }

  private func position(_ point: CGPoint, canvas: CGRect, scale: CGFloat) -> CGPoint {
    CGPoint(x: canvas.midX + (point.x - area.midX) * scale, y: canvas.midY + (point.y - area.midY) * scale)
  }

}

extension OnboardingLiveExercise {

  // MARK: Internal

  var explanation: LocalizedStringResource {
    switch self {
    case .stackGroups: "Windows in a Stack Group share one tile instead of shrinking the screen, and flip in place."
    case .swap: "Swap the focused window with a neighbor in any direction (← ↑ ↓ →)."
    case .resize: "Grow or shrink the split divider to give the focused window more or less space."
    case .drag: "Drag a window’s title bar onto another tile’s edge (top, bottom, left, right) to place it there, or onto the center to swap positions."
    case .zoom: "Let the focused window fill the display without creating a native fullscreen Space."
    case .unzoom: "Press the same Zoom shortcut again to bring your split layout back."
    case .balance: "Reset your windows to a balanced BSP layout with even splits."
    case .mouseFollowsFocus: "When you move focus in any direction (← ↑ ↓ →) or cycle windows, the pointer follows automatically."
    case .focusFollowsMouse: "Move the pointer over another window to give it keyboard focus without clicking."
    case .focusDisplay: "Move keyboard focus to the next or previous display without rearranging either workspace."
    case .borrow: "Both workspaces stay open, each with its own layout."
    case .scratchpad: "Keep reference apps beside the workspace you’re using, then tuck them away."
    case .returnBorrow: "The current workspace fills the display again."
    case .alwaysOnTop: "Keep this window above the tiles."
    case .keepPosition: "Leave this window where it is."
    case .sharedApps: "A shared app stays visible when you switch workspaces."
    case .workspaceChain: "Open any workspace in the chain. Tatami opens the others on available displays."
    case .switchProfile: "Switch to a different set of workspaces and shortcuts."
    case .automaticProfile: "Connect or disconnect a display to let Tatami choose the matching profile."
    case .shortcut,
         .gesture,
         .commandLine: "The other workspace brings its apps and layout into view."
    case .hook: "Run a practice hook as the next workspace opens."
    case .feedback: "See which workspace opened in on-screen feedback."
    }
  }

  // MARK: Fileprivate

  fileprivate var showsPointer: Bool {
    self == .mouseFollowsFocus || self == .focusFollowsMouse || self == .drag
  }

  fileprivate var shortcutAction: HotKeyAction? {
    switch self {
    case .swap: .swapRight
    case .resize: .resizeGrow
    case .zoom,
         .unzoom: .toggleFullscreen
    case .balance: .balance
    case .mouseFollowsFocus: .cycleNextWindow
    case .focusDisplay: .focusNextDisplay
    case .returnBorrow: .dismissBorrow
    case .shortcut,
         .feedback: .switchToNextWorkspace
    default: nil
    }
  }

  fileprivate var instruction: LocalizedStringResource {
    switch self {
    case .drag: "Drag a title bar onto another tile’s edge to place it, or onto its center to swap."
    case .focusFollowsMouse: "Move the pointer over another window without clicking."
    case .automaticProfile: "Connect or disconnect a display."
    case .alwaysOnTop: "Keep this window above the tiles."
    case .keepPosition: "Leave this window where it is."
    case .shortcut: "Press the shortcut to open the next workspace."
    case .gesture: "Swipe on the trackpad."
    case .commandLine: "Run the command in Terminal."
    default: title
    }
  }

  fileprivate func inputCue(
    in state: OnboardingFeature.State,
    overrideAction: HotKeyAction? = nil,
  ) -> OnboardingInputCue? {
    if let action = overrideAction ?? shortcutAction {
      return state.shortcut(for: action).map { .keyboard($0.symbols) } ?? .click
    }
    switch self {
    case .gesture: return OnboardingLiveExercise.trialGesture(in: state.draft.settings.gestures).map(OnboardingInputCue.trackpad)
    case .drag: return .drag
    case .focusFollowsMouse: return .point
    case .commandLine,
         .hook,
         .automaticProfile: return nil
    default: return .click
    }
  }

  fileprivate func actionLabel(before: OnboardingExerciseSnapshot) -> LocalizedStringResource {
    switch self {
    case .stackGroups where before.stackedWindows.count >= 2: "Next window"
    case .stackGroups: "Stack These Windows"
    case .zoom where before.focused.map(before.zoomed.contains) == true: "Restore Split Layout"
    case .mouseFollowsFocus: "Next window"
    case .workspaceChain: "Choose One Workspace"
    case .sharedApps,
         .shortcut,
         .gesture,
         .feedback: "Next workspace"
    case .hook: "Switch Workspace and Run Practice Hook"
    default: title
    }
  }

  fileprivate func confirmation(
    before: OnboardingExerciseSnapshot,
    after _: OnboardingExerciseSnapshot,
  ) -> LocalizedStringResource {
    switch self {
    case .stackGroups where before.stackedWindows.count >= 2: "The stacked tile switched windows in place."

    case .stackGroups: "Both windows now share one tile."

    case .swap: "Your windows changed places."

    case .drag: "Your window moved to its new position."

    case .resize: "The divider moved."

    case .zoom: "The focused window fills the layout."

    case .unzoom: "The window is back in the split layout."

    case .balance: "Layout Balanced"

    case .mouseFollowsFocus: "The pointer moved to the focused window."

    case .focusFollowsMouse,
         .focusDisplay: "You changed the focused window."

    case .borrow,
         .scratchpad: "Both workspaces are on screen."

    case .returnBorrow: "You returned the borrowed workspace."

    case .alwaysOnTop: "Your window stayed above the tiles."

    case .keepPosition: "Your window kept its position and size."

    case .sharedApps: "The shared window stayed on screen."

    case .workspaceChain: "Linked workspaces opened on separate displays."

    case .switchProfile,
         .automaticProfile: "Your active profile changed."

    case .shortcut,
         .gesture,
         .commandLine: "You switched to another workspace."

    case .hook: "The practice hook ran after switching workspaces."

    case .feedback: "Tatami showed on-screen feedback."
    }
  }

}
