// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

// MARK: - Repository

enum Repository {
  static let name = "PangMo5/Tatami"
  static let liveURL = "https://tatami.pangmo5.dev/appcast.xml"

  static func output(_ arguments: [String]) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let result = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw ReleaseError("\(arguments.prefix(2).joined(separator: " ")) failed (\(process.terminationStatus))")
    }
    return result
  }

  static func text(_ arguments: [String]) throws -> String {
    try String(decoding: output(arguments), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func version() throws -> String {
    let file = try String(contentsOfFile: "TatamiCLIProtocol/Sources/TatamiVersion.swift", encoding: .utf8)
    let lines = file.components(separatedBy: "public static let current = \"")
    guard lines.count == 2, let version = lines.last?.split(separator: "\"").first, ReleasePlan.validVersion(String(version))
    else { throw ReleaseError("Could not read TatamiVersion.current") }
    return String(version)
  }

  static func sameProduct(_ lhs: String, _ rhs: String, checkout: String = ".") throws -> Bool {
    // Compare trees, independent of commit identity and timestamps. A failing
    // diff must never be mistaken for an empty result.
    let diff = ["git", "-C", checkout, "diff", "--name-only", "--no-renames", "--no-ext-diff", "-z", lhs, rhs, "--"]
    return try output(diff + ReleasePlan.productPaths).isEmpty
  }

  static func fetch(_ ref: String) throws -> String {
    _ = try output(["git", "fetch", "--quiet", "--no-tags", "--depth=1", "--filter=blob:none", "origin", ref])
    return try text(["git", "rev-parse", "FETCH_HEAD^{commit}"])
  }

  static func appcastData(_ tag: String) throws -> Data {
    try output(["gh", "release", "download", tag, "--repo", name, "--pattern", "appcast.xml", "--output", "-"])
  }

  static func matchesLiveFeed(_ expected: Data, response: Data) throws -> Bool {
    switch String(decoding: response.suffix(3), as: UTF8.self) {
    case "200": response.dropLast(3) == expected
    case "404": false
    default: throw ReleaseError("Could not verify the published update feed")
    }
  }
}

// MARK: - PublishedReleases

/// Resolve the releases inside the publication lock. A website-only deployment
/// must not drop a still-current preview or republish one superseded by stable.
struct PublishedReleases {

  // MARK: Lifecycle

  init() throws {
    let releases = try GitHubRelease.load()
    nightlies = releases.nightlies
    stableFeed = try Appcast(Repository.appcastData(releases.stable.tagName))
    stable = try releases.stable.validate(stableFeed)
    if let latest = GitHubRelease.latestNightly(in: nightlies, after: stable.build) {
      if latest.uploadedSize("appcast.xml") != nil {
        // Network errors must stop publication. A confirmed broken preview
        // must not displace stable or prevent a fresh build on the next run.
        let xml = try Repository.appcastData(latest.tagName)
        do {
          let feed = try Appcast(xml)
          let item = try latest.validate(feed)
          preview = item
          previewFeed = feed
          return
        } catch {
          print("::warning::Withdrawing invalid \(latest.tagName) metadata")
        }
      } else {
        print("::warning::Withdrawing \(latest.tagName) without an uploaded feed")
      }
    }
    preview = nil
    previewFeed = nil
  }

  // MARK: Internal

  let stable: Update
  let stableFeed: Appcast
  let preview: Update?
  let previewFeed: Appcast?

  let nightlies: [GitHubRelease]

  func feed(mainMatchesStable: Bool) throws -> Appcast {
    // A revert to the shipping product withdraws the earlier preview without
    // issuing another build or downgrading anyone who already installed it.
    guard let previewFeed, !mainMatchesStable else { return stableFeed }
    return try stableFeed.adding(previewFeed)
  }

  func plan(ref: String, build: Int) throws -> ReleasePlan {
    let version = try Repository.version()
    let candidate = try Repository.text(["git", "rev-parse", "HEAD"])
    var matches = [String: Bool]()
    func matchesTag(_ tag: String) throws -> Bool {
      if let result = matches[tag] {
        return result
      }
      let result = try Repository.sameProduct(candidate, Repository.fetch("refs/tags/" + tag))
      matches[tag] = result
      return result
    }
    if ref == "refs/heads/main" {
      let main = try Repository.fetch(ref)
      guard try Repository.sameProduct(candidate, main) else {
        throw ReleaseError("main has changed since this run was queued. Start a new run on main.")
      }
    }
    let plan = try ReleasePlan(
      ref: ref,
      version: version,
      build: build,
      stable: stable,
      preview: preview,
      sameAs: matchesTag,
      feedIsCurrent: {
        let expected = try feed(mainMatchesStable: matchesTag(stable.tag))
        let response = try Repository.output(["curl", "-sSL", "--max-time", "30", "-w", "%{http_code}", Repository.liveURL])
        return try Repository.matchesLiveFeed(expected.data, response: response)
      },
    )
    if plan.nightly, plan.skip == nil {
      let ref = "refs/tags/" + plan.tag
      guard
        !nightlies.contains(where: { $0.tagName == plan.tag }),
        try Repository.text(["git", "ls-remote", "--refs", "origin", ref]).isEmpty
      else { throw ReleaseError("Nightly tag or release already exists. Start a new run on main.") }
    }
    return plan
  }

}
