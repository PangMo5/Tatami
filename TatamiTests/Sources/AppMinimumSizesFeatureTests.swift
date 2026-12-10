// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Testing
@testable import TatamiKit

@MainActor
struct AppMinimumSizesFeatureTests {
  @Test
  func `picker filters, adds, updates dimensions, toggles auto adaptation, and removes apps`() async {
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let music = MacApp(bundleIdentifier: "com.apple.Music", name: "Music")
    let tatami = MacApp(bundleIdentifier: "dev.PangMo5.Tatami.debug", name: "Tatami Dev")
    let state = AppMinimumSizesFeature.State()
    state.$config.withLock {
      $0.settings.layout = .init(appMinimumSizes: [
        AppMinimumSize(bundleIdentifier: slack.bundleIdentifier, minWidth: 760)
      ])
    }
    let store = TestStore(initialState: state) {
      AppMinimumSizesFeature()
    } withDependencies: {
      $0.runningApps.current = { [slack, music, tatami] }
    }
    store.exhaustivity = .off

    await store.send(.onAppear)
    #expect(store.state.rows == [
      .init(app: slack, minWidth: 760, minHeight: nil)
    ])

    await store.send(.addAppButtonTapped)
    #expect(store.state.isAppPickerPresented)
    #expect(store.state.availableRunningApps == [music])

    await store.send(.appPickerAppSelected(music))
    #expect(!store.state.isAppPickerPresented)
    #expect(store.state.rows == [
      .init(app: slack, minWidth: 760, minHeight: nil),
      .init(app: music, minWidth: nil, minHeight: nil),
    ])

    await store.send(.minimumSizeChanged(
      bundleIdentifier: music.bundleIdentifier,
      minWidth: 920,
      minHeight: 600,
    ))
    #expect(store.state.rows[1].minWidth == 920)
    #expect(store.state.rows[1].minHeight == 600)

    await store.send(.adaptToAppMinimumSizesChanged(true))
    #expect(store.state.config.settings.layout.adaptToAppMinimumSizes)

    await store.send(.appRemoveRequested(bundleIdentifier: slack.bundleIdentifier))
    #expect(store.state.rows.count == 2)
    await store.send(.alert(.presented(.confirmRemoval(slack.bundleIdentifier))))
    #expect(store.state.rows == [
      .init(app: music, minWidth: 920, minHeight: 600)
    ])
  }

  @Test
  func `registered app metadata resolves after relaunch while app is not running`() async {
    let slack = MacApp(
      bundleIdentifier: "com.tinyspeck.slackmacgap",
      name: "Slack",
      iconPath: "/Applications/Slack.app",
    )
    let state = AppMinimumSizesFeature.State()
    state.$config.withLock {
      $0.settings.layout = .init(appMinimumSizes: [
        AppMinimumSize(bundleIdentifier: slack.bundleIdentifier, minWidth: 760)
      ])
    }
    let store = TestStore(initialState: state) {
      AppMinimumSizesFeature()
    } withDependencies: {
      $0.runningApps.current = { [] }
      $0.runningApps.resolveInstalled = { _ in [slack] }
    }

    await store.send(.onAppear)
    await store.receive(\.installedAppsResolved) {
      $0.knownApps[slack.bundleIdentifier] = slack
    }

    #expect(store.state.rows == [
      .init(app: slack, minWidth: 760, minHeight: nil)
    ])
  }

  @Test
  func `capture current size reads visible frame, falls back to AX frame, and surfaces empty window state`() async {
    let slackId = "com.tinyspeck.slackmacgap"
    let slackKey = WindowKey(pid: 42, windowID: 101, bundleId: slackId)
    let state = AppMinimumSizesFeature.State()
    state.$config.withLock {
      $0.settings.layout = .init(appMinimumSizes: [
        AppMinimumSize(bundleIdentifier: slackId)
      ])
    }

    // 1. On-screen WindowServer frame hit
    let visibleStore = TestStore(initialState: state) {
      AppMinimumSizesFeature()
    } withDependencies: {
      $0.windowSnapshot.discoverKeysAsync = { _, _ in .value([slackKey]) }
      $0.windowSnapshot.onScreenWindowSurfacesAsync = {
        .value([
          slackKey.windowID: WindowServerSurface(
            ownerPID: slackKey.pid,
            layer: 0,
            frame: CGRect(x: 10, y: 40, width: 762.4, height: 618.6),
          )
        ])
      }
    }
    await visibleStore.send(.captureCurrentSizeTapped(bundleIdentifier: slackId)) {
      $0.measuringBundleId = slackId
    }
    await visibleStore.receive(
      .currentSizeCaptured(bundleIdentifier: slackId, size: CGSize(width: 762.4, height: 618.6))
    ) {
      $0.measuringBundleId = nil
      $0.$config.withLock {
        $0.settings.layout.updateAppMinimumSize(
          bundleIdentifier: slackId,
          minWidth: 762,
          minHeight: 619,
        )
      }
    }

    // 2. Off-screen window falls back to AX windowFrameOffMain
    let hiddenState = AppMinimumSizesFeature.State()
    hiddenState.$config.withLock {
      $0.settings.layout = .init(appMinimumSizes: [
        AppMinimumSize(bundleIdentifier: slackId)
      ])
    }
    let hiddenStore = TestStore(initialState: hiddenState) {
      AppMinimumSizesFeature()
    } withDependencies: {
      $0.windowSnapshot.discoverKeysAsync = { _, _ in .value([slackKey]) }
      $0.windowSnapshot.onScreenWindowSurfacesAsync = { .value([:]) }
      $0.windowSnapshot.windowFrameAsync = { _ in
        .value(CGRect(x: 0, y: 0, width: 800, height: 550))
      }
    }
    await hiddenStore.send(.captureCurrentSizeTapped(bundleIdentifier: slackId)) {
      $0.measuringBundleId = slackId
    }
    await hiddenStore.receive(
      .currentSizeCaptured(bundleIdentifier: slackId, size: CGSize(width: 800, height: 550))
    ) {
      $0.measuringBundleId = nil
      $0.$config.withLock {
        $0.settings.layout.updateAppMinimumSize(
          bundleIdentifier: slackId,
          minWidth: 800,
          minHeight: 550,
        )
      }
    }

    // 3. No live window surfaces inline feedback
    let emptyState = AppMinimumSizesFeature.State()
    emptyState.$config.withLock {
      $0.settings.layout = .init(appMinimumSizes: [
        AppMinimumSize(bundleIdentifier: slackId)
      ])
    }
    let emptyStore = TestStore(initialState: emptyState) {
      AppMinimumSizesFeature()
    } withDependencies: {
      $0.windowSnapshot.discoverKeysAsync = { _, _ in .value([]) }
    }
    await emptyStore.send(.captureCurrentSizeTapped(bundleIdentifier: slackId)) {
      $0.measuringBundleId = slackId
    }
    await emptyStore.receive(.currentSizeCaptured(bundleIdentifier: slackId, size: nil)) {
      $0.measuringBundleId = nil
      $0.measurementFeedback = .noVisibleWindow(bundleIdentifier: slackId)
    }
  }
}
