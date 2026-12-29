// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ComposableArchitecture
import Foundation
import Perception
import Sharing

// MARK: - AppTab

/// A top-level tab in the main window.
public enum AppTab: String, Equatable, Sendable {
  case workspaces
  case settings
  case about
}

// MARK: - AppFeature

/// Top-level reducer. Composes the feature reducers that make up the
/// Tatami app and routes global hotkey events to the right child.
@Reducer
public struct AppFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init() { }

    // MARK: Public

    @Shared(.tatamiConfig) public var config
    public var settings = SettingsFeature.State()
    public var workspaceList = WorkspaceListFeature.State()
    public var activation = WorkspaceActivationFeature.State()
    public var hotKeys = HotKeysFeature.State()
    public var cli = CLIServerFeature.State()
    public var hooks = HooksFeature.State()
    public var onboarding = OnboardingFeature.State()
    /// The selected top-level tab. Driven by the TabView and set
    /// programmatically for deep-links (e.g. jump to a Settings pane).
    public var selectedTab = AppTab.workspaces
    public var isEditorOpen = false
    /// Standing internal failures (config parse errors, invalid shortcuts,
    /// I/O failures) surfaced via the menu bar until resolved or dismissed.
    public var errorReports: IdentifiedArrayOf<ErrorReport> = []

    public var isConfigurationReady: Bool {
      !$config.isLoading && $config.loadError == nil
    }

    public var configurationLoadError: String? {
      $config.loadError.map(ErrorReportClient.describe)
    }

    // MARK: Internal

    var appliedSettings: AppSettings?

    /// `.task` is driven by the menu bar label, independently of auxiliary
    /// windows. Defend against SwiftUI recreating that label: startup must
    /// run once per process because the subscriptions below consume
    /// process-singleton `AsyncStream`s that support a single consumer.
    var didStartUp = false
    var didStartUpdaterSchedule = false
    /// Records the process launch event even when no matching hook existed at
    /// startup, so adding one later cannot replay an event from the past.
    var didPublishTatamiLaunched = false
    /// Startup hooks require both the restored profile and a terminal CLI
    /// listener result. A failed listener still completes Tatami startup.
    var didRestoreStartupProfile = false
    var didCompleteCLIStart = false

  }

  public enum Action {
    case task(Send<Action>)
    case configurationLoadFailed
    /// Startup profile reconciliation completed; publish its initial hook
    /// context without widening WorkspaceActivationFeature's delegate contract.
    case startupProfileRestored
    /// The top-level tab changed (TabView selection).
    case tabSelected(AppTab)
    case editorWindowOpenChanged(Bool)
    case settings(SettingsFeature.Action)
    case gesturePerformed(TrackpadGesture)
    /// Global settings changed on disk (e.g. via the Settings tab) —
    /// reconfigure the launch-time integrations that don't re-read
    /// config on their own (focus-follows-mouse, gesture tap).
    case settingsChanged(AppSettings)
    case workspaceList(WorkspaceListFeature.Action)
    case activation(WorkspaceActivationFeature.Action)
    case hotKeys(HotKeysFeature.Action)
    case cli(CLIServerFeature.Action)
    case hooks(HooksFeature.Action)
    case onboarding(OnboardingFeature.Action)
    case revealConfigurationTapped
    case quitTapped
    case checkForUpdatesTapped
    /// An internal failure was reported or resolved (ErrorReportClient).
    case errorReportEvent(ErrorReportEvent)
    /// A compact HUD publication captured centrally by WorkspaceHUDClient.
    case actionHUDPresented(ActionHUDPresentation)
    case errorReportsDismissed
    /// Switch to (activate) a profile — from the menu or a profile hotkey.
    /// Switch the active profile. `focus`, when set, is a workspace to land as
    /// the focused one after the switch's per-display retile (used by the detail
    /// Activate button on a non-active profile's workspace).
    /// `interactionDisplay` carries the pointer display captured at the user
    /// command's parent-reducer entry across the profile-switch transaction.
    case activateProfile(
      Profile.ID,
      focus: Workspace.ID?,
      interactionDisplay: DisplayName? = nil,
    )
    /// Switch after deleting the active profile while retaining the outgoing
    /// profile snapshot for the `profileChanged` hook payload.
    case activateProfileAfterDeletion(Profile.ID, previousProfile: Profile)
  }

  public var body: some ReducerOf<Self> {
    Scope(state: \.settings, action: \.settings) {
      SettingsFeature()
    }
    Scope(state: \.workspaceList, action: \.workspaceList) {
      WorkspaceListFeature()
    }
    Scope(state: \.activation, action: \.activation) {
      WorkspaceActivationFeature()
    }
    Scope(state: \.hotKeys, action: \.hotKeys) {
      HotKeysFeature()
    }
    Scope(state: \.cli, action: \.cli) {
      CLIServerFeature()
    }
    Scope(state: \.hooks, action: \.hooks) {
      HooksFeature()
    }
    Scope(state: \.onboarding, action: \.onboarding) {
      OnboardingFeature()
        .onChange(of: \.draft) { _, state in
          if state.isLiveSetup {
            state.liveDraftRevision &+= 1
          }
          return .none
        }
    }
    .onChange(of: \.onboarding.liveDraftRevision) { _, _ in
      Reduce { state, action in
        commitLiveOnboardingEdit(action, state: &state)
      }
    }
    Reduce { state, action in
      switch action {
      case .configurationLoadFailed:
        return .none

      case .task(let events):
        guard !state.didStartUp else { return .none }
        if state.$config.isLoading || state.$config.loadError != nil {
          let config = state.$config
          return .run { send in
            do {
              try await config.load()
              await send(.task(events))
            } catch {
              await send(.configurationLoadFailed)
            }
          }
        }
        state.didStartUp = true
        let settings = state.config.settings
        let sharedConfig = state.$config
        // Existing setup = at least one configured workspace or shared app;
        // a brand-new install has nothing migrated worth announcing.
        let hasExistingConfig =
          !(state.config.activeProfile?.workspaces.isEmpty ?? true)
            || !state.config.sharedApps.isEmpty
        let permissionPrompt: Effect<Action> = hasExistingConfig
          ? .send(.activation(.surfaceMissingPermissions))
          : .none
        // Normalize the config on disk: re-save so any legacy carbon
        // hotkey tables migrate to the skhd-style string form.
        state.$config.withLock { $0 = $0 }
        return .concatenate(
          // Establish the process-wide safety bound before any startup effect
          // can issue AX IPC. A parallel `.merge` left initial activation and
          // observer setup free to race this one-time initialization.
          .run { _ in
            await MainActor.run { boundGlobalAXMessagingTimeout() }
          },
          // Seed overlay awareness before profile restoration can trigger the
          // first workspace activation. Keeping this in the sequential prefix
          // avoids a startup race with `.settingsChanged`, which intentionally
          // joins the later subscription merge.
          .run { [overlayAwareness, windowSnapshot] _ in
            overlayAwareness.configure(settings.visibility.overlayAwareApps)
            let frontmost = await windowSnapshot.frontmostAppOffMain()
            guard let frontmost else { return }
            let process = OverlayAwareProcess(
              bundleId: frontmost.bundleId,
              pid: frontmost.pid,
            )
            let evaluation = overlayAwareness.beginEvaluation([process])
            defer { overlayAwareness.endEvaluation(evaluation) }
            let preserved = await overlayAwareness.processesToKeepVisible(
              evaluation,
              [process],
            )
            guard !Task.isCancelled else { return }
            _ = overlayAwareness.commitEvaluation(evaluation, preserved)
          },
          // Resolve the persisted profile and workspace session before any
          // display observer can emit its initial topology. Otherwise that
          // first event can auto-select a profile from the empty startup state
          // and overwrite a valid last-used manual profile.
          .run { [profileSessionStore] send in
            let session = await profileSessionStore.load()
            await send(
              .activation(
                .restoreStartupSession(
                  lastUsedProfileId: session.activeProfileId,
                  displayWorkspaceHistory: session.historyByDisplay,
                  workspaceMRU: session.workspaceMRU,
                )
              )
            )
            await send(.startupProfileRestored)
          },
          .merge(
            .run { [whatsNew] _ in await whatsNew.showIfNeeded(hasExistingConfig) },
            .run { send in
              let config = await MainActor.run { sharedConfig.wrappedValue }
              await send(.onboarding(.appStarted(config: config, hasExistingConfig: hasExistingConfig)))
            },
            .run { @MainActor send in
              let activation = Send<WorkspaceActivationFeature.Action> { events(.activation($0)) }
              send(.hotKeys(.onAppear(Send { events(.hotKeys($0)) })))
              send(.cli(.start(Send { events(.cli($0)) })))
              send(.hooks(.start(Send { events(.hooks($0)) })))
              send(.activation(.startObservingWindowEvents(activation)))
              send(.activation(.startObservingAppLaunches(activation)))
            },
            // Guided Setup owns first-run permission education. Existing users
            // keep the established launch-time warning if a grant goes missing.
            permissionPrompt,
            // Always consume swipe events; the tap itself is toggled on/off
            // in `.settingsChanged`.
            .run { [client = gestures] _ in
              for await gesture in client.events() {
                await events(.gesturePerformed(gesture))
              }
            },
            // The HUD captures navigation without becoming the active app.
            // Selection and commit still run through the activation reducer.
            .run { [workspaceHUD] _ in
              for await interaction in workspaceHUD.windowSwitcherEvents() {
                await events(.activation(.windowCycleHUDInteraction(interaction)))
              }
            },
            // Bridge the exact localized action feedback sent to the visual HUD
            // into the configured `hud` hooks. Keeping this at the client
            // boundary covers every producer, including errors and permissions.
            .run { [workspaceHUD] _ in
              for await presentation in workspaceHUD.actionPresentations() {
                await events(.actionHUDPresented(presentation))
              }
            },
            // Shared publishes the whole config on willSet. Read on the
            // writer's actor and apply the first snapshot plus actual changes.
            .run { [loginItem, debugLog] _ in
              var previous: AppSettings?
              for await settings in Perceptions({ @MainActor in sharedConfig.wrappedValue.settings }) {
                guard previous != settings else { continue }
                await events(.settingsChanged(settings))
                guard !Task.isCancelled else { return }
                if previous?.general.launchAtLogin != settings.general.launchAtLogin {
                  loginItem.setEnabled(settings.general.launchAtLogin)
                }
                let logging = settings.general.debugLogging
                if previous?.general.debugLogging != logging {
                  debugLog.setEnabled(logging)
                  if logging {
                    debugLog.log("App", "debug log enabled (settings toggle)")
                  }
                }
                previous = settings
              }
            },
            // Surface internal failures (config parse, invalid shortcuts,
            // I/O errors) in the UI. Replays anything reported before this
            // subscription — the initial config decode runs at the first
            // `@Shared` access, well before `.task`.
            .run { [errorReporter] _ in
              for await event in errorReporter.events() {
                await events(.errorReportEvent(event))
              }
            },
          ),
        )
        .cancellable(id: CancelID.startupSubscriptions, cancelInFlight: true)

      case .settings(.guidedSetupTapped):
        return .send(.onboarding(.startRequested(config: state.config)))

      case .revealConfigurationTapped:
        return .run { [appCommands] _ in await appCommands.revealConfiguration() }

      case .quitTapped:
        return .run { [appCommands] _ in await appCommands.quit() }

      case .checkForUpdatesTapped:
        return .run { @MainActor [appCommands, updater, config = state.$config] _ in
          appCommands.activate()
          updater.checkForUpdates(UpdatePreferences(config.wrappedValue.settings.general))
        }

      case .actionHUDPresented(let presentation):
        if
          state.onboarding.liveTrial?.exercise == .feedback,
          let old = state.onboarding.liveTrial?.before?.workspace,
          state.onboarding.liveTrial?.pending == true,
          state.config.activeProfile?.workspaces.contains(where: { $0.id != old && $0.name == presentation.title }) == true
        {
          state.onboarding.liveTrial?.observedInput = true
        }
        guard
          state.config.hasEnabledHook(for: .hud),
          let profile = state.config.activeProfile
        else { return .none }
        return .send(.hooks(.emit(HookInvocation(
          event: .hud,
          occurredAt: now,
          profile: .init(profile),
          display: presentation.display.map(HookInvocation.DisplaySnapshot.init),
          hud: .init(
            title: presentation.title,
            symbolIconName: presentation.symbolIconName,
            subtitle: presentation.subtitle,
            subtitleSymbolIconName: presentation.subtitleSymbolIconName,
            durationMs: presentation.durationMs,
            position: presentation.position,
            size: presentation.size,
          ),
        ))))

      case .errorReportEvent(.reported(let report)):
        // Skip redundant state churn + a duplicate HUD when an identical
        // report is re-emitted (the Hub replays standing reports on every
        // subscribe). Symmetric with `.resolved` below, which already guards.
        guard state.errorReports[id: report.id] != report else { return .none }
        state.errorReports[id: report.id] = report
        // Errors always show, regardless of the HUD category toggles —
        // gating them would hide exactly what the user asked to see.
        // Linger longer than action HUDs so the detail is readable.
        let duration = max(state.config.settings.hud.durationMs * 2, 2400)
        let position = state.config.settings.hud.position
        let size = state.config.settings.hud.size
        return .run { [workspaceHUD] _ in
          await workspaceHUD.showAction(
            ActionHUDRequest(
              name: report.message,
              symbolIconName: "exclamationmark.triangle.fill",
              subtitle: report.detail,
              durationMs: duration,
              position: position,
              size: size,
              emitsHookEvent: !report.domain.hasPrefix("Hook"),
              priority: .warning,
              warningDomain: report.domain,
            )
          )
        }

      case .errorReportEvent(.resolved(let domain)):
        guard state.errorReports[id: domain] != nil else { return .none }
        state.errorReports.remove(id: domain)
        // Confirm the recovery (e.g. the config edit that fixed the parse).
        let duration = max(state.config.settings.hud.durationMs, 900)
        let position = state.config.settings.hud.position
        let size = state.config.settings.hud.size
        return .run { [workspaceHUD] _ in
          await workspaceHUD.showAction(
            ActionHUDRequest(
              name: String(localized: "\(domain) issue resolved"),
              symbolIconName: "checkmark.circle",
              subtitle: nil,
              durationMs: duration,
              position: position,
              size: size,
              emitsHookEvent: !domain.hasPrefix("Hook"),
              priority: .completion,
              warningDomain: domain,
            )
          )
        }

      case .errorReportsDismissed:
        state.errorReports.removeAll()
        return .none

      case .settingsChanged(let settings):
        let previous = state.appliedSettings
        guard previous != settings else { return .none }
        state.appliedSettings = settings
        let markerChanged = previous?.marker != settings.marker
        let layoutChanged = previous != nil && previous?.layout != settings.layout
        if markerChanged {
          debugLog.log(
            "Marker",
            "settings sharedEnabled=\(settings.marker.sharedEnabled) sharedColor=\(settings.marker.sharedColorHex)",
          )
        }
        // This registry is synchronous state. Commit it in reducer order so a
        // delayed effect from an older settings snapshot cannot restore a
        // removed allowlist entry.
        if previous?.visibility.overlayAwareApps != settings.visibility.overlayAwareApps {
          overlayAwareness.configure(settings.visibility.overlayAwareApps)
        }
        var effects = [Effect<Action>]()
        if state.didStartUpdaterSchedule, previous.map({ UpdatePreferences($0.general) }) != UpdatePreferences(settings.general) {
          effects.append(configureUpdater(state: state))
        }
        if markerChanged {
          effects.append(.send(.activation(.refreshWindowMarkers)))
        }
        if layoutChanged {
          effects.append(.send(.activation(.layoutSettingsChanged)))
        }
        let ffm = settings.focusConfiguration
        if previous?.focusConfiguration != ffm {
          effects.append(.run { [focusFollowsMouse] _ in await focusFollowsMouse.configure(ffm) })
        }
        if
          previous?.gestures.enabled != settings.gestures.enabled || previous?.gestures.threshold != settings.gestures
            .threshold
        {
          effects.append(.run { [gestures] _ in
            await gestures.stop()
            if settings.gestures.enabled {
              await gestures.start(settings.gestures.threshold)
            }
          })
        }
        return .merge(effects)

      case .gesturePerformed(let gesture):
        if
          state.onboarding.isPresented,
          state.onboarding.liveTrial == nil,
          !state.onboarding.isLiveSetup || OnboardingStep.optionalSteps.contains(state.onboarding.step),
          state.onboarding.draft.settings.gestures.enabled
        {
          return .send(.onboarding(.demoGesturePerformed(gesture)))
        }
        guard
          !state.onboarding.isPresented || canRunOnboardingCommands(state),
          state.config.settings.gestures.enabled
        else { return .none }
        let action = state.config.settings.gestures.action(for: gesture)
        guard let hotKeyAction = action.hotKeyAction else { return .none }
        if
          let trial = state.onboarding.liveTrial,
          trial.before != nil,
          (trial.exercise == .gesture && isTrialWorkspaceInput(hotKeyAction))
          || ((trial.exercise == .balance || trial.exercise == .resetLayout)
            && isTrialShortcut(hotKeyAction, exercise: trial.exercise))
        {
          state.onboarding.liveTrial?.observedInput = true
        }
        debugLog.log(
          "Gesture",
          "dispatch fingers=\(gesture.fingerCount) direction=\(gesture.direction) "
            + "action=\(action.id)",
        )
        if let practice = practiceSplitEffect(hotKeyAction, state: state) {
          return practice
        }
        return route(
          hotKeyAction,
          config: state.config,
          interactionDisplay: practiceDisplay(for: hotKeyAction, state: state)
            ?? commandInteractionDisplay(state: state),
        )

      case .hotKeys(.actionTriggered(let hotKeyAction)):
        if state.onboarding.isPresented {
          if
            state.onboarding.liveTrial == nil,
            !state.onboarding.isLiveSetup || OnboardingStep.optionalSteps.contains(state.onboarding.step)
          {
            return .send(.onboarding(.demoShortcutPerformed(hotKeyAction)))
          }
          guard canRunOnboardingCommands(state) else { return .none }
        }
        if
          let trial = state.onboarding.liveTrial,
          trial.before != nil,
          isTrialShortcut(hotKeyAction, exercise: trial.exercise)
        {
          let needsResolvedWindowCycle = trial.exercise == .mouseFollowsFocus
            && (hotKeyAction == .cycleNextWindow || hotKeyAction == .cyclePreviousWindow)
          if needsResolvedWindowCycle || trial.exercise == .feedback || trial.exercise == .hook {
            state.onboarding.liveTrial?.pending = true
            if trial.exercise == .hook {
              state.onboarding.liveTrial?.hookFailed = false
            }
          } else {
            state.onboarding.liveTrial?.observedInput = true
          }
        }
        if let practice = practiceSplitEffect(hotKeyAction, state: state) {
          return practice
        }
        let holdModifiers: HotKeyModifiers? =
          switch hotKeyAction {
          case .cycleNextWindow:
            state.config.settings.shortcuts.cycleNextWindow?.holdModifiers
          case .cyclePreviousWindow:
            state.config.settings.shortcuts.cyclePreviousWindow?.holdModifiers
          default:
            nil
          }
        return route(
          hotKeyAction,
          config: state.config,
          windowCycleHoldModifiers: holdModifiers,
          interactionDisplay: practiceDisplay(for: hotKeyAction, state: state)
            ?? commandInteractionDisplay(state: state),
        )

      case .activation(.cycleWindowResolved(let key, _, _, _, let generation)),
           .activation(.cycleWindowShortcutResolved(let key, _, _, _, _, let generation)):
        guard
          state.onboarding.liveTrial?.exercise == .mouseFollowsFocus,
          state.onboarding.liveTrial?.pending == true,
          generation == nil || generation == state.activation.activationGeneration,
          let key
        else { return .none }
        state.onboarding.liveTrial?.before?.focused = key
        state.onboarding.liveTrial?.observedInput = true
        state.onboarding.liveTrial?.pending = false
        return .none

      case .activation(.borrowChordKey(let key)):
        guard state.onboarding.isPresented, !canRunOnboardingCommands(state) else { return .none }
        return .send(.onboarding(.demoBorrowChordKey(key)))

      case .activateProfile(let id, let focus, let interactionDisplay):
        return activateProfileEffect(
          id,
          focus: focus,
          interactionDisplay: interactionDisplay,
          previousProfile: nil,
          state: &state,
        )

      case .activateProfileAfterDeletion(let id, let previousProfile):
        return activateProfileEffect(
          id,
          focus: nil,
          interactionDisplay: nil,
          previousProfile: previousProfile,
          state: &state,
        )

      case .onboarding(.delegate(.launchGuideSkipped)),
           .onboarding(.viewDisappeared):
        // A scheduled update can present a window as soon as Sparkle starts.
        // Give first-run setup the window until the guide closes or is skipped.
        guard state.didStartUp, !state.didStartUpdaterSchedule else { return .none }
        state.didStartUpdaterSchedule = true
        return configureUpdater(state: state)

      case .onboarding(.beginLiveSetupButtonTapped),
           .onboarding(.accessibilityChanged),
           .onboarding(.viewAppeared),
           .onboarding(.preparationResponse),
           .onboarding(.nextButtonTapped),
           .onboarding(.stepSelected(.switching)):
        guard
          state.onboarding.isLiveSetup,
          state.onboarding.step == .workspaces || state.onboarding.step == .switching,
          let workspace = OnboardingFeature.firstWorkspaceToActivate(
            in: state.onboarding.draft,
            runningApps: state.onboarding.runningApps,
            preferredWorkspaceID: state.activation.primaryActiveWorkspaceID,
          )
        else { return .none }
        let enteringPractice = state.onboarding.step == .switching
        if !state.onboarding.draft.hasSamePersistedContent(as: state.onboarding.baseline) {
          return commitLiveOnboardingDraft(
            target: workspace.id,
            setFocus: enteringPractice,
            state: &state,
          )
        }
        if enteringPractice {
          return .send(.onboarding(.liveWorkspaceSelected(workspace.id, setFocus: true)))
        }
        return .none

      case .onboarding(.liveWorkspaceSelected(let id, let setFocus)):
        guard
          canRunOnboardingCommands(state),
          let profile = state.config.activeProfile,
          let workspace = profile.workspaces[id: id],
          workspace.kind == .normal,
          !workspace.apps.isEmpty
        else { return .none }
        let targetDisplay = workspace.displayHint ?? commandInteractionDisplay(state: state)
        let additionalBundleIDs = Set(
          profile.workspaces
            .filter { candidate in
              candidate.kind == .scratchpad
                || candidate.displayHint == nil
                || targetDisplay.map { candidate.displayHint?.matches($0) == true } ?? true
            }
            .flatMap { $0.apps.map(\.bundleIdentifier) }
        )
        return .send(.activation(.activateAndGatherManagedDesktop(
          workspaceId: id,
          setFocus: setFocus,
          interactionDisplay: commandInteractionDisplay(state: state),
          additionalBundleIDs: additionalBundleIDs,
        )))

      case .onboarding(.liveLayoutSampleRequested(let request)):
        guard
          canPracticeOnboardingLayout(request.workspaceID, state: state),
          state.activation.tilingTrees[request.workspaceID] == request.tree,
          let workspace = state.config.activeProfile?.workspaces[id: request.workspaceID]
        else { return .none }
        let tiledApps = Set(workspace.apps.filter { $0.layout == .tiled }.map(\.bundleIdentifier))
        let keys = Set(request.tree.windows.filter { tiledApps.contains($0.bundleId) })
          .subtracting(state.activation.fullscreenZoomed[request.workspaceID] ?? [])
        return .run { [windowSnapshot] send in
          let nativeFrames = await windowSnapshot.onScreenWindowFramesOffMain(Array(keys))
          guard !Task.isCancelled else { return }
          let frames = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            nativeFrames[key.windowID].map { (key, $0) }
          })
          await send(.onboarding(.liveLayoutSampleResolved(.init(request: request, frames: frames))))
        }

      case .onboarding(.liveSplitTapped(let id)):
        guard
          canPracticeOnboardingLayout(id, state: state),
          let sample = state.onboarding.liveLayoutSample,
          sample.request.workspaceID == id,
          sample.request.tree == state.activation.tilingTrees[id],
          sample.frames.count >= 2
        else { return .none }
        return .send(.activation(.layoutEdited(workspaceId: id, op: .toggleOrientation(branchPath: []))))

      case .onboarding(.liveNextWindowTapped(let id)):
        guard
          canPracticeOnboardingLayout(id, state: state),
          let display = state.activation.activeWorkspacesByDisplay.first(where: { $0.value == id })?.key
        else { return .none }
        return .send(.activation(.cycleWindow(.next, interactionDisplay: display)))

      case .onboarding(.liveBorrowTapped(let id, let hostID)):
        guard
          canRunOnboardingCommands(state),
          let workspace = state.config.activeProfile?.workspaces[id: id],
          !workspace.apps.isEmpty,
          hostID != id,
          let display = state.activation.activeWorkspacesByDisplay.first(where: { $0.value == hostID })?.key
        else { return .none }
        return .send(.activation(.borrow(
          workspaceId: id,
          edge: workspace.borrowEdge ?? state.config.settings.switching.borrowDefaultEdge ?? .right,
          interactionDisplay: display,
        )))

      case .onboarding(.liveReturnTapped(let hostID)):
        guard
          canRunOnboardingCommands(state),
          let display = state.activation.activeWorkspacesByDisplay.first(where: { $0.value == hostID })?.key,
          state.activation.compositionsByDisplay[display]?.borrowed.isEmpty == false
        else { return .none }
        return .send(.activation(.dismissBorrow(display: display)))

      case .onboarding(.liveTrialReadRequested(let id)):
        return readOnboardingTrial(id, state: state)

      case .onboarding(.liveTrialLayoutExampleTapped):
        guard
          canRunOnboardingCommands(state),
          let trial = state.onboarding.liveTrial,
          trial.before == nil,
          let sample = trial.latest,
          let id = sample.workspace,
          id == state.activation.primaryActiveWorkspaceID,
          sample.layout == state.activation.tilingTrees[id],
          !state.activation.isActivating,
          state.activation.activeLayoutWriteGenerations.isEmpty,
          let example = state.onboarding.liveLayoutLesson?.preparation
        else { return .none }
        return .send(.activation(.layoutEdited(workspaceId: id, op: example)))

      case .onboarding(.liveTrialPrimaryTapped):
        return performOnboardingTrial(state: &state)

      case .onboarding(.liveTrialBorrowTapped(let workspace, let edge)):
        return borrowForOnboardingTrial(workspace, edge: edge, state: state)

      case .onboarding(.liveTrialProfileSelected(let profile)):
        guard
          canRunOnboardingCommands(state),
          let trial = state.onboarding.liveTrial,
          trial.exercise == .switchProfile,
          let before = trial.before,
          !trial.completed,
          profile != before.profile,
          state.config.profiles.contains(where: { $0.id == profile })
        else { return .none }
        state.onboarding.draft.activeProfileId = profile
        state.onboarding.baseline.activeProfileId = profile
        return .send(.activateProfile(profile, focus: nil, interactionDisplay: before.display))

      case .onboarding(.liveTrialRead(let id, let snapshot)):
        return autoPrepareOnboardingTrialLayout(id: id, snapshot: snapshot, state: &state)

      case .onboarding(.liveTrialOpened(let exercise)):
        var effects: [Effect<Action>] = [
          .send(.onboarding(.liveTrialConfigurationRefreshed(state.config)))
        ]
        if exercise != .returnBorrow {
          for (display, composition) in state.activation.compositionsByDisplay where !composition.borrowed.isEmpty {
            effects.append(.send(.activation(.dismissBorrow(display: display))))
          }
        }
        let keepsActiveBorrow = exercise == .returnBorrow
          && state.activation.compositionsByDisplay.values.contains { !$0.borrowed.isEmpty }
        if
          state.onboarding.isLiveSetup,
          state.onboarding.liveTrial != nil,
          !keepsActiveBorrow,
          let workspace = OnboardingFeature.preferredWorkspace(
            for: exercise,
            in: state.onboarding.draft,
            runningApps: state.onboarding.runningApps,
            preferredWorkspaceID: state.activation.primaryActiveWorkspaceID,
            tilingTrees: state.activation.tilingTrees,
          )
        {
          let alreadyActiveWithTiles = state.activation.primaryActiveWorkspaceID == workspace.id
            && !(state.activation.tilingTrees[workspace.id]?.windows.isEmpty ?? true)
          if !alreadyActiveWithTiles {
            effects.append(.send(.onboarding(.liveWorkspaceSelected(workspace.id, setFocus: true))))
          }
        }
        return .merge(effects)

      case .onboarding(.liveTrialClosed):
        return .send(.onboarding(.liveTrialConfigurationRefreshed(state.config)))

      case .onboarding(.delegate(.applyRequested(let baseline, let draft))):
        // Startup restores the active profile after the onboarding baseline
        // is captured. Session-only changes must not invalidate that draft.
        guard state.config.hasSamePersistedContent(as: baseline) else {
          return .send(.onboarding(.configurationConflictDetected(state.config)))
        }
        state.$config.withLock { $0 = draft }
        return .merge(
          .send(.hotKeys(.refreshBindings)),
          .send(.onboarding(.configurationApplied)),
          .run { [profileSessionStore] _ in
            await profileSessionStore.saveActiveProfileId(draft.activeProfileId)
          },
        )

      case .onboarding(.delegate(.gesturePreviewChanged(let enabled, let threshold))):
        return .run { [gestures] _ in
          await gestures.stop()
          if enabled {
            await gestures.start(threshold)
          }
        }

      case .onboarding(.delegate(.gesturePreviewEnded)):
        let settings = state.config.settings.gestures
        return .run { [gestures] _ in
          await gestures.stop()
          if settings.enabled {
            await gestures.start(settings.threshold)
          }
        }

      case .onboarding(.delegate(.borrowChordPreviewChanged(let armed))):
        return .run { [borrowChord] _ in
          await borrowChord.setArmed(armed)
        }

      case .onboarding(.delegate(.shortcutPreviewChanged(let draft))):
        guard !state.onboarding.isLiveSetup else { return .none }
        return .send(.hotKeys(.previewChanged(draft.hotKeyBindings)))

      case .onboarding(.delegate(.shortcutPreviewEnded)):
        return .send(.hotKeys(.previewChanged(nil)))

      case .onboarding(.delegate(.shortcutRecordingChanged(let recording))):
        return .run { [hotKeys] _ in
          await hotKeys.setRecording(recording)
        }

      case .cli(.delegate(.activateProfileRequested(let profileId, let complete))):
        guard state.config.profiles.contains(where: { $0.id == profileId }) else {
          return .run { _ in complete("The requested profile no longer exists") }
        }
        let request = WorkspaceActivationFeature.CLIActivationRequest(
          target: .profile(profileId),
          complete: complete,
        )
        guard state.config.activeProfile?.id != profileId else {
          if
            state.activation.isActivating
            || state.activation.activeActivationGeneration != nil
            || !state.activation.pendingDisplayRestores.isEmpty
          {
            return .send(.activation(.trackCLIActivation(
              request,
              joinCurrentActivation: true,
            )))
          }
          return .run { _ in complete(nil) }
        }
        return .concatenate(
          .send(.activation(.trackCLIActivation(
            request,
            joinCurrentActivation: false,
          ))),
          .send(.activateProfile(profileId, focus: nil)),
        )

      case .cli(.delegate(.activateWorkspaceRequested(let workspaceId, let complete))):
        // The CLI drives the same cross-profile activation pipeline as hotkeys.
        guard let owner = state.config.profileId(owning: workspaceId) else {
          return .run { _ in complete("The requested workspace no longer exists") }
        }
        if
          state.onboarding.liveTrial?.exercise == .commandLine,
          state.onboarding.liveTrial?.before != nil,
          owner == state.config.activeProfile?.id
        {
          state.onboarding.liveTrial?.observedInput = true
        }
        let request = WorkspaceActivationFeature.CLIActivationRequest(
          target: .workspace(workspaceId),
          complete: complete,
        )
        let interactionDisplay = commandInteractionDisplay(state: state)
        let activation: Effect<Action> =
          if owner != state.config.activeProfile?.id {
            .send(.activateProfile(
              owner,
              focus: workspaceId,
              interactionDisplay: interactionDisplay,
            ))
          } else {
            .send(.activation(.activateFromCLI(
              workspaceId: workspaceId,
              requestID: request.id,
              interactionDisplay: interactionDisplay,
            )))
          }
        return .concatenate(
          .send(.activation(.trackCLIActivation(
            request,
            joinCurrentActivation: false,
          ))),
          activation,
        )

      case .cli(.delegate(.dispatchDomainCommandRequested(let action, let complete))):
        if let error = actionAvailabilityError(action, config: state.config) {
          return .run { _ in complete(error) }
        }
        // The CLI shares the exact dispatcher used by gestures and hotkeys.
        // Its response is intentionally `accepted`: child reducers can still
        // decide that changed live window/focus state leaves nothing to do.
        return .concatenate(
          route(
            action,
            config: state.config,
            interactionDisplay: commandInteractionDisplay(state: state),
          ),
          .run { _ in complete(nil) },
        )

      case .cli(.delegate(.configurationChanged)):
        return .send(.hotKeys(.refreshBindings))

      case .cli(.startCompleted):
        state.didCompleteCLIStart = true
        return publishStartupHooksIfReady(state: &state)

      case .workspaceList(.addWorkspaceFormSubmitted),
           .workspaceList(.alert(.presented(.confirmDeletion))),
           .workspaceList(.detail(.activateShortcutChanged)),
           .workspaceList(.detail(.assignAppShortcutChanged)),
           .workspaceList(.detail(.keyEquivalentChanged)),
           .workspaceList(.detail(.borrowShortcutChanged)):
        return .send(.hotKeys(.refreshBindings))

      // Profile management (sidebar toolbar) routes its side-effecting ops here.
      case .workspaceList(.delegate(.activateProfile(let id))):
        return .send(.activateProfile(id, focus: nil))

      case .workspaceList(.delegate(.activateProfileAfterDeletion(
        let id,
        previousProfile: let previousProfile,
      ))):
        return .send(.activateProfileAfterDeletion(id, previousProfile: previousProfile))

      case .workspaceList(.delegate(.profilesChanged)):
        return .send(.hotKeys(.refreshBindings))

      case .activation(.displaysReconfigured(let displays)):
        // Reuse the topology event that drives live workspace placement.
        state.workspaceList.detail?.availableDisplays = displays
        return .none

      case .activation(.delegate(.profileSwitchRequested(
        let id,
        let focus,
        let interactionDisplay,
      ))):
        return .send(.activateProfile(
          id,
          focus: focus,
          interactionDisplay: interactionDisplay,
        ))

      // A display rule auto-switched the profile: activation already retiled;
      // run the remaining switch side effects (rebind hotkeys, persist, HUD).
      case .activation(.delegate(.profileAutoActivated(let previousID, let id))):
        guard let current = state.config.profiles.first(where: { $0.id == id }) else { return .none }
        let previous = previousID.flatMap { previousID in
          state.config.profiles.first(where: { $0.id == previousID })
        }
        // The per-display HUD is shown from the activation reconfigure path
        // (it has the plan); here we just persist + rebind.
        var effects: [Effect<Action>] = [
          .send(.hotKeys(.refreshBindings)),
          .run { [profileSessionStore] _ in await profileSessionStore.saveActiveProfileId(id) },
        ]
        if state.config.hasEnabledHook(for: .profileChanged) {
          effects.append(.send(.hooks(.emit(HookInvocation(
            event: .profileChanged,
            occurredAt: now,
            profile: .init(current),
            previousProfile: previous.map(HookInvocation.ProfileSnapshot.init),
          )))))
        }
        return .merge(effects)

      case .startupProfileRestored:
        state.didRestoreStartupProfile = true
        return publishStartupHooksIfReady(state: &state)

      case .activation(.delegate(.startupProfileResolved(let id))):
        guard state.config.profiles.contains(where: { $0.id == id }) else { return .none }
        return .run { [profileSessionStore] _ in
          await profileSessionStore.saveActiveProfileId(id)
        }

      case .activation(.activationCompleted(let workspaceId, let display, let generation, _)):
        let trialHook = state.onboarding.liveTrial.flatMap { trial in
          trial.exercise == .hook && trial.pending && trial.before?.workspace != workspaceId ? trial : nil
        }
        let hasConfiguredHook = state.config.hasEnabledHook(for: .workspaceActivated)
        guard
          state.activation.activeActivationGeneration == generation,
          hasConfiguredHook || trialHook != nil,
          let profileID = state.config.profileId(owning: workspaceId),
          let profile = state.config.profiles.first(where: { $0.id == profileID }),
          let workspace = profile.workspaces[id: workspaceId]
        else { return .none }
        let invocation = HookInvocation(
          event: .workspaceActivated,
          occurredAt: now,
          profile: .init(profile),
          workspace: .init(workspace),
          display: display.map(HookInvocation.DisplaySnapshot.init),
        )
        let configured: Effect<Action> = hasConfiguredHook
          ? .send(.hooks(.emit(invocation)))
          : .none
        guard let trial = trialHook else { return configured }
        state.onboarding.liveTrial?.pending = false
        return .merge(configured, .run { [hookRunner] send in
          let check = HookDefinition(
            id: "onboarding-\(trial.id.uuidString)",
            event: .workspaceActivated,
            command: OnboardingPracticeHook.command,
          )
          let succeeded = await hookRunner.run(check, invocation) == .success(stdout: OnboardingPracticeHook.stdout, stderr: "")
          await send(.onboarding(.liveTrialHookFinished(trial.id, succeeded)))
        })

      case .workspaceList(.detail(.stackGroupsApplied(let bundleIds))):
        guard let id = state.workspaceList.detail?.workspaceId else { return .none }
        return .send(.activation(.windowGroupingChanged(bundleIds: bundleIds, workspaceId: id)))

      case .workspaceList(.shared(.stackGroupsApplied(let bundleIds))):
        return .send(.activation(.windowGroupingChanged(bundleIds: bundleIds, workspaceId: nil)))

      case .workspaceList(.detail(.layoutApplied)),
           .workspaceList(.detail(.alert(.presented(.confirmAppRemoval)))):
        // Re-tile now if the edited workspace is the active one, so the window
        // drops out of (or back into) the layout immediately.
        guard
          let wsId = state.workspaceList.detail?.workspaceId,
          state.activation.activeWorkspacesByDisplay.values.contains(wsId)
        else { return .none }
        return .send(.activation(.activate(workspaceId: wsId, setFocus: false)))

      case .workspaceList(.detail(.delegate(.importApplied(let workspaceId)))):
        // Only a successfully committed import delegates here. A rejected
        // conflict/stale review must not rebind or re-tile unchanged state.
        var effects: [Effect<Action>] = [.send(.hotKeys(.refreshBindings))]
        if state.activation.activeWorkspacesByDisplay.values.contains(workspaceId) {
          effects.append(.send(.activation(.activate(workspaceId: workspaceId, setFocus: false))))
        }
        return .merge(effects)

      case .workspaceList(.shared(.appPickerAppSelected)),
           .workspaceList(.shared(.alert(.presented(.confirmAppRemoval)))),
           .workspaceList(.shared(.layoutApplied)):
        // Shared apps are part of every workspace — re-tile the active one
        // so the change (tiled / float / ignore / removed) lands immediately.
        guard let wsId = state.activation.primaryActiveWorkspaceID else { return .none }
        return .send(.activation(.activate(workspaceId: wsId, setFocus: false)))

      // Layout-preview edits to the *active* workspace: the layout reducer can't
      // reach the activation sibling, so it delegates and we forward here.
      case .workspaceList(.detail(.layout(.delegate(.activeLayoutEdited(let workspaceId, let op))))):
        return .send(.activation(.layoutEdited(workspaceId: workspaceId, op: op)))

      case .workspaceList(.detail(.layout(.delegate(.activeFullscreenToggled(let windowKey))))):
        return .send(.activation(.bspOpResolved(windowKey: windowKey, op: .toggleZoomFullscreen)))

      case .workspaceList(.detail(.layout(.delegate(.residentLayoutInvalidated(let workspaceId))))):
        return .send(.activation(.invalidateResidentLayout(workspaceId: workspaceId)))

      // "Configure" on a non-tiled chip: send the user to where the app is
      // set up — the Shared Apps sidebar section, or this workspace's Apps
      // section (already the selected detail).
      case .workspaceList(.detail(.layout(.delegate(.revealAppSettings(let bundleId, let isShared))))):
        return isShared
          ? .send(.workspaceList(.topSelected(.shared)))
          : .send(.workspaceList(.detail(.scrollToApp(bundleId: bundleId))))

      // The detail Activate button. Activation only runs on the active profile,
      // so if the viewed workspace belongs to another profile, switch to that
      // profile first, then activate the specific workspace with focus.
      case .workspaceList(.detail(.activateTapped)):
        guard let wsId = state.workspaceList.detail?.workspaceId else { return .none }
        let interactionDisplay = commandInteractionDisplay(state: state)
        let owning = state.config.profileId(owning: wsId)
        let activeId = state.config.activeProfileId ?? state.config.profiles.first?.id
        if let owning, owning != activeId {
          // Switch to the workspace's profile; the reactivate plan ends on this
          // workspace so it lands active + focused (no race with the retile).
          return .send(.activateProfile(
            owning,
            focus: wsId,
            interactionDisplay: interactionDisplay,
          ))
        }
        return .send(.activation(.activate(
          workspaceId: wsId,
          setFocus: true,
          interactionDisplay: interactionDisplay,
        )))

      // A workspace's derived shortcut deep-links to the modifier scheme it
      // reads from: jump to the Settings tab and route it to Workspace Keys.
      case .workspaceList(.detail(.openWorkspaceKeysTapped)):
        state.selectedTab = .settings
        return .send(.settings(.sectionRequested(.workspaceKeys)))

      case .tabSelected(let tab):
        state.selectedTab = tab
        return .none

      case .editorWindowOpenChanged(let open):
        guard state.isEditorOpen != open else { return .none }
        state.isEditorOpen = open
        guard !open, state.workspaceList.detail != nil else { return .none }
        return .send(.workspaceList(.detail(.layout(.editorClosed))))

      default:
        return .none
      }
    }
    // Seed a new selection immediately. Once the window closes the retained
    // editor stops following live writes, then takes one snapshot on reopen.
    Reduce { state, action in
      switch action {
      case .workspaceList(.sidebarSelected):
        break
      case .activation,
           .workspaceList,
           .tabSelected,
           .editorWindowOpenChanged:
        guard state.isEditorOpen, state.selectedTab == .workspaces else { return .none }
      default:
        return .none
      }
      guard let current = state.workspaceList.detail?.layout else { return .none }
      let id = current.workspaceId
      let active = state.activation.activeWorkspacesByDisplay.values.contains(id)
      let borrowed = !active && state.activation.displayShowing(id) != nil
      let tree = state.activation.tilingTrees[id]
      let zoom = state.activation.fullscreenZoomed[id] ?? []
      let bindings = state.activation.layoutRestorationBindings[id] ?? [:]
      if current.isActive != active {
        state.workspaceList.detail?.layout.isActive = active
      }
      if current.isBorrowed != borrowed {
        state.workspaceList.detail?.layout.isBorrowed = borrowed
      }
      if current.liveTree != tree {
        state.workspaceList.detail?.layout.liveTree = tree
      }
      if current.liveZoomed != zoom {
        state.workspaceList.detail?.layout.liveZoomed = zoom
      }
      if current.liveRestorationBindings != bindings {
        state.workspaceList.detail?.layout.liveRestorationBindings = bindings
      }

      return .none
    }
  }

  // MARK: Internal

  @Dependency(\.appCommands) var appCommands
  @Dependency(\.runningApps) var runningApps
  @Dependency(\.focusFollowsMouse) var focusFollowsMouse
  @Dependency(\.displays) var displays
  @Dependency(\.overlayAwareness) var overlayAwareness
  @Dependency(\.windowSnapshot) var windowSnapshot
  @Dependency(\.floatingOverlay) var floatingOverlay
  @Dependency(\.borrowChord) var borrowChord
  @Dependency(\.gestures) var gestures
  @Dependency(\.updater) var updater
  @Dependency(\.loginItem) var loginItem
  @Dependency(\.whatsNew) var whatsNew
  @Dependency(\.debugLog) var debugLog
  @Dependency(\.errorReporter) var errorReporter
  @Dependency(\.workspaceHUD) var workspaceHUD
  @Dependency(\.mouse) var mouse
  @Dependency(\.hookRunner) var hookRunner
  @Dependency(\.hotKeys) var hotKeys
  @Dependency(\.profileSessionStore) var profileSessionStore
  @Dependency(\.date.now) var now

  // MARK: Private

  /// Identifies the app-lifetime subscription bundle so a duplicate
  /// `.task` (defensive; see `didStartUp`) replaces rather than doubles it.
  private enum CancelID { case startupSubscriptions }

  /// The app-wide settings stream observes edits and external file updates.
  /// Read on the writer's actor to avoid replaying an obsolete channel.
  private func configureUpdater(state: State) -> Effect<Action> {
    .run { @MainActor [updater, config = state.$config] _ in
      updater.configure(UpdatePreferences(config.wrappedValue.settings.general))
    }
  }

  private func isTrialWorkspaceInput(_ action: HotKeyAction) -> Bool {
    switch action {
    case .activateWorkspace,
         .switchToNextWorkspace,
         .switchToPreviousWorkspace,
         .switchToRecentWorkspace:
      true
    default:
      false
    }
  }

  private func isTrialShortcut(_ action: HotKeyAction, exercise: OnboardingLiveExercise) -> Bool {
    switch (exercise, action) {
    case (.stackGroups, .cycleNextWindow),
         (.stackGroups, .cyclePreviousWindow),
         (.swap, .swapLeft),
         (.swap, .swapRight),
         (.swap, .swapUp),
         (.swap, .swapDown),
         (.resize, .resizeGrow),
         (.resize, .resizeShrink),
         (.balance, .balance),
         (.resetLayout, .resetLayout),
         (.zoom, .toggleFullscreen),
         (.unzoom, .toggleFullscreen),
         (.mouseFollowsFocus, .cycleNextWindow),
         (.mouseFollowsFocus, .cyclePreviousWindow),
         (.mouseFollowsFocus, .focusLeft),
         (.mouseFollowsFocus, .focusRight),
         (.mouseFollowsFocus, .focusUp),
         (.mouseFollowsFocus, .focusDown),
         (.focusDisplay, .focusNextDisplay),
         (.focusDisplay, .focusPreviousDisplay):
      true
    case (.shortcut, _),
         (.feedback, _),
         (.hook, _):
      isTrialWorkspaceInput(action)
    default:
      false
    }
  }

  private func readOnboardingTrial(_ id: UUID, state: State) -> Effect<Action> {
    guard
      state.onboarding.isLiveSetup,
      state.onboarding.liveTrial?.id == id,
      state.onboarding.liveTrial?.completed != true,
      !state.activation.isActivating,
      state.activation.activeLayoutWriteGenerations.isEmpty,
      state.activation.borrowHydrationsByDisplay.isEmpty
    else { return .none }

    let workspace = state.activation.primaryActiveWorkspaceID
    let layout = workspace.flatMap { state.activation.tilingTrees[$0] }
    let display = workspace.flatMap { state.activation.displayShowing($0) }
    let borrowed = display.flatMap { state.activation.compositionsByDisplay[$0]?.borrowed.first?.workspace }
    let borrowedKeys = borrowed.flatMap { state.activation.tilingTrees[$0]?.windows } ?? []
    let members = state.config.activeProfile?.validateWorkspaceChains().validChains
      .first { chain in workspace.map(chain.workspaceIDs.contains) == true }?.workspaceIDs ?? []
    let shared = Set(state.config.sharedApps.map(\.bundleIdentifier))
    let assigned = Set(workspace.flatMap { state.config.workspace(id: $0)?.apps.map(\.bundleIdentifier) } ?? [])
    let displayTiles = state.activation.activeWorkspacesByDisplay.mapValues {
      state.activation.tilingTrees[$0]?.windows.map(\.windowID) ?? []
    }
    let snapshot = OnboardingExerciseSnapshot(
      workspace: workspace,
      profile: state.config.activeProfile?.id,
      display: state.activation.focusedDisplay ?? display,
      displays: state.activation.connectedDisplays.sorted { ($0.uuid ?? $0.name) < ($1.uuid ?? $1.name) },
      activeWorkspaces: state.activation.activeWorkspacesByDisplay,
      layout: layout,
      layoutWorkArea: workspace.map { WorkspaceActivationFeature().tilingContext(for: $0, state: state.activation).rect },
      zoomed: workspace.flatMap { state.activation.fullscreenZoomed[$0] } ?? [],
      windows: [:],
      activeTileIDs: Set(displayTiles.values.joined()),
      focused: state.activation.lastObservedFocusedWindow,
      pointer: .zero,
      pointerDrivenFocusRevision: state.activation.pointerDrivenFocusRevision,
      borrowed: borrowed,
      borrowedWindows: [],
      sharedWindows: [],
      mirroredWindows: [],
      visibleWorkspaceWindows: [],
      chainMembers: Set(members),
    )
    return .run { [windowSnapshot, mouse, runningApps, displays] send in
      // An unavailable census must not look like every window vanished.
      guard let windows = await windowSnapshot.onScreenWindowsInStackingOrder() else { return }
      guard !Task.isCancelled else { return }
      let surfaces = Dictionary(windows.map { ($0.id, $0.surface) }, uniquingKeysWith: { first, _ in first })
      let (pointer, workAreas) = await MainActor.run {
        var workAreas = [DisplayName: CGRect]()
        for display in snapshot.displays where displays.connected(display) != nil {
          workAreas[display] = displays.workArea(display)
        }
        return (mouse.axLocation(), workAreas)
      }
      let owners = await runningApps.windowOwners(Set(surfaces.values.map(\.ownerPID)))
      guard !Task.isCancelled else { return }
      let appIDs = owners.compactMapValues(\.bundleID)
      let appNames = owners.compactMapValues(\.name)
      var result = snapshot
      result.pointer = pointer
      result.windows = surfaces.mapValues(\.frame)
      let mirrors = MirrorWindowRegistry.shared.allTargets()
      var seen = Set<CGWindowID>()
      result.windowStack = windows.compactMap { window in
        guard window.alpha > 0 else { return nil }
        let id = mirrors[window.id]?.windowID ?? window.id
        return seen.insert(id).inserted ? id : nil
      }
      result.windowNames = surfaces.compactMapValues { appNames[$0.ownerPID] }
      result.windowAppIDs = surfaces.compactMapValues { appIDs[$0.ownerPID] }
      result.displayWorkAreas = workAreas
      result.displaysWithVisibleTiles = Set(displayTiles.compactMap { display, ids in
        guard let area = workAreas[display], ids.contains(where: { id in
          surfaces[id].map { area.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) } == true
        }) else { return nil }
        return display
      })
      result.borrowedWindows = Set(borrowedKeys.compactMap { key in
        surfaces[key.windowID]?.ownerPID == key.pid ? key.windowID : nil
      })
      result.sharedWindows = Set(surfaces.compactMap { id, surface in
        guard surface.layer == 0, let bundle = appIDs[surface.ownerPID], shared.contains(bundle) else { return nil }
        return id
      })
      result.visibleWorkspaceWindows = Set(surfaces.compactMap { id, surface in
        guard surface.layer == 0, let bundle = appIDs[surface.ownerPID], assigned.contains(bundle) else { return nil }
        return id
      })
      result.mirroredWindows = Set(mirrors.compactMap { id, target in
        surfaces[id] != nil ? target.windowID : nil
      })
      var stacked = Set<WindowKey>()
      layout?.collectAutomaticallyStackedWindows(into: &stacked)
      result.stackedWindows = Set(stacked.compactMap { key in
        surfaces[key.windowID]?.ownerPID == key.pid ? key.windowID : nil
      })
      await send(.onboarding(.liveTrialRead(id, result)))
    }
  }

  private func performOnboardingTrial(state: inout State) -> Effect<Action> {
    guard
      canRunOnboardingCommands(state),
      let trial = state.onboarding.liveTrial,
      let before = trial.before,
      !trial.completed,
      !state.activation.isActivating,
      state.activation.activeLayoutWriteGenerations.isEmpty
    else { return .none }

    let display = before.display
    let workspace = state.activation.primaryActiveWorkspaceID
    if trial.exercise == .balance || trial.exercise == .resetLayout {
      // The practice panel can own focus. Route the real command (including
      // its HUD) to the exact workspace and tree the user agreed to edit.
      guard
        let id = before.workspace,
        workspace == id,
        let tree = state.activation.tilingTrees[id],
        tree == before.layout,
        let key = before.focused.flatMap({ tree.windows.contains($0) ? $0 : nil }) ?? tree.windows.first,
        state.activation.workspaceOwning(key) == id
      else { return .none }
      state.onboarding.liveTrial?.observedInput = true
      let operation: WorkspaceActivationFeature.BSPOp = trial.exercise == .balance ? .balance : .resetLayout
      return .send(.activation(.bspOpResolved(windowKey: key, op: operation)))
    }
    if
      let id = before.workspace,
      workspace == id,
      let tree = state.activation.tilingTrees[id],
      let operation = trial.exercise.layoutEdit(in: tree)
    {
      state.onboarding.liveTrial?.observedInput = true
      return .send(.activation(.layoutEdited(workspaceId: id, op: operation)))
    }

    switch trial.exercise {
    case .stackGroups:
      guard before.stackedWindows.count >= 2, workspace == before.workspace else { return .none }
      state.onboarding.liveTrial?.observedInput = true
      return .send(.activation(.cycleWindow(.next, interactionDisplay: display)))

    case .zoom,
         .unzoom:
      guard
        let target = trial.exercise == .unzoom ? (before.zoomed.first ?? before.focused) : before.focused,
        let workspace,
        workspace == before.workspace,
        state.activation.workspaceOwning(target) == workspace,
        state.activation.tilingTrees[workspace]?.windows.contains(target) == true
      else { return .none }
      state.onboarding.liveTrial?.observedInput = true
      // The HUD has its own panel. Keep the native window selected while
      // arming the trial instead of resolving focus again after the click.
      return .send(.activation(.bspOpResolved(windowKey: target, op: .toggleZoomFullscreen)))

    case .mouseFollowsFocus:
      guard state.config.settings.focus.mouseFollowsFocus, workspace == before.workspace else { return .none }
      state.onboarding.liveTrial?.pending = true
      return .send(.activation(.cycleWindow(.next, interactionDisplay: display)))

    case .returnBorrow:
      guard let display, state.activation.compositionsByDisplay[display] != nil else { return .none }
      return .send(.activation(.dismissBorrow(display: display)))

    case .focusDisplay:
      guard state.activation.connectedDisplays.count > 1 else { return .none }
      return .send(.activation(.focusAdjacentDisplay(direction: 1, interactionDisplay: display)))

    case .sharedApps,
         .hook,
         .feedback:
      if trial.exercise == .hook || trial.exercise == .feedback {
        state.onboarding.liveTrial?.pending = true
        state.onboarding.liveTrial?.hookFailed = false
      }
      return route(.switchToNextWorkspace, config: state.config, interactionDisplay: display)

    default:
      return .none
    }
  }

  private func borrowForOnboardingTrial(_ workspace: Workspace.ID, edge: BorrowEdge, state: State) -> Effect<Action> {
    guard
      canRunOnboardingCommands(state),
      let trial = state.onboarding.liveTrial,
      !trial.completed,
      trial.exercise == .borrow || trial.exercise == .scratchpad,
      let before = trial.before,
      let display = before.display,
      let host = before.workspace,
      state.activation.activeWorkspace(on: display) == host,
      state.activation.compositionsByDisplay[display]?.borrowed.isEmpty != false,
      let target = state.config.activeProfile?.workspaces[id: workspace],
      target.id != host,
      target.kind == (trial.exercise == .scratchpad ? .scratchpad : .normal),
      target.apps.contains(where: { $0.layout == .tiled }),
      state.activation.displayShowing(target.id) == nil
    else { return .none }
    return .send(.activation(.borrow(workspaceId: target.id, edge: edge, interactionDisplay: display)))
  }

  private func canRunOnboardingCommands(_ state: State) -> Bool {
    state.onboarding.canRunLiveCommands
      && state.config.hasSamePersistedContent(as: state.onboarding.baseline)
      && (state.onboarding.liveTrial != nil || state.config.activeProfile?.id == state.onboarding.draft.activeProfile?.id)
  }

  private func practiceSplitEffect(_ action: HotKeyAction, state: State) -> Effect<Action>? {
    guard
      action == .toggleOrientation,
      state.onboarding.step == .switching,
      let sample = state.onboarding.liveLayoutSample,
      state.onboarding.isPresented,
      state.onboarding.isLiveSetup
    else { return nil }
    return .send(.onboarding(.liveSplitTapped(sample.request.workspaceID)))
  }

  private func practiceDisplay(for action: HotKeyAction, state: State) -> DisplayName? {
    guard
      state.onboarding.isPresented,
      state.onboarding.isLiveSetup,
      state.onboarding.step == .switching,
      let workspaceID = state.activation.primaryActiveWorkspaceID
    else { return nil }
    switch action {
    case .cycleNextWindow,
         .cyclePreviousWindow,
         .borrowWorkspace,
         .dismissBorrow:
      return state.activation.activeWorkspacesByDisplay.first { $0.value == workspaceID }?.key
    default:
      return nil
    }
  }

  private func canPracticeOnboardingLayout(_ id: Workspace.ID, state: State) -> Bool {
    canRunOnboardingCommands(state)
      && state.onboarding.step == .switching
      && state.activation.primaryActiveWorkspaceID == id
      && state.activation.layoutWorkspaceIDs.contains(id)
      && state.activation.activeLayoutWriteGenerations.isEmpty
      && !state.activation.isActivating
  }

  private func commitLiveOnboardingEdit(_ action: Action, state: inout State) -> Effect<Action> {
    guard case .onboarding(let onboardingAction) = action else { return .none }
    let isDisappearing =
      if case .viewDisappeared = onboardingAction {
        true
      } else {
        false
      }
    guard
      state.onboarding.isPresented || isDisappearing,
      state.onboarding.isLiveSetup,
      state.onboarding.canApply
    else { return .none }

    let draft = state.onboarding.draft
    let target: Workspace.ID?
    switch onboardingAction {
    case .preparationResponse,
         .liveTrialConfigurationRefreshed,
         .alert(.presented(.confirmReload)):
      return .none

    case .liveTrialWindowRuleApplied:
      target = state.onboarding.liveTrial?.before?.workspace

    case .liveTrialStackGroupApplied,
         .liveTrialStackGroupReverted:
      target = nil

    case .appDestinationChanged(_, .workspace(let id), _),
         .chosenAppResponse(_, workspaceID: .some(let id)),
         .liveTrialWorkspacePlaced(let id, _):
      target = id

    case .appDestinationChanged,
         .demoLayoutModeChanged,
         .alert(.presented(.confirmDeleteWorkspace)):
      target = state.activation.primaryActiveWorkspaceID.flatMap { draft.workspace(id: $0) == nil
        ? OnboardingFeature.firstWorkspaceToActivate(in: draft)?.id
        : $0
      }

    case .alert(.presented(.confirmRecommendation)):
      target = OnboardingFeature.firstWorkspaceToActivate(in: draft)?.id

    default:
      target = nil
    }

    return commitLiveOnboardingDraft(
      target: target,
      allowWhenDismissing: isDisappearing,
      state: &state,
    )
  }

  private func commitLiveOnboardingDraft(
    target: Workspace.ID?,
    setFocus: Bool = false,
    allowWhenDismissing: Bool = false,
    state: inout State,
  ) -> Effect<Action> {
    guard
      state.onboarding.isPresented || allowWhenDismissing,
      state.onboarding.isLiveSetup,
      state.onboarding.canApply
    else {
      return .none
    }
    let draft = state.onboarding.draft
    let previousConfig = state.config
    var committed = false
    let baseline = state.onboarding.baseline
    state.$config.withLock { configuration in
      guard configuration.hasSamePersistedContent(as: baseline) else { return }
      configuration = draft
      committed = true
    }
    guard committed else {
      return .send(.onboarding(.configurationConflictDetected(state.config)))
    }

    state.onboarding.baseline = draft
    var effects: [Effect<Action>] = [
      .send(.onboarding(.liveConfigurationCommitted)),
      .send(.hotKeys(.refreshBindings)),
    ]
    if
      previousConfig.settings.gestures.enabled != draft.settings.gestures.enabled
      || previousConfig.settings.gestures.threshold != draft.settings.gestures.threshold
    {
      let nextGestures = draft.settings.gestures
      effects.append(.run { [gestures] _ in
        await gestures.stop()
        if nextGestures.enabled {
          await gestures.start(nextGestures.threshold)
        }
      })
    }
    if
      let previousProfileID = previousConfig.activeProfile?.id,
      let nextProfileID = draft.activeProfile?.id,
      previousProfileID != nextProfileID
    {
      effects.append(.send(.activateProfile(
        nextProfileID,
        focus: nil,
        interactionDisplay: commandInteractionDisplay(state: state),
      )))
    }
    for newWorkspace in draft.activeProfile?.workspaces ?? [] {
      guard
        let oldWorkspace = previousConfig.workspace(id: newWorkspace.id),
        oldWorkspace.stackGroups != newWorkspace.stackGroups
      else { continue }
      let bundleIDs = Set(newWorkspace.apps.map(\.bundleIdentifier))
      if !bundleIDs.isEmpty {
        effects.append(.send(.activation(.windowGroupingChanged(
          bundleIds: bundleIDs,
          workspaceId: newWorkspace.id,
        ))))
      }
    }
    if
      target == nil,
      let activeWorkspaceID = state.activation.primaryActiveWorkspaceID,
      let oldWorkspace = previousConfig.workspace(id: activeWorkspaceID),
      let newWorkspace = draft.workspace(id: activeWorkspaceID),
      Dictionary(oldWorkspace.apps.map { ($0.bundleIdentifier, $0.layout) }, uniquingKeysWith: { _, new in new })
      != Dictionary(newWorkspace.apps.map { ($0.bundleIdentifier, $0.layout) }, uniquingKeysWith: { _, new in new })
    {
      effects.append(.send(.onboarding(.liveWorkspaceSelected(activeWorkspaceID, setFocus: false))))
    }
    if
      let target,
      let workspace = draft.activeProfile?.workspaces[id: target],
      workspace.kind == .normal,
      !workspace.apps.isEmpty,
      state.onboarding.step == .workspaces || state.onboarding.step == .switching || state.onboarding.liveTrial != nil
    {
      effects.append(.send(.onboarding(.liveWorkspaceSelected(target, setFocus: setFocus))))
    }
    return .merge(effects)
  }

  private func autoPrepareOnboardingTrialLayout(
    id: UUID,
    snapshot: OnboardingExerciseSnapshot,
    state: inout State,
  ) -> Effect<Action> {
    guard
      canRunOnboardingCommands(state),
      let trial = state.onboarding.liveTrial,
      trial.id == id,
      trial.before == nil,
      !trial.completed,
      !trial.didAutoPrepareLayout,
      !state.activation.isActivating,
      state.activation.activeLayoutWriteGenerations.isEmpty,
      state.activation.borrowHydrationsByDisplay.isEmpty
    else { return .none }

    let needsUnzoomedSplit =
      switch trial.exercise {
      case .stackGroups,
           .swap,
           .resize,
           .drag,
           .zoom,
           .balance,
           .resetLayout,
           .mouseFollowsFocus,
           .focusFollowsMouse,
           .alwaysOnTop,
           .keepPosition:
        true
      default:
        false
      }

    if
      trial.exercise != .returnBorrow,
      snapshot.borrowed != nil,
      let display = snapshot.display
    {
      // Dismiss any leftover borrow (e.g. after Scratchpad) before preparing
      // the next exercise so the full display work area is restored.
      return .send(.activation(.dismissBorrow(display: display)))
    }

    if
      needsUnzoomedSplit,
      let workspaceID = snapshot.workspace,
      let zoomedWindow = snapshot.zoomed.first,
      state.activation.workspaceOwning(zoomedWindow) == workspaceID
    {
      // Wait for the unzoomed layout before evaluating this exercise.
      return .send(.activation(.bspOpResolved(windowKey: zoomedWindow, op: .toggleZoomFullscreen)))
    }

    switch trial.exercise {
    case .unzoom:
      if snapshot.zoomed.isEmpty {
        guard
          let workspaceID = snapshot.workspace,
          let tree = snapshot.layout,
          let target = snapshot.focused.flatMap({ tree.windows.contains($0) ? $0 : nil }) ?? tree.windows.first,
          state.activation.workspaceOwning(target) == workspaceID
        else { return .none }
        let attempts = (state.onboarding.liveTrial?.autoPrepareAttempts ?? 0) + 1
        state.onboarding.liveTrial?.autoPrepareAttempts = attempts
        if attempts >= 3 {
          state.onboarding.liveTrial?.didAutoPrepareLayout = true
        }
        return .send(.activation(.bspOpResolved(windowKey: target, op: .toggleZoomFullscreen)))
      }
      state.onboarding.liveTrial?.didAutoPrepareLayout = true
      return .none

    case .borrow,
         .scratchpad:
      if snapshot.borrowed != nil, let display = snapshot.display {
        state.onboarding.liveTrial?.didAutoPrepareLayout = true
        return .send(.activation(.dismissBorrow(display: display)))
      }
      state.onboarding.liveTrial?.didAutoPrepareLayout = true
      return .none

    case .zoom,
         .alwaysOnTop,
         .keepPosition:
      state.onboarding.liveTrial?.didAutoPrepareLayout = true
      guard let workspaceID = snapshot.workspace, let tree = snapshot.layout, !tree.windows.isEmpty else {
        return .none
      }
      let assignedBundles = Set(
        state.config.workspace(id: workspaceID)?.apps.map(\.bundleIdentifier) ?? []
      )
      let validFocus: Bool =
        if let focused = snapshot.focused, snapshot.tiledFrames[focused.windowID] != nil {
          trial.exercise == .zoom || assignedBundles.contains(focused.bundleId)
        } else {
          false
        }
      if !validFocus {
        return .send(.activation(.cycleWindow(.next, interactionDisplay: snapshot.display)))
      }
      return .none

    case .focusDisplay:
      state.onboarding.liveTrial?.didAutoPrepareLayout = true
      guard snapshot.displays.count >= 2, snapshot.activeWorkspaces.count < 2 else { return .none }
      let unoccupiedDisplay = snapshot.displays.first { display in
        !snapshot.activeWorkspaces.keys.contains { $0.matches(display) }
      }
      let availableWorkspace = state.onboarding.normalWorkspaces.first { workspace in
        !workspace.apps.isEmpty && !snapshot.activeWorkspaces.values.contains(workspace.id)
      }
      if let unoccupiedDisplay, let availableWorkspace {
        return .send(.onboarding(.liveTrialWorkspacePlaced(availableWorkspace.id, unoccupiedDisplay)))
      }
      return .none

    default:
      state.onboarding.liveTrial?.didAutoPrepareLayout = true
      return .none
    }
  }

  /// Publishes startup work only after profile restoration and the CLI
  /// listener's terminal result. Launch precedes the initial `profileChanged`
  /// publication and workspace activation. The CLI is available to the launch
  /// hook only when that terminal result was successful.
  private func publishStartupHooksIfReady(state: inout State) -> Effect<Action> {
    guard
      state.didRestoreStartupProfile,
      state.didCompleteCLIStart,
      !state.didPublishTatamiLaunched
    else { return .none }
    state.didPublishTatamiLaunched = true

    // `AppConfig` always seeds at least one profile. Treat an empty profile
    // list as a broken startup invariant and surface it instead of silently
    // dropping the launch lifecycle event.
    guard let profile = state.config.activeProfile else {
      errorReporter.report(
        "StartupHooks",
        String(localized: "Hook configuration is invalid"),
        "Tatami launch context has no active profile after startup restoration",
      )
      return .none
    }

    let launchEffect: Effect<Action> =
      if state.config.hasEnabledHook(for: .tatamiLaunched) {
        .send(.hooks(.emit(HookInvocation(
          event: .tatamiLaunched,
          occurredAt: now,
          profile: .init(profile),
        ))))
      } else {
        .none
      }
    let profileChangedEffect: Effect<Action> =
      if state.config.hasEnabledHook(for: .profileChanged) {
        .send(.hooks(.emit(HookInvocation(
          event: .profileChanged,
          occurredAt: now,
          profile: .init(profile),
        ))))
      } else {
        .none
      }
    return .concatenate(
      launchEffect,
      profileChangedEffect,
      .send(.activation(.activateInitial)),
    )
  }

  private func activateProfileEffect(
    _ id: Profile.ID,
    focus: Workspace.ID?,
    interactionDisplay: DisplayName?,
    previousProfile: Profile?,
    state: inout State,
  ) -> Effect<Action> {
    guard state.config.profiles.contains(where: { $0.id == id }) else {
      guard
        let request = state.activation.pendingCLIActivation,
        request.target == .profile(id)
      else { return .none }
      return .send(.activation(.failCLIActivation(
        requestID: request.id,
        error: "The requested profile no longer exists",
      )))
    }
    guard state.config.activeProfileId != id else {
      // Already the active profile. Just focus the requested workspace, if any.
      if let focus {
        return .send(.activation(.activate(
          workspaceId: focus,
          setFocus: true,
          interactionDisplay: interactionDisplay,
        )))
      }
      return .none
    }
    let outgoingProfile = previousProfile ?? state.config.activeProfile
    state.$config.withLock { $0.activeProfileId = id }
    let currentProfile = state.config.activeProfile
    let hook: Effect<Action> =
      if
        state.config.hasEnabledHook(for: .profileChanged),
        let currentProfile,
        outgoingProfile?.id != currentProfile.id
      {
        .send(.hooks(.emit(HookInvocation(
          event: .profileChanged,
          occurredAt: now,
          profile: .init(currentProfile),
          previousProfile: outgoingProfile.map(HookInvocation.ProfileSnapshot.init),
        ))))
      } else {
        .none
      }
    // The sidebar is independent of the active profile, so switching which
    // profile runs does not disturb what is being viewed or edited.
    return .merge(
      .send(.hotKeys(.refreshBindings)),
      // Retile every display for the new profile. When `focus` is set, the
      // plan ends on that workspace so it lands active.
      .send(.activation(.reactivateActiveProfile(
        focus: focus,
        interactionDisplay: interactionDisplay,
      ))),
      .run { [profileSessionStore] _ in await profileSessionStore.saveActiveProfileId(id) },
      hook,
    )
  }

  /// Freeze the pointer display in the parent reducer beat that receives a
  /// hotkey, gesture, CLI command, or detail-button tap. Routing through a
  /// child action takes another reducer beat; resolving the pointer there can
  /// otherwise make a fast cross-monitor move retarget the original command.
  private func commandInteractionDisplay(state: State) -> DisplayName? {
    displays.current() ?? state.activation.focusedDisplay
  }

  private func route(
    _ action: HotKeyAction,
    config: AppConfig,
    windowCycleHoldModifiers: HotKeyModifiers? = nil,
    interactionDisplay: DisplayName?,
  ) -> Effect<Action> {
    switch action {
    case .activateWorkspace(let id):
      if let owner = config.profileId(owning: id), owner != config.activeProfile?.id {
        return .send(.activateProfile(
          owner,
          focus: id,
          interactionDisplay: interactionDisplay,
        ))
      }
      return .send(.activation(.activate(
        workspaceId: id,
        setFocus: true,
        interactionDisplay: interactionDisplay,
      )))

    case .assignFocusedAppToWorkspace(let id):
      return .send(.activation(.membershipEdit(
        .assign(to: id),
        interactionDisplay: interactionDisplay,
      )))

    case .borrowWorkspace(let id):
      guard config.activeProfile?.workspaces[id: id] != nil else {
        debugLog.log("Gesture", "borrow target belongs to an inactive profile — dropped")
        return .none
      }
      return .send(.activation(.beginBorrowDirection(
        workspaceId: id,
        interactionDisplay: interactionDisplay,
      )))

    case .switchToNextWorkspace:
      return .send(.activation(.activateNext(
        interactionDisplay: interactionDisplay
      )))

    case .switchToPreviousWorkspace:
      return .send(.activation(.activatePrevious(
        interactionDisplay: interactionDisplay
      )))

    case .switchToRecentWorkspace:
      return .send(.activation(.activateRecent(
        interactionDisplay: interactionDisplay
      )))

    case .activateProfile(let id):
      return .send(.activateProfile(id, focus: nil))

    case .assignFocusedAppToRecentWorkspace:
      return .send(.activation(.assignFocusedAppToRecentWorkspace(
        interactionDisplay: interactionDisplay
      )))

    case .assignFocusedAppToNextWorkspace:
      return .send(.activation(.assignFocusedAppToAdjacentWorkspace(
        direction: 1,
        interactionDisplay: interactionDisplay,
      )))

    case .assignFocusedAppToPreviousWorkspace:
      return .send(.activation(.assignFocusedAppToAdjacentWorkspace(
        direction: -1,
        interactionDisplay: interactionDisplay,
      )))

    case .borrowRecentWorkspace:
      return .send(.activation(.borrowRecentWorkspace(
        interactionDisplay: interactionDisplay
      )))

    case .borrowNextWorkspace:
      return .send(.activation(.borrowAdjacentWorkspace(
        direction: 1,
        interactionDisplay: interactionDisplay,
      )))

    case .borrowPreviousWorkspace:
      return .send(.activation(.borrowAdjacentWorkspace(
        direction: -1,
        interactionDisplay: interactionDisplay,
      )))

    case .dismissBorrow:
      return .send(.activation(.dismissBorrow(display: interactionDisplay)))

    case .moveFocusedAppToNextWorkspace:
      return .send(.activation(.moveFocusedAppToAdjacent(
        direction: 1,
        interactionDisplay: interactionDisplay,
      )))

    case .moveFocusedAppToPreviousWorkspace:
      return .send(.activation(.moveFocusedAppToAdjacent(
        direction: -1,
        interactionDisplay: interactionDisplay,
      )))

    case .focusNextDisplay:
      return .send(.activation(.focusAdjacentDisplay(
        direction: 1,
        interactionDisplay: interactionDisplay,
      )))

    case .focusPreviousDisplay:
      return .send(.activation(.focusAdjacentDisplay(
        direction: -1,
        interactionDisplay: interactionDisplay,
      )))

    case .focusLeft:
      return .send(.activation(.bspFocus(.west)))

    case .focusRight:
      return .send(.activation(.bspFocus(.east)))

    case .focusUp:
      return .send(.activation(.bspFocus(.north)))

    case .focusDown:
      return .send(.activation(.bspFocus(.south)))

    case .cycleNextWindow:
      if let windowCycleHoldModifiers, !windowCycleHoldModifiers.isEmpty {
        return .send(.activation(
          .cycleWindowShortcut(
            .next,
            holdModifiers: windowCycleHoldModifiers,
            interactionDisplay: interactionDisplay,
          )
        ))
      }
      return .send(.activation(.cycleWindow(
        .next,
        interactionDisplay: interactionDisplay,
      )))

    case .cyclePreviousWindow:
      if let windowCycleHoldModifiers, !windowCycleHoldModifiers.isEmpty {
        return .send(.activation(
          .cycleWindowShortcut(
            .previous,
            holdModifiers: windowCycleHoldModifiers,
            interactionDisplay: interactionDisplay,
          )
        ))
      }
      return .send(.activation(.cycleWindow(
        .previous,
        interactionDisplay: interactionDisplay,
      )))

    case .toggleFloating:
      return .send(.activation(.membershipEdit(.toggleFloating)))

    case .toggleSharedFloating:
      return .send(.activation(.membershipEdit(.toggleSharedFloating)))

    case .toggleSpaceActivated:
      return .send(.activation(.togglePaused))

    case .toggleFocusedAppInActiveWorkspace:
      return .send(.activation(.membershipEdit(.toggleInActiveWorkspace)))

    case .toggleAppInSharedApps:
      return .send(.activation(.membershipEdit(.toggleShared)))

    case .resizeGrow:
      return .send(.activation(.bspResizeFocused(delta: 0.05)))

    case .resizeShrink:
      return .send(.activation(.bspResizeFocused(delta: -0.05)))

    case .swapLeft:
      return .send(.activation(.bspSwap(.west)))

    case .swapRight:
      return .send(.activation(.bspSwap(.east)))

    case .swapUp:
      return .send(.activation(.bspSwap(.north)))

    case .swapDown:
      return .send(.activation(.bspSwap(.south)))

    case .toggleOrientation:
      return .send(.activation(.bspToggleOrientation))

    case .toggleFullscreen:
      // Multi-window fullscreen: several windows can be fullscreen-
      // zoomed at once, the tree shapes around their absence, focus
      // determines which sits on top. (The tree also supports a
      // single-tile parent-zoom — `BSPNode.togglingParentZoom` — with
      // no binding surface yet.)
      return .send(.activation(.bspToggleZoomFullscreen))

    case .balance:
      return .send(.activation(.bspBalance))

    case .resetLayout:
      return .send(.activation(.bspResetLayout))
    }
  }

  private func actionAvailabilityError(
    _ action: HotKeyAction,
    config: AppConfig,
  ) -> String? {
    switch action {
    case .activateWorkspace(let id),
         .assignFocusedAppToWorkspace(let id):
      config.workspace(id: id) == nil ? "The requested workspace no longer exists" : nil

    case .borrowWorkspace(let id):
      config.activeProfile?.workspaces[id: id] == nil
        ? "The requested workspace is no longer available in the active profile"
        : nil

    case .activateProfile(let id):
      config.profiles.contains(where: { $0.id == id })
        ? nil
        : "The requested profile no longer exists"

    default:
      nil
    }
  }

}

extension GestureAction {
  var hotKeyAction: HotKeyAction? {
    switch self {
    case .none: nil
    case .nextWorkspace: .switchToNextWorkspace
    case .previousWorkspace: .switchToPreviousWorkspace
    case .recentWorkspace: .switchToRecentWorkspace
    case .moveAppToNextWorkspace: .moveFocusedAppToNextWorkspace
    case .moveAppToPreviousWorkspace: .moveFocusedAppToPreviousWorkspace
    case .assignAppToRecentWorkspace: .assignFocusedAppToRecentWorkspace
    case .assignAppToNextWorkspace: .assignFocusedAppToNextWorkspace
    case .assignAppToPreviousWorkspace: .assignFocusedAppToPreviousWorkspace
    case .focusNextDisplay: .focusNextDisplay
    case .focusPreviousDisplay: .focusPreviousDisplay
    case .focusLeft: .focusLeft
    case .focusRight: .focusRight
    case .focusUp: .focusUp
    case .focusDown: .focusDown
    case .cycleNextWindow: .cycleNextWindow
    case .cyclePreviousWindow: .cyclePreviousWindow
    case .growWindow: .resizeGrow
    case .shrinkWindow: .resizeShrink
    case .swapLeft: .swapLeft
    case .swapRight: .swapRight
    case .swapUp: .swapUp
    case .swapDown: .swapDown
    case .toggleOrientation: .toggleOrientation
    case .toggleFullscreen: .toggleFullscreen
    case .balanceLayout: .balance
    case .resetLayout: .resetLayout
    case .toggleFloating: .toggleFloating
    case .toggleSharedFloating: .toggleSharedFloating
    case .toggleTiling: .toggleSpaceActivated
    case .toggleAppInWorkspace: .toggleFocusedAppInActiveWorkspace
    case .toggleAppInSharedApps: .toggleAppInSharedApps
    case .borrowRecentWorkspace: .borrowRecentWorkspace
    case .borrowNextWorkspace: .borrowNextWorkspace
    case .borrowPreviousWorkspace: .borrowPreviousWorkspace
    case .dismissBorrow: .dismissBorrow
    case .activateWorkspace(let id): .activateWorkspace(id)
    case .assignAppToWorkspace(let id): .assignFocusedAppToWorkspace(id)
    case .borrowWorkspace(let id): .borrowWorkspace(id)
    case .activateProfile(let id): .activateProfile(id)
    }
  }
}

extension AppConfig {
  fileprivate func hasEnabledHook(for event: HookEvent) -> Bool {
    guard hooks.contains(where: { $0.enabled && $0.event == event }) else { return false }
    return HookDefinition.validate(hooks).validHooks.contains {
      $0.enabled && $0.event == event
    }
  }
}

extension AppSettings {
  fileprivate var focusConfiguration: FocusFollowsMouseConfig {
    FocusFollowsMouseConfig(
      enabled: focus.focusFollowsMouse,
      disableModifier: focus.focusFollowsMouseDisableHotkey,
      ignoreFullscreen: focus.focusFollowsMouseIgnoreFullscreen,
    )
  }
}
