// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import Testing
@testable import TatamiKit

@MainActor
struct MarkerSettingsRefreshTests {
  @Test
  func `the first tile after a delayed launch rechecks shared badges around the actual write`() async {
    let key = WindowKey(pid: 2, windowID: 21, bundleId: "app.chat")
    let display = DesktopSpacesTests.left
    let workspace = Workspace(name: "Chat", apps: [
      AppAssignment(bundleIdentifier: key.bundleId, name: "Chat", autoOpen: true)
    ])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.sharedApps = [SharedApp(bundleIdentifier: "app.shared", name: "Notes", layout: .unmanaged)]
      $0.settings.marker.sharedEnabled = true
    }
    state.activeWorkspacesByDisplay[display] = workspace.id
    state.focusedDisplay = display
    let events = LockIsolated<[String]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.displays.current = { display }
      $0.displays.workArea = { _ in CGRect(x: 0, y: 0, width: 1920, height: 1200) }
      $0.marker.beginWorkspaceSwitch = { target, ids in
        #expect(target?.matches(display) == true)
        #expect(ids == ["app.shared"])
        events.withValue { $0.append("begin") }
        return { frames in
          #expect(frames[key] != nil)
          events.withValue { $0.append("end") }
        }
      }
      $0.windowTiler.apply = { request in
        #expect(request.windowFrames[key] != nil)
        events.withValue { $0.append("tile") }
      }
    }
    store.exhaustivity = .off
    let appeared = WorkspaceActivationFeature.Action.syncAppWindowsResolved(
      bundleId: key.bundleId,
      resizableKeys: [key],
      onScreenFrames: [key.windowID: CGRect(x: 80, y: 90, width: 800, height: 540)],
    )
    await store.send(appeared)
    await store.finish()
    #expect(events.value == ["begin", "tile", "end"])
    await store.send(appeared)
    await store.finish()
    #expect(events.value == ["begin", "tile", "end"])
  }

  @Test(arguments: [false, true], [false, true])
  func `unmanaged badges wait for the foreground switch and release on cancellation`(
    foreground: Bool,
    cancel: Bool,
  ) async throws {
    let display = DesktopSpacesTests.left
    let current = Workspace(name: "Writing")
    let incoming = Workspace(name: "Chat", apps: [AppAssignment(bundleIdentifier: "app.chat", name: "Chat")])
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [current, incoming])]
      $0.sharedApps = [
        SharedApp(bundleIdentifier: "app.shared", name: "Notes", layout: .unmanaged),
        SharedApp(bundleIdentifier: "app.float", name: "Music", layout: .floating),
        SharedApp(bundleIdentifier: "app.tiled", name: "Editor", layout: .tiled),
      ]
      $0.settings.marker.sharedEnabled = true
    }
    state.activeWorkspacesByDisplay[display] = current.id
    state.focusedDisplay = display
    state.isTilingPaused = true
    let events = LockIsolated<[String]>([])
    let entered = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.continuousClock = TestClock()
      $0.displays.current = { display }
      $0.floatingOverlay.retainOnly = { _ in }
      $0.floatingOverlay.setFloating = { _ in }
      $0.marker.beginWorkspaceSwitch = { target, ids in
        #expect(target?.matches(display) == true)
        #expect(ids == ["app.shared"])
        events.withValue { $0.append("begin") }
        return { frames in
          #expect(frames.isEmpty)
          events.withValue { $0.append("end") }
        }
      }
      $0.workspaceManager.activate = { _ in
        events.withValue { $0.append("activate") }
        entered.continuation.yield()
        for await _ in release.stream { break }
      }
    }
    store.exhaustivity = .off
    await store.send(.activate(workspaceId: incoming.id, setFocus: foreground, interactionDisplay: display))
    var iterator = entered.stream.makeAsyncIterator()
    _ = await iterator.next()
    #expect(events.value == (foreground ? ["begin", "activate"] : ["activate"]))
    if cancel {
      let generation = try #require(store.state.activeActivationGeneration)
      await store.send(.activationTimedOut(generation: generation))
    }
    release.continuation.finish()
    await store.finish()
    #expect(events.value == (foreground ? ["begin", "activate", "end"] : ["activate"]))
  }

  @Test
  func `activation rechecks shared badge exposure after the new window fills the display`() async {
    let panel = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    let incoming = Workspace(name: "Chat")
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [incoming])]
      $0.sharedApps = [SharedApp(bundleIdentifier: panel.bundleId, name: "Notes", layout: .unmanaged)]
    }
    state.isActivating = true
    state.activationGeneration = 2
    state.activeActivationGeneration = 2
    let refreshes = LockIsolated(0)
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.profileSessionStore.saveWorkspaceState = { _, _ in }
      $0.marker.windowPresentationChanged = { windowID in
        #expect(windowID == nil)
        refreshes.withValue { $0 += 1 }
      }
    }
    store.exhaustivity = .off

    await store.send(.activationCompleted(workspaceId: incoming.id, display: DesktopSpacesTests.left, generation: 1))
    await store.finish()
    #expect(refreshes.value == 0)
    await store.send(.activationCompleted(workspaceId: incoming.id, display: DesktopSpacesTests.left, generation: 2))
    await store.finish()
    #expect(refreshes.value == 1)
  }

  @Test
  func `finishing overlapping layout writes rechecks occlusion once even without repair candidates`() async {
    var state = WorkspaceActivationFeature.State()
    state.layoutWriteGeneration = 2
    state.activeLayoutWriteGenerations = [1, 2]
    let refreshes = LockIsolated(0)
    let store = TestStore(initialState: state) {
      WorkspaceActivationFeature()
    } withDependencies: {
      $0.marker.windowPresentationChanged = { _ in refreshes.withValue { $0 += 1 } }
    }
    store.exhaustivity = .off
    await store.send(.layoutWriteFinished(generation: 2, verificationKeys: []))
    await store.finish()
    #expect(refreshes.value == 0)
    await store.send(.layoutWriteFinished(generation: 1, verificationKeys: []))
    await store.finish()
    #expect(refreshes.value == 1)
    await store.send(.layoutWriteFinished(generation: 1, verificationKeys: []))
    await store.finish()
    #expect(refreshes.value == 1)
  }

  @Test
  func `shared marker settings immediately replace an existing floating marker target`() async throws {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    let workspace = Workspace(name: "Work")
    var state = AppFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.sharedApps = [SharedApp(bundleIdentifier: key.bundleId, name: "Shared", layout: .floating)]
    }
    state.activation.activeWorkspacesByDisplay = [DesktopSpacesTests.left: workspace.id]
    let targets = LockIsolated<[[WindowKey: MarkerTarget]]>([])
    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.focusFollowsMouse.configure = { _ in }
      $0.gestures.start = { _ in }
      $0.gestures.stop = { }
      $0.windowSnapshot.cachedKeys = { _, _ in [key] }
      $0.marker.setTargets = { value, _, _, _ in targets.withValue { $0.append(value) } }
    }
    store.exhaustivity = .off
    await store.send(.settingsChanged(store.state.config.settings))
    await store.finish()
    #expect(targets.value.last?[key]?.badges.first(where: { $0.kind == .shared })?.colorHex == MarkerPalette.shared)
    store.state.$config.withLock { $0.settings.marker.sharedEnabled = false }
    await store.send(.settingsChanged(store.state.config.settings))
    await store.finish()
    let disabled = try #require(targets.value.last?[key])
    #expect(disabled.badges == [WindowMarker(kind: .floating, colorHex: MarkerPalette.floating)])
    store.state.$config.withLock {
      $0.settings.marker.sharedEnabled = true
      $0.settings.marker.sharedColorHex = "#ABCDEF"
    }
    await store.send(.settingsChanged(store.state.config.settings))
    await store.finish()
    #expect(targets.value.last?[key]?.badges.first(where: { $0.kind == .shared })?.colorHex == "#ABCDEF")
  }

  @Test
  func `discovering a shared unmanaged window updates markers without changing the tree`() async throws {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    let workspace = Workspace(name: "Work")
    var state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
      $0.sharedApps = [SharedApp(bundleIdentifier: key.bundleId, name: "Shared", layout: .unmanaged)]
    }
    state.activeWorkspacesByDisplay = [DesktopSpacesTests.left: workspace.id]
    let targets = LockIsolated<[[WindowKey: MarkerTarget]]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.windowSnapshot.cachedKeys = { _, _ in [key] }
      $0.marker.setTargets = { value, _, _, _ in targets.withValue { $0.append(value) } }
    }
    store.exhaustivity = .off
    await store.send(.syncAppWindowsResolved(bundleId: key.bundleId, resizableKeys: nil, onScreenFrames: [:]))
    await store.finish()
    let target = try #require(targets.value.last?[key])
    #expect(target.badges == [WindowMarker(kind: .shared, colorHex: MarkerPalette.shared, symbol: "person.2.fill")])
    #expect(store.state.tilingTrees[workspace.id] == nil)
  }

  @Test
  func `a shared floating badge does not depend on the floating status dot setting`() async throws {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    let state = WorkspaceActivationFeature.State()
    state.$config.withLock {
      $0.settings.marker.floatingEnabled = false
      $0.sharedApps = [SharedApp(bundleIdentifier: key.bundleId, name: "Shared", layout: .floating)]
    }
    let targets = LockIsolated<[[WindowKey: MarkerTarget]]>([])
    let store = TestStore(initialState: state) { WorkspaceActivationFeature() } withDependencies: {
      $0.windowSnapshot.cachedKeys = { _, _ in [key] }
      $0.marker.setTargets = { value, _, _, _ in targets.withValue { $0.append(value) } }
    }
    store.exhaustivity = .off
    await store.send(.refreshWindowMarkers)
    await store.finish()
    let target = try #require(targets.value.last?[key])
    #expect(target.badges == [WindowMarker(kind: .shared, colorHex: MarkerPalette.shared, symbol: "person.2.fill")])
  }
}
