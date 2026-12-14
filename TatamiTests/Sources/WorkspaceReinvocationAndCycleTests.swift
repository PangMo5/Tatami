// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import CustomDump
import Foundation
import IdentifiedCollections
import TatamiCLIProtocol
import Testing
@testable import TatamiKit

@MainActor
@Suite("Focused-display re-invocation and cycle exclusion")
struct WorkspaceReinvocationAndCycleTests {

  // MARK: Internal

  @Test
  func `re-invoking the active workspace on the focused display runs full activation and preserves recent history`() async {
    let coding = Workspace(
      name: "Coding",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: "app.code", name: "Code")],
    )
    let browser = Workspace(name: "Browser", displayHint: Self.display)
    let codeWindow = WindowKey(pid: 1, windowID: 101, bundleId: "app.code")
    let transientWindow = WindowKey(pid: 9, windowID: 901, bundleId: "app.unregistered")
    let state = Self.makeState(workspaces: [coding, browser]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: coding.id]
      $0.previousWorkspacesByDisplay = [Self.display: browser.id]
      $0.tilingTrees = [
        coding.id: .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(codeWindow), right: .leaf(transientWindow)))
      ]
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let appliedFrames = LockIsolated<[FrameApplication]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.continuousClock = TestClock()
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
      $0.windowSnapshot.cachedKeysAsync = { _, _ in .value([codeWindow]) }
      $0.windowTiler.apply = { application in
        appliedFrames.withValue { $0.append(application) }
      }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowObserver.observe = { _ in }
      $0.profileSessionStore.saveWorkspaceState = { _, _ in }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: coding.id, setFocus: true))
    await Self.receiveActivationCompletion(store, workspaceID: coding.id, display: Self.display)
    await store.finish()

    #expect(activations.value.count == 1)
    #expect(activations.value.first?.workspace.id == coding.id)
    #expect(activations.value.first?.managedBundleIds.isEmpty == true)
    #expect(!appliedFrames.value.isEmpty)
    #expect(store.state.tilingTrees[coding.id] == .leaf(codeWindow))
    #expect(store.state.previousWorkspacesByDisplay[Self.display] == browser.id)
  }

  @Test
  func `re-invoking host workspace on focused display dismisses borrow with full hide pass`() async {
    let host = Workspace(
      name: "Host",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: "app.host", name: "Host")],
    )
    let scratch = Workspace(
      name: "Scratch",
      kind: .scratchpad,
      apps: [AppAssignment(bundleIdentifier: "app.scratch", name: "Scratch")],
    )
    let hostWindow = WindowKey(pid: 1, windowID: 101, bundleId: "app.host")
    let transientWindow = WindowKey(pid: 9, windowID: 901, bundleId: "app.unregistered")
    let scratchWindow = WindowKey(pid: 2, windowID: 201, bundleId: "app.scratch")
    let state = Self.makeState(workspaces: [host, scratch]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: host.id]
      $0.compositionsByDisplay[Self.display] = Composition(
        host: host.id,
        borrowed: [BorrowedSlot(workspace: scratch.id, edge: .right, fraction: 0.4)],
      )
      $0.tilingTrees = [
        host.id: .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(hostWindow), right: .leaf(transientWindow))),
        scratch.id: .leaf(scratchWindow),
      ]
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.continuousClock = TestClock()
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
      $0.windowSnapshot.cachedKeysAsync = { bundles, _ in
        let keys = [hostWindow, transientWindow].filter { bundles.contains($0.bundleId) }
        return .value(keys)
      }
      $0.windowTiler.apply = { _ in }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowObserver.observe = { _ in }
      $0.profileSessionStore.saveWorkspaceState = { _, _ in }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: host.id, setFocus: true))
    await Self.receiveActivationCompletion(store, workspaceID: host.id, display: Self.display)
    await store.finish()

    #expect(store.state.compositionsByDisplay[Self.display] == nil)
    #expect(activations.value.count == 1)
    #expect(activations.value.first?.managedBundleIds.isEmpty == true)
    #expect(store.state.tilingTrees[host.id] == .leaf(hostWindow))
  }

  @Test
  func `explicit dismissBorrow still uses managed-scoped hide and preserves host transients`() async {
    let host = Workspace(
      name: "Host",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: "app.host", name: "Host")],
    )
    let scratch = Workspace(
      name: "Scratch",
      kind: .scratchpad,
      apps: [AppAssignment(bundleIdentifier: "app.scratch", name: "Scratch")],
    )
    let hostWindow = WindowKey(pid: 1, windowID: 101, bundleId: "app.host")
    let transientWindow = WindowKey(pid: 9, windowID: 901, bundleId: "app.unregistered")
    let scratchWindow = WindowKey(pid: 2, windowID: 201, bundleId: "app.scratch")
    let state = Self.makeState(workspaces: [host, scratch]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: host.id]
      $0.compositionsByDisplay[Self.display] = Composition(
        host: host.id,
        borrowed: [BorrowedSlot(workspace: scratch.id, edge: .right, fraction: 0.4)],
      )
      $0.tilingTrees = [
        host.id: .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(hostWindow), right: .leaf(transientWindow))),
        scratch.id: .leaf(scratchWindow),
      ]
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.continuousClock = TestClock()
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
      $0.windowSnapshot.cachedKeysAsync = { bundles, _ in
        let keys = [hostWindow, transientWindow].filter { bundles.contains($0.bundleId) }
        return .value(keys)
      }
      $0.windowTiler.apply = { _ in }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowObserver.observe = { _ in }
      $0.profileSessionStore.saveWorkspaceState = { _, _ in }
    }
    store.exhaustivity = .off

    await store.send(.dismissBorrow(display: Self.display))
    await Self.receiveActivationCompletion(store, workspaceID: host.id, display: Self.display)
    await store.finish()

    #expect(store.state.compositionsByDisplay[Self.display] == nil)
    #expect(activations.value.count == 1)
    #expect(activations.value.first?.managedBundleIds == ["app.host", "app.scratch"])
    #expect(Set(store.state.tilingTrees[host.id]?.windows ?? []) == [hostWindow, transientWindow])
  }

  @Test
  func `re-invoking a chain member on the focused display re-activates it while leaving unchanged companions untouched`() async {
    let displayA = DisplayName("A")
    let displayB = DisplayName("B")
    let wsA = Workspace(
      name: "Code",
      displayHint: displayA,
      apps: [AppAssignment(bundleIdentifier: "app.code", name: "Code")],
    )
    let wsB = Workspace(
      name: "Docs",
      displayHint: displayB,
      apps: [AppAssignment(bundleIdentifier: "app.docs", name: "Docs")],
    )
    let scratch = Workspace(name: "Scratch", kind: .scratchpad)
    let windowA = WindowKey(pid: 1, windowID: 101, bundleId: "app.code")
    let windowB = WindowKey(pid: 2, windowID: 201, bundleId: "app.docs")
    let scratchWindow = WindowKey(pid: 3, windowID: 301, bundleId: "app.scratch")
    let companionComposition = Composition(
      host: wsB.id,
      borrowed: [BorrowedSlot(workspace: scratch.id, edge: .right, fraction: 0.4)],
    )
    let chain = WorkspaceChain(name: "Pair", workspaceIDs: [wsA.id, wsB.id])
    let state = Self.makeState(workspaces: [wsA, wsB, scratch], chains: [chain]) {
      $0.connectedDisplays = [displayA, displayB]
      $0.focusedDisplay = displayA
      $0.activeWorkspacesByDisplay = [displayA: wsA.id, displayB: wsB.id]
      $0.compositionsByDisplay[displayB] = companionComposition
      $0.tilingTrees = [
        wsA.id: .leaf(windowA),
        wsB.id: .leaf(windowB),
        scratch.id: .leaf(scratchWindow),
      ]
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [displayA, displayB] }
      $0.displays.primary = { displayA }
      $0.displays.current = { displayA }
      $0.displays.connected = { ref in
        [displayA, displayB].first { $0.matches(ref) }
      }
      $0.uuid = .incrementing
      $0.continuousClock = TestClock()
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
      $0.windowSnapshot.cachedKeysAsync = { _, _ in .value([windowA]) }
      $0.windowTiler.apply = { _ in }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowObserver.observe = { _ in }
      $0.profileSessionStore.saveWorkspaceState = { _, _ in }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: wsA.id, setFocus: true))
    await Self.receiveActivationCompletion(store, workspaceID: wsA.id, display: displayA)
    await store.finish()

    #expect(activations.value.map(\.workspace.id) == [wsA.id])
    #expect(store.state.compositionsByDisplay[displayB] == companionComposition)
  }

  @Test
  func `delayed SLS becameInvisible after re-invocation hides an unregistered transient never re-admits it`() async {
    let editor = WindowKey(pid: 1, windowID: 53, bundleId: "app.editor")
    let docs = WindowKey(pid: 2, windowID: 55, bundleId: "app.docs")
    let terminal = WindowKey(pid: 9, windowID: 89, bundleId: "app.terminal")
    let workspace = Workspace(
      name: "Workspace A",
      displayHint: Self.display,
      apps: [
        AppAssignment(bundleIdentifier: editor.bundleId, name: "Editor"),
        AppAssignment(bundleIdentifier: docs.bundleId, name: "Docs"),
      ],
    )
    let state = Self.makeState(workspaces: [workspace]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: workspace.id]
      // Post-reinvocation state: `terminal` was hidden and evicted from the tree.
      $0.tilingTrees = [
        workspace.id: .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(editor), right: .leaf(docs)))
      ]
    }
    let discoverCalls = LockIsolated(0)
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.windowSnapshot.cachedWindowKey = { windowID in
        windowID == terminal.windowID ? terminal : nil
      }
      $0.windowSnapshot.discoverKeys = { _, _ in
        discoverCalls.withValue { $0 += 1 }
        return [terminal]
      }
    }
    store.exhaustivity = .off

    await store.send(.windowServerWindowEvent(.becameInvisible(terminal.windowID)))
    await store.finish()

    #expect(discoverCalls.value == 0)
    #expect(store.state.tilingTrees[workspace.id]?.windows == [editor, docs])
    #expect(store.state.windowServerHiddenWindows.isEmpty)
  }

  @Test
  func `sync does not re-admit an off-screen unregistered app when live on-screen frames are present`() async {
    let editor = WindowKey(pid: 1, windowID: 53, bundleId: "app.editor")
    let docs = WindowKey(pid: 2, windowID: 55, bundleId: "app.docs")
    let hiddenTerminal = WindowKey(pid: 9, windowID: 89, bundleId: "app.terminal")
    let workspace = Workspace(
      name: "Workspace A",
      displayHint: Self.display,
      apps: [
        AppAssignment(bundleIdentifier: editor.bundleId, name: "Editor"),
        AppAssignment(bundleIdentifier: docs.bundleId, name: "Docs"),
      ],
    )
    let state = Self.makeState(workspaces: [workspace]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: workspace.id]
      $0.tilingTrees = [
        workspace.id: .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(editor), right: .leaf(docs)))
      ]
    }
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1_920, height: 1_080) }
    }
    store.exhaustivity = .off

    await store.send(.syncAppWindowsResolved(
      bundleId: hiddenTerminal.bundleId,
      resizableKeys: [hiddenTerminal],
      onScreenFrames: [
        editor.windowID: CGRect(x: 0, y: 0, width: 960, height: 1_080),
        docs.windowID: CGRect(x: 960, y: 0, width: 960, height: 1_080),
      ],
    ))
    await store.finish()

    #expect(store.state.tilingTrees[workspace.id]?.windows == [editor, docs])
  }

  @Test
  func `re-invoking an already-settled workspace on the focused display is a clean no-op`() async {
    let editor = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let workspace = Workspace(
      name: "Coding",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: editor.bundleId, name: "Editor")],
    )
    let state = Self.makeState(workspaces: [workspace]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: workspace.id]
      $0.tilingTrees = [workspace.id: .leaf(editor)]
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let appliedFrames = LockIsolated<[FrameApplication]>([])
    let hudRequests = LockIsolated<[ActionHUDRequest]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1_920, height: 1_080) }
      $0.uuid = .incrementing
      $0.workspaceManager.isAlreadySettled = { _ in true }
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
      $0.windowTiler.apply = { application in
        appliedFrames.withValue { $0.append(application) }
      }
      $0.workspaceHUD.showAction = { request in
        hudRequests.withValue { $0.append(request) }
      }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: workspace.id, setFocus: true))
    await store.receive(\.reinvocationCheckResolved)
    await store.finish()

    #expect(activations.value.isEmpty)
    #expect(appliedFrames.value.isEmpty)
    #expect(hudRequests.value.isEmpty)
    #expect(!store.state.isActivating)
    #expect(store.state.pendingReinvocationCheck == nil)
  }

  @Test
  func `re-invoking an already-settled workspace still skips when pendingLayoutRestorations holds absent slots`() async {
    let editor = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let workspace = Workspace(
      name: "AI",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: editor.bundleId, name: "Editor")],
    )
    // Simulate a persisted layout snapshot retaining a closed secondary or
    // formerly transient slot (e.g. Music) that keeps pendingLayoutRestorations non-nil.
    let savedSnapshot = LayoutSnapshot(
      tree: .branch(.init(
        split: .vertical,
        ratio: 0.5,
        left: .leaf(SlotID(bundleId: editor.bundleId, occurrence: 0)),
        right: .leaf(SlotID(bundleId: "com.apple.Music", occurrence: 0)),
      )),
      fullscreenZoomedSlots: [],
    )
    let state = Self.makeState(workspaces: [workspace]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: workspace.id]
      $0.tilingTrees = [workspace.id: .leaf(editor)]
      $0.pendingLayoutRestorations[workspace.id] = savedSnapshot
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let settlementChecked = LockIsolated(0)
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1_920, height: 1_080) }
      $0.workspaceManager.isAlreadySettled = { _ in
        settlementChecked.withValue { $0 += 1 }
        return true
      }
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: workspace.id, setFocus: true))
    await store.receive(\.reinvocationCheckResolved)
    await store.finish()

    #expect(settlementChecked.value == 1)
    #expect(activations.value.isEmpty)
    #expect(!store.state.isActivating)
  }

  @Test
  func `CLI re-invocation of an already-settled workspace completes cleanly without reactivating`() async {
    let editor = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let workspace = Workspace(
      name: "Coding",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: editor.bundleId, name: "Editor")],
    )
    let state = Self.makeState(workspaces: [workspace]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: workspace.id]
      $0.tilingTrees = [workspace.id: .leaf(editor)]
    }
    let activations = LockIsolated<[ActivationRequest]>([])
    let completions = LockIsolated<[String?]>([])
    let request = WorkspaceActivationFeature.CLIActivationRequest(
      target: .workspace(workspace.id),
      complete: { error in completions.withValue { $0.append(error) } },
    )
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1_920, height: 1_080) }
      $0.uuid = .incrementing
      $0.workspaceManager.isAlreadySettled = { _ in true }
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
    }
    store.exhaustivity = .off

    await store.send(.trackCLIActivation(request, joinCurrentActivation: false))
    await store.send(.activateFromCLI(
      workspaceId: workspace.id,
      requestID: request.id,
      interactionDisplay: Self.display,
    ))
    await store.receive(\.reinvocationCheckResolved)
    await store.finish()

    #expect(activations.value.isEmpty)
    #expect(completions.value == [nil])
    #expect(store.state.pendingCLIActivation == nil)
  }

  @Test
  func `stale reinvocation settlement check superseded by another switch is ignored`() async {
    let editor = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let coding = Workspace(
      name: "Coding",
      displayHint: Self.display,
      apps: [AppAssignment(bundleIdentifier: editor.bundleId, name: "Editor")],
    )
    let browser = Workspace(name: "Browser", displayHint: Self.display)
    let state = Self.makeState(workspaces: [coding, browser]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay = [Self.display: coding.id]
      $0.tilingTrees = [coding.id: .leaf(editor)]
    }
    let (gate, gateContinuation) = AsyncStream<Bool>.makeStream()
    let activations = LockIsolated<[ActivationRequest]>([])
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.all = { [Self.display] }
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1_920, height: 1_080) }
      $0.uuid = .incrementing
      $0.continuousClock = TestClock()
      $0.workspaceManager.isAlreadySettled = { _ in
        for await value in gate { return value }
        return false
      }
      $0.workspaceManager.activate = { request in
        activations.withValue { $0.append(request) }
      }
      $0.windowSnapshot.cachedKeysAsync = { _, _ in .value([]) }
      $0.windowTiler.apply = { _ in }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowObserver.observe = { _ in }
      $0.profileSessionStore.saveWorkspaceState = { _, _ in }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: coding.id, setFocus: true))
    #expect(store.state.pendingReinvocationCheck != nil)

    // Switching to Browser cancels the pending settlement check for Coding.
    await store.send(.activate(workspaceId: browser.id, setFocus: true))
    #expect(store.state.pendingReinvocationCheck == nil)
    gateContinuation.yield(false)
    gateContinuation.finish()
    await Self.receiveActivationCompletion(store, workspaceID: browser.id, display: Self.display)
    await store.finish()

    #expect(activations.value.map(\.workspace.id) == [browser.id])
    #expect(store.state.activeWorkspace(on: Self.display) == browser.id)
  }

  @Test
  func `evaluateSettlement returns true only when workspace apps, focus, visibility, and frames match`() {
    let editorKey = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let docsKey = WindowKey(pid: 2, windowID: 201, bundleId: "app.docs")
    let editorFrame = CGRect(x: 8, y: 38, width: 948, height: 1_075)
    let docsFrame = CGRect(x: 964, y: 38, width: 948, height: 1_075)
    let workspace = Workspace(
      name: "Coding",
      displayHint: Self.display,
      apps: [
        AppAssignment(bundleIdentifier: editorKey.bundleId, name: "Editor", autoOpen: true),
        AppAssignment(bundleIdentifier: docsKey.bundleId, name: "Docs"),
      ],
    )
    let check = WorkspaceSettlementCheck(
      workspace: workspace,
      sharedApps: [],
      targetDisplay: Self.display,
      retainedBundleIds: ["app.other-monitor"],
      nativeFullscreenWindows: [
        DesktopSpaces.FullscreenWindow(spaceID: 9, windowID: 700, pid: 70)
      ],
      expectedTreeWindows: [editorKey, docsKey],
      expectedFrames: [editorKey: editorFrame, docsKey: docsFrame],
      isTilingPaused: false,
      tiledBundleIds: [editorKey.bundleId, docsKey.bundleId],
      protectedWindowKeys: [],
    )
    let editorApp = WorkspaceSettlementSnapshot.RunningApp(
      bundleId: editorKey.bundleId,
      pid: editorKey.pid,
      isHidden: false,
      isFinder: false,
      isBackgrounded: false,
      isOverlayPreserved: false,
    )
    let docsApp = WorkspaceSettlementSnapshot.RunningApp(
      bundleId: docsKey.bundleId,
      pid: docsKey.pid,
      isHidden: false,
      isFinder: false,
      isBackgrounded: false,
      isOverlayPreserved: false,
    )
    let windowlessFinder = WorkspaceSettlementSnapshot.RunningApp(
      bundleId: MacApp.finderBundleId,
      pid: 50,
      isHidden: false,
      isFinder: true,
      isBackgrounded: false,
      isOverlayPreserved: false,
    )
    let overlayApp = WorkspaceSettlementSnapshot.RunningApp(
      bundleId: "app.meeting-pill",
      pid: 60,
      isHidden: false,
      isFinder: false,
      isBackgrounded: true,
      isOverlayPreserved: true,
    )
    let nativeFullscreenApp = WorkspaceSettlementSnapshot.RunningApp(
      bundleId: "app.fullscreen-video",
      pid: 70,
      isHidden: false,
      isFinder: false,
      isBackgrounded: false,
      isOverlayPreserved: false,
    )
    let otherMonitorApp = WorkspaceSettlementSnapshot.RunningApp(
      bundleId: "app.other-monitor",
      pid: 80,
      isHidden: false,
      isFinder: false,
      isBackgrounded: false,
      isOverlayPreserved: false,
    )
    let baseSnapshot = WorkspaceSettlementSnapshot(
      runningApps: [editorApp, docsApp, windowlessFinder, overlayApp, nativeFullscreenApp, otherMonitorApp],
      frontmostApp: editorApp,
      focusedWindowKey: editorKey,
      onScreenFrames: [
        editorKey.windowID: editorFrame,
        docsKey.windowID: docsFrame,
        600: CGRect(x: 10, y: 10, width: 200, height: 40),
        700: CGRect(x: 0, y: 0, width: 1_920, height: 1_200),
        800: CGRect(x: 2_000, y: 0, width: 800, height: 600),
      ],
      onScreenOwnerPids: [editorKey.pid, docsKey.pid, 60, 70, 80],
      pidsExclusivelyOnTargetDisplay: nil,
      discoveredTiledKeys: [editorKey, docsKey],
    )

    // 1. Clean settled state (windowless Finder, overlay-preserved, native fullscreen, retained app allowed).
    #expect(WorkspaceManagerClient.evaluateSettlement(check, snapshot: baseSnapshot))

    // 2. Visible unrelated app on target display -> dirty.
    var unrelatedVisible = baseSnapshot
    unrelatedVisible.runningApps.append(.init(
      bundleId: "app.terminal",
      pid: 99,
      isHidden: false,
      isFinder: false,
      isBackgrounded: false,
      isOverlayPreserved: false,
    ))
    unrelatedVisible.onScreenOwnerPids.insert(99)
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: unrelatedVisible))

    // 3. Hidden workspace app -> dirty.
    var hiddenWorkspaceApp = baseSnapshot
    hiddenWorkspaceApp.runningApps[1].isHidden = true
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: hiddenWorkspaceApp))

    // 4. Missing autoOpen app -> dirty.
    var missingAutoOpen = baseSnapshot
    missingAutoOpen.runningApps.removeAll { $0.bundleId == editorKey.bundleId }
    missingAutoOpen.frontmostApp = docsApp
    missingAutoOpen.focusedWindowKey = docsKey
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: missingAutoOpen))

    // 5. Frontmost app outside workspace -> dirty.
    var externalFocus = baseSnapshot
    externalFocus.frontmostApp = windowlessFinder
    externalFocus.focusedWindowKey = nil
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: externalFocus))

    // 6. Pinned appToFocusBundleId not frontmost -> dirty.
    var pinnedCheck = check
    pinnedCheck.workspace.appToFocusBundleId = docsKey.bundleId
    #expect(!WorkspaceManagerClient.evaluateSettlement(pinnedCheck, snapshot: baseSnapshot))

    // 7. Drifted tiled window frame -> dirty.
    var driftedFrame = baseSnapshot
    driftedFrame.onScreenFrames[editorKey.windowID] = CGRect(x: 80, y: 38, width: 700, height: 1_075)
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: driftedFrame))

    // 8. Missing expected tiled window (e.g. minimized/closed) -> dirty.
    var missingWindow = baseSnapshot
    missingWindow.onScreenFrames.removeValue(forKey: docsKey.windowID)
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: missingWindow))

    // 9. Newly opened untracked tiled window on screen -> dirty.
    var untrackedWindow = baseSnapshot
    let extraEditor = WindowKey(pid: 1, windowID: 102, bundleId: editorKey.bundleId)
    untrackedWindow.discoveredTiledKeys?.insert(extraEditor)
    untrackedWindow.onScreenFrames[extraEditor.windowID] = CGRect(x: 100, y: 100, width: 600, height: 500)
    #expect(!WorkspaceManagerClient.evaluateSettlement(check, snapshot: untrackedWindow))
  }

  @Test
  func `workspace excludeFromCycle round-trips through TOML and defaults to false when omitted`() throws {
    let normal = Workspace(name: "Coding", excludeFromCycle: false)
    let summonOnly = Workspace(name: "Admin", excludeFromCycle: true)
    let config = AppConfig(profiles: [Profile(name: "Default", workspaces: [normal, summonOnly])])

    let encoded = try encodeTatamiConfig(config)
    let decoded = try decodeTatamiConfig(encoded)
    #expect(decoded.activeProfile?.workspaces[id: normal.id]?.excludeFromCycle == false)
    #expect(decoded.activeProfile?.workspaces[id: summonOnly.id]?.excludeFromCycle == true)

    let legacyTOML = """
      [[profiles]]
      id = "\(UUID().uuidString)"
      name = "Legacy"

      [[profiles.workspaces]]
      id = "\(normal.id.uuidString)"
      name = "Coding"
      kind = "normal"
      """
    let legacyConfig = try decodeTatamiConfig(Data(legacyTOML.utf8))
    #expect(legacyConfig.activeProfile?.workspaces[id: normal.id]?.excludeFromCycle == false)
  }

  @Test
  func `CLI WorkspaceInfo decodes excludeFromCycle with false default for older payloads`() throws {
    let info = CLIMessage.WorkspaceInfo(
      id: UUID(),
      name: "Admin",
      profileId: UUID(),
      profileName: "Default",
      kind: "normal",
      excludeFromCycle: true,
    )
    let roundTripped = try JSONDecoder().decode(
      CLIMessage.WorkspaceInfo.self,
      from: JSONEncoder().encode(info),
    )
    #expect(roundTripped == info)

    let legacyJSON = """
      {
        "id": "\(info.id.uuidString)",
        "name": "Admin",
        "profileId": "\(info.profileId.uuidString)",
        "profileName": "Default",
        "kind": "normal"
      }
      """
    let legacyDecoded = try JSONDecoder().decode(
      CLIMessage.WorkspaceInfo.self,
      from: Data(legacyJSON.utf8),
    )
    #expect(!legacyDecoded.excludeFromCycle)
  }

  @Test
  func `next and previous skip excluded workspaces and preserve order when starting from an excluded workspace`() {
    let wsA = Workspace(name: "A")
    let wsB = Workspace(name: "B", excludeFromCycle: true)
    let wsC = Workspace(name: "C")
    let feature = WorkspaceActivationFeature()

    let fromA = Self.makeState(workspaces: [wsA, wsB, wsC]) {
      $0.$config.withLock { $0.settings.switching.loop = true }
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay[Self.display] = wsA.id
    }
    #expect(feature.adjacentWorkspaceId(by: 1, state: fromA, display: Self.display) == wsC.id)
    #expect(feature.adjacentWorkspaceId(by: -1, state: fromA, display: Self.display) == wsC.id)

    let fromAWithoutLoop = Self.makeState(workspaces: [wsA, wsB, wsC]) {
      $0.$config.withLock { $0.settings.switching.loop = false }
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay[Self.display] = wsA.id
    }
    #expect(feature.adjacentWorkspaceId(by: 1, state: fromAWithoutLoop, display: Self.display) == wsC.id)
    #expect(feature.adjacentWorkspaceId(by: -1, state: fromAWithoutLoop, display: Self.display) == nil)

    // Starting from directly-summoned B steps to C (next) and A (previous) in sidebar order.
    let fromB = Self.makeState(workspaces: [wsA, wsB, wsC]) {
      $0.$config.withLock { $0.settings.switching.loop = false }
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay[Self.display] = wsB.id
    }
    #expect(feature.adjacentWorkspaceId(by: 1, state: fromB, display: Self.display) == wsC.id)
    #expect(feature.adjacentWorkspaceId(by: -1, state: fromB, display: Self.display) == wsA.id)
  }

  @Test
  func `next and previous do not self-reactivate when only one cycle-eligible workspace exists or all are excluded`() {
    let wsA = Workspace(name: "A")
    let wsB = Workspace(name: "B", excludeFromCycle: true)
    let feature = WorkspaceActivationFeature()

    let singleEligible = Self.makeState(workspaces: [wsA, wsB]) {
      $0.$config.withLock { $0.settings.switching.loop = true }
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay[Self.display] = wsA.id
    }
    #expect(feature.adjacentWorkspaceId(by: 1, state: singleEligible, display: Self.display) == nil)
    #expect(feature.adjacentWorkspaceId(by: -1, state: singleEligible, display: Self.display) == nil)

    let allExcluded = Self.makeState(workspaces: [
      Workspace(name: "X", excludeFromCycle: true),
      Workspace(name: "Y", excludeFromCycle: true),
    ]) {
      $0.$config.withLock { $0.settings.switching.loop = true }
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay[Self.display] = $0.config.activeProfile?.workspaces.first?.id
    }
    #expect(feature.adjacentWorkspaceId(by: 1, state: allExcluded, display: Self.display) == nil)
    #expect(feature.adjacentWorkspaceId(by: -1, state: allExcluded, display: Self.display) == nil)
  }

  @Test
  func `move, assign, and borrow adjacent actions skip excluded workspaces while recent keeps them`() async {
    let wsA = Workspace(name: "A")
    let wsB = Workspace(name: "B", excludeFromCycle: true)
    let wsC = Workspace(name: "C")
    let baseState = Self.makeState(workspaces: [wsA, wsB, wsC]) {
      $0.focusedDisplay = Self.display
      $0.activeWorkspacesByDisplay[Self.display] = wsA.id
      $0.previousWorkspacesByDisplay[Self.display] = wsB.id
      $0.workspaceMRU = [wsA.id, wsB.id]
    }

    // Recent workspace still includes an excluded workspace once summoned.
    #expect(WorkspaceActivationFeature().recentWorkspaceId(state: baseState, display: Self.display) == wsB.id)

    let moveStore = TestStore(initialState: baseState) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.uuid = .incrementing
      $0.continuousClock = TestClock()
    }
    moveStore.exhaustivity = .off
    await moveStore.send(.moveFocusedAppToAdjacent(direction: 1, interactionDisplay: Self.display))
    await moveStore.receive {
      guard case .membershipEdit(.move(to: let target, direction: 1), _) = $0 else { return false }
      return target == wsC.id
    }

    let assignStore = TestStore(initialState: baseState) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.uuid = .incrementing
      $0.continuousClock = TestClock()
    }
    assignStore.exhaustivity = .off
    await assignStore.send(.assignFocusedAppToAdjacentWorkspace(direction: 1, interactionDisplay: Self.display))
    await assignStore.receive {
      guard case .membershipEdit(.assign(to: let target), _) = $0 else { return false }
      return target == wsC.id
    }

    let borrowStore = TestStore(initialState: baseState) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.borrowChord.setArmed = { _ in }
      $0.continuousClock = TestClock()
    }
    borrowStore.exhaustivity = .off
    await borrowStore.send(.borrowAdjacentWorkspace(direction: 1, interactionDisplay: Self.display))
    await borrowStore.receive {
      guard case .beginBorrowDirection(workspaceId: let target, _) = $0 else { return false }
      return target == wsC.id
    }
  }

  @Test
  func `workspace detail reducer toggles excludeFromCycle`() async {
    let ws = Workspace(name: "Admin")
    let state = WorkspaceDetailFeature.State(workspaceId: ws.id)
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [ws])]
    }
    let store = TestStore(initialState: state) { WorkspaceDetailFeature() }

    await store.send(.excludeFromCycleChanged(true)) {
      $0.$config.withLock { $0.mutateWorkspace(ws.id) { $0.excludeFromCycle = true } }
    }
    #expect(store.state.workspace?.excludeFromCycle == true)

    await store.send(.excludeFromCycleChanged(false)) {
      $0.$config.withLock { $0.mutateWorkspace(ws.id) { $0.excludeFromCycle = false } }
    }
    #expect(store.state.workspace?.excludeFromCycle == false)
  }

  // MARK: Private

  nonisolated private static let display = DisplayName("Test Display")

  private static func makeState(
    workspaces: [Workspace],
    chains: [WorkspaceChain] = [],
    mutate: (inout WorkspaceActivationFeature.State) -> Void = { _ in },
  ) -> WorkspaceActivationFeature.State {
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [
        Profile(
          name: "Default",
          workspaceChains: chains,
          workspaces: IdentifiedArray(uniqueElements: workspaces),
        )
      ]
    }
    mutate(&state)
    return state
  }

  private static func receiveActivationCompletion(
    _ store: TestStoreOf<WorkspaceActivationFeature>,
    workspaceID: Workspace.ID,
    display: DisplayName,
  ) async {
    await store.receive {
      guard case .activationCompleted(let receivedID, let receivedDisplay, _, _) = $0 else {
        return false
      }
      return receivedID == workspaceID && receivedDisplay?.matches(display) == true
    }
    await store.receive {
      guard case .activationTailFinished = $0 else { return false }
      return true
    }
  }

}
