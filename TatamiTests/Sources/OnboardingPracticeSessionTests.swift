// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct OnboardingPracticeSessionTests {

  // MARK: Internal

  @Test
  func `practice requires live consent and verifies layout and focus on the same windows`() async throws {
    let state = initialState()
    let host = try #require(state.practiceWorkspaces.first?.id)
    let first = WindowKey(pid: 1, windowID: 11, bundleId: "editor")
    let second = WindowKey(pid: 2, windowID: 22, bundleId: "notes")
    let tree = BSPNode<WindowKey>.branch(.init(split: .vertical, ratio: 0.5, left: .leaf(first), right: .leaf(second)))
    let area = CGRect(x: 0, y: 0, width: 1200, height: 800)
    let before = OnboardingLiveLayoutSample(
      request: .init(workspaceID: host, tree: tree),
      frames: tree.frames(in: area, gap: 0),
    )
    let start = PracticeSnapshot(host: host, layout: before, focused: first)
    var noConsent = state
    noConsent.liveSetupRequested = false
    let blocked = TestStore(initialState: noConsent) { OnboardingFeature() }
    await blocked.send(.practice(.tryButtonTapped(start)))
    #expect(!blocked.state.practice.isTrying)

    let store = TestStore(initialState: state) { OnboardingFeature() }
    store.exhaustivity = .off
    await store.send(.practice(.tryButtonTapped(start)))
    #expect(store.state.practice.isTrying)
    let flipped = tree.applying(.toggleOrientation(branchPath: []))
    let request = OnboardingLiveLayoutRequest(workspaceID: host, tree: flipped)
    var current = start
    current.layout = OnboardingLiveLayoutSample(request: request, frames: before.frames)
    await store.send(.practice(.snapshotChanged(current)))
    #expect(store.state.practice.completion == nil)

    current.layout = OnboardingLiveLayoutSample(request: request, frames: flipped.frames(in: area, gap: 0))
    current.isSettling = true
    await store.send(.practice(.snapshotChanged(current)))
    #expect(store.state.practice.completion == nil)
    current.isSettling = false
    await store.send(.practice(.snapshotChanged(current)))
    await store.receive(\.liveLayoutLessonEnded)
    #expect(store.state.practice.completion?.lesson.topic == .layout)
    #expect(store.state.practice.lesson == .focusing(host: host, windows: [first, second], from: first))
    await store.send(.practice(.continueButtonTapped))
    #expect(store.state.practice.completion == nil)
    await store.send(.practice(.tryButtonTapped(current)))
    current.focused = WindowKey(pid: 3, windowID: 33, bundleId: "unrelated")
    await store.send(.practice(.snapshotChanged(current)))
    #expect(store.state.practice.completion == nil)
    current.focused = second
    await store.send(.practice(.snapshotChanged(current)))
    #expect(store.state.practice.completion?.lesson.topic == .focus)
    #expect(store.state.practice.lesson == .switching(from: host))
  }

  @Test
  func `retrying a Borrow returns the practice workspace before showing it again`() async throws {
    let state = initialState()
    let first = try #require(state.practiceWorkspaces.first?.id)
    let second = try #require(state.practiceWorkspaces.last?.id)
    let store = TestStore(initialState: state) { OnboardingFeature() }
    store.exhaustivity = .off

    let initial = PracticeSnapshot(host: first)
    let switched = PracticeSnapshot(host: second)
    await store.send(.practice(.skipButtonTapped(initial)))
    await store.receive(\.liveLayoutLessonEnded)
    await store.send(.practice(.tryButtonTapped(initial)))
    await store.send(.practice(.snapshotChanged(switched)))
    #expect(store.state.practice.originalWorkspace == first)
    #expect(store.state.practice.lesson == .borrowing(previous: first))
    await store.send(.practice(.continueButtonTapped))
    await store.send(.practice(.tryButtonTapped(switched)))
    await store.send(.practice(.snapshotChanged(PracticeSnapshot(host: second, borrowedWorkspace: first))))
    #expect(store.state.practice.lesson == .returning(host: second))
    await store.send(.practice(.retryButtonTapped))
    await store.receive { action in
      guard case .liveReturnTapped(let host) = action else { return false }
      return host == second
    }
    #expect(store.state.practice.lesson == .borrowing(previous: first))
    #expect(store.state.practice.completion == nil)
    #expect(!store.state.practice.isTrying)
    await store.send(.practice(.previousButtonTapped(switched)))
    #expect(store.state.practice.lesson == .switching(from: first))
  }

  @Test
  func `the accessibility lesson offers relaunch only after requesting permission`() async {
    var state = initialState()
    state.hasAccessibility = false
    state.step = .environment
    let events = LockIsolated<[String]>([])
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.onboardingProgress.save = { _ in events.withValue { $0.append("save") } }
      $0.onboardingProgress.requestResumeAfterRelaunch = { events.withValue { $0.append("resume") } }
      $0.accessibility.requestAccess = { events.withValue { $0.append("prompt") } }
      $0.accessibility.openSettings = { events.withValue { $0.append("open") } }
    }
    #expect(!store.state.didRequestAccessibility)
    await store.send(.grantAccessibilityButtonTapped) { $0.didRequestAccessibility = true }
    await store.finish()
    #expect(events.value == ["save", "resume", "prompt", "open"])
  }

  @Test
  func `live trial observation waits for its read and stops with the subscription`() async {
    var state = initialState()
    let id = UUID()
    state.liveTrial = OnboardingLiveTrial(id: id, exercise: .borrow)
    let clock = TestClock()
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.continuousClock = clock
    }
    let started = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let reads = LockIsolated(0)
    let observation = await store.send(.liveTrialObservationStarted(id) {
      reads.withValue { $0 += 1 }
      started.continuation.finish()
      for await _ in release.stream { }
      return true
    })
    for await _ in started.stream { }
    await clock.advance(by: .seconds(1))
    #expect(reads.value == 1)
    release.continuation.finish()
    await clock.advance(by: .milliseconds(350))
    #expect(reads.value == 2)
    await observation.cancel()
    await clock.advance(by: .seconds(1))
    #expect(reads.value == 2)
  }

  @Test
  func `only the current CLI exercise can copy the command for its own target`() async throws {
    var state = initialState()
    let id = UUID()
    let command = "tatami workspace activate"
    let first = try #require(state.practiceWorkspaces.first?.id)
    let second = try #require(state.practiceWorkspaces.last?.id)
    let snapshot = sample(host: first)
    var trial = OnboardingLiveTrial(id: id, exercise: .commandLine)
    trial.latest = snapshot
    state.liveTrial = trial
    let copied = LockIsolated<[String]>([])
    let store = TestStore(initialState: state) { OnboardingFeature() } withDependencies: {
      $0.cliInstaller.workspaceActivationCommand = { "\(command) \($0.uuidString)" }
      $0.clipboard.writeString = { text in
        copied.withValue { $0.append(text) }
        return true
      }
    }

    await store.send(.liveTrialCommandCopyButtonTapped(id))
    #expect(copied.value.isEmpty)
    await store.send(.liveTrialArmed) { $0.liveTrial?.before = snapshot }
    await store.send(.liveTrialCommandCopyButtonTapped(UUID()))
    #expect(copied.value.isEmpty)
    await store.send(.liveTrialCommandCopyButtonTapped(id)) { $0.liveTrial?.copiedCommand = true }
    #expect(copied.value == ["\(command) \(second.uuidString)"])
  }

  @Test
  func `visible workspaces cannot be selected as Borrow targets`() async throws {
    var state = initialState()
    let id = UUID()
    let first = try #require(state.practiceWorkspaces.first?.id)
    let second = try #require(state.practiceWorkspaces.last?.id)
    var snapshot = sample(host: first)
    snapshot.activeWorkspaces["Other"] = second
    var trial = OnboardingLiveTrial(id: id, exercise: .borrow)
    trial.latest = snapshot
    state.liveTrial = trial
    #expect(!state.canStartLiveTrial)
    snapshot.activeWorkspaces["Other"] = nil
    state.liveTrial?.latest = snapshot
    #expect(state.canStartLiveTrial)
    let store = TestStore(initialState: state) { OnboardingFeature() }
    await store.send(.liveTrialArmed) { $0.liveTrial?.before = snapshot }
    #expect(store.state.trialBorrowTarget == second)
    await store.send(.liveTrialBorrowSelectionChanged(id, first))
    #expect(store.state.trialBorrowTarget == second)
    await store.send(.liveTrialBorrowSelectionChanged(id, second)) {
      $0.liveTrial?.selectedBorrowWorkspace = second
    }
  }

  // MARK: Private

  private func initialState() -> OnboardingFeature.State {
    let editor = Workspace(name: "Editor", apps: [AppAssignment(bundleIdentifier: "editor", name: "Editor")])
    let notes = Workspace(name: "Notes", apps: [AppAssignment(bundleIdentifier: "notes", name: "Notes")])
    let profile = Profile(name: "Practice", workspaces: [editor, notes])
    var state = OnboardingFeature.State()
    state.draft = AppConfig(profiles: [profile], activeProfileId: profile.id)
    state.baseline = state.draft
    state.isPresented = true
    state.liveSetupRequested = true
    state.step = .switching
    return state
  }

  private func sample(host: Workspace.ID) -> OnboardingExerciseSnapshot {
    OnboardingExerciseSnapshot(
      workspace: host,
      profile: nil,
      display: "Main",
      displays: ["Main"],
      activeWorkspaces: ["Main": host],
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
  }

}
