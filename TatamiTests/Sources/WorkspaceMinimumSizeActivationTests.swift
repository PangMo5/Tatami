// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct WorkspaceMinimumSizeActivationTests {

  // MARK: Internal

  @Test
  func `learning a minimum on one display preserves a deferred position repair on another`() async {
    let first = Workspace(name: "Work")
    let second = Workspace(name: "Reference")
    let secondary = DisplayName("Secondary")
    let secondaryArea = Self.screenArea.offsetBy(dx: Self.screenArea.width, dy: 0)
    let left = WindowKey(pid: 1, windowID: 101, bundleId: "app.editor")
    let right = WindowKey(pid: 2, windowID: 102, bundleId: "app.shell")
    let other = WindowKey(pid: 3, windowID: 103, bundleId: "app.docs")
    let state = Self.makeState(
      workspaces: [first, second],
      layout: .init(gapInner: 0, gapOuter: 0, adaptToAppMinimumSizes: true),
    ) {
      $0.activeWorkspacesByDisplay = [Self.display: first.id, secondary: second.id]
      $0.tilingTrees[first.id] = .branch(.init(split: .vertical, ratio: 0.5, left: .leaf(left), right: .leaf(right)))
      $0.tilingTrees[second.id] = .leaf(other)
      $0.presentationConvergenceWindows = [left, right, other]
      $0.layoutWriteGeneration = 2
      $0.activeLayoutWriteGenerations = [1, 2]
      $0.presentationWrites = [1: [left, right], 2: [other]]
    }
    let drift = secondaryArea.offsetBy(dx: 24, dy: 0)
    let frames = LockIsolated([
      left.windowID: CGRect(x: 0, y: 0, width: 880, height: 900),
      right.windowID: CGRect(x: 720, y: 0, width: 720, height: 900),
      other.windowID: drift,
    ])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.displays.workArea = { $0 == secondary ? secondaryArea : Self.screenArea }
      $0.windowSnapshot.onScreenWindowFrames = { frames.value }
      $0.windowSnapshot.acknowledgedWindowFrames = { _, ids in .value(frames.value.filter { ids.contains($0.key) }) }
      $0.windowTiler.apply = { request in
        // The secondary window stays displaced until its own writer corrects it.
        frames.withValue { current in
          for (key, frame) in request.windowFrames { current[key.windowID] = frame }
        }
      }
    }
    store.exhaustivity = .off
    await store.send(.windowChanged(.windowFrameChanged(key: other, frame: drift)))
    #expect(store.state.dirtyPresentationSnapshotWindows == [other])
    await store.send(.layoutWriteFinished(generation: 2, verificationKeys: [other]))
    await store.send(.layoutWriteFinished(generation: 1, verificationKeys: [left, right]))
    await store.receive(\.presentationFramesResolved)
    #expect(store.state.observedMinimumSizes.byBundleId[left.bundleId]?.width == 880)
    await store.finish()
    await store.skipReceivedActions(strict: false)
    #expect(store.state.observedMinimumSizes.byBundleId[left.bundleId]?.width == 880)
    #expect(frames.value[right.windowID]?.minX == 880)
    #expect(frames.value[other.windowID] == secondaryArea)
    #expect(store.state.dirtyPresentationSnapshotWindows.isEmpty)
    #expect(store.state.presentationRepairAttempts.isEmpty)
  }

  @Test
  func `BSP activation respects configured per app minimum width`() async throws {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let termApp = AppAssignment(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let workspace = Workspace(name: "Work", apps: [slackApp, termApp])
    let slackKey = WindowKey(pid: 10, windowID: 101, bundleId: slackApp.bundleIdentifier)
    let termKey = WindowKey(pid: 11, windowID: 102, bundleId: termApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    let state = Self.makeState(
      workspaces: [workspace],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 760)
        ],
      ),
    )

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowSnapshot.discoverKeysAsync = { _, _ in .value([slackKey, termKey]) }
      $0.windowSnapshot.existingWindowKeysAsync = { keys in .value(Set(keys)) }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    await store.send(.activate(workspaceId: workspace.id, setFocus: true))
    await store.finish()

    let frames = try #require(applied.value.last?.windowFrames)
    // Screen 1440x900 inset by outer gap 8 -> workArea 1424x884; inner gap 8 -> usable 1416
    #expect(frames[slackKey]?.width == 760)
    #expect(frames[termKey]?.width == 656)
  }

  @Test
  func `Borrow composition expands for constrained borrower and for constrained host`() async throws {
    let xcodeApp = AppAssignment(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let host = Workspace(name: "Code", apps: [xcodeApp])
    let borrowed = Workspace(name: "Chat", apps: [slackApp])
    let xcodeKey = WindowKey(pid: 20, windowID: 201, bundleId: xcodeApp.bundleIdentifier)
    let slackKey = WindowKey(pid: 21, windowID: 202, bundleId: slackApp.bundleIdentifier)

    // Case 1: Constrained borrower (Slack minWidth 760 overrides 40% = 566)
    let borrowerApplied = LockIsolated<[FrameApplication]>([])
    let borrowerState = Self.makeState(
      workspaces: [host, borrowed],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 760)
        ],
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = host.id
      $0.tilingTrees[host.id] = .leaf(xcodeKey)
      $0.tilingTrees[borrowed.id] = .leaf(slackKey)
      $0.compositionsByDisplay[Self.display] = Composition(
        host: host.id,
        borrowed: [BorrowedSlot(workspace: borrowed.id, edge: .right, fraction: 0.4)],
      )
    }

    let borrowerStore = TestStore(initialState: borrowerState) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowTiler.apply = { request in borrowerApplied.withValue { $0.append(request) } }
    }
    borrowerStore.exhaustivity = .off

    await borrowerStore.send(.displayGeometryChanged)
    await borrowerStore.finish()

    let borrowerFrames = try #require(borrowerApplied.value.last?.windowFrames)
    #expect(borrowerFrames[slackKey]?.width == 760)
    #expect(borrowerFrames[xcodeKey]?.width == 656)

    // Case 2: Constrained host (Xcode minWidth 900 overrides 60% = 850)
    let hostApplied = LockIsolated<[FrameApplication]>([])
    let hostState = Self.makeState(
      workspaces: [host, borrowed],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: xcodeApp.bundleIdentifier, minWidth: 900)
        ],
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = host.id
      $0.tilingTrees[host.id] = .leaf(xcodeKey)
      $0.tilingTrees[borrowed.id] = .leaf(slackKey)
      $0.compositionsByDisplay[Self.display] = Composition(
        host: host.id,
        borrowed: [BorrowedSlot(workspace: borrowed.id, edge: .right, fraction: 0.4)],
      )
    }

    let hostStore = TestStore(initialState: hostState) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowTiler.apply = { request in hostApplied.withValue { $0.append(request) } }
    }
    hostStore.exhaustivity = .off

    await hostStore.send(.displayGeometryChanged)
    await hostStore.finish()

    let hostFrames = try #require(hostApplied.value.last?.windowFrames)
    #expect(hostFrames[xcodeKey]?.width == 900)
    #expect(hostFrames[slackKey]?.width == 516)
  }

  @Test
  func `automatic adaptation observes oversized window, triggers one bounded reflow, and clears when disabled`() async {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let termApp = AppAssignment(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let workspace = Workspace(name: "Work", apps: [slackApp, termApp])
    let slackKey = WindowKey(pid: 30, windowID: 301, bundleId: slackApp.bundleIdentifier)
    let termKey = WindowKey(pid: 31, windowID: 302, bundleId: termApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    // Live WindowServer reports Slack clamped at 760pt when tiled into 708pt, then
    // settles cleanly at 760pt / 656pt after the single adaptation pass.
    let liveFrames = LockIsolated<[CGWindowID: CGRect]>([
      slackKey.windowID: CGRect(x: 8, y: 8, width: 760, height: 884),
      termKey.windowID: CGRect(x: 724, y: 8, width: 708, height: 884),
    ])

    let state = Self.makeState(
      workspaces: [workspace],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        adaptToAppMinimumSizes: true,
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = workspace.id
      $0.tilingTrees[workspace.id] = .branch(BSPBranch(
        split: .vertical,
        ratio: 0.5,
        left: .leaf(slackKey),
        right: .leaf(termKey),
      ))
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowSnapshot.onScreenWindowSurfacesAsync = {
        let current = liveFrames.value
        return .value(Dictionary(uniqueKeysWithValues: current.map { id, rect in
          (id, WindowServerSurface(ownerPID: id == slackKey.windowID ? slackKey.pid : termKey.pid, layer: 0, frame: rect))
        }))
      }
      $0.windowTiler.apply = { request in
        applied.withValue { $0.append(request) }
        // Simulate Slack holding >= 760pt while Terminal obeys any target frame.
        liveFrames.withValue { map in
          if let slackTarget = request.windowFrames[slackKey] {
            map[slackKey.windowID] = CGRect(
              x: slackTarget.minX,
              y: slackTarget.minY,
              width: max(slackTarget.width, 760),
              height: slackTarget.height,
            )
          }
          if let termTarget = request.windowFrames[termKey] {
            map[termKey.windowID] = termTarget
          }
        }
      }
    }
    store.exhaustivity = .off

    // Trigger initial layout pass (50/50 = 708 | 708) -> verification observes Slack at 760
    // -> triggers exactly one bounded auto-adaptation reflow (760 | 656) -> converges.
    await store.send(.displayGeometryChanged)
    await store.finish()
    await store.skipReceivedActions()

    #expect(applied.value.count == 2)
    #expect(applied.value[0].windowFrames[slackKey]?.width == 708)
    #expect(applied.value[0].windowFrames[termKey]?.width == 708)
    #expect(applied.value[1].windowFrames[slackKey]?.width == 760)
    #expect(applied.value[1].windowFrames[termKey]?.width == 656)
    #expect(store.state.observedMinimumSizes.byBundleId[slackApp.bundleIdentifier] == CGSize(width: 760, height: 0))

    // Disabling adaptToAppMinimumSizes clears observed session minimums and reflows back to 708 | 708.
    store.state.$config.withLock {
      $0.settings.layout.adaptToAppMinimumSizes = false
    }
    await store.send(.layoutSettingsChanged)
    await store.finish()
    await store.skipReceivedActions()

    #expect(store.state.observedMinimumSizes.isEmpty)
    #expect(applied.value.last?.windowFrames[slackKey]?.width == 708)
    #expect(applied.value.last?.windowFrames[termKey]?.width == 708)
  }

  @Test
  func `automatic adaptation does not loop more than once when an app keeps overshooting`() async {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let termApp = AppAssignment(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let workspace = Workspace(name: "Work", apps: [slackApp, termApp])
    let slackKey = WindowKey(pid: 40, windowID: 401, bundleId: slackApp.bundleIdentifier)
    let termKey = WindowKey(pid: 41, windowID: 402, bundleId: termApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])
    let observedReads = LockIsolated(0)

    let state = Self.makeState(
      workspaces: [workspace],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        adaptToAppMinimumSizes: true,
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = workspace.id
      $0.tilingTrees[workspace.id] = .branch(BSPBranch(
        split: .vertical,
        ratio: 0.5,
        left: .leaf(slackKey),
        right: .leaf(termKey),
      ))
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowSnapshot.onScreenWindowSurfacesAsync = {
        let readIndex = observedReads.withValue { count -> Int in
          count += 1
          return count
        }
        // First read reports 760; second read still reports an even wider 820 to
        // verify the single-pass guard refuses to chain a second adaptation pass.
        let slackWidth: CGFloat = readIndex == 1 ? 760 : 820
        return .value([
          slackKey.windowID: WindowServerSurface(
            ownerPID: slackKey.pid,
            layer: 0,
            frame: CGRect(x: 8, y: 8, width: slackWidth, height: 884),
          ),
          termKey.windowID: WindowServerSurface(
            ownerPID: termKey.pid,
            layer: 0,
            frame: CGRect(x: 776, y: 8, width: 656, height: 884),
          ),
        ])
      }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    await store.send(.displayGeometryChanged)
    await store.finish()

    // Initial pass + 1 auto-adaptation pass (760) + normal bounded drift retries (at most 3),
    // never a second auto-adaptation pass targeting 820.
    #expect(!applied.value.contains { $0.windowFrames[slackKey]?.width == 820 })
    #expect(applied.value.contains { $0.windowFrames[slackKey]?.width == 760 })
  }

  @Test
  func `AppFeature dispatches live reflow when settings layout changes after startup`() async throws {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let termApp = AppAssignment(bundleIdentifier: "com.apple.Terminal", name: "Terminal")
    let workspace = Workspace(name: "Work", apps: [slackApp, termApp])
    let slackKey = WindowKey(pid: 50, windowID: 501, bundleId: slackApp.bundleIdentifier)
    let termKey = WindowKey(pid: 51, windowID: 502, bundleId: termApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    var state = AppFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: IdentifiedArray(uniqueElements: [workspace]))]
      $0.settings.layout = AppSettings.Layout(gapInner: 8, gapOuter: 8)
    }
    state.activation.activeWorkspacesByDisplay[Self.display] = workspace.id
    state.activation.tilingTrees[workspace.id] = .branch(BSPBranch(
      split: .vertical,
      ratio: 0.5,
      left: .leaf(slackKey),
      right: .leaf(termKey),
    ))

    let store = TestStore(initialState: state) {
      AppFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    // First settingsChanged seeds appliedLayoutSettings without triggering a spurious startup reflow.
    let initialSettings = store.state.config.settings
    await store.send(.settingsChanged(initialSettings))
    await store.finish()
    #expect(applied.value.isEmpty)

    // Adding a minimum size override triggers .activation(.layoutSettingsChanged) and re-tiles immediately.
    var updatedSettings = initialSettings
    updatedSettings.layout.addAppMinimumSize(
      AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 780)
    )
    store.state.$config.withLock { $0.settings = updatedSettings }
    await store.send(.settingsChanged(updatedSettings))
    await store.finish()

    let frames = try #require(applied.value.last?.windowFrames)
    #expect(frames[slackKey]?.width == 780)
    #expect(frames[termKey]?.width == 636)
  }

  @Test
  func `newly opened constrained window wins BSP overflow and focus changes do not alter priority`() async throws {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let musicApp = AppAssignment(bundleIdentifier: "com.apple.Music", name: "Music")
    let workspace = Workspace(name: "Media", apps: [slackApp, musicApp])
    let slackKey = WindowKey(pid: 60, windowID: 601, bundleId: slackApp.bundleIdentifier)
    let musicKey = WindowKey(pid: 61, windowID: 602, bundleId: musicApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    let state = Self.makeState(
      workspaces: [workspace],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 800),
          AppMinimumSize(bundleIdentifier: musicApp.bundleIdentifier, minWidth: 800),
        ],
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = workspace.id
      $0.tilingTrees[workspace.id] = .leaf(slackKey)
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    // Newly opened Music window joins existing Slack window -> 800 + 800 > 1416 usable.
    // Music receives fresh action priority and gets its full 800pt; Slack gets 616pt.
    await store.send(.syncAppWindowsResolved(
      bundleId: musicApp.bundleIdentifier,
      resizableKeys: [musicKey],
      onScreenFrames: [
        slackKey.windowID: CGRect(x: 8, y: 8, width: 1424, height: 884),
        musicKey.windowID: CGRect(x: 100, y: 100, width: 800, height: 600),
      ],
    ))
    await store.finish()

    let afterInsert = try #require(applied.value.last?.windowFrames)
    #expect(afterInsert[musicKey]?.width == 800)
    #expect(afterInsert[slackKey]?.width == 616)
    let orderAfterInsert = store.state.windowActionOrder
    #expect((orderAfterInsert[musicKey] ?? 0) > (orderAfterInsert[slackKey] ?? 0))

    // Focus-only event on Slack must NOT update windowActionOrder or flip overflow widths.
    let applyCountBeforeFocus = applied.value.count
    await store.send(.windowChanged(.windowFocused(
      bundleId: slackApp.bundleIdentifier,
      pid: slackKey.pid,
      key: slackKey,
    )))
    await store.finish()

    #expect(store.state.windowActionOrder == orderAfterInsert)
    #expect(applied.value.count == applyCountBeforeFocus)
  }

  @Test
  func `directional swap and drag drop grant overflow priority to moved window`() async throws {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let musicApp = AppAssignment(bundleIdentifier: "com.apple.Music", name: "Music")
    let workspace = Workspace(name: "Media", apps: [slackApp, musicApp])
    let slackKey = WindowKey(pid: 70, windowID: 701, bundleId: slackApp.bundleIdentifier)
    let musicKey = WindowKey(pid: 71, windowID: 702, bundleId: musicApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    let state = Self.makeState(
      workspaces: [workspace],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 800),
          AppMinimumSize(bundleIdentifier: musicApp.bundleIdentifier, minWidth: 800),
        ],
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = workspace.id
      $0.tilingTrees[workspace.id] = .branch(BSPBranch(
        split: .vertical,
        ratio: 0.5,
        left: .leaf(slackKey),
        right: .leaf(musicKey),
      ))
      $0.recordWindowAction(musicKey)
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.dragPreview.show = { _, _ in }
      $0.dragPreview.hide = { }
      $0.mouse.axLocation = { CGPoint(x: 1000, y: 450) }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    // Keyboard swap initiated on Slack grants Slack overflow priority (800pt vs Music's 616pt).
    await store.send(.bspOpResolved(windowKey: slackKey, op: .swap(.east)))
    await store.finish()

    let afterSwap = try #require(applied.value.last?.windowFrames)
    #expect(afterSwap[slackKey]?.width == 800)
    #expect(afterSwap[musicKey]?.width == 616)

    // Drag-dropping Music onto Slack's center (x=1000, y=450) transfers overflow priority back to Music.
    await store.send(.windowChanged(.windowPointerDown(windowID: musicKey.windowID)))
    await store.send(.windowChanged(.windowMoved(
      key: musicKey,
      frame: CGRect(x: 900, y: 100, width: 616, height: 884),
    )))
    await store.send(.windowChanged(.windowDragEnded(
      trackedWindowID: musicKey.windowID,
      key: musicKey,
      frame: CGRect(x: 900, y: 100, width: 616, height: 884),
      pointerMoved: true,
      pointerLocation: CGPoint(x: 1000, y: 450),
    )))
    await store.finish()

    let afterDrop = try #require(applied.value.last?.windowFrames)
    #expect(afterDrop[musicKey]?.width == 800)
    #expect(afterDrop[slackKey]?.width == 616)
  }

  @Test
  func `Borrow composition prioritizes borrower on minimum size overflow`() async throws {
    let xcodeApp = AppAssignment(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode")
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let host = Workspace(name: "Code", apps: [xcodeApp])
    let borrowed = Workspace(name: "Chat", apps: [slackApp])
    let xcodeKey = WindowKey(pid: 80, windowID: 801, bundleId: xcodeApp.bundleIdentifier)
    let slackKey = WindowKey(pid: 81, windowID: 802, bundleId: slackApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    // Host min 900 + Borrower min 760 = 1660 > usable 1416 -> borrower wins full 760, host gets 656.
    let state = Self.makeState(
      workspaces: [host, borrowed],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: xcodeApp.bundleIdentifier, minWidth: 900),
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 760),
        ],
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = host.id
      $0.tilingTrees[host.id] = .leaf(xcodeKey)
      $0.tilingTrees[borrowed.id] = .leaf(slackKey)
      $0.compositionsByDisplay[Self.display] = Composition(
        host: host.id,
        borrowed: [BorrowedSlot(workspace: borrowed.id, edge: .right, fraction: 0.4)],
      )
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    await store.send(.displayGeometryChanged)
    await store.finish()

    let frames = try #require(applied.value.last?.windowFrames)
    #expect(frames[slackKey]?.width == 760)
    #expect(frames[xcodeKey]?.width == 656)
  }

  @Test
  func `automatic adaptation gives newly opened wide app overflow priority in a single reflow`() async {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let musicApp = AppAssignment(bundleIdentifier: "com.apple.Music", name: "Music")
    let workspace = Workspace(name: "Media", apps: [slackApp, musicApp])
    let slackKey = WindowKey(pid: 90, windowID: 901, bundleId: slackApp.bundleIdentifier)
    let musicKey = WindowKey(pid: 91, windowID: 902, bundleId: musicApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])
    let liveFrames = LockIsolated<[CGWindowID: CGRect]>([
      slackKey.windowID: CGRect(x: 8, y: 8, width: 1424, height: 884),
      musicKey.windowID: CGRect(x: 200, y: 100, width: 800, height: 600),
    ])

    let state = Self.makeState(
      workspaces: [workspace],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        adaptToAppMinimumSizes: true,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 800)
        ],
      ),
    ) {
      $0.activeWorkspacesByDisplay[Self.display] = workspace.id
      $0.tilingTrees[workspace.id] = .leaf(slackKey)
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.windowSnapshot.onScreenWindowSurfacesAsync = {
        let current = liveFrames.value
        return .value(Dictionary(uniqueKeysWithValues: current.map { id, rect in
          (id, WindowServerSurface(ownerPID: id == slackKey.windowID ? slackKey.pid : musicKey.pid, layer: 0, frame: rect))
        }))
      }
      $0.windowTiler.apply = { request in
        applied.withValue { $0.append(request) }
        liveFrames.withValue { map in
          if let slackTarget = request.windowFrames[slackKey] {
            map[slackKey.windowID] = slackTarget
          }
          if let musicTarget = request.windowFrames[musicKey] {
            // Music refuses to shrink narrower than 800pt.
            map[musicKey.windowID] = CGRect(
              x: musicTarget.minX,
              y: musicTarget.minY,
              width: max(musicTarget.width, 800),
              height: musicTarget.height,
            )
          }
        }
      }
    }
    store.exhaustivity = .off

    // Music joins existing Slack (minWidth 800):
    // Pass 1 tiles Slack 800 | Music 616 -> verification observes Music at 800 ->
    // single auto-adaptation reflow sees Music has higher overflow priority -> tiles Music 800 | Slack 616.
    await store.send(.syncAppWindowsResolved(
      bundleId: musicApp.bundleIdentifier,
      resizableKeys: [musicKey],
      onScreenFrames: liveFrames.value,
    ))
    await store.finish()
    await store.skipReceivedActions()

    #expect(applied.value.count == 2)
    #expect(applied.value[0].windowFrames[slackKey]?.width == 800)
    #expect(applied.value[0].windowFrames[musicKey]?.width == 616)
    #expect(applied.value[1].windowFrames[musicKey]?.width == 800)
    #expect(applied.value[1].windowFrames[slackKey]?.width == 616)
  }

  @Test
  func `moving an app into an existing workspace prioritizes it on minimum size overflow`() async throws {
    let slackApp = AppAssignment(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let musicApp = AppAssignment(bundleIdentifier: "com.apple.Music", name: "Music")
    let work = Workspace(name: "Work", apps: [slackApp])
    let media = Workspace(name: "Media", apps: [musicApp])
    let slackKey = WindowKey(pid: 95, windowID: 951, bundleId: slackApp.bundleIdentifier)
    let musicKey = WindowKey(pid: 96, windowID: 952, bundleId: musicApp.bundleIdentifier)
    let applied = LockIsolated<[FrameApplication]>([])

    let state = Self.makeState(
      workspaces: [work, media],
      layout: AppSettings.Layout(
        gapInner: 8,
        gapOuter: 8,
        appMinimumSizes: [
          AppMinimumSize(bundleIdentifier: slackApp.bundleIdentifier, minWidth: 800),
          AppMinimumSize(bundleIdentifier: musicApp.bundleIdentifier, minWidth: 800),
        ],
      ),
    ) {
      $0.$config.withLock {
        $0.settings.confirmations = AppSettings.Confirmations(enabled: false)
      }
      $0.activeWorkspacesByDisplay[Self.display] = work.id
      $0.tilingTrees[work.id] = .leaf(slackKey)
      $0.recordWindowAction(slackKey)
    }

    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.current = { Self.display }
      $0.displays.workArea = { _ in Self.screenArea }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.windowSnapshot.discoverKeysAsync = { _, _ in .value([slackKey, musicKey]) }
      $0.windowSnapshot.existingWindowKeysAsync = { keys in .value(Set(keys)) }
      $0.windowTiler.apply = { request in applied.withValue { $0.append(request) } }
    }
    store.exhaustivity = .off

    await store.send(.membershipEditResolved(
      bundleId: musicApp.bundleIdentifier,
      name: "Music",
      edit: .move(to: work.id),
      pid: musicKey.pid,
      interactionDisplay: Self.display,
    ))
    await store.finish()
    await store.skipReceivedActions()

    let frames = try #require(applied.value.last?.windowFrames)
    #expect(frames[musicKey]?.width == 800)
    #expect(frames[slackKey]?.width == 616)
    #expect((store.state.windowActionOrder[musicKey] ?? 0) > (store.state.windowActionOrder[slackKey] ?? 0))
  }

  // MARK: Private

  nonisolated private static let display = DisplayName("Test Display")
  nonisolated private static let screenArea = CGRect(x: 0, y: 0, width: 1440, height: 900)

  private static func makeState(
    workspaces: [Workspace],
    layout: AppSettings.Layout = AppSettings.Layout(),
    mutate: (inout WorkspaceActivationFeature.State) -> Void = { _ in },
  ) -> WorkspaceActivationFeature.State {
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: IdentifiedArray(uniqueElements: workspaces))]
      $0.settings.layout = layout
    }
    mutate(&state)
    return state
  }

}
