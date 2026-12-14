// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CustomDump
import Dependencies
import Foundation
import Testing
import TOML
@testable import TatamiKit

// MARK: - ConfigDecodeTests

/// Decode policy: missing keys default quietly; present-but-corrupt
/// values are surfaced — a typo'd settings field reports and defaults,
/// while corrupt top-level sections fail the decode so the fileStorage
/// containment keeps the previous config instead of silently resetting.
struct ConfigDecodeTests {
  @Test
  func `scratchpad display transfer defaults on and preserves explicit opt out`() throws {
    let legacy = try TOMLDecoder().decode(AppConfig.self, from: "[settings.switching]\n")
    #expect(legacy.settings.switching.bringScratchpadToPointerDisplay)
    let disabled = try TOMLDecoder().decode(
      AppConfig.self,
      from: "[settings.switching]\nbringScratchpadToPointerDisplay = false",
    )
    let data = try TOMLEncoder().encode(disabled)
    let restored = try TOMLDecoder().decode(AppConfig.self, from: data)
    #expect(!restored.settings.switching.bringScratchpadToPointerDisplay)
  }

  @Test
  func `legacy assignment confirmation migrates to the global policy`() throws {
    let config = try TOMLDecoder().decode(AppConfig.self, from: "[settings.switching]\nconfirmAppAssignment = false")
    #expect(ConfirmationKind.allCases.allSatisfy { !config.settings.confirmations[$0] })
    let encoded = try TOMLEncoder().encode(config)
    let decoded = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    expectNoDifference(decoded.settings.confirmations, config.settings.confirmations)
    #expect(!String(decoding: encoded, as: UTF8.self).contains("confirmAppAssignment"))
  }

  @Test(arguments: [false, true])
  func `explicit global confirmation setting takes precedence over legacy setting`(_ enabled: Bool) throws {
    let config = try TOMLDecoder().decode(
      AppConfig.self,
      from: "[settings.general]\nconfirmDestructiveActions = \(enabled)\n[settings.switching]\nconfirmAppAssignment = \(!enabled)",
    )
    #expect(ConfirmationKind.allCases.allSatisfy { config.settings.confirmations[$0] == enabled })
  }

  @Test
  func `explicit per action confirmations override legacy defaults`() throws {
    let config = try TOMLDecoder().decode(
      AppConfig.self,
      from: "[settings.general]\nconfirmDestructiveActions = false\n[settings.confirmations]\nmoveWorkspaceApp = true",
    )
    #expect(config.settings.confirmations[.moveWorkspaceApp])
    #expect(ConfirmationKind.allCases.filter { $0 != .moveWorkspaceApp }.allSatisfy { !config.settings.confirmations[$0] })
    let encoded = try TOMLEncoder().encode(config)
    #expect(!String(decoding: encoded, as: UTF8.self).contains("confirmDestructiveActions"))
    let roundTrip = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    expectNoDifference(roundTrip.settings.confirmations, config.settings.confirmations)
  }

  @Test(arguments: ConfirmationKind.allCases)
  func `each confirmation can be disabled independently`(_ kind: ConfirmationKind) throws {
    var settings = AppSettings.Confirmations()
    settings[kind] = false
    let roundTrip = try TOMLDecoder().decode(AppSettings.Confirmations.self, from: TOMLEncoder().encode(settings))
    #expect(!roundTrip[kind])
    #expect(ConfirmationKind.allCases.filter { $0 != kind }.allSatisfy { roundTrip[$0] })
  }

  @Test(arguments: ["\"typo\"", "42", "[]"])
  func `invalid auto balance reports the field and uses its default`(_ value: String) throws {
    let reports = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { domain, message, _ in
        reports.withValue { $0.append("\(domain): \(message)") }
      }
    } operation: {
      try TOMLDecoder().decode(AppConfig.self, from: "[settings.layout]\nautoBalance = \(value)")
    }
    expectNoDifference(config.settings.layout.autoBalance, .none)
    #expect(reports.value.count == 1)
    #expect(reports.value.first?.contains("settings.layout.autoBalance") == true)
  }

  @Test(arguments: ["true", "false", "\"both\"", "\"none\"", "\"horizontal\"", "\"vertical\"", ""])
  func `legacy and current auto balance settings decode without warnings`(_ value: String) throws {
    let reports = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { domain, _, _ in reports.withValue { $0.append(domain) } }
    } operation: {
      try TOMLDecoder().decode(AppConfig.self, from: "[settings.layout]\n" + (value.isEmpty ? "" : "autoBalance = \(value)"))
    }
    let expected: AutoBalanceMode =
      switch value {
      case "true",
           "\"both\"": .both
      case "\"horizontal\"": .horizontal
      case "\"vertical\"": .vertical
      default: .none
      }
    expectNoDifference(config.settings.layout.autoBalance, expected)
    #expect(reports.value.isEmpty)
  }

  @Test
  func `typoed settings field reports and uses default`() throws {
    let toml = """
      [settings.general]
      launchAtLogin = "yes"
      """
    let reported = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { domain, message, _ in
        reported.withValue { $0.append("\(domain): \(message)") }
      }
    } operation: {
      try TOMLDecoder().decode(AppConfig.self, from: toml)
    }
    // The typo'd field falls back to its default…
    #expect(config.settings.general.launchAtLogin == false)
    #expect(config.settings.visibility.overlayAwareApps.isEmpty)
    // …and the user is told, instead of a silent reset.
    #expect(
      reported.value.contains { $0.hasPrefix("Settings:") && $0.contains("launchAtLogin") }
    )
  }

  @Test
  func `missing keys default without reporting`() throws {
    let reported = LockIsolated(0)
    let config = try withDependencies {
      $0.errorReporter.report = { _, _, _ in reported.withValue { $0 += 1 } }
    } operation: {
      try TOMLDecoder().decode(AppConfig.self, from: "")
    }
    #expect(config.settings.general.launchAtLogin == false)
    #expect(config.settings.switching.recentAcrossDisplays)
    #expect(config.settings.switching.includeSharedAppsInWindowSwitcher)
    #expect(config.settings.switching.toggleBorrowOnRepeat)
    #expect(ConfirmationKind.allCases.allSatisfy { config.settings.confirmations[$0] })
    #expect(config.settings.hud.windowCycle)
    #expect(config.settings.hud.position == .top)
    #expect(config.settings.hud.size == .standard)
    #expect(config.hooks.isEmpty)
    #expect(reported.value == 0)
  }

  @Test
  func `profile without workspace chains defaults to an empty list`() throws {
    let profileID = UUID()
    let toml = """
      [[profiles]]
      id = "\(profileID.uuidString)"
      name = "Default"
      workspaces = []
      """

    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)

    #expect(decoded.profiles.count == 1)
    #expect(decoded.profiles[0].workspaceChains.isEmpty)
  }

  @Test
  func `workspace chains decode and round trip ordered stable references`() throws {
    let profileID = UUID()
    let firstWorkspaceID = UUID()
    let secondWorkspaceID = UUID()
    let chainID = UUID()
    let toml = """
      [[profiles]]
      id = "\(profileID.uuidString)"
      name = "Default"

      [[profiles.workspaces]]
      id = "\(firstWorkspaceID.uuidString)"
      name = "Code"
      displayHint = "display-a::Studio Display"

      [[profiles.workspaces]]
      id = "\(secondWorkspaceID.uuidString)"
      name = "Chat"
      displayHint = "display-b::Built-in Retina Display"

      [[profiles.workspaceChains]]
      id = "\(chainID.uuidString)"
      name = "Coding"
      workspaceIds = ["\(firstWorkspaceID.uuidString)", "\(secondWorkspaceID.uuidString)"]
      """

    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)
    let profile = try #require(decoded.profiles.first)
    let chain = try #require(profile.workspaceChains.first)

    #expect(chain.id == chainID)
    #expect(chain.name == "Coding")
    #expect(chain.workspaceIDs == [firstWorkspaceID, secondWorkspaceID])
    #expect(chain.dynamicWorkspaceIDs.isEmpty)
    #expect(profile.validateWorkspaceChains().isValid)

    let encoded = try TOMLEncoder().encode(decoded)
    let roundTripped = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(roundTripped == decoded)
    let encodedText = String(decoding: encoded, as: UTF8.self)
    #expect(encodedText.contains("workspaceChains"))
    #expect(encodedText.contains("workspaceIds"))
  }

  @Test
  func `workspace chain dynamic IDs decode and round trip`() throws {
    let profileID = UUID()
    let firstWorkspaceID = UUID()
    let secondWorkspaceID = UUID()
    let chainID = UUID()
    let toml = """
      [[profiles]]
      id = "\(profileID.uuidString)"
      name = "Default"

      [[profiles.workspaces]]
      id = "\(firstWorkspaceID.uuidString)"
      name = "Code"
      displayHint = "display-a::Studio Display"

      [[profiles.workspaces]]
      id = "\(secondWorkspaceID.uuidString)"
      name = "Chat"

      [[profiles.workspaceChains]]
      id = "\(chainID.uuidString)"
      name = "Coding"
      workspaceIds = ["\(firstWorkspaceID.uuidString)", "\(secondWorkspaceID.uuidString)"]
      dynamicWorkspaceIds = ["\(firstWorkspaceID.uuidString)"]
      """

    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)
    let chain = try #require(decoded.profiles.first?.workspaceChains.first)

    #expect(chain.dynamicWorkspaceIDs == [firstWorkspaceID])
    #expect(decoded.profiles.first?.validateWorkspaceChains().isValid == true)

    let encoded = try TOMLEncoder().encode(decoded)
    let encodedText = String(decoding: encoded, as: UTF8.self)
    #expect(encodedText.contains("dynamicWorkspaceIds"))
    let roundTripped = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(roundTripped == decoded)
  }

  @Test
  func `empty workspace chain dynamic IDs stay omitted when encoding`() throws {
    let first = Workspace(name: "Code")
    let second = Workspace(name: "Chat")
    let chain = WorkspaceChain(
      workspaceIDs: [first.id, second.id],
      dynamicWorkspaceIDs: [],
    )
    let profile = Profile(
      name: "Default",
      workspaceChains: [chain],
      workspaces: [first, second],
    )

    let encoded = try TOMLEncoder().encode(AppConfig(profiles: [profile]))
    let encodedText = String(decoding: encoded, as: UTF8.self)

    #expect(encodedText.contains("workspaceChains"))
    #expect(!encodedText.contains("dynamicWorkspaceIds"))
  }

  @Test
  func `empty workspace chains stay omitted when encoding`() throws {
    let profile = Profile(name: "Default")
    let encoded = try TOMLEncoder().encode(AppConfig(profiles: [profile]))

    #expect(!String(decoding: encoded, as: UTF8.self).contains("workspaceChains"))
  }

  @Test(arguments: HUDPosition.allCases)
  func `HUD position decodes and round trips`(_ position: HUDPosition) throws {
    let toml = """
      [settings.hud]
      position = "\(position.rawValue)"
      """
    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)

    #expect(decoded.settings.hud.position == position)

    let encoded = try TOMLEncoder().encode(decoded)
    let roundTripped = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(roundTripped.settings.hud == decoded.settings.hud)
  }

  @Test
  func `invalid HUD position reports and uses top`() throws {
    let reported = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { domain, message, _ in
        reported.withValue { $0.append("\(domain): \(message)") }
      }
    } operation: {
      try TOMLDecoder().decode(
        AppConfig.self,
        from: """
          [settings.hud]
          position = "middle"
          """,
      )
    }

    #expect(config.settings.hud.position == .top)
    #expect(reported.value.contains { $0.contains("settings.hud.position") })
  }

  @Test(arguments: HUDSize.allCases)
  func `HUD size decodes and round trips`(_ size: HUDSize) throws {
    let toml = """
      [settings.hud]
      size = "\(size.rawValue)"
      """
    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)

    #expect(decoded.settings.hud.size == size)

    let encoded = try TOMLEncoder().encode(decoded)
    let roundTripped = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(roundTripped.settings.hud == decoded.settings.hud)
  }

  @Test
  func `invalid HUD size reports and uses default`() throws {
    let reported = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { domain, message, _ in
        reported.withValue { $0.append("\(domain): \(message)") }
      }
    } operation: {
      try TOMLDecoder().decode(
        AppConfig.self,
        from: """
          [settings.hud]
          size = "huge"
          """,
      )
    }

    #expect(config.settings.hud.size == .standard)
    #expect(reported.value.contains { $0.contains("settings.hud.size") })
  }

  @Test
  func `shared app switcher option decodes and round trips`() throws {
    let toml = """
      [settings.switching]
      includeSharedAppsInWindowSwitcher = false
      """
    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)

    #expect(!decoded.settings.switching.includeSharedAppsInWindowSwitcher)

    let encoded = try TOMLEncoder().encode(decoded)
    let roundTripped = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(roundTripped.settings.switching == decoded.settings.switching)
  }

  @Test
  func `overlay aware apps normalize and round trip`() throws {
    let toml = """
      [settings.visibility]
      overlayAwareApps = [" notion.id ", "", "notion.id", "Com.Example.App"]
      """
    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)

    #expect(
      decoded.settings.visibility.overlayAwareApps
        == ["notion.id", "Com.Example.App"]
    )

    let encoded = try TOMLEncoder().encode(decoded)
    let roundTripped = try TOMLDecoder().decode(AppConfig.self, from: encoded)
    #expect(roundTripped.settings.visibility == decoded.settings.visibility)
  }

  @Test
  func `invalid overlay aware apps reports and uses default`() throws {
    let reported = LockIsolated<[String]>([])
    let config = try withDependencies {
      $0.errorReporter.report = { domain, message, _ in
        reported.withValue { $0.append("\(domain): \(message)") }
      }
    } operation: {
      try TOMLDecoder().decode(
        AppConfig.self,
        from: """
          [settings.visibility]
          overlayAwareApps = "notion.id"
          """,
      )
    }

    #expect(config.settings.visibility.overlayAwareApps.isEmpty)
    #expect(reported.value.contains { $0.contains("visibility.overlayAwareApps") })
  }

  @Test
  func `hooks decode with defaults and round trip`() throws {
    let toml = """
      [[hooks]]
      id = "notify"
      event = "workspaceActivated"
      command = ["/usr/bin/true"]

      [[hooks]]
      id = "profile-log"
      event = "profileChanged"
      enabled = false
      command = ["/bin/zsh", "-c", "print changed"]
      timeoutMs = 1234
      workingDirectory = "~/Documents"
      environment = { MODE = "test" }

      [[hooks]]
      id = "external-hud"
      event = "hud"
      command = ["/usr/bin/true"]
      """

    let decoded = try TOMLDecoder().decode(AppConfig.self, from: toml)

    #expect(decoded.hooks.count == 3)
    #expect(decoded.hooks[0].enabled)
    #expect(decoded.hooks[0].timeoutMs == 5_000)
    #expect(decoded.hooks[1].environment == ["MODE": "test"])
    #expect(decoded.hooks[2].event == .hud)

    let encoder = TOMLEncoder()
    let encoded = try encoder.encode(decoded)
    #expect(try TOMLDecoder().decode(AppConfig.self, from: encoded).hooks == decoded.hooks)
  }

  @Test
  func `unknown hook event fails the whole config decode`() {
    let toml = """
      [[hooks]]
      id = "unknown"
      event = "windowFocused"
      command = ["/usr/bin/true"]
      """

    #expect(throws: (any Error).self) {
      try TOMLDecoder().decode(AppConfig.self, from: toml)
    }
  }

  @Test
  func `legacy gesture finger count migrates to directional bindings`() throws {
    let toml = """
      [settings.gestures]
      enabled = true
      fingerCount = 4
      threshold = 0.42
      """
    let config = try TOMLDecoder().decode(AppConfig.self, from: toml)
    let gestures = config.settings.gestures

    #expect(gestures.enabled)
    #expect(gestures.threshold == 0.42)
    #expect(gestures.threeFinger == AppSettings.GestureBindings())
    #expect(gestures.fourFinger.left == .nextWorkspace)
    #expect(gestures.fourFinger.right == .previousWorkspace)
    #expect(gestures.fourFinger.up == .none)
    #expect(gestures.fourFinger.down == .none)
  }

  @Test
  func `directional gesture bindings decode without legacy defaults`() throws {
    let toml = """
      [settings.gestures]
      enabled = true

      [settings.gestures.threeFinger]
      up = "toggleFullscreen"

      [settings.gestures.fourFinger]
      down = "dismissBorrow"
      """
    let config = try TOMLDecoder().decode(AppConfig.self, from: toml)
    let gestures = config.settings.gestures

    #expect(gestures.threeFinger.up == .toggleFullscreen)
    #expect(gestures.threeFinger.left == .none)
    #expect(gestures.fourFinger.down == .dismissBorrow)
  }

  @Test
  func `workspace specific gesture binding uses stable ID coding`() throws {
    let id = try #require(UUID(uuidString: "01234567-89AB-CDEF-0123-456789ABCDEF"))
    let toml = """
      [settings.gestures.threeFinger]
      up = "activateWorkspace:\(id.uuidString)"

      [settings.gestures.fourFinger]
      down = "borrowWorkspace:\(id.uuidString)"
      """
    let gestures = try TOMLDecoder().decode(AppConfig.self, from: toml).settings.gestures

    #expect(gestures.threeFinger.up == .activateWorkspace(id))
    #expect(gestures.fourFinger.down == .borrowWorkspace(id))
  }

  @Test
  func `corrupt profiles section fails the decode`() {
    // `profiles` present but not an array of tables: defaulting here
    // would wipe the user's workspaces on the next write.
    #expect(throws: (any Error).self) {
      _ = try TOMLDecoder().decode(AppConfig.self, from: "profiles = 3")
    }
  }
}

// MARK: - RecommendedShortcutsTests

/// The recommended starter shortcuts seed a fresh install (`TatamiConfigKey`).
/// They're built from skhd strings via `HotKey(parsing:)`, which fails soft to
/// nil — so a typo'd string would silently ship an unbound action. Guard both
/// the parse and the resulting bindings being conflict-free.
struct RecommendedShortcutsTests {
  @Test
  func `layout reset is recommended only on fresh installs and never captures an existing shortcut`() throws {
    let recommended = AppSettings.Shortcuts.recommended
    #expect(recommended.balance?.symbols == "⌃⌥E")
    #expect(recommended.resetLayout?.symbols == "⌃⌥R")

    let legacy = try TOMLDecoder().decode(
      AppConfig.self,
      from: "[settings.shortcuts]\nbalance = \"ctrl + alt - r\"",
    )
    #expect(legacy.settings.shortcuts.balance == recommended.resetLayout)
    #expect(legacy.settings.shortcuts.resetLayout == nil)
    #expect(!legacy.hotKeyBindings.contains { $0.action == .resetLayout })
    let restored = try TOMLDecoder().decode(AppConfig.self, from: TOMLEncoder().encode(legacy))
    #expect(restored.settings.shortcuts == legacy.settings.shortcuts)
  }

  @Test
  func `balance and reset preserve distinct shortcut and gesture bindings`() throws {
    let toml = """
      [settings.shortcuts]
      balance = "ctrl + alt - r"
      resetLayout = "ctrl + alt - e"

      [settings.gestures.threeFinger]
      up = "balanceLayout"
      down = "resetLayout"
      """
    let config = try TOMLDecoder().decode(AppConfig.self, from: toml)
    let restored = try TOMLDecoder().decode(AppConfig.self, from: TOMLEncoder().encode(config))
    let settings = restored.settings
    #expect(settings.shortcuts.balance?.symbols == "⌃⌥R")
    #expect(settings.shortcuts.resetLayout?.symbols == "⌃⌥E")
    #expect(settings.gestures.threeFinger.up == .balanceLayout)
    #expect(settings.gestures.threeFinger.down == .resetLayout)
    #expect(restored.hotKeyBindings.first { $0.action == .balance }?.hotKey == settings.shortcuts.balance)
    #expect(restored.hotKeyBindings.first { $0.action == .resetLayout }?.hotKey == settings.shortcuts.resetLayout)
  }

  @Test
  func `every intended binding parses`() {
    let s = AppSettings.Shortcuts.recommended
    let bound: [HotKey?] = [
      s.focusLeft,
      s.focusRight,
      s.focusUp,
      s.focusDown,
      s.moveToNextWorkspace,
      s.moveToPreviousWorkspace,
      s.focusNextDisplay,
      s.focusPreviousDisplay,
      s.cycleNextWindow,
      s.cyclePreviousWindow,
      s.resizeGrow,
      s.resizeShrink,
      s.swapLeft,
      s.swapRight,
      s.swapUp,
      s.swapDown,
      s.toggleOrientation,
      s.toggleFullscreen,
      s.balance,
      s.resetLayout,
      s.toggleFloating,
      s.toggleSharedFloating,
      s.toggleSpaceActivated,
      s.toggleFocusedAppInActiveWorkspace,
      s.toggleAppInSharedApps,
      s.dismissBorrow,
    ]
    #expect(bound.allSatisfy { $0 != nil })
  }

  @Test
  func `seeded config has no conflicting bindings`() {
    // The exact fresh-install seed used by `@Shared(.tatamiConfig)`.
    let config = AppConfig(settings: AppSettings(shortcuts: .recommended))
    let bindings = config.hotKeyBindings
    #expect(!bindings.isEmpty)
    // No two distinct actions may resolve to the same key combo.
    let clashes = Dictionary(grouping: bindings, by: \.hotKey)
      .filter { Set($0.value.map(\.action)).count > 1 }
    #expect(
      clashes.isEmpty,
      "conflicting recommended shortcuts: \(clashes.keys.map(\.displayString))",
    )
  }
}
