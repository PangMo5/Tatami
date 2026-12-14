// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Dependencies
import Foundation
import Testing
import TOML
@testable import TatamiKit

@MainActor
struct UpdateChannelTests {
  @Test(arguments: ["", "updateChannel = \"stable\"", "updateChannel = \"nightly\""])
  func `nightly requires an explicit channel and round trips independently of automatic checks`(_ line: String) throws {
    let text = """
      [settings.general]
      checkForUpdatesAutomatically = false
      checkInterval = "weekly"
      \(line)
      """
    let config = try TOMLDecoder().decode(AppConfig.self, from: text)
    let preferences = UpdatePreferences(config.settings.general)
    let nightly = line.contains("nightly")
    #expect(preferences.channel == (nightly ? .nightly : .stable))
    #expect(preferences.allowedChannels == (nightly ? ["nightly"] : []))
    #expect(!preferences.automaticallyChecks)
    #expect(preferences.interval == UpdateCheckInterval.weekly.seconds)
    let encoded = try TOMLEncoder().encode(config)
    let restored = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(restored.settings.general == config.settings.general)
  }

  @Test(arguments: ["\"Nightly\"", "\"beta\"", "true", "1"])
  func `invalid channel reports its path and stays on stable`(_ value: String) throws {
    let reports = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { _, message, _ in reports.withValue { $0.append(message) } }
    } operation: {
      try TOMLDecoder().decode(AppConfig.self, from: "[settings.general]\nupdateChannel = \(value)\ncheckInterval = \"hourly\"")
    }
    #expect(config.settings.general.checkInterval == .hourly)
    #expect(config.settings.general.updateChannel == .stable)
    #expect(UpdatePreferences(config.settings.general).allowedChannels.isEmpty)
    #expect(reports.value.count == 1)
    #expect(reports.value.first?.contains("settings.general.updateChannel") == true)
  }

  @Test
  func `a pending nightly result is rejected immediately after opting back into stable`() throws {
    let state = SettingsFeature.State()
    state.$config.withLock { $0.settings.general = .init(updateChannel: .nightly) }
    let policy = UpdateChannelPolicy()
    #expect(policy.allowedChannels == ["nightly"])
    try policy.validate(nil)
    try policy.validate("nightly")
    #expect(throws: CocoaError.self) { try policy.validate("unrelated") }

    state.$config.withLock { $0.settings.general.updateChannel = .stable }
    #expect(policy.allowedChannels.isEmpty)
    #expect(throws: CocoaError.self) { try policy.validate("nightly") }
    try policy.validate(nil)
  }

  @Test
  func `both manual update commands use the latest settings before the observer catches up`() async {
    let state = AppFeature.State()
    state.$config.withLock { $0.settings.general = .init(checkForUpdatesAutomatically: false) }
    let checks = LockIsolated<[UpdatePreferences]>([])
    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.appCommands.activate = { }
      $0.updater.checkForUpdates = { preferences in checks.withValue { $0.append(preferences) } }
    }
    store.exhaustivity = .off

    for channel in [UpdateChannel.nightly, .stable] {
      await store.send(.settings(.set(\.[setting: \.general.updateChannel], channel))).finish()
      await store.send(.checkForUpdatesTapped).finish()
      await store.send(.settings(.checkForUpdatesTapped)).finish()
    }
    #expect(checks.value.map(\.channel) == [.nightly, .nightly, .stable, .stable])
    #expect(checks.value.allSatisfy { !$0.automaticallyChecks })
    #expect(!store.state.didStartUpdaterSchedule)
  }

  @Test
  func `scheduled checks wait for the guide and react to channel-only changes`() async {
    var state = AppFeature.State()
    state.didStartUp = true
    state.$config.withLock { $0.settings.general = .init() }
    state.appliedSettings = state.config.settings
    let schedules = LockIsolated<[UpdatePreferences]>([])
    let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
      $0.updater.configure = { preferences in schedules.withValue { $0.append(preferences) } }
    }
    store.exhaustivity = .off

    store.state.$config.withLock { $0.settings.general.updateChannel = .nightly }
    await store.send(.settingsChanged(store.state.config.settings)).finish()
    #expect(schedules.value.isEmpty)
    await store.send(.onboarding(.delegate(.launchGuideSkipped))).finish()
    await store.send(.onboarding(.delegate(.launchGuideSkipped))).finish()
    #expect(schedules.value.map(\.channel) == [.nightly])
    store.state.$config.withLock { $0.settings.general.updateChannel = .stable }
    await store.send(.settingsChanged(store.state.config.settings)).finish()
    store.state.$config.withLock { $0.settings.general.debugLogging.toggle() }
    await store.send(.settingsChanged(store.state.config.settings)).finish()
    #expect(schedules.value.map(\.channel) == [.nightly, .stable])
    store.state.$config.withLock {
      $0.settings.general.checkForUpdatesAutomatically = false
      $0.settings.general.checkInterval = .weekly
    }
    await store.send(.settingsChanged(store.state.config.settings)).finish()
    #expect(schedules.value.count == 3)
    #expect(schedules.value.last == UpdatePreferences(store.state.config.settings.general))
  }

  @Test(arguments: ["nightly", "stable", "update channel", "나이틀리"])
  func `channel names lead to the General picker`(_ text: String) {
    let results = SettingsSearch.results(for: text, in: SettingsSearchCatalog.items(config: AppConfig())) {
      $0.key == "Nightly" ? "나이틀리" : $0.key
    }
    #expect(results.first?.id == "general.updateChannel")
    #expect(results.first?.pane == "general")
  }
}
