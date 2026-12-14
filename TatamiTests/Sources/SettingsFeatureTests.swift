// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Dependencies
import Testing
@testable import TatamiKit

@MainActor
struct SettingsFeatureTests {
  @Test
  func `reopening Settings replaces the permission subscription and closing releases it`() async {
    let listeners = LockIsolated(0)
    let store = TestStore(initialState: SettingsFeature.State()) { SettingsFeature() } withDependencies: {
      $0.accessibility.changes = {
        AsyncStream { continuation in
          listeners.withValue { $0 += 1 }
          continuation.onTermination = { _ in listeners.withValue { $0 -= 1 } }
          continuation.yield()
        }
      }
    }
    store.exhaustivity = .off
    let first = await store.send(.task)
    await store.receive(\.accessibilityChanged)
    #expect(listeners.value == 1)
    let next = await store.send(.task)
    await store.receive(\.accessibilityChanged)
    await first.finish()
    #expect(listeners.value == 1)
    await next.cancel()
    await store.finish()
    #expect(listeners.value == 0)
  }

  @Test
  func `single field bindings retain other configuration and use domain normalization`() async {
    let state = SettingsFeature.State()
    state.$config.withLock {
      $0.settings.layout.gapInner = 11
      $0.settings.layout.gapOuter = 32
      $0.settings.gestures.threshold = 0.2
    }
    let store = TestStore(initialState: state) { SettingsFeature() }
    await store.send(.set(\.[setting: \.layout.gapInner], 7)) {
      $0.$config.withLock { $0.settings.layout.gapInner = 7 }
    }
    await store.send(.set(\.[setting: \.gestures.sensitivity], 0.125)) {
      $0.$config.withLock { $0.settings.gestures.threshold = 0.8 }
    }
    await store.send(.confirmationChanged(.deleteProfile, false)) {
      $0.$config.withLock { $0.settings.confirmations[.deleteProfile] = false }
    }
    #expect(store.state.config.settings.layout.gapOuter == 32)
    #expect(store.state.config.settings.confirmations[.deleteWorkspace])
  }

  @Test
  func `selecting a settings result repeatedly navigates each time and a deep link clears the query`() async throws {
    let store = TestStore(initialState: SettingsFeature.State()) { SettingsFeature() }
    await store.send(.set(\.searchText, "layout.gapInner")) { $0.searchText = "layout.gapInner" }
    let result = try #require(store.state.searchResults.first { $0.id == "layout.gapInner" })
    await store.send(.searchResultSelected(result)) {
      $0.pane = .tiling
      $0.searchRequest = 1
      $0.searchSelection = .init(id: result.id, request: 1)
    }
    await store.send(.searchResultSelected(result)) {
      $0.searchRequest = 2
      $0.searchSelection = .init(id: result.id, request: 2)
    }
    await store.send(.sectionRequested(.workspaceKeys)) {
      $0.searchText = ""
      $0.pane = .workspaceKeys
      $0.searchSelection = nil
    }
    #expect(!store.state.isSearching)
  }

  @Test
  func `shortcut edits use the same overrides and conflicts as live registration`() async throws {
    let state = SettingsFeature.State()
    let focus = try #require(HotKey(parsing: "ctrl - a"))
    let explicit = try #require(HotKey(parsing: "cmd - x"))
    state.$config.withLock {
      $0.profiles = []
      $0.settings.shortcuts = AppSettings.Shortcuts(keyEquivalentModifiers: ["ctrl"], assignModifiers: [], borrowModifiers: [])
    }
    let store = TestStore(initialState: state) { SettingsFeature() }
    await store.send(.shortcutRecorded(.focusLeft, focus)) {
      $0.$config.withLock { $0.settings.shortcuts.focusLeft = focus }
    }
    await store.send(.navigationKeyRecorded(.recent, "a"))
    await store.send(.shortcutRecorded(.focusRight, focus))
    await store.send(.shortcutRecorded(.focusRight, HotKey(carbonKeyCode: 0, carbonModifiers: 0)))
    #expect(HotKey(carbonKeyCode: 96, carbonModifiers: 0).canRecordGlobally)
    let recent = WorkspaceNavigationTarget.recent.shortcut(for: .activate)
    await store.send(.shortcutRecorded(recent, explicit)) {
      $0.$config.withLock { $0.settings.shortcuts.switchToRecentWorkspace = explicit }
    }
    await store.send(.navigationKeyRecorded(.recent, "a")) {
      $0.$config.withLock { $0.settings.shortcuts.recentWorkspaceKey = "a" }
    }
    await store.send(.modifierChanged(.borrow, token: "alt", enabled: true)) {
      $0.$config.withLock { $0.settings.shortcuts.borrowModifiers = ["alt"] }
    }
    let bindings = store.state.config.hotKeyBindings
    let derived = try #require(HotKey(parsing: "alt - a"))
    #expect(bindings.map(\.action) == [.switchToRecentWorkspace, .borrowRecentWorkspace, .focusLeft])
    #expect(bindings.map(\.hotKey) == [explicit, derived, focus])
  }

  @Test
  func `all global and navigation shortcut fields register exactly once in display order`() {
    var config = AppConfig(profiles: [])
    config.settings.shortcuts = .init()
    let fields = WorkspaceNavigationTarget.allCases.flatMap { target in
      WorkspaceNavigationOperation.allCases.map { target.shortcut(for: $0) }
    } + ShortcutSetting.standalone
    for (index, field) in fields.enumerated() {
      config.settings.shortcuts[field] = HotKey(carbonKeyCode: index, carbonModifiers: 4096)
    }
    let bindings = config.hotKeyBindings
    #expect(bindings.count == 35)
    #expect(Set(bindings.map(\.action)).count == fields.count)
    #expect(Set(bindings.map(\.hotKey)).count == fields.count)
    #expect(bindings.map(\.action) == fields.map(\.action))
  }

  @Test
  func `gesture choices reject stale borrow targets and preserve the other finger count`() async {
    let active = Workspace(name: "Active")
    let inactive = Workspace(name: "Inactive")
    let state = SettingsFeature.State()
    state.$config.withLock {
      $0.profiles = [Profile(name: "One", workspaces: [active]), Profile(name: "Two", workspaces: [inactive])]
      $0.activeProfileId = nil
      $0.settings.gestures = .init()
    }
    let store = TestStore(initialState: state) { SettingsFeature() }
    let gesture = TrackpadGesture(fingerCount: 4, direction: .down)
    await store.send(.gestureSelected(gesture, .borrowWorkspace(inactive.id)))
    await store.send(.gestureSelected(gesture, .borrowWorkspace(active.id))) {
      $0.$config.withLock { $0.settings.gestures.fourFinger.down = .borrowWorkspace(active.id) }
    }
    await store.send(.gestureSelected(gesture, .activateWorkspace(inactive.id))) {
      $0.$config.withLock { $0.settings.gestures.fourFinger.down = .activateWorkspace(inactive.id) }
    }
    #expect(store.state.config.settings.gestures.threeFinger.down == .none)
  }

  @Test
  func `the feature opens the log and brings the app forward before asking for updates`() async {
    let calls = LockIsolated<[String]>([])
    let store = TestStore(initialState: SettingsFeature.State()) { SettingsFeature() } withDependencies: {
      $0.appCommands.revealDebugLog = { calls.withValue { $0.append("log") } }
      $0.appCommands.activate = { calls.withValue { $0.append("activate") } }
      $0.updater.checkForUpdates = { _ in calls.withValue { $0.append("update") } }
    }
    await store.send(.revealDebugLogTapped).finish()
    await store.send(.checkForUpdatesTapped).finish()
    #expect(calls.value == ["log", "activate", "update"])
  }
}
