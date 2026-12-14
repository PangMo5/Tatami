// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Dependencies
import Foundation
import Testing
@testable import TatamiKit

struct OnboardingLiveExerciseTests {

  // MARK: Internal

  @Test
  func `the Welcome tour covers the standalone exercises and integrates the input lessons`() {
    let exercises: [OnboardingLiveExercise] = OnboardingTourChapter.allCases.flatMap(\.scenes).compactMap { scene in
      if case .exercise(let exercise) = scene {
        return exercise
      }
      return nil
    }
    let expected = Set(OnboardingLiveExercise.allCases).subtracting([.feedback, .shortcut, .gesture, .unzoom])
    #expect(Set(exercises) == expected)
    #expect(exercises.count == expected.count)
    #expect(OnboardingLiveExercise.exercises(for: .controlsAndAutomation).contains(.feedback))
  }

  @Test
  func `the Welcome drag selects the native drop zone and lands in its promised half`() {
    #expect(OnboardingTourDrag.target(at: OnboardingTourDrag.grabPoint) == nil)
    #expect(OnboardingTourDrag.target(at: OnboardingTourDrag.hoverPoint) == .swap)
    #expect(OnboardingTourDrag.target(at: OnboardingTourDrag.releasePoint) == .left)
    let outline = OnboardingTourDrag.area(of: .outline, afterDrop: false)
    #expect(DropZone.swap.highlightRect(in: outline) == outline)
    let highlight = DropZone.left.highlightRect(in: outline)
    let draft = OnboardingTourDrag.area(of: .draft, afterDrop: true)
    let remaining = OnboardingTourDrag.area(of: .outline, afterDrop: true)
    #expect(highlight.minX == outline.minX)
    #expect(highlight.width == outline.width / 2)
    #expect(draft.minX == outline.minX)
    #expect(draft.width == remaining.width)
    #expect(draft.height == remaining.height)
    #expect(draft.maxX < remaining.minX)
  }

  @Test
  func `Welcome seeking resolves setup action result and restored layout at exact boundaries`() throws {
    let timeline = OnboardingTourTimeline()
    let start = timeline.position(in: .tiling)
    let scene = OnboardingTourScene.autoTile
    #expect(timeline.moment(at: start).scene == .autoTile)
    #expect(!timeline.moment(at: start).showsInput)
    #expect(timeline.moment(at: start + scene.inputTime).showsInput)
    #expect(!timeline.moment(at: start + scene.inputTime).showsSecondInput)
    #expect(timeline.moment(at: start + (scene.secondInputTime ?? 0)).showsSecondInput)
    #expect(!timeline.moment(at: start + scene.actionTime - 0.001).showsOutcome)
    #expect(timeline.moment(at: start + scene.actionTime).showsOutcome)
    let stackStart = start + scene.duration
    let stackScene = OnboardingTourScene.exercise(.stackGroups)
    #expect(timeline.moment(at: stackStart).scene == stackScene)
    #expect(!timeline.moment(at: stackStart).showsOutcome)
    #expect(timeline.moment(at: stackStart + stackScene.actionTime).showsOutcome)
    #expect(!timeline.moment(at: stackStart + stackScene.actionTime).hasReturned)
    let stackSwitch = try #require(stackScene.returnTime)
    #expect(timeline.moment(at: stackStart + stackSwitch - 0.01).pressesInput)
    #expect(timeline.moment(at: stackStart + stackSwitch).hasReturned)
    #expect(timeline.moment(at: stackStart + stackScene.duration).scene == .split)
    let zoom = try #require(timeline.entries.first { $0.scene == .exercise(.zoom) })
    let restore = try #require(zoom.scene.returnTime)
    #expect(timeline.moment(at: zoom.start + restore - 0.01).pressesInput)
    #expect(timeline.moment(at: zoom.start + restore).hasReturned)
    #expect(timeline.moment(at: timeline.duration + 1).scene == .continuing)
    #expect(timeline.milestones == timeline.milestones.sorted())
    #expect(!OnboardingTourTimeline(includeWindowGesture: false).entries.contains { $0.scene == .windowGesture })
  }

  @Test
  func `Welcome balances the resized rows in place then rebuilds the default columns`() throws {
    let timeline = OnboardingTourTimeline()
    let original = BSPNode<String>.branch(.init(split: .vertical, ratio: 0.5, left: .leaf("draft"), right: .leaf("outline")))
    func tree(_ exercise: OnboardingLiveExercise, after: Bool) throws -> BSPNode<String> {
      let entry = try #require(timeline.entries.first { $0.scene == .exercise(exercise) })
      let position = entry.start + (after ? entry.scene.actionTime : 0)
      return OnboardingTourLayout.sizingExample(from: original, at: timeline.moment(at: position))
    }
    let grown = try tree(.resize, after: true)
    let beforeBalance = try tree(.balance, after: false)
    let balanced = try tree(.balance, after: true)
    let beforeReset = try tree(.resetLayout, after: false)
    let reset = try tree(.resetLayout, after: true)
    #expect(grown == beforeBalance)
    #expect(balanced == original.applying(.toggleOrientation(branchPath: [])))
    #expect(balanced != grown)
    #expect(balanced == beforeReset)
    #expect(reset == original)
  }

  @Test
  func `guided input uses the same workspace and window bindings as settings`() {
    let gestures = AppSettings.Gestures.recommended
    #expect(gestures.binding(for: .nextWorkspace) == TrackpadGesture(fingerCount: 4, direction: .left))
    #expect(gestures.binding(for: .cycleNextWindow) == TrackpadGesture(fingerCount: 3, direction: .right))
    var custom = AppSettings.Gestures(threeFinger: .init(up: .nextWorkspace))
    #expect(custom.binding(for: .nextWorkspace) == TrackpadGesture(fingerCount: 3, direction: .up))
    #expect(custom.binding(for: .cycleNextWindow) == nil)
    custom.fourFinger.down = .cycleNextWindow
    #expect(custom.binding(for: .cycleNextWindow) == TrackpadGesture(fingerCount: 4, direction: .down))
    custom.threeFinger.up = .balanceLayout
    custom.fourFinger.down = .resetLayout
    #expect(custom.practiceGesture(for: .resetLayout) == nil)
    custom.enabled = true
    #expect(custom.practiceGesture(for: .balance) == TrackpadGesture(fingerCount: 3, direction: .up))
    #expect(custom.practiceGesture(for: .resetLayout) == TrackpadGesture(fingerCount: 4, direction: .down))

    let config = AppConfig(settings: AppSettings(shortcuts: .recommended))
    #expect(config.hotKeyBindings.first { $0.action == .switchToRecentWorkspace }?.hotKey.symbols == "⌃⌥⇧\\")
  }

  @Test
  func `Welcome uses native insertion zoom and gaps`() {
    let area = OnboardingTourLayout.workArea
    let gap = OnboardingTourLayout.gap
    let tree = BSPNode<String>.branch(.init(split: .vertical, ratio: 0.5, left: .leaf("draft"), right: .leaf("outline")))
    let inserted = OnboardingTourLayout.inserting("notes", near: "outline", in: tree)
    let frames = inserted.frames(in: area, gap: gap)
    let original = tree.frames(in: area, gap: gap)
    #expect(frames["draft"] == original["draft"])
    #expect(frames["outline"]?.width == original["outline"]?.width)
    #expect(frames["notes"]?.minY == (frames["outline"]?.maxY ?? 0) + gap)
    let zoomed = tree.presentationFrames(in: area, gap: gap, fullscreenZoomed: ["draft"])
    #expect(zoomed["draft"] == area)
    #expect(zoomed["outline"] == area)
    let flipped = tree.togglingSplit(at: "draft").frames(in: area, gap: gap)
    #expect(flipped["draft"]?.minY == area.minY)
    #expect(flipped["outline"]?.maxY == area.maxY)
  }

  @Test
  func `Welcome stack group keeps both windows in one tile without moving the draft`() throws {
    let area = OnboardingTourLayout.workArea
    let gap = OnboardingTourLayout.gap
    let writing = BSPNode<String>.branch(.init(split: .vertical, ratio: 0.5, left: .leaf("draft"), right: .leaf("outline")))
    let opened = OnboardingTourLayout.inserting("notes", near: "outline", in: writing)
    let stacked = OnboardingTourLayout.stacking(["outline", "notes"], in: opened)
    let paths = try #require(stacked.pathTo(window: "outline"))
    #expect(stacked.pathTo(window: "notes") == paths)
    #expect(Set(stacked.windows) == ["draft", "outline", "notes"])
    #expect(stacked.frames(in: area, gap: gap)["draft"] == opened.frames(in: area, gap: gap)["draft"])
    #expect(OnboardingTourChapter.tiling.scenes.contains(.exercise(.stackGroups)))
  }

  @Test
  func `stack groups live trial completes when two tiled windows share a stack`() throws {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let original = snapshot(first: first, second: second)
    let stackedTree = OnboardingTourLayout.stacking([first, second], in: try #require(original.layout))
    var stacked = original
    stacked.layout = stackedTree
    stacked.stackedWindows = [first.windowID, second.windowID]
    stacked.windows[first.windowID] = CGRect(x: 0, y: 0, width: 200, height: 100)
    stacked.windows[second.windowID] = CGRect(x: 0, y: 0, width: 200, height: 100)

    var trial = OnboardingLiveTrial(id: UUID(), exercise: .stackGroups)
    trial.before = original
    trial.latest = stacked
    #expect(!trial.completed)

    trial.observedInput = true
    #expect(trial.completed)
  }

  @MainActor
  @Test
  func `feedback live trial accepts workspace switching shortcuts`() async {
    let first = Workspace(name: "Write", apps: [AppAssignment(MacApp(bundleIdentifier: "a", name: "A"))])
    let second = Workspace(name: "Plan", apps: [AppAssignment(MacApp(bundleIdentifier: "b", name: "B"))])
    let profile = Profile(name: "Default", workspaces: [first, second])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var state = AppFeature.State()
    state.$config.withLock { $0 = config }
    state.onboarding.baseline = config
    state.onboarding.draft = config
    state.onboarding.isPresented = true
    state.onboarding.liveSetupRequested = true
    state.onboarding.hasAccessibility = true
    state.onboarding.step = .controlsAndAutomation

    let firstWindow = WindowKey(pid: 10, windowID: 1, bundleId: "a")
    let secondWindow = WindowKey(pid: 20, windowID: 2, bundleId: "b")
    var before = snapshot(first: firstWindow, second: secondWindow)
    before.workspace = first.id
    var trial = OnboardingLiveTrial(id: UUID(), exercise: .feedback)
    trial.before = before
    state.onboarding.liveTrial = trial

    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.displays.current = { nil }
      $0.displays.all = { [] }
      $0.continuousClock = TestClock()
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.hotKeys(.actionTriggered(.switchToNextWorkspace)))
    #expect(store.state.onboarding.liveTrial?.pending == true)
    #expect(store.state.onboarding.liveTrial?.observedInput == false)
    await store.receive(\.activation.activateNext)
    await store.send(.actionHUDPresented(ActionHUDPresentation(
      title: second.name,
      symbolIconName: "square.stack.3d.up",
      subtitle: nil,
      durationMs: 1200,
      position: state.config.settings.hud.position,
      size: state.config.settings.hud.size,
      display: nil,
    )))
    #expect(store.state.onboarding.liveTrial?.observedInput == true)
    await store.finish()
  }

  @Test
  func `FFM needs a pointer-driven focus event`() {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let original = snapshot(first: first, second: second)
    var moved = original
    moved.focused = second
    moved.pointer = CGPoint(x: 150, y: 50)
    var trial = OnboardingLiveTrial(id: UUID(), exercise: .focusFollowsMouse)
    trial.before = original
    trial.latest = moved

    #expect(!trial.completed)
    moved.pointerDrivenFocusRevision += 1
    trial.latest = moved
    #expect(trial.completed)
  }

  @Test(arguments: [
    OnboardingLiveExercise.shortcut,
    .gesture,
    .commandLine,
    .feedback,
  ])
  func `workspace changes need evidence of the chosen input`(exercise: OnboardingLiveExercise) {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let original = snapshot(first: first, second: second)
    var switched = original
    switched.workspace = UUID()
    var trial = OnboardingLiveTrial(id: UUID(), exercise: exercise)
    trial.before = original
    trial.latest = switched

    #expect(!trial.completed)
    trial.observedInput = true
    #expect(trial.completed)
    switched.visibleWorkspaceWindows = []
    trial.latest = switched
    #expect(!trial.completed)
  }

  @Test
  func `layout resize requires changed native window frames`() {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let original = snapshot(first: first, second: second)
    var resized = original
    resized.layout = original.layout?.applying(.setRatio(path: [], ratio: 0.6))
    var trial = OnboardingLiveTrial(id: UUID(), exercise: .resize)
    trial.before = original
    trial.observedInput = true
    trial.latest = resized

    #expect(!trial.completed)
    resized.windows[first.windowID]?.size.width = 120
    trial.latest = resized
    #expect(trial.completed)
  }

  @Test
  func `a satisfied layout trial only offers preparation and waits for an explicit edit`() throws {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let sample = snapshot(first: first, second: second)
    let tree = try #require(sample.layout)
    let area = CGRect(x: 0, y: 0, width: 1000, height: 700)
    let settings = AppSettings.Layout(autoBalance: .none)
    for exercise in [OnboardingLiveExercise.balance, .resetLayout] {
      let lesson = try #require(exercise.layoutLesson(for: tree, in: area, settings: settings))
      let edit = try #require(lesson.preparation)
      #expect(lesson.before == tree.applying(edit))
      #expect(lesson.after == tree)
      let prepared = try #require(exercise.layoutLesson(for: lesson.before, in: area, settings: settings))
      #expect(prepared.preparation == nil)
      #expect(prepared.after == tree)
    }
  }

  @MainActor
  @Test
  func `rounding metadata and minimum sizes cannot arm an invisible layout change`() throws {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let area = CGRect(x: 0, y: 0, width: 1000, height: 700)
    func columns(_ ratio: CGFloat) -> BSPNode<WindowKey> {
      .branch(.init(split: .vertical, ratio: ratio, preferredChild: .second, left: .leaf(first), right: .leaf(second)))
    }
    let settings = AppSettings.Layout(gapInner: 0)
    for exercise in [OnboardingLiveExercise.balance, .resetLayout] {
      for ratio: CGFloat in [0.498, 0.499, 0.5] {
        let lesson = try #require(exercise.layoutLesson(for: columns(ratio), in: area, settings: settings))
        #expect(lesson.preparation != nil)
        #expect(lesson.beforeFrames != lesson.afterFrames)
      }
      let visible = try #require(exercise.layoutLesson(for: columns(0.497), in: area, settings: settings))
      #expect(visible.preparation == nil)
    }
    // The first resize direction is clamped. The opposite direction works.
    var limits = AppSettings.Layout(gapInner: 0, appMinimumSizes: [.init(bundleIdentifier: first.bundleId, minWidth: 520)])
    let lesson = try #require(OnboardingLiveExercise.balance.layoutLesson(for: columns(0.5), in: area, settings: limits))
    #expect(lesson.beforeFrames[first]?.width == 660)
    #expect(lesson.afterFrames[first]?.width == 520)
    limits = AppSettings.Layout(gapInner: 0, appMinimumSizes: [
      .init(bundleIdentifier: first.bundleId, minWidth: 520),
      .init(bundleIdentifier: second.bundleId, minWidth: 480),
    ])
    #expect(OnboardingLiveExercise.balance.layoutLesson(for: columns(0.7), in: area, settings: limits) == nil)
  }

  @MainActor
  @Test(arguments: [OnboardingLiveExercise.balance, .resetLayout])
  func `an armed layout waits for native frames but an unrelated tree returns to preparation`(
    exercise: OnboardingLiveExercise
  ) async throws {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    var sample = snapshot(first: first, second: second)
    sample.layoutWorkArea = CGRect(x: 0, y: 0, width: 200, height: 100)
    sample.layout = sample.layout?.applying(.setRatio(path: [], ratio: 0.7))
    sample.windows[first.windowID]?.size.width = 140
    sample.windows[second.windowID] = CGRect(x: 140, y: 0, width: 60, height: 100)
    let tree = try #require(sample.layout)
    var state = OnboardingFeature.State()
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    state.step = .tiling
    state.draft.settings.layout = .init(gapInner: 0)
    state.baseline = state.draft
    let id = UUID()
    var trial = OnboardingLiveTrial(id: id, exercise: exercise)
    trial.latest = sample
    trial.before = sample
    trial.observedInput = true
    trial.expectedLayout = tree.balanced()
    state.liveTrial = trial
    let store = TestStore(initialState: state) { OnboardingFeature() }
    store.exhaustivity = .off
    sample.layout = trial.expectedLayout
    await store.send(.liveTrialRead(id, sample))
    #expect(store.state.liveTrial?.expectedLayout == trial.expectedLayout)
    #expect(store.state.liveTrial?.before == trial.before)
    #expect(store.state.liveTrial?.completed == false)
    sample.layout = tree.applying(.setRatio(path: [], ratio: 0.6))
    await store.send(.liveTrialRead(id, sample))
    #expect(store.state.liveTrial?.before == nil)
    #expect(store.state.liveTrial?.expectedLayout == nil)
    #expect(store.state.liveTrial?.observedInput == false)
    #expect(store.state.canStartLiveTrial)
  }

  @MainActor
  @Test(arguments: [OnboardingLiveExercise.balance, .resetLayout])
  func `layout trials require their own result and a real frame change even without a shortcut`(
    exercise: OnboardingLiveExercise
  ) async throws {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let area = CGRect(x: 0, y: 0, width: 1000, height: 700)
    let rows = BSPNode<WindowKey>.branch(.init(split: .horizontal, ratio: 0.7, left: .leaf(first), right: .leaf(second)))
    var sample = snapshot(first: first, second: second)
    sample.layoutWorkArea = area
    sample.layout = rows
    sample.windows = Dictionary(uniqueKeysWithValues: rows.frames(in: area, gap: 0).map { ($0.key.windowID, $0.value) })
    var state = OnboardingFeature.State()
    state.isPresented = true
    state.liveSetupRequested = true
    state.hasAccessibility = true
    state.step = .tiling
    state.draft.settings.shortcuts = .init()
    state.draft.settings.layout = .init(gapInner: 0, autoBalance: .vertical, splitType: .vertical)
    state.baseline = state.draft
    state.liveTrial = OnboardingLiveTrial(id: UUID(), exercise: exercise)
    state.liveTrial?.latest = sample
    #expect(state.canStartLiveTrial)
    state.liveTrial?.latest?.zoomed.insert(second)
    #expect(!state.canStartLiveTrial)
    state.liveTrial?.latest = sample
    let store = TestStore(initialState: state) { OnboardingFeature() }
    store.exhaustivity = .off
    await store.send(.liveTrialArmed)
    var trial = try #require(store.state.liveTrial)
    let expected = exercise == .balance ? rows.balanced() : rows.bspBalanced(in: area, splitAxis: .vertical)
    #expect(trial.expectedLayout == expected)
    trial.observedInput = true
    trial.latest?.layout = expected
    #expect(!trial.completed)
    trial.latest?
      .windows = Dictionary(uniqueKeysWithValues: expected.frames(in: area, gap: 0).map { ($0.key.windowID, $0.value) })
    #expect(trial.completed)
    trial.latest?.layout = rows.applying(.setRatio(path: [], ratio: 0.3))
    #expect(!trial.completed)
  }

  @Test
  func `zoom preview draws only the visible front window regardless of ID`() {
    let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    let frames: [CGWindowID: CGRect] = [4: frame, 20: frame]

    let forward = OnboardingDiagramWindow.visibleWindows(frontToBack: [4, 20], frames: frames)
    let reversed = OnboardingDiagramWindow.visibleWindows(frontToBack: [20, 4], frames: frames)

    #expect(forward.map(\.id) == [4])
    #expect(forward.first?.labelRegions == [frame])
    #expect(reversed.map(\.id) == [20])
  }

  @Test
  func `display focus waits for a focused window on the destination display`() {
    let first = WindowKey(pid: 10, windowID: 1, bundleId: "first")
    let second = WindowKey(pid: 20, windowID: 2, bundleId: "second")
    let third = WindowKey(pid: 30, windowID: 3, bundleId: "third")
    let original = snapshot(first: first, second: second)
    var changed = original
    changed.display = "Desk"
    changed.displays.append("Desk")
    changed.displayWorkAreas["Desk"] = CGRect(x: 200, y: 0, width: 100, height: 100)
    changed.windows[third.windowID] = CGRect(x: 200, y: 0, width: 100, height: 100)
    changed.focused = second

    var trial = OnboardingLiveTrial(id: UUID(), exercise: .focusDisplay)
    trial.before = original
    trial.latest = changed
    #expect(!trial.completed)

    changed.focused = third
    trial.latest = changed
    #expect(trial.completed)
  }

  @Test
  func `partly covered windows keep their labels clear of foreground windows`() {
    let base = CGRect(x: 0, y: 0, width: 100, height: 100)
    let cover = CGRect(x: 0, y: 0, width: 70, height: 100)
    let exposed = CGRect(x: 70, y: 0, width: 30, height: 100)

    let windows = OnboardingDiagramWindow.visibleWindows(frontToBack: [2, 3], frames: [2: cover, 3: base])
    #expect(windows.map(\.id) == [3, 2])
    #expect(windows.first?.labelRegions == [exposed])

    let covered = OnboardingDiagramWindow.visibleWindows(frontToBack: [2, 4, 3], frames: [2: cover, 3: base, 4: exposed])
    #expect(covered.map(\.id) == [4, 2])
  }

  @Test
  func `drag exercise ignores split ratio resizes and aborted drags, succeeding only on structural tile relocation`() throws {
    let first = WindowKey(pid: 1, windowID: 10, bundleId: "com.example.left")
    let second = WindowKey(pid: 2, windowID: 20, bundleId: "com.example.right")
    let before = snapshot(first: first, second: second)
    let tree = try #require(before.layout)
    let area = CGRect(x: 0, y: 0, width: 200, height: 100)

    // Resizing the divider changes branch ratio + right tile origin, but NOT tree paths -> must NOT complete drag.
    let resizedTree = tree.applying(.setRatio(path: [], ratio: 0.65))
    let resizedFrames = Dictionary(uniqueKeysWithValues: resizedTree.frames(in: area, gap: 0).map { ($0.key.windowID, $0.value) })
    var resizeTrial = OnboardingLiveTrial(id: UUID(), exercise: .drag)
    resizeTrial.before = before
    var resizedSnapshot = before
    resizedSnapshot.layout = resizedTree
    resizedSnapshot.windows = resizedFrames
    resizeTrial.latest = resizedSnapshot
    #expect(!resizeTrial.completed)

    // Relocating first onto second via center swap completes drag.
    let relocatedTree = tree.applying(.swap(a: [.left], b: [.right]))
    let relocatedFrames = Dictionary(uniqueKeysWithValues: relocatedTree.frames(in: area, gap: 0)
      .map { ($0.key.windowID, $0.value) })
    var dragTrial = OnboardingLiveTrial(id: UUID(), exercise: .drag)
    dragTrial.before = before
    var relocatedSnapshot = before
    relocatedSnapshot.layout = relocatedTree
    relocatedSnapshot.windows = relocatedFrames
    dragTrial.latest = relocatedSnapshot
    #expect(dragTrial.completed)

    // Relocating left onto right's TOP edge keeps paths [.left]/[.right] while changing split orientation -> completes drag.
    let edgeRelocatedTree = tree.applying(.relocate(source: [.left], target: [.right], zone: .top))
    let edgeFrames = Dictionary(uniqueKeysWithValues: edgeRelocatedTree.frames(in: area, gap: 0)
      .map { ($0.key.windowID, $0.value) })
    var edgeTrial = OnboardingLiveTrial(id: UUID(), exercise: .drag)
    edgeTrial.before = before
    var edgeSnapshot = before
    edgeSnapshot.layout = edgeRelocatedTree
    edgeSnapshot.windows = edgeFrames
    edgeTrial.latest = edgeSnapshot
    #expect(edgeTrial.completed)
  }

  @Test
  func `normalizedFrames deduplicates stacked back-windows and clamps oversized tiles to display work area`() {
    let frontStacked = WindowKey(pid: 1, windowID: 10, bundleId: "com.example.front")
    let backStacked = WindowKey(pid: 2, windowID: 11, bundleId: "com.example.back")
    let topWindow = WindowKey(pid: 3, windowID: 20, bundleId: "com.example.top")
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 600)

    var snap = snapshot(first: topWindow, second: frontStacked)
    snap.displayWorkAreas = ["Main": screen]
    snap.layout = .branch(.init(
      split: .horizontal,
      ratio: 0.5,
      left: .leaf(.init(windowList: [topWindow])),
      right: .leaf(.init(windowList: [frontStacked, backStacked])),
    ))
    snap.windowStack = [topWindow.windowID, frontStacked.windowID, backStacked.windowID]
    snap.stackedWindows = [frontStacked.windowID, backStacked.windowID]
    // Back stacked window extends 40pt past the bottom of the screen due to macOS min-height.
    snap.windows = [
      topWindow.windowID: CGRect(x: 0, y: 0, width: 1000, height: 300),
      frontStacked.windowID: CGRect(x: 0, y: 300, width: 1000, height: 310),
      backStacked.windowID: CGRect(x: 0, y: 300, width: 1000, height: 340),
    ]

    let normalized = OnboardingDiagramWindow.normalizedFrames(
      for: snap,
      ids: [topWindow.windowID, frontStacked.windowID, backStacked.windowID],
    )
    #expect(normalized[backStacked.windowID] == nil)
    #expect(normalized[frontStacked.windowID] == CGRect(x: 0, y: 300, width: 1000, height: 300))
    #expect(normalized[topWindow.windowID] == CGRect(x: 0, y: 0, width: 1000, height: 300))

    let visible = OnboardingDiagramWindow.visibleWindows(frontToBack: snap.windowStack, frames: normalized)
    #expect(visible.map(\.id) == [frontStacked.windowID, topWindow.windowID])
  }

  @MainActor
  @Test
  func `unzoom shortcut and existing stack group flip complete their live trials`() async throws {
    let first = WindowKey(pid: 1, windowID: 10, bundleId: "com.example.left")
    let second = WindowKey(pid: 2, windowID: 20, bundleId: "com.example.right")

    // 1. Unzoom trial accepts `.toggleFullscreen` hotkey and completes when zoomed clears.
    var unzoomBefore = snapshot(first: first, second: second)
    unzoomBefore.zoomed = [first]
    unzoomBefore.windows[first.windowID] = CGRect(x: 0, y: 0, width: 200, height: 100)
    var unzoomTrial = OnboardingLiveTrial(id: UUID(), exercise: .unzoom)
    unzoomTrial.before = unzoomBefore

    let workspace = Workspace(id: try #require(unzoomBefore.workspace), name: "Work")
    let profile = Profile(name: "Default", workspaces: [workspace])
    let config = AppConfig(profiles: [profile], activeProfileId: profile.id)
    var appState = AppFeature.State()
    appState.$config.withLock { $0 = config }
    appState.onboarding.isPresented = true
    appState.onboarding.liveSetupRequested = true
    appState.onboarding.hasAccessibility = true
    appState.onboarding.step = .switching
    appState.onboarding.draft = config
    appState.onboarding.baseline = config
    appState.onboarding.liveTrial = unzoomTrial

    let store = TestStore(initialState: appState) { AppFeature() } withDependencies: {
      $0.displays.current = { nil }
      $0.onboardingProgress.save = { _ in }
    }
    store.exhaustivity = .off
    await store.send(.hotKeys(.actionTriggered(.toggleFullscreen)))
    #expect(store.state.onboarding.liveTrial?.observedInput == true)
    await store.receive(\.activation.bspToggleZoomFullscreen)

    var unzoomAfter = unzoomBefore
    unzoomAfter.zoomed = []
    unzoomAfter.windows[first.windowID] = CGRect(x: 0, y: 0, width: 100, height: 100)
    await store.send(.onboarding(.liveTrialRead(unzoomTrial.id, unzoomAfter)))
    await store.finish()
    #expect(store.state.onboarding.liveTrial?.completed == true)
    #expect(store.state.onboarding.completedLiveExercises.contains(.unzoom))

    // 2. Existing Stack Group completes when cycling focus within OR out of the stacked tile.
    let third = WindowKey(pid: 3, windowID: 30, bundleId: "com.example.other")
    var stackBefore = snapshot(first: first, second: second)
    stackBefore.layout = .branch(.init(
      split: .vertical,
      ratio: 0.5,
      left: .leaf(.init(windowList: [first, second])),
      right: .leaf(.init(windowList: [third])),
    ))
    stackBefore.stackedWindows = [first.windowID, second.windowID]
    stackBefore.focused = first
    var stackTrial = OnboardingLiveTrial(id: UUID(), exercise: .stackGroups)
    stackTrial.before = stackBefore
    stackTrial.observedInput = true
    var stackAfter = stackBefore
    stackAfter.focused = second
    stackTrial.latest = stackAfter
    #expect(stackTrial.completed)

    var cycleOutAfter = stackBefore
    cycleOutAfter.focused = third
    stackTrial.latest = cycleOutAfter
    #expect(stackTrial.completed)
  }

  // MARK: Private

  private func snapshot(first: WindowKey, second: WindowKey) -> OnboardingExerciseSnapshot {
    let workspace = UUID()
    return OnboardingExerciseSnapshot(
      workspace: workspace,
      profile: UUID(),
      display: "Main",
      displays: ["Main"],
      activeWorkspaces: ["Main": workspace],
      layout: .branch(.init(
        split: .vertical,
        ratio: 0.5,
        left: .leaf(.init(windowList: [first])),
        right: .leaf(.init(windowList: [second])),
      )),
      zoomed: [],
      windows: [
        first.windowID: CGRect(x: 0, y: 0, width: 100, height: 100),
        second.windowID: CGRect(x: 100, y: 0, width: 100, height: 100),
      ],
      focused: first,
      pointer: CGPoint(x: 20, y: 20),
      pointerDrivenFocusRevision: 0,
      borrowed: nil,
      borrowedWindows: [],
      sharedWindows: [],
      mirroredWindows: [],
      visibleWorkspaceWindows: [first.windowID, second.windowID],
      chainMembers: [],
    )
  }

}
