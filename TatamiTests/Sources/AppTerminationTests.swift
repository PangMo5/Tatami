// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import Dependencies
import Testing
@testable import TatamiKit

// MARK: - AppTerminationTests

struct AppTerminationTests {
  @Test
  func `menu quit lets the delegate finish saving on the main actor`() async {
    await #expect(processExitsWith: .success) {
      // Bound a stuck AppKit modal loop without relying on the main queue.
      alarm(10)
      await MainActor.run {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.delegate = QuitDelegate.shared
        AppCommandsClient.liveValue.quit()
      }
      // Only a successful AppKit termination should end this child process.
      try await Task.never()
    }
  }
}

// MARK: - QuitDelegate

@MainActor
private final class QuitDelegate: NSObject, NSApplicationDelegate {
  static let shared = QuitDelegate()

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    Task {
      let failure = await flushConfigurationWrites()
      sender.reply(toApplicationShouldTerminate: failure == nil)
    }
    return .terminateLater
  }
}
