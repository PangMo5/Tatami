// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct OnboardingFeatureTests {

  // MARK: Internal

  @Test
  func `refreshing after a CLI install discards cached paths and ignores an older shell result`() {
    let paths = AgentSearchPaths()
    #expect(paths.resolve { ["/old"] } == ["/old"])
    #expect(paths.resolve { ["/other"] } == ["/old"])
    paths.invalidate()
    let stale = paths.resolve {
      paths.invalidate()
      let newest = paths.resolve { ["/new"] }
      #expect(newest == ["/new"])
      return ["/stale"]
    }
    #expect(stale == ["/stale"])
    #expect(paths.resolve { [] } == ["/new"])
  }

  @Test
  func `Codex uses its configured home and distinguishes a custom provider from a login`() throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let directory = root.appendingPathComponent("test-home")
    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: root) }
    #expect(!isLocalAgentExecutable(directory.path))
    let file = directory.appendingPathComponent("config.toml")
    try """
      model = 'local-test'
      model_reasoning_effort = "high"
      model_provider = "lab"
      [profiles.secondary]
      model = "other"
      """.write(to: file, atomically: true, encoding: .utf8)
    let defaults = LocalAgentConfigDefaults.codex(home: root, environment: ["CODEX_HOME": directory.path])
    #expect(defaults == .init(model: "local-test", effort: "high", customProvider: "lab"))
    #expect(LocalAgentConfigDefaults.codex(home: root, environment: [:]) == .init())
    try "model_provider = \"openai\"".write(to: file, atomically: true, encoding: .utf8)
    #expect(LocalAgentConfigDefaults.codex(home: root, environment: ["CODEX_HOME": directory.path]).customProvider == nil)
  }

  @Test
  func `an invalid custom executable never substitutes the detected agent or a stale probe`() async {
    let missing = OnboardingLocalAIAgentStatus(
      agent: .codex,
      detectedPath: "/bin/codex",
      customPath: "/custom/missing",
      executableIsValid: false,
    )
    var state = OnboardingFeature.State()
    state.localAgentDiscovery = .finished
    state.localAIAgentStatuses = [missing]
    state.customLocalAIAgentPaths[.codex] = "/custom/missing"
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    }
    store.exhaustivity = .off
    #expect(store.state.availableLocalAIAgentStatuses.isEmpty)
    await store.send(.localAIAgentInspected(
      store.state.localAgentSearchID,
      .init(agent: .codex, detectedPath: "/bin/codex", accountState: .signedIn(nil)),
    ))
    #expect(store.state.localAIAgentStatuses == [missing])
    await store.send(.localAIAgentRecommendationButtonTapped(.codex))
    #expect(!store.state.isGeneratingRecommendation)
    #expect(store.state.aiRecommendationError != nil)
  }

  @Test
  func `preparing the same guide twice discovers installed tools without an options popover`() async {
    let editor = MacApp(bundleIdentifier: "org.example.Editor", name: "Editor")
    let paths = LockIsolated(0)
    let inspected = LockIsolated(0)
    let expected = OnboardingLocalAIAgent.allCases.map {
      OnboardingLocalAIAgentStatus(agent: $0, detectedPath: "/mock/" + $0.executableName)
    }
    let store = TestStore(initialState: OnboardingFeature.State()) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.uuid = .incrementing
      $0.onboardingRecommendations.refreshAgentSearchPaths = { paths.withValue { $0 += 1 } }
      $0.onboardingRecommendations.detectLocalAgentStatuses = { _ in expected }
      $0.onboardingRecommendations.inspectLocalAgent = { status in
        inspected.withValue { $0 += 1 }
        var ready = status
        ready.accountState = .signedIn(nil)
        return ready
      }
    }
    store.exhaustivity = .off
    #expect(!store.state.hasCheckedLocalAgents)
    let prepared = OnboardingPreparation(
      apps: [editor],
      config: AppConfig(),
      displays: [],
      hasAccessibility: true,
      hasScreenRecording: false,
      mode: .review,
      progress: nil,
      requestsPresentation: true,
    )
    for count in 1...2 {
      await store.send(.preparationResponse(prepared)).finish()
      await store.skipReceivedActions()
      #expect(store.state.hasCheckedLocalAgents)
      #expect(store.state.availableLocalAIAgentStatuses.map(\.agent) == OnboardingLocalAIAgent.allCases)
      #expect(store.state.availableLocalAIAgentStatuses.allSatisfy { $0.accountState == .signedIn(nil) })
      #expect(paths.value == count && inspected.value == count * 3)
    }
    let old = store.state.localAgentSearchID - 1
    await store.send(.localAIAgentStatusesUpdated(old, []))
    await store.send(.localAIAgentInspected(old, expected[0]))
    #expect(store.state.availableLocalAIAgentStatuses.count == 3)
    #expect(store.state.availableLocalAIAgentStatuses.first?.accountState == .signedIn(nil))
  }

  @Test
  func `finishing setup discards late replies from a tool and window scan`() async {
    var state = OnboardingFeature.State()
    state.isPresented = true
    state.localAgentDiscovery = .searching
    let requestID = state.localAgentSearchID
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.complete = { }
    }
    store.exhaustivity = .off
    await store.send(.configurationApplied).finish()
    let statuses = store.state.localAIAgentStatuses
    await store.send(.localAIAgentStatusesUpdated(requestID, [.init(agent: .codex, detectedPath: "/mock/codex")]))
    await store.send(.openWindowsUpdated(requestID, ["stale": []]))
    #expect(store.state.localAIAgentStatuses == statuses)
    #expect(store.state.openWindowsByBundleID.isEmpty)
    #expect(!store.state.hasCheckedLocalAgents)
    #expect(!store.state.isFindingLocalAgents)
  }

  @Test
  func `a closed app in an accepted plan survives replacement and the selection cannot silently expand`() async throws {
    let app = MacApp(bundleIdentifier: "example.closed", name: "Closed")
    let unrelated = MacApp(bundleIdentifier: "example.unrelated", name: "Unrelated")
    let current = Workspace(name: "Old", apps: [AppAssignment(app)])
    let profile = Profile(name: "Desktop", workspaces: [current])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.runningApps = [unrelated]
    state.selectedRecommendationAppIDs = ["example.gone"]
    #expect(state.recommendationAppsForPrompt.isEmpty)
    #expect(!state.canRequestAIRecommendation)
    state.selectedRecommendationAppIDs = [app.bundleIdentifier]
    state.aiRecommendation = .init(
      workspaces: [.init(name: "Focus", kind: .normal)],
      assignments: [.init(bundleIdentifier: app.bundleIdentifier, workspaceName: "Focus")],
    )
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.aiRecommendationApplyButtonTapped)
    await store.send(.alert(.presented(.confirmRecommendation)))
    let work = try #require(store.state.normalWorkspaces.first)
    #expect(work.apps.map(\.bundleIdentifier) == [app.bundleIdentifier])
  }

  @Test
  func `a shared workspace membership is visible on each row and moving it preserves other assignments`() async {
    let app = MacApp(bundleIdentifier: "example.browser", name: "Browser")
    let a = Workspace(name: "A", apps: [AppAssignment(app, autoOpen: true)])
    let b = Workspace(name: "B", apps: [AppAssignment(app, autoOpen: false)])
    let c = Workspace(name: "C")
    let profile = Profile(name: "Desktop", workspaces: [a, b, c])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off
    #expect(store.state.apps(in: a.id) == [app])
    #expect(store.state.apps(in: b.id) == [app])
    await store.send(.appDestinationChanged(app.bundleIdentifier, .workspace(c.id), from: b.id))
    #expect(store.state.draft.workspace(id: a.id) == a)
    #expect(store.state.apps(in: b.id).isEmpty)
    #expect(store.state.draft.workspace(id: c.id)?.apps == b.apps)
    await store.send(.appDestinationChanged(app.bundleIdentifier, .unassigned, from: c.id))
    #expect(store.state.draft.workspace(id: a.id) == a)
    #expect(store.state.apps(in: c.id).isEmpty)
  }

  @Test
  func `a layout exercise needs an actual frame change for the same windows`() {
    let first = WindowKey(pid: 10, windowID: 11, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 21, bundleId: "second")
    let tree = BSPNode<WindowKey>.branch(.init(split: .vertical, ratio: 0.5, left: .leaf(first), right: .leaf(second)))
    let flipped = tree.applying(.toggleOrientation(branchPath: []))
    let workspace = UUID()
    let bounds = CGRect(x: 0, y: 0, width: 1280, height: 800)
    let before = OnboardingLiveLayoutSample(
      request: .init(workspaceID: workspace, tree: tree),
      frames: tree.frames(in: bounds, gap: 0),
    )
    let modelOnly = OnboardingLiveLayoutSample(
      request: .init(workspaceID: workspace, tree: flipped),
      frames: before.frames,
    )
    let nativeChange = OnboardingLiveLayoutSample(
      request: modelOnly.request,
      frames: flipped.frames(in: bounds, gap: 0),
    )
    let missingWindow = OnboardingLiveLayoutSample(
      request: modelOnly.request,
      frames: [first: bounds],
    )

    #expect(!modelOnly.showsChangedFrames(from: before))
    #expect(!missingWindow.showsChangedFrames(from: before))
    #expect(nativeChange.showsChangedFrames(from: before))
  }

  @Test
  func `the setup route is independent of optional practice`() {
    #expect(OnboardingStep.setupSteps == [.welcome, .workspaces, .switching, .finish])
    #expect(OnboardingStep.welcome.next == .workspaces)
    #expect(OnboardingStep.workspaces.previous == .welcome)
    #expect(OnboardingStep.switching.next == .finish)
    #expect(OnboardingStep.finish.previous == .switching)
    #expect(OnboardingStep.tiling.previous == nil)
    #expect(OnboardingStep.floating.next == .focusAndCycling)
    #expect(OnboardingStep.environment.next == .controlsAndAutomation)
    #expect(OnboardingStep.controlsAndAutomation.next == nil)
    let routedSteps = OnboardingStep.setupSteps + OnboardingStep.optionalSteps
    #expect(Set(routedSteps) == Set(OnboardingStep.allCases))
    #expect(routedSteps.count == OnboardingStep.allCases.count)
  }

  @Test
  func `saving a fresh preview does not require an overwrite confirmation`() async {
    let app = MacApp(bundleIdentifier: "editor", name: "Editor")
    let workspace = Workspace(name: "Write", apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [Workspace(name: "Empty"), workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.step = .finish
    let store = TestStore(initialState: state) { OnboardingFeature() }

    await store.send(.applyButtonTapped) { $0.isApplying = true }
    await store.receive { action in
      guard case .delegate(.applyRequested(let baseline, let draft)) = action else {
        return false
      }
      return baseline == state.baseline && draft == state.draft
    }
    #expect(store.state.alert == nil)
  }

  @Test
  func `choosing a file adds the app to the requested workspace and preserves other profiles`() async {
    let app = MacApp(bundleIdentifier: "editor", name: "Editor")
    let workspace = Workspace(name: "Write")
    let otherWorkspace = Workspace(name: "Build", apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    let otherProfile = Profile(name: "Desk", workspaces: [otherWorkspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile, otherProfile], activeProfileId: profile.id)
    state.isPresented = true
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.appChooser.choose = { app }
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.chooseAppButtonTapped(workspaceID: workspace.id))
    await store.receive(\.chosenAppResponse)
    #expect(store.state.draft.workspace(id: workspace.id)?.apps.map(\.bundleIdentifier) == [app.bundleIdentifier])
    #expect(store.state.draft.workspace(id: otherWorkspace.id) == otherWorkspace)
  }

  @Test(arguments: [false, true])
  func `window control uses the existing permission or opens the access step`(granted: Bool) async {
    let app = MacApp(bundleIdentifier: "editor", name: "Editor")
    let workspace = Workspace(name: "Write", apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.isPresented = true
    state.hasAccessibility = granted
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.beginLiveSetupButtonTapped)
    #expect(store.state.liveSetupRequested)
    #expect(store.state.isLiveSetup == granted)
    #expect(store.state.step == (granted ? .switching : .environment))
    #expect(store.state.canNavigate(to: .switching) == granted)
    #expect(store.state.canNavigate(to: .tiling) == granted)
    #expect(store.state.canNavigate(to: .workspaces))
    if !granted {
      await store.send(.stepSelected(.switching))
      #expect(store.state.step == .environment)
      await store.send(.stepSelected(.workspaces))
      #expect(store.state.step == .workspaces)
    }
  }

  @Test
  func `firstWorkspaceToActivate prefers a workspace with at least two running tiled apps`() {
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let figma = MacApp(bundleIdentifier: "com.figma.Desktop", name: "Figma")
    let single = Workspace(name: "Design", apps: [AppAssignment(figma)])
    let pair = Workspace(name: "Code", apps: [AppAssignment(xcode), AppAssignment(safari)])
    let profile = Profile(name: "Default", workspaces: [single, pair])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)

    let picked = OnboardingFeature.firstWorkspaceToActivate(
      in: config,
      runningApps: [figma, xcode, safari],
      preferredWorkspaceID: single.id,
    )
    #expect(picked?.id == pair.id)
  }

  @Test
  func `stack group live trial saves and reverts a workspace stack group`() async throws {
    let notes = MacApp(bundleIdentifier: "com.apple.Notes", name: "Notes")
    let textEdit = MacApp(bundleIdentifier: "com.apple.TextEdit", name: "TextEdit")
    let workspace = Workspace(name: "Write", apps: [AppAssignment(notes), AppAssignment(textEdit)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    let firstKey = WindowKey(pid: 10, windowID: 1, bundleId: notes.bundleIdentifier)
    let secondKey = WindowKey(pid: 20, windowID: 2, bundleId: textEdit.bundleIdentifier)
    var state = OnboardingFeature.State()
    state.draft = config
    state.baseline = config
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    state.step = .tiling
    var trial = OnboardingLiveTrial(id: UUID(), exercise: .stackGroups)
    trial.before = OnboardingExerciseSnapshot(
      workspace: workspace.id,
      profile: profile.id,
      display: "Main",
      displays: ["Main"],
      activeWorkspaces: ["Main": workspace.id],
      layout: .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(firstKey), right: .leaf(secondKey))),
      zoomed: [],
      windows: [
        firstKey.windowID: CGRect(x: 0, y: 0, width: 100, height: 100),
        secondKey.windowID: CGRect(x: 100, y: 0, width: 100, height: 100),
      ],
      focused: firstKey,
      pointer: .zero,
      pointerDrivenFocusRevision: 0,
      borrowed: nil,
      borrowedWindows: [],
      sharedWindows: [],
      mirroredWindows: [],
      visibleWorkspaceWindows: [firstKey.windowID, secondKey.windowID],
      chainMembers: [],
    )
    state.liveTrial = trial

    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.liveTrialStackGroupApplied)
    let group = try #require(store.state.draft.workspace(id: workspace.id)?.stackGroups.first)
    #expect(Set(group.bundleIdentifiers) == [notes.bundleIdentifier, textEdit.bundleIdentifier])
    #expect(store.state.liveTrial?.observedInput == true)
    #expect(store.state.liveTrial?.createdStackGroupID == group.id)

    await store.send(.liveTrialStackGroupReverted(workspace.id, group.id))
    #expect(store.state.draft.workspace(id: workspace.id)?.stackGroups.isEmpty == true)
  }

  @Test
  func `live chain exercise can use connected displays without rewriting workspace pins`() async throws {
    let app = MacApp(bundleIdentifier: "preview", name: "Preview")
    let oldPin = DisplayName(uuid: "old", name: "Old display")
    let first = Workspace(name: "First", displayHint: oldPin, apps: [AppAssignment(app)])
    let second = Workspace(name: "Second", displayHint: oldPin, apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [first, second])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = OnboardingFeature.State()
    state.step = .environment
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    state.displays = ["One", "Two"]
    state.draft = config
    state.baseline = config
    state.liveTrial = OnboardingLiveTrial(id: UUID(), exercise: .workspaceChain)
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.liveTrialChainCreated(first.id, second.id))

    let edited = try #require(store.state.draft.activeProfile)
    let chain = try #require(edited.validateWorkspaceChains().validChains.first)
    #expect(chain.dynamicWorkspaceIDs == [first.id, second.id])
    #expect(edited.workspaces[id: first.id]?.displayHint == oldPin)
    #expect(edited.workspaces[id: second.id]?.displayHint == oldPin)
  }

  @Test
  func `pointer experiments change the preview and only apply when chosen`() async {
    var state = OnboardingFeature.State()
    state.liveSetupRequested = true
    state.step = .focusAndCycling
    state.draft.settings.focus.mouseFollowsFocus = false
    state.draft.settings.focus.focusFollowsMouse = false
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoFocusSettingsChanged(mouseFollowsFocus: true, focusFollowsMouse: false))
    #expect(store.state.demoFocusSettings.mouseFollowsFocus)
    #expect(!store.state.draft.settings.focus.mouseFollowsFocus)
    await store.send(.stepSelected(.finish))
    #expect(!store.state.demoFocusSettings.mouseFollowsFocus)

    await store.send(.stepSelected(.focusAndCycling))
    await store.send(.demoFocusSettingsChanged(mouseFollowsFocus: false, focusFollowsMouse: true))
    #expect(!store.state.draft.settings.focus.focusFollowsMouse)
    await store.send(.applyDemoFocusSettingsButtonTapped)
    #expect(!store.state.draft.settings.focus.mouseFollowsFocus)
    #expect(store.state.draft.settings.focus.focusFollowsMouse)
    #expect(store.state.demoFocusSettingsOverride == nil)
  }

  @Test(arguments: [false, true])
  func `live assignment commits only after permission and consent`(consented: Bool) async {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let workspace = Workspace(name: "Write")
    let otherWorkspace = Workspace(name: "Research")
    let profile = Profile(name: "Default", workspaces: [workspace, otherWorkspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = AppFeature.State()
    state.$config.withLock { $0 = config }
    state.onboarding.baseline = config
    state.onboarding.draft = config
    state.onboarding.step = .workspaces
    state.onboarding.isPresented = true
    state.onboarding.liveSetupRequested = consented
    state.onboarding.hasAccessibility = true
    state.onboarding.runningApps = [editor]

    let store = liveSetupStore(state, app: editor)
    await store.send(.onboarding(.appDestinationChanged(
      editor.bundleIdentifier,
      .workspace(workspace.id),
    )))
    #expect(store.state.onboarding.draft.workspace(id: workspace.id)?.apps.first?.bundleIdentifier == editor.bundleIdentifier)
    #expect(store.state.config.workspace(id: workspace.id)?.apps.isEmpty == !consented)
    #expect(store.state.onboarding.canRunLiveCommands == consented)
    if !consented {
      await store.finish()
      #expect(store.state.config == config)
      await store.send(.onboarding(.beginLiveSetupButtonTapped))
    }
    await store.receive(\.onboarding.liveConfigurationCommitted)
    await store.receive { action in
      guard case .activation(.activateAndGatherManagedDesktop(let id, let setFocus, _, _)) = action else { return false }
      return id == workspace.id && setFocus == !consented
    }
    await store.finish()
    #expect(store.state.onboarding.canRunLiveCommands)
    #expect(store.state.config.workspace(id: workspace.id)?.apps.first?.bundleIdentifier == editor.bundleIdentifier)
    #expect(store.state.config.workspace(id: workspace.id)?.apps.first?.autoOpen == consented)
    #expect(store.state.onboarding.baseline == store.state.config)
  }

  @Test
  func `setup validation rejects duplicate workspace keys`() {
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [
      Profile(name: "Default", workspaces: [
        Workspace(name: "Focus", keyEquivalent: "f"),
        Workspace(name: "Fallback", keyEquivalent: "f"),
      ])
    ])

    #expect(!state.canApply)
    #expect(state.validationMessage == "Workspace keys must be unique.")
  }

  @Test
  func `fresh install builds a starter setup from this mac and presents it`() async {
    let apps = [
      MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode"),
      MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack"),
      MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari"),
    ]
    let display = DisplayName("Studio Display")
    let store = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.accessibility.isTrusted = { true }
      $0.displays.all = { [display] }
      $0.onboardingProgress.consumeResumeAfterRelaunch = { false }
      $0.onboardingProgress.hasCompleted = { false }
      $0.onboardingProgress.load = { nil }
      $0.onboardingProgress.save = { _ in }
      $0.runningApps.current = { apps }
      $0.screenRecording.isGranted = { true }
      $0.uuid = .incrementing
    }
    store.exhaustivity = .off

    let persistedFreshConfig = AppConfig(settings: AppSettings(shortcuts: .recommended))
    await store.send(.appStarted(config: persistedFreshConfig, hasExistingConfig: false))
    await store.receive(\.preparationResponse)

    #expect(store.state.isPresented)
    #expect(store.state.presentationRequest == 1)
    #expect(store.state.normalWorkspaces.map(\.name) == ["Primary", "Secondary"])
    #expect(store.state.normalWorkspaces.compactMap(\.keyEquivalent) == ["1", "2"])
    #expect(store.state.normalWorkspaces.allSatisfy { $0.displayHint == display })
    #expect(apps.allSatisfy { store.state.destination(for: $0.bundleIdentifier) == .unassigned })
    #expect(!store.state.draft.settings.general.launchAtLogin)
    #expect(!store.state.draft.settings.focus.focusFollowsMouse)
    #expect(!store.state.draft.settings.gestures.enabled)
    #expect(store.state.draft.settings.gestures.threeFinger.right == .cycleNextWindow)
    #expect(store.state.draft.settings.gestures.fourFinger.left == .nextWorkspace)
    #expect(store.state.draft.settings.switching.borrowDefaultEdge == nil)
    #expect(store.state.draft.settings.shortcuts.focusRight?.symbols == "⌃⌥L")
    #expect(store.state.draft.settings.shortcuts.swapRight?.symbols == "⌃⌥→")
    #expect(store.state.draft.settings.shortcuts.toggleFullscreen?.symbols == "⌃⌥↩")
    #expect(store.state.draft.settings.shortcuts.toggleFloating?.symbols == "⌥⌘↩")
    #expect(store.state.draft.settings.shortcuts.balance?.symbols == "⌃⌥E")
    #expect(store.state.draft.settings.shortcuts.resetLayout?.symbols == "⌃⌥R")
    #expect(store.state.draft.settings.shortcuts.keyEquivalentModifiers == ["ctrl", "alt", "shift"])
    #expect(store.state.draft.settings.shortcuts.assignModifiers == ["alt", "shift", "cmd"])
    #expect(store.state.draft.settings.shortcuts.recentWorkspaceKey == "\\")
    #expect(store.state.draft.settings.shortcuts.nextWorkspaceKey == ".")
    #expect(store.state.draft.settings.shortcuts.previousWorkspaceKey == ",")
  }

  @Test
  func `completed or existing setup does not interrupt launch`() async {
    let existing = AppConfig(profiles: [
      Profile(name: "Default", workspaces: [Workspace(name: "Focus")])
    ])
    let existingStore = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.consumeResumeAfterRelaunch = { false }
    }
    existingStore.exhaustivity = .off

    await existingStore.send(.appStarted(config: existing, hasExistingConfig: true))
    #expect(existingStore.state.presentationRequest == 0)

    let completedStore = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.consumeResumeAfterRelaunch = { false }
      $0.onboardingProgress.hasCompleted = { true }
    }
    completedStore.exhaustivity = .off

    await completedStore.send(.appStarted(config: AppConfig(), hasExistingConfig: false))
    await completedStore.finish()
    #expect(completedStore.state.presentationRequest == 0)
  }

  @Test
  func `onboarding relaunch resumes the guide after an existing config launch`() async {
    let calls = LockIsolated<[String]>([])
    let relaunchStore = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.accessibility.relaunch = {
        calls.withValue { $0.append("relaunch") }
      }
      $0.onboardingProgress.save = { _ in }
      $0.onboardingProgress.requestResumeAfterRelaunch = {
        calls.withValue { $0.append("resume") }
      }
    }
    relaunchStore.exhaustivity = .off

    await relaunchStore.send(.relaunchButtonTapped)
    await relaunchStore.finish()
    #expect(calls.value == ["resume", "relaunch"])

    let existing = AppConfig(profiles: [
      Profile(name: "Default", workspaces: [Workspace(name: "Focus")])
    ])
    let launchStore = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.consumeResumeAfterRelaunch = { true }
      $0.onboardingProgress.load = { nil }
      $0.onboardingProgress.save = { _ in }
      $0.screenRecording.isGranted = { false }
    }
    launchStore.exhaustivity = .off

    await launchStore.send(.appStarted(config: existing, hasExistingConfig: true))
    await launchStore.receive(\.preparationResponse)

    #expect(launchStore.state.isPresented)
    #expect(launchStore.state.presentationRequest == 1)
    #expect(launchStore.state.mode == .review)
  }

  @Test
  func `screen recording grant preserves the guide before macOS can restart the app`() async {
    let calls = LockIsolated<[String]>([])
    let store = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.onboardingProgress.requestResumeAfterRelaunch = {
        calls.withValue { $0.append("resume") }
      }
      $0.screenRecording.requestAccess = {
        calls.withValue { $0.append("request") }
      }
      $0.screenRecording.openSettings = {
        calls.withValue { $0.append("settings") }
      }
    }
    store.exhaustivity = .off

    await store.send(.grantScreenRecordingButtonTapped)
    await store.finish()

    #expect(calls.value == ["resume", "request", "settings"])
  }

  @Test
  func `successful apply commits the baseline and requests one window dismissal`() async {
    let workspace = Workspace(name: "Applied")
    let profile = Profile(name: "Default", workspaces: [workspace])
    let draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    let completions = LockIsolated(0)
    var state = OnboardingFeature.State()
    state.draft = draft
    state.dismissalRequest = 2
    state.isApplying = true
    state.isPresented = true
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.complete = {
        completions.withValue { $0 += 1 }
      }
      $0.onboardingProgress.save = { _ in
        Issue.record("Closing an applied guide must not recreate its saved draft")
      }
    }

    await store.send(.configurationApplied) {
      $0.baseline = draft
      $0.dismissalRequest = 3
      $0.isApplying = false
      $0.isPresented = false
    }
    await store.finish()

    #expect(completions.value == 1)

    store.exhaustivity = .off
    await store.send(.viewDisappeared)
    await store.finish()
  }

  @Test
  func `closing an unfinished guide preserves its draft`() async {
    let saved = LockIsolated<OnboardingProgress?>(nil)
    var state = OnboardingFeature.State()
    state.isPresented = true
    state.draft.settings.focus.focusFollowsMouse = true
    let draft = state.draft
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { progress in saved.setValue(progress) }
    }
    store.exhaustivity = .off

    await store.send(.viewDisappeared)
    await store.finish()

    #expect(!store.state.isPresented)
    #expect(saved.value?.draft.restored == draft)
  }

  @Test
  func `editing an app destination only changes the draft`() async {
    let workspace = Workspace(name: "Focus")
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    let app = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    var initialState = OnboardingFeature.State()
    initialState.baseline = config
    initialState.draft = config
    initialState.runningApps = [app]
    initialState.demoActiveWorkspaceID = workspace.id
    initialState.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [app.bundleIdentifier]
    )
    let store = TestStore(initialState: initialState) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.appDestinationChanged(app.bundleIdentifier, .workspace(workspace.id)))

    #expect(store.state.baseline == config)
    #expect(store.state.baseline.workspace(id: workspace.id)?.apps.isEmpty == true)
    #expect(store.state.draft.workspace(id: workspace.id)?.apps.map(\.bundleIdentifier) == [app.bundleIdentifier])

    await store.send(.demoLayoutModeChanged(.unmanaged))

    #expect(store.state.baseline.workspace(id: workspace.id)?.apps.isEmpty == true)
    #expect(store.state.draft.workspace(id: workspace.id)?.apps.first?.layout == .unmanaged)
  }

  @Test
  func `switching preview teaches window and workspace gestures independently`() async {
    let focus = Workspace(name: "Focus", apps: [
      AppAssignment(MacApp(bundleIdentifier: "editor", name: "Editor")),
      AppAssignment(MacApp(bundleIdentifier: "browser", name: "Browser")),
    ])
    let browse = Workspace(name: "Browse")
    let profile = Profile(name: "Default", workspaces: [focus, browse])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.gestures = AppSettings.Gestures(
      enabled: true,
      threeFinger: .init(
        left: .cyclePreviousWindow,
        right: .cycleNextWindow,
      ),
      fourFinger: .workspaceSwitch,
    )
    state.demoActiveWorkspaceID = focus.id
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoWorkspaceTapped(browse.id))
    #expect(store.state.demoActiveWorkspaceID == browse.id)

    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 4, direction: .left)))
    #expect(store.state.demoActiveWorkspaceID == focus.id)
    #expect(store.state.demoLastGesture?.direction == .left)
    #expect(store.state.practices.contains(.gesture))
    #expect(store.state.practices.contains(.workspaceGesture))
    #expect(store.state.practices.contains(.workspaceSwitch))

    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 3, direction: .right)))
    #expect(store.state.demoActiveWorkspaceID == focus.id)
    #expect(store.state.demoGestureWindowIndex == 1)
    #expect(store.state.practices.contains(.windowGesture))
  }

  @Test
  func `switching preview follows loop skip empty recent and scratchpad rules`() async {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let browser = MacApp(bundleIdentifier: "browser", name: "Browser")
    let terminal = MacApp(bundleIdentifier: "terminal", name: "Terminal")
    let focus = Workspace(name: "Focus", apps: [AppAssignment(editor)])
    let empty = Workspace(name: "Empty")
    let browse = Workspace(name: "Browse", apps: [AppAssignment(browser)])
    let scratchpad = Workspace(
      name: "Terminal",
      kind: .scratchpad,
      apps: [AppAssignment(terminal)],
    )
    let profile = Profile(name: "Default", workspaces: [focus, empty, browse, scratchpad])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.switching.skipEmpty = true
    state.demoActiveWorkspaceID = focus.id
    state.runningApps = [editor, browser, terminal]
    state.step = .switching
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoShortcutPerformed(.switchToNextWorkspace))
    #expect(store.state.demoActiveWorkspaceID == browse.id)
    #expect(store.state.demoPreviousWorkspaceID == focus.id)

    await store.send(.demoShortcutPerformed(.switchToRecentWorkspace))
    #expect(store.state.demoActiveWorkspaceID == focus.id)
    #expect(store.state.demoPreviousWorkspaceID == browse.id)

    await store.send(.demoShortcutPerformed(.activateWorkspace(browse.id)))
    await store.send(.binding(.set(\.draft.settings.switching.loop, false)))
    await store.send(.demoShortcutPerformed(.switchToNextWorkspace))
    #expect(store.state.demoActiveWorkspaceID == browse.id)
    #expect(store.state.demoActionResult == "No eligible next workspace")
  }

  @Test
  func `switching shortcuts can be overridden and drive the workspace cycle`() async throws {
    let focus = Workspace(name: "Focus")
    let browse = Workspace(name: "Browse")
    let profile = Profile(name: "Default", workspaces: [focus, browse])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.demoActiveWorkspaceID = focus.id
    state.step = .switching
    let next = try #require(HotKey(parsing: "ctrl + alt - ]"))
    let previous = try #require(HotKey(parsing: "ctrl + alt - ["))
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.shortcutChanged(.switchToNextWorkspace, next))
    await store.send(.shortcutChanged(.switchToPreviousWorkspace, previous))
    #expect(store.state.draft.settings.shortcuts.switchToNextWorkspace == next)
    #expect(store.state.draft.settings.shortcuts.switchToPreviousWorkspace == previous)

    await store.send(.demoShortcutPerformed(.switchToNextWorkspace))
    #expect(store.state.demoActiveWorkspaceID == browse.id)
    #expect(store.state.demoLastShortcut == .switchToNextWorkspace)

    await store.send(.demoShortcutPerformed(.switchToPreviousWorkspace))
    #expect(store.state.demoActiveWorkspaceID == focus.id)
    #expect(store.state.demoLastShortcut == .switchToPreviousWorkspace)
  }

  @Test
  func `scratchpad workspace shortcut borrows instead of being discarded`() async {
    let host = Workspace(name: "Build")
    let scratchpad = Workspace(
      name: "Team Chat",
      kind: .scratchpad,
      borrowEdge: .right,
    )
    let profile = Profile(name: "Default", workspaces: [host, scratchpad])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.demoActiveWorkspaceID = host.id
    state.demoBorrowWorkspaceID = scratchpad.id
    state.step = .borrow
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoShortcutPerformed(.activateWorkspace(scratchpad.id)))

    #expect(store.state.demoBorrowed)
    #expect(store.state.demoBorrowWorkspaceID == scratchpad.id)
    #expect(store.state.demoBorrowEdge == .right)
    #expect(store.state.demoLastShortcut == .borrowWorkspace(scratchpad.id))
  }

  @Test
  func `window gesture cycles every window rendered in the switching monitor`() async {
    let simulator = MacApp(bundleIdentifier: "simulator", name: "Simulator")
    let xcode = MacApp(bundleIdentifier: "xcode", name: "Xcode")
    let messages = MacApp(bundleIdentifier: "messages", name: "Messages")
    let workspace = Workspace(name: "Build", apps: [
      AppAssignment(simulator),
      AppAssignment(xcode),
      AppAssignment(messages, layout: .unmanaged),
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.gestures = AppSettings.Gestures(
      enabled: true,
      threeFinger: .init(
        left: .cyclePreviousWindow,
        right: .cycleNextWindow,
      ),
      fourFinger: .workspaceSwitch,
    )
    state.runningApps = [simulator, xcode, messages]
    state.demoActiveWorkspaceID = workspace.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [simulator.bundleIdentifier, xcode.bundleIdentifier]
    )
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 3, direction: .right)))
    #expect(store.state.demoGestureWindowIndex == 1)

    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 3, direction: .right)))
    #expect(store.state.demoGestureWindowIndex == 2)
    #expect(Set(store.state.gestureDemoApps.map(\.name)) == ["Simulator", "Xcode", "Messages"])

    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 3, direction: .right)))
    #expect(store.state.demoGestureWindowIndex == 0)
  }

  @Test
  func `window gesture controls the shared layout in the cumulative lab`() async throws {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let browser = MacApp(bundleIdentifier: "browser", name: "Browser")
    let workspace = Workspace(name: "Build", apps: [
      AppAssignment(editor),
      AppAssignment(browser),
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.gestures = AppSettings.Gestures(
      enabled: true,
      threeFinger: .init(
        left: .cyclePreviousWindow,
        right: .cycleNextWindow,
      ),
      fourFinger: .workspaceSwitch,
    )
    state.runningApps = [editor, browser]
    state.demoActiveWorkspaceID = workspace.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier, browser.bundleIdentifier]
    )
    state.demoSelectedSlot = state.demoLayoutTree?.windows.first
    state.step = .focusAndCycling
    let expected = try #require(state.demoLayoutTree?.windows.last)
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 3, direction: .right)))

    #expect(store.state.demoSelectedSlot == expected)
    #expect(store.state.demoGestureWindowIndex == 0)
    #expect(store.state.practices.contains(.cycle))
    #expect(store.state.practices.contains(.windowGesture))
  }

  @Test
  func `MFF and FFM share focus state with the cumulative layout`() async throws {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let browser = MacApp(bundleIdentifier: "browser", name: "Browser")
    let workspace = Workspace(name: "Build", apps: [
      AppAssignment(editor),
      AppAssignment(browser),
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.focus.mouseFollowsFocus = true
    state.draft.settings.focus.focusFollowsMouse = true
    state.runningApps = [editor, browser]
    state.demoActiveWorkspaceID = workspace.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier, browser.bundleIdentifier]
    )
    let slots = try #require(state.demoLayoutTree?.windows)
    state.demoSelectedSlot = slots[0]
    state.demoPointerLocation = OnboardingDemoPoint(x: 0.1, y: 0.1)
    state.step = .focusAndCycling
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoCommandTapped(.cycle(.next)))

    #expect(store.state.demoSelectedSlot == slots[1])
    #expect(store.state.demoPointerLocation != OnboardingDemoPoint(x: 0.1, y: 0.1))
    #expect(store.state.practices.contains(.mouseFollowsFocus))

    let hoverPoint = OnboardingDemoPoint(x: 0.25, y: 0.5)
    await store.send(.demoPointerHovered(.host, slots[0], hoverPoint))

    #expect(store.state.demoSelectedSlot == slots[0])
    #expect(store.state.demoPointerLocation == hoverPoint)
    #expect(store.state.practices.contains(.focusFollowsMouse))
  }

  @Test
  func `fullscreen set remains attached and supports multiple windows`() async throws {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let browser = MacApp(bundleIdentifier: "browser", name: "Browser")
    let workspace = Workspace(name: "Build", apps: [
      AppAssignment(editor),
      AppAssignment(browser),
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.runningApps = [editor, browser]
    state.demoActiveWorkspaceID = workspace.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier, browser.bundleIdentifier]
    )
    let tree = try #require(state.demoLayoutTree)
    let zoomed = try #require(tree.windows.first)
    let focused = try #require(
      tree.directionalNeighbor(
        of: zoomed,
        direction: .east,
        in: CGRect(x: 0, y: 0, width: 1200, height: 720),
        gap: CGFloat(state.draft.settings.layout.gapInner),
        focusOrder: tree.windows,
      )
    )
    state.demoSelectedSlot = zoomed
    state.step = .focusAndCycling
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoCommandTapped(.fullscreen))
    #expect(store.state.demoFullscreenSlots == [zoomed])

    await store.send(.demoCommandTapped(.focus(.east)))
    #expect(store.state.demoSelectedSlot == focused)
    #expect(store.state.demoFullscreenSlots == [zoomed])

    await store.send(.demoCommandTapped(.fullscreen))
    #expect(store.state.demoFullscreenSlots == [zoomed, focused])

    await store.send(.demoTileTapped(.host, zoomed))
    await store.send(.demoCommandTapped(.fullscreen))
    #expect(store.state.demoFullscreenSlots == [focused])
  }

  @Test
  func `onboarding progress preserves fullscreen sets and restores legacy snapshots`() throws {
    let workspace = Workspace(name: "Build")
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    let first = SlotID(bundleId: "editor", occurrence: 0)
    let second = SlotID(bundleId: "browser", occurrence: 0)
    let tree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [first.bundleId, second.bundleId]
    )
    var progress = OnboardingProgress(
      baseline: OnboardingConfigSnapshot(config),
      demoActiveWorkspaceID: workspace.id,
      demoBorrowed: false,
      demoFullscreenZoomed: [workspace.id: [first, second]],
      demoLayoutMode: .tiled,
      demoLayoutTree: tree,
      draft: OnboardingConfigSnapshot(config),
      contextStyle: .focused,
      practices: [.fullscreen],
      prefersScratchpads: true,
      recurringWork: "",
      roleDescription: "",
      step: .tiling,
    )

    let current = try JSONDecoder().decode(
      OnboardingProgress.self,
      from: JSONEncoder().encode(progress),
    )
    #expect(current.restoredDemoFullscreenZoomed == [workspace.id: [first, second]])

    progress.demoFullscreenZoomed = nil
    progress.demoFullscreenSlot = first
    let legacy = try JSONDecoder().decode(
      OnboardingProgress.self,
      from: JSONEncoder().encode(progress),
    )
    #expect(legacy.restoredDemoFullscreenZoomed == [workspace.id: [first]])
  }

  @Test
  func `stored practice resumes the same lesson across insertion of Reset Layout`() throws {
    let config = OnboardingConfigSnapshot(AppConfig())
    let sequence = OnboardingLiveExercise.guidedSequence
    let reset = try #require(sequence.firstIndex(of: .resetLayout))
    let mouse = try #require(sequence.firstIndex(of: .mouseFollowsFocus))
    let progress = OnboardingProgress(
      baseline: config,
      demoActiveWorkspaceID: nil,
      demoBorrowed: false,
      demoFullscreenZoomed: [:],
      demoLayoutMode: .tiled,
      demoLayoutTree: nil,
      draft: config,
      contextStyle: .focused,
      practices: [],
      prefersScratchpads: true,
      recurringWork: "",
      roleDescription: "",
      guidedPracticeExerciseIndex: reset,
      pausedGuidedPracticeExerciseIndex: mouse,
      step: .switching,
    )
    let data = try JSONEncoder().encode(progress)
    let restored = try JSONDecoder().decode(OnboardingProgress.self, from: data)
    #expect(restored.restoredGuidedPracticeIndex == reset)
    #expect(restored.restoredPausedPracticeIndex == mouse)
    var raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    raw["guidedLesson"] = nil
    raw["pausedLesson"] = nil
    raw["pausedGuidedPracticeExerciseIndex"] = mouse - 1
    let legacy = try JSONDecoder().decode(OnboardingProgress.self, from: JSONSerialization.data(withJSONObject: raw))
    #expect(legacy.restoredGuidedPracticeIndex == mouse)
    #expect(legacy.restoredPausedPracticeIndex == mouse)
  }

  @Test
  func `borrow focuses its MRU window and MFF follows into the borrowed block`() async {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let chat = MacApp(bundleIdentifier: "chat", name: "Chat")
    let host = Workspace(name: "Build", apps: [AppAssignment(editor)])
    let scratchpad = Workspace(
      name: "Team Chat",
      kind: .scratchpad,
      borrowEdge: .right,
      apps: [AppAssignment(chat)],
    )
    let profile = Profile(name: "Default", workspaces: [host, scratchpad])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.focus.mouseFollowsFocus = true
    state.runningApps = [editor, chat]
    state.demoActiveWorkspaceID = host.id
    state.demoBorrowWorkspaceID = scratchpad.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier]
    )
    state.demoSelectedSlot = state.demoLayoutTree?.windows.first
    state.step = .focusAndCycling
    let expected = SlotID(bundleId: chat.bundleIdentifier, occurrence: 0)
    state.demoWindowMRU[scratchpad.id] = [expected]
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoShortcutPerformed(.borrowWorkspace(scratchpad.id)))

    #expect(store.state.demoBorrowed)
    #expect(store.state.demoFocusedBlock == .borrowed)
    #expect(store.state.demoBorrowSelectedSlot == expected)
    #expect(store.state.demoPointerBlock == .borrowed)
    #expect(store.state.demoPointerLocation != nil)
    #expect(store.state.demoWindowMRU[scratchpad.id]?.first == expected)
    #expect(store.state.practices.contains(.mouseFollowsFocus))
  }

  @Test
  func `cycling crosses between the host and borrowed block`() async throws {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let chat = MacApp(bundleIdentifier: "chat", name: "Chat")
    let host = Workspace(name: "Build", apps: [AppAssignment(editor)])
    let scratchpad = Workspace(
      name: "Team Chat",
      kind: .scratchpad,
      borrowEdge: .right,
      apps: [AppAssignment(chat)],
    )
    let profile = Profile(name: "Default", workspaces: [host, scratchpad])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.runningApps = [editor, chat]
    state.demoActiveWorkspaceID = host.id
    state.demoBorrowWorkspaceID = scratchpad.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier]
    )
    let hostSlot = try #require(state.demoLayoutTree?.windows.first)
    state.demoSelectedSlot = hostSlot
    state.demoBorrowed = true
    state.demoBorrowEdge = .right
    state.demoBorrowLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [chat.bundleIdentifier]
    )
    let borrowedSlot = try #require(state.demoBorrowLayoutTree?.windows.first)
    state.demoBorrowSelectedSlot = borrowedSlot
    state.demoFocusedBlock = .host
    state.step = .focusAndCycling
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoCommandTapped(.cycle(.next)))
    #expect(store.state.demoFocusedBlock == .borrowed)
    #expect(store.state.demoBorrowSelectedSlot == borrowedSlot)

    await store.send(.demoCommandTapped(.cycle(.next)))
    #expect(store.state.demoFocusedBlock == .host)
    #expect(store.state.demoSelectedSlot == hostSlot)
  }

  @Test
  func `FFM and directional focus cross the host Borrow boundary`() async throws {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let chat = MacApp(bundleIdentifier: "chat", name: "Chat")
    let host = Workspace(name: "Build", apps: [AppAssignment(editor)])
    let scratchpad = Workspace(
      name: "Team Chat",
      kind: .scratchpad,
      borrowEdge: .right,
      apps: [AppAssignment(chat)],
    )
    let profile = Profile(name: "Default", workspaces: [host, scratchpad])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.focus.mouseFollowsFocus = true
    state.draft.settings.focus.focusFollowsMouse = true
    state.runningApps = [editor, chat]
    state.demoActiveWorkspaceID = host.id
    state.demoBorrowWorkspaceID = scratchpad.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier]
    )
    let hostSlot = try #require(state.demoLayoutTree?.windows.first)
    state.demoSelectedSlot = hostSlot
    state.demoBorrowed = true
    state.demoBorrowEdge = .right
    state.demoBorrowLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [chat.bundleIdentifier]
    )
    let borrowedSlot = try #require(state.demoBorrowLayoutTree?.windows.first)
    state.demoBorrowSelectedSlot = borrowedSlot
    state.demoFocusedBlock = .host
    state.step = .focusAndCycling
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoCommandTapped(.focus(.east)))

    #expect(store.state.demoFocusedBlock == .borrowed)
    #expect(store.state.demoBorrowSelectedSlot == borrowedSlot)
    #expect(store.state.demoPointerBlock == .borrowed)

    let hostPoint = OnboardingDemoPoint(x: 0.4, y: 0.5)
    await store.send(.demoPointerHovered(.host, hostSlot, hostPoint))

    #expect(store.state.demoFocusedBlock == .host)
    #expect(store.state.demoSelectedSlot == hostSlot)
    #expect(store.state.demoPointerBlock == .host)
    #expect(store.state.demoPointerLocation == hostPoint)
    #expect(store.state.demoWindowMRU[host.id]?.first == hostSlot)
  }

  @Test
  func `app-level cycle recalls the app MRU window`() async throws {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let browser = MacApp(bundleIdentifier: "browser", name: "Browser")
    let workspace = Workspace(name: "Build", apps: [
      AppAssignment(editor),
      AppAssignment(browser),
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.draft.settings.switching.cycleSameAppWindows = false
    state.demoActiveWorkspaceID = workspace.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [editor.bundleIdentifier, editor.bundleIdentifier, browser.bundleIdentifier]
    )
    let editorMRU = SlotID(bundleId: editor.bundleIdentifier, occurrence: 1)
    let browserSlot = try #require(state.demoLayoutTree?.windows.first {
      $0.bundleId == browser.bundleIdentifier
    })
    state.demoSelectedSlot = browserSlot
    state.demoWindowMRU[workspace.id] = [editorMRU, browserSlot]
    state.step = .focusAndCycling
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoCommandTapped(.cycle(.next)))

    #expect(store.state.demoSelectedSlot == editorMRU)
    #expect(store.state.demoWindowMRU[workspace.id]?.first == editorMRU)
  }

  @Test
  func `tiling preview applies the same BSP edit operations as workspace layouts`() async throws {
    let original = try #require(BSPNode<SlotID>.synthesizedTemplate(tiledBundleIds: ["a", "b", "c"]))
    let source = try #require(original.pathTo(window: SlotID(bundleId: "a", occurrence: 0)))
    let target = try #require(original.pathTo(window: SlotID(bundleId: "c", occurrence: 0)))
    var state = OnboardingFeature.State()
    state.demoLayoutTree = original
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoTileMoved(source: source, target: target, zone: .swap))
    #expect(store.state.demoLayoutTree == original.applying(.relocate(
      source: source,
      target: target,
      zone: .swap,
    )))

    await store.send(.demoDividerResized([], 0.65))
    guard case .branch(let root) = store.state.demoLayoutTree else {
      Issue.record("Expected a branch")
      return
    }
    #expect(root.ratio == 0.65)
  }

  @Test
  func `tiling lesson records every supported edit family independently`() async throws {
    let tree = try #require(BSPNode<SlotID>.synthesizedTemplate(tiledBundleIds: ["a", "b", "c"]))
    var state = OnboardingFeature.State()
    state.demoActiveWorkspaceID = UUID()
    state.demoLayoutTree = tree
    state.demoSelectedSlot = tree.windows.first
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    for command in [
      OnboardingDemoCommand.resize(delta: 0.05),
      OnboardingDemoCommand.focus(.east),
      .cycle(.next),
      .swap(.south),
      .orientation,
      .fullscreen,
    ] {
      await store.send(.demoCommandTapped(command))
    }
    let zoomedTree = store.state.demoLayoutTree
    await store.send(.demoCommandTapped(.balance))
    await store.send(.demoCommandTapped(.resetLayout))
    #expect(!store.state.practices.contains(.balance))
    #expect(!store.state.practices.contains(.resetLayout))
    #expect(store.state.demoLayoutTree == zoomedTree)
    await store.send(.demoCommandTapped(.fullscreen))
    await store.send(.demoDividerResized([], 0.74))
    await store.send(.demoCommandTapped(.balance))
    await store.send(.demoDividerResized([], 0.74))
    await store.send(.demoCommandTapped(.resetLayout))

    #expect(store.state.practices.isSuperset(of: [
      .focus,
      .cycle,
      .swap,
      .resize,
      .orientation,
      .fullscreen,
      .balance,
      .resetLayout,
    ]))
  }

  @Test
  func `a rounded adjustment cannot award draft balance or reset`() async {
    let a = SlotID(bundleId: "a", occurrence: 0)
    let b = SlotID(bundleId: "b", occurrence: 0)
    let initial = BSPNode<SlotID>.branch(.init(split: .vertical, ratio: 0.499, left: .leaf(a), right: .leaf(b)))
    var state = OnboardingFeature.State()
    state.demoLayoutTree = initial
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.demoCommandTapped(.balance))
    await store.send(.demoCommandTapped(.resetLayout))
    #expect(store.state.practices.isEmpty)
    #expect(store.state.demoLayoutTree == initial)
  }

  @Test
  func `draft shortcuts balance the current rows and an assigned reset gesture rebuilds columns`() async {
    var state = OnboardingFeature.State()
    let top = SlotID(bundleId: "draft", occurrence: 0)
    let bottom = SlotID(bundleId: "outline", occurrence: 0)
    state.demoLayoutTree = .branch(.init(split: .horizontal, ratio: 0.7, left: .leaf(top), right: .leaf(bottom)))
    state.demoSelectedSlot = top
    state.step = .tiling
    state.draft.settings.layout.autoBalance = .vertical
    state.draft.settings.layout.splitType = .vertical
    state.draft.settings.gestures = .init(enabled: true, fourFinger: .init(up: .resetLayout))
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.demoShortcutPerformed(.balance))
    #expect(store.state.demoLayoutTree == .branch(.init(split: .horizontal, ratio: 0.5, left: .leaf(top), right: .leaf(bottom))))
    #expect(store.state.practices.contains(.balance))
    #expect(!store.state.practices.contains(.resetLayout))
    await store.send(.demoGesturePerformed(TrackpadGesture(fingerCount: 4, direction: .up)))
    #expect(store.state.demoLayoutTree == .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(top), right: .leaf(bottom))))
    #expect(store.state.practices.contains(.resetLayout))
    #expect(store.state.demoSelectedSlot == top)
  }

  @Test
  func `workspace demos rebuild from the selected draft workspace apps`() async {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let terminal = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let build = Workspace(name: "Build", apps: [AppAssignment(xcode), AppAssignment(terminal)])
    let research = Workspace(name: "Research", apps: [AppAssignment(safari)])
    let profile = Profile(name: "Default", workspaces: [build, research])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.runningApps = [xcode, safari, terminal]
    state.demoActiveWorkspaceID = build.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [xcode.bundleIdentifier, terminal.bundleIdentifier]
    )
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoWorkspaceSelectionChanged(research.id))

    #expect(store.state.demoActiveWorkspaceID == research.id)
    #expect(store.state.demoLayoutTree?.windows.map(\.bundleId) == [safari.bundleIdentifier])
    #expect(store.state.demoApps == [safari])
  }

  @Test
  func `tiling uses only tiled local and shared apps while handling shows every assignment`() async {
    let editor = MacApp(bundleIdentifier: "editor", name: "Editor")
    let browser = MacApp(bundleIdentifier: "browser", name: "Browser")
    let terminal = MacApp(bundleIdentifier: "terminal", name: "Terminal")
    let notes = MacApp(bundleIdentifier: "notes", name: "Notes")
    let chat = MacApp(bundleIdentifier: "chat", name: "Chat")
    let workspace = Workspace(name: "Build", apps: [
      AppAssignment(editor),
      AppAssignment(browser, layout: .floating),
      AppAssignment(terminal, layout: .unmanaged),
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(
      profiles: [profile],
      sharedApps: [
        SharedApp(notes),
        SharedApp(chat, layout: .floating),
      ],
      activeProfileId: profile.id,
    )
    state.runningApps = [editor, browser, terminal, notes, chat]
    state.demoActiveWorkspaceID = workspace.id
    state.liveSetupRequested = true
    state.step = .tiling
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.demoWorkspaceSelectionChanged(workspace.id))
    #expect(Set(store.state.demoLayoutTree?.windows.map(\.bundleId) ?? []) == ["editor", "notes"])

    await store.send(.stepSelected(.floating))
    #expect(Set(store.state.demoLayoutTree?.windows.map(\.bundleId) ?? []) == [
      "editor",
      "browser",
      "terminal",
    ])

    await store.send(.stepSelected(.focusAndCycling))
    #expect(Set(store.state.demoLayoutTree?.windows.map(\.bundleId) ?? []) == [
      "editor",
      "browser",
      "terminal",
    ])
  }

  @Test
  func `learned shortcuts remain active throughout later onboarding steps`() async throws {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let host = Workspace(name: "Build", apps: [AppAssignment(xcode), AppAssignment(safari)])
    let scratchpad = Workspace(
      name: "Terminal",
      kind: .scratchpad,
      apps: [AppAssignment(MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal"))],
    )
    let profile = Profile(name: "Default", workspaces: [host, scratchpad])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.demoActiveWorkspaceID = host.id
    state.demoBorrowWorkspaceID = scratchpad.id
    state.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [xcode.bundleIdentifier, safari.bundleIdentifier]
    )
    state.demoSelectedSlot = state.demoLayoutTree?.windows.first
    state.liveSetupRequested = true
    state.step = .tiling
    let original = try #require(state.demoLayoutTree)
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    let selected = try #require(state.demoSelectedSlot)
    let expected = original.applyingDirectionalSwap(
      window: selected,
      direction: .south,
      in: CGRect(x: 0, y: 0, width: 1200, height: 720),
      gap: 8,
      focusOrder: original.windows,
    )
    await store.send(.demoShortcutPerformed(.swapDown))
    #expect(store.state.demoLayoutTree == expected)
    #expect(store.state.demoLastShortcut == .swapDown)
    #expect(store.state.practices.contains(.swap))

    await store.send(.stepSelected(.borrow))
    await store.send(.demoShortcutPerformed(.toggleOrientation))
    #expect(store.state.demoLastShortcut == .toggleOrientation)
    #expect(store.state.practices.contains(.orientation))

    await store.send(.demoShortcutPerformed(.borrowWorkspace(scratchpad.id)))
    #expect(store.state.demoBorrowPendingWorkspaceID == scratchpad.id)
    await store.send(.demoBorrowChordKey(.edge(.right)))
    #expect(store.state.demoBorrowed)
    #expect(store.state.demoLastShortcut == .borrowWorkspace(scratchpad.id))
    await store.send(.demoShortcutPerformed(.borrowWorkspace(scratchpad.id)))
    #expect(!store.state.demoBorrowed)
    #expect(store.state.practices.contains(.borrowDismiss))

    await store.send(.stepSelected(.floating))
    await store.send(.demoShortcutPerformed(.cycleNextWindow))
    #expect(store.state.demoLastShortcut == .cycleNextWindow)

    await store.send(.demoShortcutPerformed(.borrowWorkspace(scratchpad.id)))
    #expect(store.state.demoBorrowPendingWorkspaceID == scratchpad.id)
    await store.send(.demoBorrowChordKey(.edge(.left)))
    #expect(store.state.demoBorrowed)

    let floatingBundleID = try #require(store.state.demoPrimarySlot?.bundleId)
    await store.send(.demoShortcutPerformed(.toggleFloating))
    #expect(store.state.demoLayoutMode == .floating)
    #expect(
      store.state.draft.workspace(id: host.id)?.apps.first {
        $0.bundleIdentifier == floatingBundleID
      }?.layout == .floating
    )
    await store.send(.demoLayoutModeChanged(.unmanaged))
    #expect(store.state.practices.contains(.ignore))
    await store.send(.demoLayoutModeChanged(.tiled))
    #expect(store.state.practices.contains(.tiledHandling))

    await store.send(.stepSelected(.focusAndCycling))
    #expect(store.state.demoBorrowed)
    let selectionBeforeCycle = try #require(store.state.demoSelectedSlot)
    await store.send(.demoTileTapped(.host, selectionBeforeCycle))
    #expect(store.state.demoFocusedBlock == .host)
    await store.send(.demoShortcutPerformed(.cycleNextWindow))
    #expect(store.state.demoSelectedSlot != selectionBeforeCycle)
    #expect(store.state.demoLastShortcut == .cycleNextWindow)
    await store.send(.demoShortcutPerformed(.toggleOrientation))
    #expect(store.state.practices.contains(.orientation))
  }

  @Test
  func `global hotkeys are routed into onboarding instead of the live workspace`() async {
    let app = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let workspace = Workspace(name: "Build", apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = AppFeature.State()
    state.$config.withLock { $0 = config }
    state.onboarding.isPresented = true
    state.onboarding.step = .floating
    state.onboarding.draft = config
    state.onboarding.demoActiveWorkspaceID = workspace.id
    state.onboarding.demoLayoutTree = BSPNode<SlotID>.synthesizedTemplate(
      tiledBundleIds: [app.bundleIdentifier]
    )
    state.onboarding.demoSelectedSlot = state.onboarding.demoLayoutTree?.windows.first
    let store = TestStore(initialState: state) {
      AppFeature()
    } withDependencies: {
      $0.borrowChord.setArmed = { _ in }
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.hotKeys(.actionTriggered(.toggleFloating)))
    await store.receive {
      guard case .onboarding(.demoShortcutPerformed(.toggleFloating)) = $0 else { return false }
      return true
    }

    #expect(store.state.onboarding.demoLayoutMode == .floating)
    #expect(store.state.onboarding.draft.workspace(id: workspace.id)?.apps.first?.layout == .floating)
    #expect(store.state.config.workspace(id: workspace.id)?.apps.first?.layout == .tiled)
  }

  @Test
  func `borrow direction chord is routed into the onboarding preview`() async {
    let host = Workspace(name: "Build")
    let scratchpad = Workspace(name: "Terminal", kind: .scratchpad)
    let profile = Profile(name: "Default", workspaces: [host, scratchpad])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = AppFeature.State()
    state.$config.withLock { $0 = config }
    state.onboarding.isPresented = true
    state.onboarding.step = .borrow
    state.onboarding.draft = config
    state.onboarding.demoActiveWorkspaceID = host.id
    state.onboarding.demoBorrowWorkspaceID = scratchpad.id
    state.onboarding.demoBorrowPendingWorkspaceID = scratchpad.id
    let store = TestStore(initialState: state) {
      AppFeature()
    } withDependencies: {
      $0.borrowChord.setArmed = { _ in }
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.activation(.borrowChordKey(.edge(.right))))
    await store.receive {
      guard case .onboarding(.demoBorrowChordKey(.edge(.right))) = $0 else { return false }
      return true
    }

    #expect(store.state.onboarding.demoBorrowed)
    #expect(store.state.onboarding.demoBorrowEdge == .right)
    #expect(store.state.activation.borrowCapture == nil)
  }

  @Test
  func `adding a profile remaps workspace chains with the copied workspaces`() async throws {
    let code = Workspace(name: "Code", displayHint: DisplayName("Studio Display"))
    let chat = Workspace(name: "Chat")
    let chain = WorkspaceChain(
      name: "Coding",
      workspaceIDs: [code.id, chat.id],
      dynamicWorkspaceIDs: [code.id],
    )
    let source = Profile(
      name: "Default",
      workspaceChains: [chain],
      workspaces: [code, chat],
    )
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [source], activeProfileId: source.id)
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.uuid = .incrementing
    }
    store.exhaustivity = .off

    await store.send(.addProfileButtonTapped)
    await store.finish()

    let clone = try #require(store.state.draft.profiles.last)
    let cloneChain = try #require(clone.workspaceChains.first)
    let clonedCode = try #require(clone.workspaces.first { $0.name == code.name })
    let clonedChat = try #require(clone.workspaces.first { $0.name == chat.name })
    #expect(clone.id != source.id)
    #expect(cloneChain.id != chain.id)
    #expect(cloneChain.workspaceIDs == [clonedCode.id, clonedChat.id])
    #expect(cloneChain.dynamicWorkspaceIDs == [clonedCode.id])
    #expect(chain.dynamicWorkspaceIDs == [code.id])
    #expect(clone.validateWorkspaceChains().isValid)
  }

  @Test
  func `AI recommendation replacement clears chains whose identities no longer exist`() async {
    let code = Workspace(name: "Code")
    let chat = Workspace(name: "Chat")
    let chain = WorkspaceChain(workspaceIDs: [code.id, chat.id])
    let profile = Profile(
      name: "Default",
      workspaceChains: [chain],
      workspaces: [code, chat],
    )
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.aiRecommendation = OnboardingRecommendation(
      workspaces: [.init(name: "Development", kind: .normal)],
      assignments: [],
    )
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.uuid = .incrementing
    }
    store.exhaustivity = .off

    await store.send(.aiRecommendationApplyButtonTapped)
    await store.send(.alert(.presented(.confirmRecommendation)))
    await store.finish()

    #expect(store.state.activeProfile?.workspaceChains.isEmpty == true)
    #expect(store.state.activeProfile?.validateWorkspaceChains().isValid == true)
  }

  @Test
  func `AI recommendation stays a proposal until the user applies it`() async {
    let managedApp = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let workspace = Workspace(name: "Focus", apps: [
      AppAssignment(bundleIdentifier: managedApp.bundleIdentifier, name: managedApp.name)
    ])
    let profile = Profile(name: "Default", workspaces: [workspace])
    let app = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.runningApps = [app, managedApp]
    state.aiRecommendationAvailability = .available
    state.roleDescription = "Developer"
    state.recurringWork = "Build features and handle brief support chat"
    let recommendation = OnboardingRecommendation(
      workspaces: [
        .init(name: "Development", kind: .normal),
        .init(name: "Support", kind: .scratchpad),
      ],
      assignments: [
        .init(bundleIdentifier: app.bundleIdentifier, workspaceName: "Development"),
        .init(bundleIdentifier: managedApp.bundleIdentifier, workspaceName: "Development"),
      ],
    )
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.onboardingRecommendations.recommend = { apps, context in
        #expect(Set(apps.map(\.bundleIdentifier)) == Set([app, managedApp].map(\.bundleIdentifier)))
        #expect(context.role == "Developer")
        #expect(context.contextStyle == .focused)
        #expect(context.displays == [
          OnboardingRecommendationDisplay(
            name: "Test Display",
            usableWidth: 1920,
            usableHeight: 1080,
            isPrimary: true,
          )
        ])
        return recommendation
      }
      $0.uuid = .incrementing
    }
    store.exhaustivity = .off

    await store.send(.aiRecommendationButtonTapped)
    await store.receive(\.aiRecommendationResponse)
    #expect(store.state.destination(for: app.bundleIdentifier) == .unassigned)
    #expect(store.state.aiRecommendationChanges.count == 2)

    await store.send(.aiRecommendationApplyButtonTapped)
    await store.send(.alert(.presented(.confirmRecommendation)))
    #expect(store.state.normalWorkspaces.map(\.name) == ["Development"])
    #expect(store.state.scratchpads.map(\.name) == ["Support"])
    let developmentID = store.state.normalWorkspaces[0].id
    #expect(store.state.destination(for: app.bundleIdentifier) == .workspace(developmentID))
    #expect(store.state.destination(for: managedApp.bundleIdentifier) == .workspace(developmentID))
    #expect(store.state.aiRecommendation == nil)
  }

  @Test
  func `external AI prompt and pasted result use the same draft review flow`() async {
    let app = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let workspace = Workspace(name: "Main")
    let profile = Profile(name: "Default", workspaces: [workspace])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.runningApps = [app]
    state.roleDescription = "Developer"
    state.recurringWork = "I build product features and review changes."
    let copiedPrompt = LockIsolated<String?>(nil)
    let recommendation = OnboardingRecommendation(
      workspaces: [.init(name: "Build", kind: .normal)],
      assignments: [.init(bundleIdentifier: app.bundleIdentifier, workspaceName: "Build")],
    )
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.clipboard.writeString = { value in
        copiedPrompt.setValue(value)
        return true
      }
      $0.clipboard.readString = { "pasted result" }
      $0.onboardingProgress.save = { _ in }
      $0.onboardingRecommendations.makeExternalPrompt = { apps, context in
        #expect(apps == [app])
        #expect(context.role == "Developer")
        #expect(context.displays.first?.usableWidth == 1920)
        #expect(context.displays.first?.usableHeight == 1080)
        return "generated prompt"
      }
      $0.onboardingRecommendations.parseExternalResponse = { response, apps in
        #expect(response == "pasted result")
        #expect(apps == [app])
        return recommendation
      }
    }
    store.exhaustivity = .off

    await store.send(.externalAIPromptCopyButtonTapped)
    #expect(copiedPrompt.value == "generated prompt")
    #expect(store.state.externalAIPromptCopied)

    await store.send(.externalAIResponsePasteButtonTapped)
    #expect(store.state.aiRecommendation == recommendation)
    #expect(store.state.destination(for: app.bundleIdentifier) == .unassigned)
  }

  @Test
  func `external AI prompt supplies display constraints and general app reasoning`() {
    let context = OnboardingRecommendationContext(
      role: "Researcher",
      recurringWork: "Compare sources, synthesize findings, and coordinate reviews.",
      contextStyle: .focused,
      prefersScratchpads: true,
      displays: [
        OnboardingRecommendationDisplay(
          name: "Built-in Retina Display",
          usableWidth: 1440,
          usableHeight: 820,
          isPrimary: true,
        )
      ],
    )
    let prompt = OnboardingRecommendationClient.liveValue.makeExternalPrompt(
      [MacApp(bundleIdentifier: "com.example.Canvas", name: "Canvas")],
      context,
    )

    #expect(prompt.contains("1 display"))
    #expect(prompt.contains("usable work area 1440 × 820 points"))
    #expect(prompt.contains("likely interaction shape"))
    #expect(prompt.contains("sustained canvas or quick glance"))
    #expect(prompt.contains("scratchpad preference permits them but does not require one"))
    #expect(prompt.contains("symbolIconName"))
    #expect(!prompt.contains("Slack"))
  }

  @Test
  func `external AI parser validates SF Symbol names and drops invalid ones`() throws {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let figma = MacApp(bundleIdentifier: "com.figma.Desktop", name: "Figma")
    let response = """
      {
        "workspaces": [
          {"name":"Code","kind":"workspace","symbolIconName":"hammer","bundleIdentifiers":["com.apple.dt.Xcode"]},
          {"name":"Design","kind":"workspace","symbolIconName":"not.a.real.symbol.xyz","bundleIdentifiers":["com.figma.Desktop"]}
        ]
      }
      """

    let recommendation = try OnboardingRecommendationClient.liveValue.parseExternalResponse(
      response,
      [xcode, figma],
    )

    #expect(recommendation.workspaces.map(\.symbolIconName) == ["hammer", nil])
  }

  @Test
  func `workflow tags build recommendation context and filter ambient OS noise`() async {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let stocks = MacApp(bundleIdentifier: "com.apple.stocks", name: "Stocks")
    let settings = MacApp(bundleIdentifier: "com.apple.systempreferences", name: "System Settings")
    let capturedPrompt = LockIsolated<String?>(nil)
    var state = OnboardingFeature.State()
    state.runningApps = [xcode, slack, stocks, settings]
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.clipboard.writeString = { text in
        capturedPrompt.setValue(text)
        return true
      }
      $0.onboardingRecommendations.makeExternalPrompt = OnboardingRecommendationClient.liveValue.makeExternalPrompt
    }
    store.exhaustivity = .off

    #expect(!store.state.canRequestAIRecommendation)
    await store.send(.workflowRoleTapped(.developer))
    await store.send(.workflowRoleTapped(.designer))
    #expect(store.state.selectedWorkflowRoles == [.developer, .designer])
    #expect(store.state.selectedWorkflowActivities.isEmpty)
    #expect(store.state.visibleWorkflowActivities.contains(.coding))
    #expect(store.state.visibleWorkflowActivities.contains(.design))
    #expect(store.state.canRequestAIRecommendation)

    await store.send(.externalAIPromptCopyButtonTapped)
    let prompt = capturedPrompt.value ?? ""
    #expect(prompt.contains("com.apple.dt.Xcode | Xcode | role: coding-ide"))
    #expect(prompt.contains("com.tinyspeck.slackmacgap | Slack | role: team-messaging"))
    #expect(!prompt.contains("com.apple.stocks"))
    #expect(!prompt.contains("com.apple.systempreferences"))

    await store.send(.recommendationAppToggled(slack.bundleIdentifier))
    await store.send(.externalAIPromptCopyButtonTapped)
    let selectedOnlyPrompt = capturedPrompt.value ?? ""
    #expect(selectedOnlyPrompt.contains("com.tinyspeck.slackmacgap | Slack | role: team-messaging"))
    #expect(!selectedOnlyPrompt.contains("com.apple.dt.Xcode"))
    #expect(selectedOnlyPrompt.contains("The person explicitly picked every app in the list"))
    #expect(selectedOnlyPrompt.contains("Do NOT drop selected apps"))
  }

  @Test
  func `contextual Tatami habit tags reveal based on selected apps and apply stack groups, floating, and shared apps`(
  ) async throws {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let simulator = MacApp(bundleIdentifier: "com.apple.iphonesimulator", name: "Simulator")
    let terminal = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let notes = MacApp(bundleIdentifier: "com.apple.Notes", name: "Notes")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let kakao = MacApp(bundleIdentifier: "com.kakao.KakaoTalkMac", name: "KakaoTalk")
    let profile = Profile(name: "Default", workspaces: [Workspace(name: "Primary")])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)

    var state = OnboardingFeature.State()
    state.draft = config
    state.baseline = config
    state.runningApps = [xcode, simulator, terminal, safari, notes, slack, kakao]
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    // Selecting only Xcode shows the core main-app and multi-window stack habits without unrelated chat/browser habits.
    await store.send(.recommendationAppToggled(xcode.bundleIdentifier))
    #expect(store.state.visibleWorkflowHabits == [.keepMainAppLarge, .stackAppWindows])

    // Adding Slack + KakaoTalk reveals chat scratchpad and team/personal separation habits.
    await store.send(.recommendationAppToggled(slack.bundleIdentifier))
    await store.send(.recommendationAppToggled(kakao.bundleIdentifier))
    #expect(store.state.visibleWorkflowHabits.contains(.chatAsScratchpad))
    #expect(store.state.visibleWorkflowHabits.contains(.separateTeamAndPersonalChat))

    // Adding Safari + Notes reveals shared browser and Always on Top notes habits.
    await store.send(.recommendationAppToggled(safari.bundleIdentifier))
    await store.send(.recommendationAppToggled(notes.bundleIdentifier))
    #expect(store.state.visibleWorkflowHabits.contains(.browserAsSharedApp))
    #expect(store.state.visibleWorkflowHabits.contains(.notesAlwaysOnTop))

    // Applying a recommendation with Stack Groups, Floating, and Shared Apps persists all three.
    let response = """
      {
        "workspaces": [
          {
            "name": "Code",
            "kind": "workspace",
            "symbolIconName": "hammer",
            "bundleIdentifiers": ["com.apple.dt.Xcode", "com.apple.iphonesimulator", "com.apple.Terminal", "com.apple.Notes"],
            "stackedBundleIdentifiers": ["com.apple.iphonesimulator", "com.apple.Terminal"],
            "floatingBundleIdentifiers": ["com.apple.Notes"]
          },
          {
            "name": "Comms",
            "kind": "workspace",
            "symbolIconName": "bubble.left.and.bubble.right",
            "bundleIdentifiers": ["com.tinyspeck.slackmacgap"]
          }
        ],
        "sharedBundleIdentifiers": ["com.apple.Safari"]
      }
      """
    let parsed = try OnboardingRecommendationClient.liveValue.parseExternalResponse(
      response,
      state.runningApps,
    )
    await store.send(.aiRecommendationResponse(.success(parsed)))
    await store.send(.aiRecommendationApplyButtonTapped)
    await store.send(.alert(.presented(.confirmRecommendation)))

    let codeWorkspace = try #require(store.state.draft.activeProfile?.workspaces.first { $0.name == "Code" })
    #expect(codeWorkspace.stackGroups.count == 1)
    #expect(Set(codeWorkspace.stackGroups[0].bundleIdentifiers) == [simulator.bundleIdentifier, terminal.bundleIdentifier])
    #expect(codeWorkspace.apps.first { $0.bundleIdentifier == notes.bundleIdentifier }?.layout == .floating)
    #expect(store.state.draft.sharedApps.map(\.bundleIdentifier) == [safari.bundleIdentifier])
  }

  @Test
  func `local AI app decisions bloom after picking apps and feed into the final prompt`() async {
    let simulator = MacApp(bundleIdentifier: "com.apple.iphonesimulator", name: "Simulator")
    let terminal = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let kakao = MacApp(bundleIdentifier: "com.kakao.KakaoTalkMac", name: "KakaoTalk")
    let capturedPrompt = LockIsolated<String?>(nil)
    var state = OnboardingFeature.State()
    state.aiRecommendationAvailability = .available
    state.prefersScratchpads = false
    state.runningApps = [simulator, terminal, kakao]
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.continuousClock = ImmediateClock()
      $0.onboardingProgress.save = { _ in }
      $0.clipboard.writeString = { text in
        capturedPrompt.setValue(text)
        return true
      }
      $0.onboardingRecommendations.makeExternalPrompt = OnboardingRecommendationClient.liveValue.makeExternalPrompt
      $0.onboardingRecommendations.suggestAppDecisions = { _ in
        [
          OnboardingAppDecision(
            kind: .stackTogether,
            bundleIdentifiers: [simulator.bundleIdentifier, terminal.bundleIdentifier],
          ),
          OnboardingAppDecision(
            kind: .makeScratchpad,
            bundleIdentifiers: [kakao.bundleIdentifier],
          ),
        ]
      }
    }
    store.exhaustivity = .off

    await store.send(.recommendationAppToggled(simulator.bundleIdentifier))
    await store.send(.recommendationAppToggled(terminal.bundleIdentifier))
    await store.send(.recommendationAppToggled(kakao.bundleIdentifier))
    await store.skipReceivedActions()

    #expect(store.state.suggestedAppDecisions.count == 2)
    let stackID = store.state.suggestedAppDecisions[0].id
    let scratchpadID = store.state.suggestedAppDecisions[1].id
    await store.send(.appDecisionToggled(stackID))
    await store.send(.appDecisionToggled(scratchpadID))
    #expect(store.state.prefersScratchpads)

    await store.send(.externalAIPromptCopyButtonTapped)
    let prompt = capturedPrompt.value ?? ""
    #expect(prompt.contains("Stack Simulator (com.apple.iphonesimulator) and Terminal (com.apple.Terminal)"))
    #expect(prompt.contains("Put KakaoTalk (com.kakao.KakaoTalkMac) in a single-app borrow-only scratchpad"))
  }

  @Test
  func `reconcileRecommendation enforces explicit scratchpad decisions, keeps all selected apps, and stacks companions when main app stays large`(
  ) throws {
    let antigravity = MacApp(bundleIdentifier: "com.google.antigravity", name: "Antigravity")
    let deviceHub = MacApp(bundleIdentifier: "com.apple.dt.Devices", name: "Device Hub")
    let chatgpt = MacApp(bundleIdentifier: "com.openai.codex", name: "ChatGPT")
    let figma = MacApp(bundleIdentifier: "com.figma.Desktop", name: "Figma")
    let notion = MacApp(bundleIdentifier: "notion.id", name: "Notion")
    let calendar = MacApp(bundleIdentifier: "com.cron.electron", name: "Notion Calendar")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let kakao = MacApp(bundleIdentifier: "com.kakao.KakaoTalkMac", name: "KakaoTalk")
    let apps = [antigravity, deviceHub, chatgpt, figma, notion, calendar, slack, kakao]

    // Simulate an on-device model that dropped ChatGPT, Figma, Slack, and KakaoTalk.
    let raw = OnboardingRecommendation(
      workspaces: [
        .init(name: "코드", kind: .normal, symbolIconName: "hammer"),
        .init(name: "노트", kind: .normal, symbolIconName: "doc.text"),
        .init(name: "캘린더", kind: .scratchpad, symbolIconName: "calendar"),
      ],
      assignments: [
        .init(bundleIdentifier: antigravity.bundleIdentifier, workspaceName: "코드"),
        .init(bundleIdentifier: deviceHub.bundleIdentifier, workspaceName: "코드"),
        .init(bundleIdentifier: notion.bundleIdentifier, workspaceName: "노트"),
        .init(bundleIdentifier: calendar.bundleIdentifier, workspaceName: "캘린더"),
      ],
    )
    let context = OnboardingRecommendationContext(
      role: "Development",
      recurringWork: "",
      contextStyle: .focused,
      prefersScratchpads: true,
      displays: [],
      userSelectedApps: true,
      selectedDecisions: [
        OnboardingAppDecision(kind: .makeScratchpad, bundleIdentifiers: [kakao.bundleIdentifier])
      ],
      selectedHabits: [.keepMainAppLarge],
    )

    let reconciled = reconcileRecommendation(raw, apps: apps, context: context)

    // KakaoTalk must become a scratchpad as requested.
    let kakaoAssignment = try #require(reconciled.assignments.first { $0.bundleIdentifier == kakao.bundleIdentifier })
    let kakaoWorkspace = try #require(reconciled.workspaces.first { $0.name == kakaoAssignment.workspaceName })
    #expect(kakaoWorkspace.kind == .scratchpad)

    // Every selected app must be placed (none dropped).
    let placedIDs = Set(reconciled.assignments.map(\.bundleIdentifier)).union(reconciled.sharedBundleIdentifiers)
    #expect(placedIDs == Set(apps.map(\.bundleIdentifier)))

    // Code workspace gained ChatGPT (3 tiled apps) -> secondary apps auto-stacked so Antigravity stays large.
    let codeWorkspace = try #require(reconciled.workspaces.first { $0.name == "코드" })
    #expect(codeWorkspace.stackGroups == [[deviceHub.bundleIdentifier, chatgpt.bundleIdentifier]])
  }

  @Test
  func `reconcileRecommendation prunes empty workspaces, enforces habit tags, supports single-app multi-window stacks, and does not stack unknown apps`(
  ) throws {
    let antigravity = MacApp(bundleIdentifier: "com.google.antigravity", name: "Antigravity")
    let chatgpt = MacApp(bundleIdentifier: "com.openai.chat", name: "ChatGPT")
    let herdr = MacApp(bundleIdentifier: "dev.example.herdr", name: "Herdr")
    let notion = MacApp(bundleIdentifier: "notion.id", name: "Notion")
    let calendar = MacApp(bundleIdentifier: "com.cron.electron", name: "Notion Calendar")
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let apps = [antigravity, chatgpt, herdr, notion, calendar, safari, slack]

    // Simulate a faulty 3B response with an empty Calendar workspace, Notion Calendar jammed into Notes,
    // and Herdr stuck into Coding.
    let raw = OnboardingRecommendation(
      workspaces: [
        .init(name: "코딩", kind: .normal, symbolIconName: "hammer"),
        .init(name: "노트", kind: .normal, symbolIconName: "doc.text"),
        .init(name: "캘린더", kind: .normal, symbolIconName: "calendar"),
      ],
      assignments: [
        .init(bundleIdentifier: antigravity.bundleIdentifier, workspaceName: "코딩"),
        .init(bundleIdentifier: chatgpt.bundleIdentifier, workspaceName: "코딩"),
        .init(bundleIdentifier: notion.bundleIdentifier, workspaceName: "노트"),
        .init(bundleIdentifier: calendar.bundleIdentifier, workspaceName: "노트"),
        .init(bundleIdentifier: safari.bundleIdentifier, workspaceName: "노트"),
      ],
    )
    let context = OnboardingRecommendationContext(
      role: "Development",
      recurringWork: "",
      contextStyle: .focused,
      prefersScratchpads: true,
      displays: [],
      userSelectedApps: true,
      selectedHabits: [.keepMainAppLarge, .chatAsScratchpad, .notesAsScratchpad, .stackAppWindows],
    )

    let reconciled = reconcileRecommendation(raw, apps: apps, context: context)

    // No empty workspaces may survive reconciliation.
    for workspace in reconciled.workspaces {
      let count = reconciled.assignments.count { $0.workspaceName == workspace.name }
      #expect(count > 0)
    }

    // Slack and Notion Calendar both become scratchpads per checked habits.
    let slackAssignment = try #require(reconciled.assignments.first { $0.bundleIdentifier == slack.bundleIdentifier })
    let slackWorkspace = try #require(reconciled.workspaces.first { $0.name == slackAssignment.workspaceName })
    #expect(slackWorkspace.kind == .scratchpad)

    let calendarAssignment = try #require(reconciled.assignments.first { $0.bundleIdentifier == calendar.bundleIdentifier })
    let calendarWorkspace = try #require(reconciled.workspaces.first { $0.name == calendarAssignment.workspaceName })
    #expect(calendarWorkspace.kind == .scratchpad)

    // Unknown app Herdr is NOT stacked into Coding.
    let codingWorkspace = try #require(reconciled.workspaces.first { $0.name == "코딩" })
    #expect(!codingWorkspace.stackGroups.flatMap(\.self).contains(herdr.bundleIdentifier))
    // Multi-window app Antigravity receives a single-app stack group.
    #expect(codingWorkspace.stackGroups.contains([antigravity.bundleIdentifier]))
  }

  @Test
  func `multi-display recommendation assigns display hints, workspace chains, and single-app stack groups`(
  ) async throws {
    let antigravity = MacApp(bundleIdentifier: "com.google.antigravity", name: "Antigravity")
    let terminal = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let notion = MacApp(bundleIdentifier: "notion.id", name: "Notion")
    let primaryDisplay = DisplayName("Studio Display")
    let secondaryDisplay = DisplayName("Built-in Retina Display")

    let profile = Profile(name: "Default", workspaces: [Workspace(name: "Primary")])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = OnboardingFeature.State()
    state.draft = config
    state.baseline = config
    state.displays = [primaryDisplay, secondaryDisplay]
    state.runningApps = [antigravity, terminal, slack, notion]

    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.recommendationAppToggled(antigravity.bundleIdentifier))
    #expect(store.state.visibleWorkflowHabits.contains(.splitAcrossDisplays))
    #expect(store.state.visibleWorkflowHabits.contains(.pinReferenceOnSecondaryDisplay))
    #expect(store.state.visibleWorkflowHabits.contains(.linkDisplaysTogether))

    let raw = OnboardingRecommendation(
      workspaces: [
        .init(name: "Code", kind: .normal, symbolIconName: "hammer"),
        .init(name: "Docs", kind: .normal, symbolIconName: "doc.text"),
      ],
      assignments: [
        .init(bundleIdentifier: antigravity.bundleIdentifier, workspaceName: "Code"),
        .init(bundleIdentifier: terminal.bundleIdentifier, workspaceName: "Code"),
        .init(bundleIdentifier: notion.bundleIdentifier, workspaceName: "Docs"),
        .init(bundleIdentifier: slack.bundleIdentifier, workspaceName: "Docs"),
      ],
    )
    let reconciled = reconcileRecommendation(
      raw,
      apps: state.runningApps,
      context: OnboardingRecommendationContext(
        role: "Development",
        recurringWork: "",
        contextStyle: .balanced,
        prefersScratchpads: true,
        displays: [
          .init(name: primaryDisplay.name, usableWidth: 2560, usableHeight: 1400, isPrimary: true),
          .init(name: secondaryDisplay.name, usableWidth: 1512, usableHeight: 945, isPrimary: false),
        ],
        userSelectedApps: true,
        selectedHabits: [.splitAcrossDisplays, .pinReferenceOnSecondaryDisplay, .linkDisplaysTogether, .stackAppWindows],
      ),
    )

    await store.send(.aiRecommendationResponse(.success(reconciled)))
    await store.send(.aiRecommendationApplyButtonTapped)
    await store.send(.alert(.presented(.confirmRecommendation)))

    let appliedProfile = try #require(store.state.draft.activeProfile)
    let code = try #require(appliedProfile.workspaces.first { $0.name == "Code" })
    let docs = try #require(appliedProfile.workspaces.first { $0.name == "Docs" })
    #expect(code.displayHint == primaryDisplay)
    #expect(docs.displayHint == secondaryDisplay)
    #expect(code.stackGroups.contains { $0.bundleIdentifiers == [antigravity.bundleIdentifier] })
    #expect(appliedProfile.workspaceChains.count == 1)
    #expect(appliedProfile.workspaceChains[0].workspaceIDs == [code.id, docs.id])
  }

  @Test
  func `validatedAppDecisions blocks IDE scratchpads, cross-batch duplicate apps, and redundant habits`() {
    let antigravity = MacApp(bundleIdentifier: "com.google.antigravity", name: "Antigravity")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let herdr = MacApp(bundleIdentifier: "dev.example.herdr", name: "Herdr")
    let apps = [antigravity, slack, herdr]

    let proposed = [
      OnboardingAppDecision(kind: .makeScratchpad, bundleIdentifiers: [antigravity.bundleIdentifier]),
      OnboardingAppDecision(kind: .makeScratchpad, bundleIdentifiers: [slack.bundleIdentifier]),
      OnboardingAppDecision(kind: .floatAlwaysOnTop, bundleIdentifiers: [herdr.bundleIdentifier]),
      OnboardingAppDecision(kind: .stackOwnWindows, bundleIdentifiers: [antigravity.bundleIdentifier]),
    ]
    let valid = validatedAppDecisions(
      proposed,
      apps: apps,
      excluding: ["makeScratchpad:\(herdr.bundleIdentifier)"],
      selectedHabits: [.chatAsScratchpad],
    )

    #expect(valid == [
      OnboardingAppDecision(kind: .stackOwnWindows, bundleIdentifiers: [antigravity.bundleIdentifier])
    ])
  }

  @Test
  func `external AI parser accepts both nested arrays and object-wrapped stackGroups`() throws {
    let antigravity = MacApp(bundleIdentifier: "com.google.antigravity", name: "Antigravity")
    let herdr = MacApp(bundleIdentifier: "dev.herdr.app", name: "Herdr")
    let codex = MacApp(bundleIdentifier: "com.openai.codex", name: "Codex")
    let deviceHub = MacApp(bundleIdentifier: "com.apple.dt.Devices", name: "Device Hub")
    let figma = MacApp(bundleIdentifier: "com.figma.Desktop", name: "Figma")
    let kakao = MacApp(bundleIdentifier: "com.kakao.KakaoTalkMac", name: "KakaoTalk")
    let apps = [antigravity, herdr, codex, deviceHub, figma, kakao]

    let json = """
      {
        "workspaces": [
          {
            "name": "코딩",
            "kind": "workspace",
            "symbolIconName": "hammer",
            "displayName": null,
            "bundleIdentifiers": ["com.google.antigravity", "dev.herdr.app", "com.openai.codex", "com.apple.dt.Devices"],
            "stackGroups": [
              { "stackedBundleIdentifiers": ["com.google.antigravity"] },
              { "stackedBundleIdentifiers": ["dev.herdr.app", "com.openai.codex", "com.apple.dt.Devices"] }
            ],
            "floatingBundleIdentifiers": []
          },
          {
            "name": "디자인",
            "kind": "workspace",
            "symbolIconName": "paintbrush",
            "displayName": null,
            "bundleIdentifiers": ["com.figma.Desktop"],
            "stackGroups": [],
            "floatingBundleIdentifiers": []
          },
          {
            "name": "카톡",
            "kind": "scratchpad",
            "symbolIconName": "message",
            "displayName": null,
            "bundleIdentifiers": ["com.kakao.KakaoTalkMac"],
            "stackGroups": [],
            "floatingBundleIdentifiers": []
          }
        ],
        "sharedBundleIdentifiers": [],
        "workspaceChains": []
      }
      """

    let parsed = try OnboardingRecommendationClient.liveValue.parseExternalResponse(json, apps)
    let coding = try #require(parsed.workspaces.first { $0.name == "코딩" })
    #expect(coding.stackGroups == [
      [antigravity.bundleIdentifier],
      [herdr.bundleIdentifier, codex.bundleIdentifier, deviceHub.bundleIdentifier],
    ])
    #expect(parsed.workspaces.first { $0.name == "카톡" }?.kind == .scratchpad)
  }

  @Test
  func `local AI CLI agent supports custom binary paths, model and effort overrides, account status, and direct recommendations`(
  ) async {
    let antigravity = MacApp(bundleIdentifier: "com.google.antigravity", name: "Antigravity")
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let capturedCall = LockIsolated<(OnboardingLocalAIAgent, OnboardingLocalAIAgentOverride?)?>(nil)
    let expected = OnboardingRecommendation(
      workspaces: [
        .init(name: "Code", kind: .normal, symbolIconName: "hammer"),
        .init(name: "Chat", kind: .normal, symbolIconName: "bubble.left.and.bubble.right"),
      ],
      assignments: [
        .init(bundleIdentifier: antigravity.bundleIdentifier, workspaceName: "Code"),
        .init(bundleIdentifier: slack.bundleIdentifier, workspaceName: "Chat"),
      ],
    )
    var state = OnboardingFeature.State()
    state.runningApps = [antigravity, slack]
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
      $0.onboardingRecommendations.detectLocalAgentStatuses = { customPaths in
        [
          OnboardingLocalAIAgentStatus(
            agent: .claudeCode,
            detectedPath: "/opt/homebrew/bin/claude",
            customPath: customPaths[.claudeCode],
            accountState: .signedIn("dev@example.com"),
            detectedModel: "sonnet",
            detectedEffort: "xhigh",
          ),
          OnboardingLocalAIAgentStatus(
            agent: .codex,
            detectedPath: "/opt/homebrew/bin/codex",
            customPath: customPaths[.codex],
            accountState: .signedIn("ChatGPT"),
            detectedModel: "gpt-6.2-sol",
            detectedEffort: "high",
          ),
          OnboardingLocalAIAgentStatus(
            agent: .antigravity,
            detectedPath: "/Users/me/.local/share/mise/shims/agy",
            customPath: customPaths[.antigravity],
            accountState: .signedIn(nil),
          ),
        ]
      }
      $0.onboardingRecommendations.recommendWithLocalAgent = { agent, override, _, _ in
        capturedCall.setValue((agent, override))
        return expected
      }
    }
    store.exhaustivity = .off

    await store.send(.chosenLocalAIAgentBinaryResponse(.claudeCode, "/custom/bin/claude"))
    await store.skipReceivedActions()
    await store.send(.localAIAgentModelChanged(.claudeCode, "opus"))
    await store.send(.localAIAgentEffortChanged(.claudeCode, "high"))
    #expect(store.state.customLocalAIAgentPaths[.claudeCode] == "/custom/bin/claude")
    #expect(store.state.customLocalAIAgentModels[.claudeCode] == "opus")
    #expect(store.state.customLocalAIAgentEfforts[.claudeCode] == "high")
    #expect(store.state.availableLocalAIAgentStatuses.count == 3)
    #expect(store.state.availableLocalAIAgentStatuses[0].accountState == .signedIn("dev@example.com"))

    await store.send(.recommendationAppToggled(antigravity.bundleIdentifier))
    await store.send(.localAIAgentRecommendationButtonTapped(.claudeCode))
    await store.skipReceivedActions()

    #expect(capturedCall.value?.0 == .claudeCode)
    #expect(capturedCall.value?.1 == OnboardingLocalAIAgentOverride(
      binaryPath: "/custom/bin/claude",
      model: "opus",
      effort: "high",
    ))
    #expect(store.state.aiRecommendation == expected)
    #expect(!store.state.isGeneratingRecommendation)
    #expect(store.state.activeLocalAIAgent == nil)
  }

  @Test
  func `guided practice steps through folded Explore More exercises forward, backward, and skips cleanly`() async {
    let profile = Profile(name: "Default", workspaces: [Workspace(name: "Code")])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = OnboardingFeature.State()
    state.draft = config
    state.baseline = config
    state.step = .switching
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    let store = TestStore(initialState: state) {
      OnboardingFeature()
    } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.guidedPracticeStarted)
    await store.skipReceivedActions()
    #expect(store.state.guidedPracticeExerciseIndex == 0)
    #expect(store.state.liveTrial?.exercise == OnboardingLiveExercise.guidedSequence[0])

    await store.send(.guidedPracticeNext)
    await store.skipReceivedActions()
    #expect(store.state.guidedPracticeExerciseIndex == 1)
    #expect(store.state.liveTrial?.exercise == OnboardingLiveExercise.guidedSequence[1])

    await store.send(.guidedPracticePrevious)
    await store.skipReceivedActions()
    #expect(store.state.guidedPracticeExerciseIndex == 0)

    await store.send(.guidedPracticePrevious)
    #expect(store.state.guidedPracticeExerciseIndex == nil)
    #expect(store.state.liveTrial == nil)

    await store.send(.guidedPracticeStarted)
    await store.skipReceivedActions()
    await store.send(.guidedPracticeSkipped)
    #expect(store.state.guidedPracticeExerciseIndex == nil)
    #expect(store.state.liveTrial == nil)
    #expect(store.state.step == .finish)
  }

  @Test
  func `centered practice HUD suspends global hotkeys and restores them when entering corner practice`() async {
    let store = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }

    await store.send(.practiceHUDCenteredChanged(true)) {
      $0.isPracticeHUDCentered = true
    }
    await store.receive {
      guard case .delegate(.shortcutRecordingChanged(true)) = $0 else { return false }
      return true
    }

    await store.send(.practiceHUDCenteredChanged(false)) {
      $0.isPracticeHUDCentered = false
    }
    await store.receive {
      guard case .delegate(.shortcutRecordingChanged(false)) = $0 else { return false }
      return true
    }
  }

  @Test
  func `external AI prompt includes per-app open window counts for multi-window awareness`() {
    let chatgpt = MacApp(bundleIdentifier: "com.openai.chat", name: "ChatGPT")
    let figma = MacApp(bundleIdentifier: "com.figma.Desktop", name: "Figma")
    let prompt = OnboardingRecommendationClient.liveValue.makeExternalPrompt(
      [chatgpt, figma],
      OnboardingRecommendationContext(
        role: "Development",
        recurringWork: "",
        contextStyle: .focused,
        prefersScratchpads: true,
        displays: [],
        userSelectedApps: true,
        openWindowCountsByBundleID: [
          chatgpt.bundleIdentifier: 3,
          figma.bundleIdentifier: 1,
        ],
      ),
    )

    #expect(prompt.contains("com.openai.chat | ChatGPT | role: ai-assistant | 3 open windows (multi-window)"))
    #expect(prompt.contains("com.figma.Desktop | Figma | role: design | 1 open window"))
  }

  @Test
  func `external AI parser accepts fenced JSON and rejects duplicate app placements`() throws {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let messages = MacApp(bundleIdentifier: "com.apple.MobileSMS", name: "Messages")
    let response = """
      Here is the result:
      ```json
      {
        "workspaces": [
          {
            "name": "Build",
            "kind": "workspace",
            "bundleIdentifiers": ["com.apple.dt.Xcode"]
          },
          {
            "name": "Team pulse",
            "kind": "workspace",
            "bundleIdentifiers": ["com.apple.MobileSMS"]
          },
          {
            "name": "Quick question",
            "kind": "scratchpad",
            "bundleIdentifiers": ["com.apple.dt.Xcode"]
          }
        ]
      }
      ```
      """

    let recommendation = try OnboardingRecommendationClient.liveValue.parseExternalResponse(
      response,
      [xcode, messages],
    )

    #expect(recommendation.workspaces.map(\.name) == ["Build", "Team pulse", "Quick question"])
    #expect(recommendation.assignments == [
      .init(bundleIdentifier: messages.bundleIdentifier, workspaceName: "Team pulse")
    ])
  }

  @Test
  func `AI recommendations keep scratchpads to one app`() throws {
    let xcode = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let terminal = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let notes = MacApp(bundleIdentifier: "com.apple.Notes", name: "Notes")
    let response = """
      {
        "workspaces": [
          {"name":"Build","kind":"workspace","bundleIdentifiers":["com.apple.dt.Xcode"]},
          {"name":"Research","kind":"workspace","bundleIdentifiers":["com.apple.Safari"]},
          {"name":"Quick tool","kind":"scratchpad","bundleIdentifiers":["com.apple.Terminal","com.apple.Notes"]}
        ]
      }
      """

    let recommendation = try OnboardingRecommendationClient.liveValue.parseExternalResponse(
      response,
      [xcode, safari, terminal, notes],
    )

    #expect(recommendation.assignments.contains(
      .init(bundleIdentifier: terminal.bundleIdentifier, workspaceName: "Quick tool")
    ))
    #expect(!recommendation.assignments.contains(where: {
      $0.bundleIdentifier == notes.bundleIdentifier
    }))
  }

  @Test
  func `apply accepts a restored session profile without discarding the draft`() async {
    let profile = Profile(name: "Default")
    let baseline = AppConfig(profiles: [profile])
    var latest = baseline
    latest.activeProfileId = profile.id
    var draft = latest
    draft.profiles[0].workspaces.append(Workspace(name: "Build"))
    draft.settings.focus.focusFollowsMouse = true
    let completions = LockIsolated(0)

    var initialState = AppFeature.State()
    initialState.$config.withLock { $0 = latest }
    initialState.onboarding.baseline = baseline
    initialState.onboarding.draft = draft
    initialState.onboarding.isPresented = true
    initialState.onboarding.mode = .review
    let store = TestStore(initialState: initialState) {
      AppFeature()
    } withDependencies: {
      $0.onboardingProgress.complete = { completions.withValue { $0 += 1 } }
    }
    store.exhaustivity = .off

    await store.send(.onboarding(.applyButtonTapped))
    #expect(store.state.onboarding.alert != nil)
    await store.send(.onboarding(.alert(.presented(.confirmApply))))
    await store.receive(\.onboarding.configurationApplied)
    await store.finish()

    #expect(store.state.config == draft)
    #expect(!store.state.onboarding.configurationConflict)
    #expect(!store.state.onboarding.isApplying)
    #expect(!store.state.onboarding.isPresented)
    #expect(store.state.onboarding.dismissalRequest == 1)
    #expect(completions.value == 1)
  }

  @Test(arguments: [false, true])
  func `resume compares saved settings independently of the session profile`(settingsChanged: Bool) async {
    let profile = Profile(name: "Default", workspaces: [Workspace(name: "Build")])
    let baseline = AppConfig(profiles: [profile])
    var latest = baseline
    latest.activeProfileId = profile.id
    if settingsChanged {
      latest.settings.layout.gapInner += 1
    }
    var draft = baseline
    draft.profiles[0].name = "My setup"
    draft.settings.focus.focusFollowsMouse = true
    let progress = OnboardingProgress(
      baseline: OnboardingConfigSnapshot(baseline),
      demoActiveWorkspaceID: profile.workspaces.first?.id,
      demoBorrowed: false,
      demoFullscreenZoomed: [:],
      demoLayoutMode: .tiled,
      demoLayoutTree: nil,
      draft: OnboardingConfigSnapshot(draft),
      liveSetupRequested: true,
      contextStyle: .focused,
      practices: [],
      prefersScratchpads: true,
      recurringWork: "",
      roleDescription: "",
      step: .finish,
    )
    let store = TestStore(initialState: OnboardingFeature.State()) {
      OnboardingFeature()
    } withDependencies: {
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off

    await store.send(.preparationResponse(OnboardingPreparation(
      apps: [],
      config: latest,
      displays: [],
      hasAccessibility: true,
      hasScreenRecording: true,
      mode: .review,
      progress: progress,
      requestsPresentation: true,
    )))
    await store.finish()

    if settingsChanged {
      #expect(store.state.baseline == latest)
      #expect(store.state.draft.profiles[0].name == "Default")
      #expect(store.state.step == .welcome)
    } else {
      #expect(store.state.baseline == baseline)
      #expect(store.state.draft == draft)
      #expect(store.state.step == .finish)
    }
  }

  @Test
  func `apply refuses to overwrite A config changed outside onboarding`() async {
    let baselineWorkspace = Workspace(name: "Focus")
    let baselineProfile = Profile(name: "Default", workspaces: [baselineWorkspace])
    let baseline = AppConfig(profiles: [baselineProfile], activeProfileId: baselineProfile.id)
    var draft = baseline
    draft.profiles[0].name = "Guided Setup"
    var latest = baseline
    latest.profiles[0].name = "Edited in config.toml"

    var initialState = AppFeature.State()
    initialState.$config.withLock { $0 = latest }
    initialState.onboarding.baseline = baseline
    initialState.onboarding.draft = draft
    let store = TestStore(initialState: initialState) {
      AppFeature()
    }
    store.exhaustivity = .off

    await store.send(.onboarding(.delegate(.applyRequested(
      baseline: baseline,
      draft: draft,
    ))))
    await store.receive {
      guard case .onboarding(.configurationConflictDetected(let received)) = $0 else {
        return false
      }
      return received == latest
    }

    #expect(store.state.config == latest)
    #expect(store.state.onboarding.configurationConflict)
    #expect(store.state.onboarding.conflictingConfig == latest)
  }

  @Test
  func `editing workspaces during guided practice resumes at the exact exercise`() async throws {
    let app = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)

    var state = OnboardingFeature.State()
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    state.step = .switching
    state.draft = config
    state.baseline = config
    let sharedIndex = try #require(OnboardingLiveExercise.guidedSequence.firstIndex(of: .sharedApps))
    state.guidedPracticeExerciseIndex = sharedIndex
    state.liveTrial = OnboardingLiveTrial(id: UUID(), exercise: .sharedApps)

    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
      $0.runningApps.current = { [app] }
    }
    store.exhaustivity = .off

    await store.send(.editWorkspacesFromPracticeTapped)
    #expect(store.state.step == .workspaces)
    #expect(store.state.guidedPracticeExerciseIndex == nil)
    #expect(store.state.pausedGuidedPracticeExerciseIndex == sharedIndex)
    #expect(store.state.pausedGuidedPracticeExercise == .sharedApps)

    await store.send(.resumeGuidedPracticeButtonTapped)
    await store.skipReceivedActions()
    #expect(store.state.step == .switching)
    #expect(store.state.guidedPracticeExerciseIndex == sharedIndex)
    #expect(store.state.pausedGuidedPracticeExerciseIndex == nil)
    #expect(store.state.liveTrial?.exercise == .sharedApps)
  }

  @Test
  func `guided practice restores active exercise after screen recording relaunch`() async throws {
    let app = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(app)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    let alwaysOnTopIndex = try #require(OnboardingLiveExercise.guidedSequence.firstIndex(of: .alwaysOnTop))

    let savedProgress = LockIsolated<OnboardingProgress?>(nil)
    var initialState = OnboardingFeature.State()
    initialState.isPresented = true
    initialState.liveSetupRequested = true
    initialState.hasAccessibility = true
    initialState.hasScreenRecording = false
    initialState.step = .switching
    initialState.draft = config
    initialState.baseline = config
    initialState.guidedPracticeExerciseIndex = alwaysOnTopIndex
    initialState.liveTrial = OnboardingLiveTrial(id: UUID(), exercise: .alwaysOnTop)
    initialState.completedLiveExercises = [.stackGroups, .swap]

    let beforeRelaunch = TestStore(initialState: initialState) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { progress in savedProgress.setValue(progress) }
      $0.onboardingProgress.requestResumeAfterRelaunch = { }
      $0.screenRecording.requestAccess = { }
      $0.screenRecording.openSettings = { }
    }
    beforeRelaunch.exhaustivity = .off

    await beforeRelaunch.send(.grantScreenRecordingButtonTapped)
    await beforeRelaunch.finish()
    #expect(savedProgress.value?.guidedPracticeExerciseIndex == alwaysOnTopIndex)
    #expect(savedProgress.value?.completedLiveExercises == [.stackGroups, .swap])

    let afterRelaunch = TestStore(initialState: OnboardingFeature.State()) { OnboardingFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
      $0.runningApps.current = { [app] }
    }
    afterRelaunch.exhaustivity = .off

    await afterRelaunch.send(.preparationResponse(OnboardingPreparation(
      apps: [app],
      config: config,
      displays: [],
      hasAccessibility: true,
      hasScreenRecording: true,
      mode: .review,
      progress: savedProgress.value,
      requestsPresentation: true,
    )))
    await afterRelaunch.skipReceivedActions()

    #expect(afterRelaunch.state.step == .switching)
    #expect(afterRelaunch.state.guidedPracticeExerciseIndex == alwaysOnTopIndex)
    #expect(afterRelaunch.state.liveTrial?.exercise == .alwaysOnTop)
    #expect(afterRelaunch.state.completedLiveExercises == [.stackGroups, .swap])
  }

  @Test
  func `live trial temporarily enables required settings and restores them on exit`() async throws {
    let appA = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let appB = MacApp(bundleIdentifier: "com.apple.Notes", name: "Notes")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(appA), AppAssignment(appB)])
    let profile = Profile(name: "Default", workspaces: [workspace])
    var config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    config.settings.focus.mouseFollowsFocus = false
    config.settings.focus.focusFollowsMouse = false

    var state = OnboardingFeature.State()
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    state.step = .switching
    state.draft = config
    state.baseline = config
    state.runningApps = [appA, appB]
    let mffIndex = try #require(OnboardingLiveExercise.guidedSequence.firstIndex(of: .mouseFollowsFocus))
    state.guidedPracticeExerciseIndex = mffIndex

    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
      $0.runningApps.current = { [appA, appB] }
    }
    store.exhaustivity = .off

    await store.send(.liveTrialOpened(.mouseFollowsFocus))
    #expect(store.state.draft.settings.focus.mouseFollowsFocus == true)
    #expect(store.state.temporaryTrialRestore?.mouseFollowsFocus == false)

    // Enabling "Keep MFF enabled" persists MFF even after advancing to FFM.
    await store.send(.liveTrialKeepTemporarySettingToggled(true))
    #expect(store.state.draft.settings.focus.mouseFollowsFocus == true)
    #expect(store.state.temporaryTrialRestore == nil)

    // Turning "Keep MFF enabled" back off marks it for restoration on exit again.
    await store.send(.liveTrialKeepTemporarySettingToggled(false))
    #expect(store.state.temporaryTrialRestore?.mouseFollowsFocus == false)

    // Advancing to FFM restores MFF back to false and temporarily enables FFM.
    await store.send(.guidedPracticeNext)
    await store.skipReceivedActions()
    #expect(store.state.draft.settings.focus.mouseFollowsFocus == false)
    #expect(store.state.draft.settings.focus.focusFollowsMouse == true)
    #expect(store.state.temporaryTrialRestore?.focusFollowsMouse == false)

    // Skipping practice restores FFM back to false too.
    await store.send(.guidedPracticeSkipped)
    #expect(store.state.draft.settings.focus.focusFollowsMouse == false)
    #expect(store.state.temporaryTrialRestore == nil)
  }

  @Test
  func `compact display recommendation prompt and reconciler cap simultaneous tiles at 3`() throws {
    let ide = MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let term = MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let ai = MacApp(bundleIdentifier: "com.openai.chat", name: "ChatGPT")
    let sim = MacApp(bundleIdentifier: "com.apple.iphonesimulator", name: "Simulator")
    let notes = MacApp(bundleIdentifier: "com.apple.Notes", name: "Notes")
    let apps = [ide, term, ai, sim, notes]
    let compactDisplay = OnboardingRecommendationDisplay(
      name: "Built-in Retina Display",
      usableWidth: 1512,
      usableHeight: 944,
      isPrimary: true,
    )
    let context = OnboardingRecommendationContext(
      role: "Developer",
      recurringWork: "Coding",
      contextStyle: .focused,
      prefersScratchpads: false,
      displays: [compactDisplay],
      userSelectedApps: true,
      openWindowsByBundleID: [
        ide.bundleIdentifier: [
          OnboardingOpenWindowInfo(width: 1512, height: 944, displayName: "Built-in Retina Display"),
          OnboardingOpenWindowInfo(width: 1400, height: 900, displayName: "Built-in Retina Display"),
        ],
        term.bundleIdentifier: [
          OnboardingOpenWindowInfo(width: 720, height: 600, displayName: "Built-in Retina Display")
        ],
      ],
    )

    let prompt = OnboardingRecommendationClient.liveValue.makeExternalPrompt(apps, context)
    #expect(prompt.contains("1512×944 pt"))
    #expect(prompt.contains("Built-in Retina Display"))
    #expect(prompt.contains("<= 3"))

    let raw = """
      {
        "workspaces": [
          {
            "name": "Code",
            "kind": "workspace",
            "symbolIconName": "hammer",
            "bundleIdentifiers": [
              "com.apple.dt.Xcode",
              "com.apple.Terminal",
              "com.openai.chat",
              "com.apple.iphonesimulator"
            ],
            "stackGroups": [],
            "floatingBundleIdentifiers": []
          },
          {
            "name": "Notes",
            "kind": "workspace",
            "symbolIconName": "doc.text",
            "bundleIdentifiers": ["com.apple.Notes"],
            "stackGroups": [],
            "floatingBundleIdentifiers": []
          }
        ],
        "sharedBundleIdentifiers": [],
        "workspaceChains": []
      }
      """
    let parsed = try OnboardingRecommendationClient.liveValue.parseExternalResponse(raw, apps)
    let reconciled = reconcileRecommendation(parsed, apps: apps, context: context)
    let codeWorkspace = try #require(reconciled.workspaces.first(where: { $0.name == "Code" }))
    let codeApps = [ide, term, ai, sim]
    let stacked = Set(codeWorkspace.stackGroups.flatMap(\.self))
    let counts = context.effectiveOpenWindowCountsByBundleID
    let unstackedTiles = codeApps
      .filter { !stacked.contains($0.bundleIdentifier) }
      .reduce(0) { $0 + max(1, counts[$1.bundleIdentifier] ?? 1) }
    let simultaneousTiles = codeWorkspace.stackGroups.count + unstackedTiles
    #expect(simultaneousTiles <= 3)
  }

  @MainActor
  @Test
  func `unconfigured structural exercises do not mutate user config and configured profile switch has no conflict`() async throws {
    let app = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let workspace = Workspace(name: "Work", apps: [AppAssignment(app)])
    let originalProfile = Profile(name: "Default", workspaces: [workspace])
    let singleProfileConfig = AppConfig(profiles: [originalProfile], activeProfileId: originalProfile.id)

    #expect(!OnboardingLiveExercise.guidedSequence.contains(.keepPosition))
    #expect(!OnboardingLiveExercise.guidedSequence.contains(.shortcut))
    #expect(!OnboardingLiveExercise.guidedSequence.contains(.commandLine))
    #expect(!OnboardingLiveExercise.guidedSequence.contains(.hook))
    #expect(!OnboardingLiveExercise.guidedSequence.contains(.feedback))

    let before = OnboardingExerciseSnapshot(
      workspace: workspace.id,
      profile: originalProfile.id,
      display: nil,
      displays: [],
      activeWorkspaces: [:],
      layout: nil,
      zoomed: [],
      windows: [:],
      focused: nil,
      pointer: .zero,
      pointerDrivenFocusRevision: 0,
      borrowed: nil,
      borrowedWindows: [],
      sharedWindows: [],
      mirroredWindows: [],
      visibleWorkspaceWindows: [],
      chainMembers: [],
    )

    var singleState = AppFeature.State()
    singleState.$config.withLock { $0 = singleProfileConfig }
    singleState.onboarding.isPresented = true
    singleState.onboarding.liveSetupRequested = true
    singleState.onboarding.hasAccessibility = true
    singleState.onboarding.step = .switching
    singleState.onboarding.draft = singleProfileConfig
    singleState.onboarding.baseline = singleProfileConfig
    singleState.onboarding.runningApps = [app]

    for exercise: OnboardingLiveExercise in [.scratchpad, .sharedApps, .switchProfile, .workspaceChain] {
      let index = try #require(OnboardingLiveExercise.guidedSequence.firstIndex(of: exercise))
      singleState.onboarding.guidedPracticeExerciseIndex = index
      let store = liveSetupStore(singleState, app: app)
      await store.send(.onboarding(.liveTrialOpened(exercise)))
      await store.receive(\.onboarding.liveTrialConfigurationRefreshed)
      await store.finish()
      let id = try #require(store.state.onboarding.liveTrial?.id)
      await store.send(.onboarding(.liveTrialRead(id, before)))
      #expect(store.state.onboarding.liveTrial?.exercise == exercise)
      #expect(store.state.onboarding.isGuidedOverviewOnly)
      #expect(store.state.onboarding.temporaryTrialRestore == nil)
      #expect(store.state.onboarding.draft == singleProfileConfig)
      #expect(store.state.config == singleProfileConfig)
      #expect(store.state.config.profiles.count == 1)
      #expect(store.state.config.sharedApps.isEmpty)
    }

    // When two real profiles are configured, switching profile during live practice causes no conflict.
    let deskProfile = Profile(name: "Desk", workspaces: [Workspace(name: "Desk Work", apps: [AppAssignment(app)])])
    let twoProfileConfig = AppConfig(profiles: [originalProfile, deskProfile], activeProfileId: originalProfile.id)
    var appState = AppFeature.State()
    appState.$config.withLock { $0 = twoProfileConfig }
    appState.onboarding.isPresented = true
    appState.onboarding.liveSetupRequested = true
    appState.onboarding.hasAccessibility = true
    appState.onboarding.step = .switching
    appState.onboarding.draft = twoProfileConfig
    appState.onboarding.baseline = twoProfileConfig
    appState.onboarding.runningApps = [app]
    let switchProfileIndex = try #require(OnboardingLiveExercise.guidedSequence.firstIndex(of: .switchProfile))
    appState.onboarding.guidedPracticeExerciseIndex = switchProfileIndex

    let store = liveSetupStore(appState, app: app)
    await store.send(.onboarding(.liveTrialOpened(.switchProfile)))
    await store.receive(\.onboarding.liveTrialConfigurationRefreshed)
    await store.finish()
    let trialID = try #require(store.state.onboarding.liveTrial?.id)
    await store.send(.onboarding(.liveTrialRead(trialID, before)))
    await store.send(.onboarding(.liveTrialArmed))
    #expect(store.state.onboarding.liveTrial?.before == before)
    await store.send(.onboarding(.liveTrialProfileSelected(deskProfile.id)))
    await store.receive { action in
      guard case .activateProfile(let id, let focus, _) = action else { return false }
      return id == deskProfile.id && focus == nil
    }
    await store.finish()
    #expect(store.state.config.activeProfileId == deskProfile.id)
    #expect(store.state.onboarding.baseline.activeProfileId == deskProfile.id)
    #expect(store.state.onboarding.draft.activeProfileId == deskProfile.id)
    await store.send(.onboarding(.guidedPracticeNext))
    await store.receive(\.onboarding.liveTrialOpened)
    await store.receive(\.onboarding.liveTrialConfigurationRefreshed)
    await store.finish()
    #expect(store.state.onboarding.liveTrial?.exercise == OnboardingLiveExercise.guidedSequence[switchProfileIndex + 1])
    #expect(!store.state.onboarding.configurationConflict)
    #expect(store.state.config.profiles.count == 2)
  }

  // MARK: Private

  private func liveSetupStore(_ state: AppFeature.State, app: MacApp) -> TestStoreOf<AppFeature> {
    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.uuid = .incrementing
      $0.onboardingProgress.save = { _ in }
      $0.runningApps.current = { [app] }
      $0.borrowChord.setArmed = { _ in }
      $0.displays.current = { nil }
      $0.displays.all = { [] }
      $0.continuousClock = TestClock()
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
    }
    store.exhaustivity = .off
    return store
  }

}
