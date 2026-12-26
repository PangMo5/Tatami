// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import Dependencies
import DependenciesMacros

// MARK: - AppCommandsClient

@DependencyClient
struct AppCommandsClient: Sendable {
  var activate: @MainActor @Sendable () -> Void
  var revealConfiguration: @MainActor @Sendable () -> Void
  var revealDebugLog: @MainActor @Sendable () -> Void
  var quit: @MainActor @Sendable () -> Void
}

// MARK: DependencyKey

extension AppCommandsClient: DependencyKey {
  static let liveValue = AppCommandsClient(
    activate: { NSApp.activate(ignoringOtherApps: true) },
    revealConfiguration: { NSWorkspace.shared.activateFileViewerSelecting([ConfigLocation.fileURL]) },
    revealDebugLog: {
      NSWorkspace.shared.activateFileViewerSelecting([ConfigLocation.directory.appendingPathComponent(
        "tatami.log",
        isDirectory: false,
      )])
    },
    quit: {
      // Let the menu effect leave the main queue before AppKit enters its
      // termination loop. The delegate needs that queue to finish saving
      // and reply to .terminateLater.
      RunLoop.main.perform(inModes: [.default]) {
        MainActor.assumeIsolated { NSApp.terminate(nil) }
      }
    },
  )

  static let testValue = AppCommandsClient()
}

extension DependencyValues {
  var appCommands: AppCommandsClient {
    get { self[AppCommandsClient.self] }
    set { self[AppCommandsClient.self] = newValue }
  }
}
