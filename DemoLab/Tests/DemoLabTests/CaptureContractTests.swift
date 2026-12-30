// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import DemoDriverKit
import Foundation
import Testing
@testable import DemoCtlKit

@MainActor
@Suite("Capture contract")
struct CaptureContractTests {
  @Test
  func `Codex captures require the original isolated launch and loopback configuration`() throws {
    #expect(try CodexExample(environment: [:]) == nil)
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("tatami-example-\(UUID())")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: home) }
    let configuration = try CodexExample(environment: ["CODEX_HOME": home.path, "DEMOLAB_CODEX_EXAMPLE_PORT": "9123"])
    let sample = try #require(configuration)
    try sample.prepare()
    #expect(sample.configuration.contains("http://127.0.0.1:9123/v1"))
    #expect(throws: (any Error).self) { try sample.prepare() }
    #expect(throws: (any Error).self) { try sample.verify(33) }
    try sample.recordLaunch(33)
    try sample.verify(33)
    #expect(throws: (any Error).self) { try sample.button(for: 33, searchPath: "") }
    let binary = home.appendingPathComponent("codex")
    try FileManager.default.createSymbolicLink(at: binary, withDestinationURL: URL(fileURLWithPath: "/usr/bin/true"))
    #expect(try sample.button(for: 33, searchPath: home.path) == "help:" + binary.path)
    #expect(throws: (any Error).self) { try sample.button(for: 34, searchPath: home.path) }
    #expect(throws: (any Error).self) { try sample.verify(34) }
    try "model_provider = \"other\"".write(to: home.appendingPathComponent("config.toml"), atomically: true, encoding: .utf8)
    #expect(throws: (any Error).self) { try sample.verify(33) }
  }

  @Test
  func `shared marker checks distinguish a hidden panel from an orphaned one`() {
    let owner = CGRect(x: 47, y: 36, width: 400, height: 338)
    func panel(_ id: Int, _ frame: CGRect, pid: Int32 = 11, alpha: Double = 1) -> [String: Any] {
      [
        kCGWindowOwnerPID as String: pid,
        kCGWindowNumber as String: CGWindowID(id),
        kCGWindowLayer as String: 1,
        kCGWindowAlpha as String: alpha,
        kCGWindowBounds as String: frame.dictionaryRepresentation,
      ]
    }
    let corner = CGRect(x: 415, y: 342, width: 24, height: 24)
    let elsewhere = corner.offsetBy(dx: 95, dy: 80)
    let other = panel(10, corner, pid: 12)
    let initial = CaptureGate.sharedBadgePanels(
      [other, panel(12, elsewhere), panel(9, corner)],
      tatamiPID: 11,
      owner: owner,
      trackedID: nil,
    )
    #expect(initial == [9])
    let hidden = CaptureGate.sharedBadgePanels(
      [other, panel(9, corner, alpha: 0)],
      tatamiPID: 11,
      owner: owner,
      trackedID: initial.first,
    )
    #expect(hidden.isEmpty)
    let detached = CaptureGate.sharedBadgePanels(
      [panel(9, elsewhere), panel(24, corner)],
      tatamiPID: 11,
      owner: owner,
      trackedID: initial.first,
    )
    #expect(detached == [9, 24])
  }

  @Test
  func `window readiness counts same-app windows and exact checks reject leftovers`() {
    #expect(!CaptureGate.containsWindowSet(["Docs"], expected: ["Docs", "Docs"], exact: false))
    #expect(CaptureGate.containsWindowSet(["Docs", "Docs", "Editor"], expected: ["Docs", "Docs"], exact: false))
    #expect(!CaptureGate.containsWindowSet(["Docs", "Docs", "Editor"], expected: ["Docs", "Docs"], exact: true))
    #expect(CaptureGate.containsWindowSet(["Docs", "Editor", "Docs"], expected: ["Editor", "Docs", "Docs"], exact: true))
    #expect(CaptureGate.containsWindowSet([], expected: [], exact: true))
  }

  @Test
  func `exact window readiness is opt-in for existing scene files`() throws {
    for exact in [false, true] {
      let data = Data("{\"kind\":\"waitWindows\",\"apps\":[\"Docs\",\"Docs\"]\(exact ? ",\"exact\":true" : "")}".utf8)
      let step = try JSONDecoder().decode(SceneStep.self, from: data)
      guard case .waitWindows(let apps, _, let decodedExact) = step else {
        Issue.record("Expected a window readiness step")
        return
      }
      #expect(apps == ["Docs", "Docs"])
      #expect(decodedExact == exact)
    }
  }

  @Test
  func `arrow events retain their hardware key identity without adding modifiers to letters`() {
    let modifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
    let arrow = KeyDriver.eventFlags(for: 124, modifiers: modifiers)
    #expect(arrow.contains(.maskNumericPad))
    #expect(arrow.contains(.maskSecondaryFn))
    #expect(arrow.contains(modifiers))
    #expect(KeyDriver.eventFlags(for: 37, modifiers: modifiers) == modifiers)
  }

  @Test
  func `a docked profile must fill both screens before unplugging`() {
    let screens = [CGRect(x: 0, y: 0, width: 1920, height: 1200), CGRect(x: 1920, y: 0, width: 1920, height: 1200)]
    let original = [
      "Docs:2": CGRect(x: 12, y: 42, width: 943, height: 1146),
      "Canvas:1": CGRect(x: 965, y: 42, width: 943, height: 1146),
    ]
    let left = CGRect(x: 12, y: 42, width: 1896, height: 1146)
    let right = left.offsetBy(dx: 1920, dy: 0)
    func fills(_ frames: [String: CGRect]) -> Bool {
      CaptureGate.fillsDisplays(frames, original: original, bundles: ["Canvas", "Docs"], displays: screens)
    }
    #expect(fills(["Canvas:1": left, "Docs:2": right]))
    #expect(!fills(["Canvas:1": left]))
    #expect(!fills(["Canvas:1": right, "Docs:2": left]))
    #expect(!fills(["Canvas:1": left, "Docs:3": right]))
    #expect(!fills(["Canvas:1": CGRect(x: 965, y: 42, width: 943, height: 1146), "Docs:2": right]))
    #expect(!fills(["Canvas:1": left, "Docs:2": right, "Docs:3": right]))
  }

  @Test
  func `restoration rejects a missing, extra, moved, or resized window`() {
    let original = ["Editor:1": CGRect(x: 12, y: 40, width: 900, height: 1100)]
    #expect(CaptureGate.matches(original, original))
    #expect(!CaptureGate.matches([:], original))
    #expect(!CaptureGate.matches(original.merging(["Docs:2": .zero]) { a, _ in a }, original))
    #expect(!CaptureGate.matches(["Editor:1": CGRect(x: 22, y: 40, width: 900, height: 1100)], original))
    #expect(!CaptureGate.matches(["Editor:1": CGRect(x: 12, y: 40, width: 910, height: 1100)], original))
  }

  @Test
  func `published scenes stage off camera and never claim synthetic key presses`() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    for name in ["tour", "workspaces", "tiling", "borrow", "shared", "switching", "autoopen"] {
      let scene = try JSONDecoder().decode(Scene.self, from: Data(contentsOf: root.appendingPathComponent("scenes/\(name).json")))
      #expect(!(scene.setup ?? []).isEmpty)
      #expect(scene.steps.contains {
        if case .caption = $0 {
          true
        } else {
          false
        }
      })
      for step in scene.steps {
        if case .keys(let chord) = step {
          #expect(chord.isEmpty, "keycast must come from a key or hold step")
        }
        if case .quitApps(let apps) = step {
          #expect(apps != nil, "whole-stage teardown belongs in setup")
        }
        if case .beat(let ms, _) = step {
          #expect(ms <= 3000, "avoid long static beats")
        }
        if case .caption(let text) = step {
          let parts = text.components(separatedBy: " | ")
          #expect(try #require(parts.first?.count) <= 66)
          #expect(parts.dropFirst().joined().count <= 78)
        }
      }
    }
  }
}
