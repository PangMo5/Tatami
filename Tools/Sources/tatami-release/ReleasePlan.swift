// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Both channels run in release.yml. Its run number is the monotonically
/// increasing CFBundleVersion, including across stable/nightly transitions.
struct ReleasePlan {

  // MARK: Lifecycle

  init(
    ref: String,
    version: String,
    build: Int,
    stable: Update,
    preview: Update?,
    sameAs: (String) throws -> Bool,
    feedIsCurrent: () throws -> Bool,
  ) throws {
    guard Self.validVersion(version), build > 0 else { throw ReleaseError("Invalid version or build") }
    self.version = version
    self.build = build
    stableTag = stable.tag
    nightly = ref == "refs/heads/main"
    tag = nightly ? "nightly-\(build)" : "v\(version)"
    guard nightly || ref == "refs/tags/\(tag)" else {
      throw ReleaseError("Release ref does not match TatamiVersion.current or main")
    }
    let latest = preview ?? stable
    if !nightly, stable.tag == tag {
      // Once a release exists its signed assets are the recovery source.
      // A re-run may finish Homebrew or site publication without replacing them.
      guard stable.build == build else { throw ReleaseError("Stable tag already published by a different run") }
      skip = "Stable release is already published"
      deploy = true
      return
    }
    if build < latest.build || (build == latest.build && tag != latest.tag) {
      throw ReleaseError("Run \(build) was superseded by \(latest.tag)")
    }
    if !nightly {
      guard version.compare(stable.version, options: .numeric) == .orderedDescending else {
        throw ReleaseError("Stable release must advance the current marketing version")
      }
      skip = nil
    } else if try sameAs(stable.tag) {
      skip = "Same product as \(stable.tag)"
    } else if let preview, try sameAs(preview.tag) {
      skip = "Same product as \(preview.tag)"
    } else {
      guard build > latest.build else { throw ReleaseError("A published build number cannot be reused") }
      skip = nil
    }
    deploy = try skip == nil || !feedIsCurrent()
  }

  // MARK: Internal

  /// A checkout can differ from the last tag without changing the product.
  /// Keep this list aligned with ProductBuilder. Documentation, test fixtures,
  /// CI edits and marketing content alone do not justify a new installer.
  static let productPaths = [
    "Tatami",
    "TatamiKit",
    "TatamiCLI",
    "TatamiCLIProtocol",
    "Package.swift",
    "Package.resolved",
    ".xcode-version",
    "Tools/Package.swift",
    "Tools/Package.resolved",
    "Tools/Sources/TatamiToolsKit/Product*.swift",
    ":(exclude)TatamiCLIProtocol/Sources/TatamiVersion.swift",
  ]

  let tag: String
  let version: String
  let build: Int
  let stableTag: String
  let nightly: Bool
  let skip: String?
  let deploy: Bool

  var outputs: [String: String] {
    [
      "version": version,
      "tag": tag,
      "stable": stableTag,
      "channel": nightly ? "nightly" : "stable",
      "asset": nightly ? "Tatami-Nightly-\(build).dmg" : "Tatami-\(version).dmg",
      "build": String(skip == nil),
      "deploy": String(deploy),
    ]
  }

  static func validVersion(_ version: String) -> Bool {
    version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil
  }

}
