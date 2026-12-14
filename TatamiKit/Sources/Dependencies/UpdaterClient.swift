// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ComposableArchitecture
import DependenciesMacros
import Sharing
import Sparkle

// MARK: - UpdatePreferences

/// Only settings that affect update checks belong in the change observation.
struct UpdatePreferences: Equatable, Sendable {
  init(_ general: AppSettings.General) {
    automaticallyChecks = general.checkForUpdatesAutomatically
    interval = general.checkInterval.seconds
    channel = general.updateChannel
  }

  let automaticallyChecks: Bool
  let interval: TimeInterval
  let channel: UpdateChannel

  /// Sparkle always includes the untagged channel containing stable releases.
  var allowedChannels: Set<String> {
    switch channel {
    case .stable: []
    case .nightly: [channel.rawValue]
    }
  }
}

// MARK: - UpdateChannelPolicy

/// The appcast can finish downloading after an opt-out. Read the shared
/// preference at both Sparkle decision points, even between reducer effects.
struct UpdateChannelPolicy {
  var allowedChannels: Set<String> {
    UpdatePreferences(config.settings.general).allowedChannels
  }

  func validate(_ channel: String?) throws {
    guard let channel, !allowedChannels.contains(channel) else { return }
    throw CocoaError(.userCancelled, userInfo: [
      NSLocalizedDescriptionKey: String(localized: "The update channel changed. Check for updates again.")
    ])
  }

  @SharedReader(.tatamiConfig) private var config
}

// MARK: - UpdaterClient

@DependencyClient
struct UpdaterClient: Sendable {
  /// A manual check must see the latest choice even if the settings observer
  /// has not received the change yet.
  var checkForUpdates: @MainActor @Sendable (_ preferences: UpdatePreferences) -> Void
  var configure: @MainActor @Sendable (_ preferences: UpdatePreferences) -> Void
}

// MARK: DependencyKey

extension UpdaterClient: DependencyKey {
  static let liveValue = UpdaterClient(
    checkForUpdates: { SparkleUpdater.shared.checkForUpdates($0) },
    configure: { SparkleUpdater.shared.configure($0) },
  )

  static let testValue = UpdaterClient(
    checkForUpdates: { _ in },
    configure: { _ in },
  )
  static let previewValue = testValue
}

extension DependencyValues {
  var updater: UpdaterClient {
    get { self[UpdaterClient.self] }
    set { self[UpdaterClient.self] = newValue }
  }
}

// MARK: - SparkleUpdater

/// The controller weakly references its delegate. This process-lifetime
/// owner is initialized on the main actor only when a check is authorized.
@MainActor
private final class SparkleUpdater: NSObject, SPUUpdaterDelegate {

  // MARK: Internal

  static let shared = SparkleUpdater()

  func allowedChannels(for _: SPUUpdater) -> Set<String> {
    policy.allowedChannels
  }

  func updater(_: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem, updateCheck _: SPUUpdateCheck) throws {
    try policy.validate(item.channel)
  }

  func configure(_ settings: UpdatePreferences) {
    let previous = preferences
    guard settings != previous else { return }
    // Publish the opt-in before creating the controller or starting a check.
    preferences = settings
    let updater = controller.updater
    if previous?.automaticallyChecks != settings.automaticallyChecks {
      updater.automaticallyChecksForUpdates = settings.automaticallyChecks
    }
    if previous?.interval != settings.interval {
      updater.updateCheckInterval = settings.interval
    }
    if let previous {
      if previous.channel != settings.channel, settings.automaticallyChecks {
        updater.resetUpdateCycleAfterShortDelay()
      }
    } else {
      controller.startUpdater()
    }
  }

  func checkForUpdates(_ settings: UpdatePreferences) {
    configure(settings)
    let updater = controller.updater
    @Dependency(\.debugLog) var debugLog
    debugLog.log(
      "Updater",
      "checkForUpdates active=\(NSApp.isActive) "
        + "policy=\(NSApp.activationPolicy().rawValue) "
        + "channel=\(settings.channel.rawValue) canCheck=\(updater.canCheckForUpdates)",
    )
    updater.checkForUpdates()
  }

  // MARK: Private

  private let policy = UpdateChannelPolicy()
  private var preferences: UpdatePreferences?
  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: false,
    updaterDelegate: self,
    userDriverDelegate: nil,
  )

}
