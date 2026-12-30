// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// A capture uses an installed Codex CLI with a temporary, account-free
/// provider. Never let the driver press an agent button on a normal launch.
struct CodexExample {

  // MARK: Lifecycle

  init?(environment: [String: String]) throws {
    guard let marker = environment["DEMOLAB_CODEX_EXAMPLE_PORT"] else { return nil }
    guard
      let port = UInt16(marker),
      port > 0,
      let path = environment["CODEX_HOME"],
      URL(fileURLWithPath: path).lastPathComponent.hasPrefix("tatami-example-")
    else { throw DemoCtlError.usage("Missing isolated Codex example home or port") }
    home = URL(fileURLWithPath: path, isDirectory: true)
    self.port = port
  }

  // MARK: Internal

  let home: URL
  let port: UInt16

  var configuration: String {
    """
    model = "tatami-example"
    model_provider = "local-example"
    cli_auth_credentials_store = "file"
    mcp_oauth_credentials_store = "file"
    check_for_update_on_startup = false
    [analytics]
    enabled = false
    [model_providers.local-example]
    name = "Tatami Demo Lab"
    base_url = "http://127.0.0.1:\(port)/v1"
    wire_api = "responses"
    requires_openai_auth = false
    """
  }

  func prepare() throws {
    guard try FileManager.default.contentsOfDirectory(atPath: home.path).isEmpty else {
      throw DemoCtlError.usage("The Codex example requires an empty temporary home")
    }
    try Data(configuration.utf8).write(to: home.appendingPathComponent("config.toml"), options: .withoutOverwriting)
  }

  func recordLaunch(_ pid: Int32) throws {
    try Data(String(pid).utf8).write(to: home.appendingPathComponent("tatami.pid"), options: .withoutOverwriting)
  }

  /// Guided Setup exposes the executable path as help text. Unlike the
  /// button label it is independent of the locale and the login status.
  func button(for pid: Int32, searchPath: String) throws -> String {
    try verify(pid)
    for directory in searchPath.split(separator: ":") where directory.hasPrefix("/") {
      let candidate = URL(fileURLWithPath: String(directory), isDirectory: true).appendingPathComponent("codex")
      var isDirectory: ObjCBool = false
      if
        FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
        !isDirectory.boolValue,
        FileManager.default.isExecutableFile(atPath: candidate.path)
      {
        return "help:" + candidate.path
      }
    }
    throw DemoCtlError.usage("The Codex example requires codex on PATH")
  }

  func verify(_ pid: Int32) throws {
    guard
      try String(contentsOf: home.appendingPathComponent("tatami.pid"), encoding: .utf8) == String(pid),
      try String(contentsOf: home.appendingPathComponent("config.toml"), encoding: .utf8) == configuration
    else { throw DemoCtlError.usage("The active Tatami process does not own this loopback example") }
  }

}
