// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing

@testable import DemoCtlKit

@Suite("Recording preferences")
struct DefaultsGuardTests {

  // MARK: Internal

  @Test
  func `restore removes demo-only progress and preserves original nested values`() throws {
    try withSnapshot { guardian in
      let original: [String: Any] = [
        "example": ["language": "ko", "bytes": Data([1, 2, 3])],
        "flags": ["user", "demo"],
        "time": Date(timeIntervalSince1970: 1_700_000_000.375),
      ]
      UserDefaults.standard.setPersistentDomain(original, forName: guardian.domain)
      try guardian.captureIfNeeded()
      try guardian.suppressFirstRunWindows(appVersion: "1.0")
      let defaults = URL(fileURLWithPath: "/usr/bin/defaults")
      try Shell.require(defaults, ["write", guardian.domain, "onboarding.progress.v1", "-data", "313233"])
      try guardian.captureIfNeeded()
      try guardian.restore()
      let restored = try #require(UserDefaults.standard.persistentDomain(forName: guardian.domain))
      #expect(NSDictionary(dictionary: original).isEqual(to: restored))
      #expect(restored["onboarding.progress.v1"] == nil)
      #expect(!guardian.hasBackup)
    }
  }

  @Test
  func `an empty initial domain has no leftover demo preferences`() throws {
    try withSnapshot { guardian in
      try guardian.captureIfNeeded()
      try guardian.suppressFirstRunWindows(appVersion: "1.0")
      try guardian.restore()
      #expect(UserDefaults.standard.persistentDomain(forName: guardian.domain)?.isEmpty ?? true)
      #expect(!guardian.hasBackup)
    }
  }

  @Test
  func `a damaged or unrelated snapshot leaves the current domain and backup intact`() throws {
    try withSnapshot { guardian in
      UserDefaults.standard.setPersistentDomain(["seed": true], forName: guardian.domain)
      try guardian.captureIfNeeded()
      let current = ["trial": true]
      UserDefaults.standard.setPersistentDomain(current, forName: guardian.domain)
      let foreign = DefaultsGuard(domain: guardian.domain + ".other", snapshotDirectory: guardian.snapshotDirectory)
      #expect(throws: DemoCtlError.self) { try foreign.restore() }
      #expect(guardian.hasBackup)
      try Data("not a preferences domain".utf8).write(to: guardian.backup)
      #expect(throws: (any Error).self) { try guardian.restore() }
      #expect(guardian.hasBackup)
      #expect(UserDefaults.standard.persistentDomain(forName: guardian.domain) as? [String: Bool] == current)
    }
  }

  // MARK: Private

  private func withSnapshot(_ test: (DefaultsGuard) throws -> Void) throws {
    let domain = "dev.PangMo5.DemoLab.Test.\(UUID().uuidString)"
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(domain, isDirectory: true)
    defer {
      UserDefaults.standard.removePersistentDomain(forName: domain)
      if FileManager.default.fileExists(atPath: directory.path) {
        try? FileManager.default.removeItem(at: directory)
      }
    }
    try test(DefaultsGuard(domain: domain, snapshotDirectory: directory))
  }

}
