// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// An orphan tag, a draft or a partial upload is not a successful checkpoint.
struct GitHubRelease: Decodable {
  struct Asset: Decodable {
    let name: String
    let state: String
    let size: Int
  }

  let tagName: String
  let prerelease: Bool
  let draft: Bool
  let assets: [Asset]

  var nightlyBuild: Int? {
    guard
      tagName.hasPrefix("nightly-"),
      let number = Int(tagName.dropFirst("nightly-".count)),
      number > 0,
      tagName == "nightly-\(number)"
    else { return nil }
    return number
  }

  static func latestNightly(in listings: [Self], after stableBuild: Int) -> Self? {
    listings.filter {
      $0.prerelease && !$0.draft && ($0.nightlyBuild ?? 0) > stableBuild
    }.max { ($0.nightlyBuild ?? 0) < ($1.nightlyBuild ?? 0) }
  }

  static func load() throws -> (stable: Self, nightlies: [Self]) {
    let api = "repos/\(Repository.name)/releases"
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let stable = try decoder.decode(Self.self, from: Repository.output(["gh", "api", api + "/latest"]))
    guard stable.tagName.hasPrefix("v"), ReleasePlan.validVersion(String(stable.tagName.dropFirst())) else {
      throw ReleaseError("Expected a published vX.Y.Z release")
    }
    // Keep the paginated response small. Release bodies can include lengthy
    // changelogs and are never interpreted as input to the workflow.
    let records = try Repository.output([
      "gh",
      "api",
      "--paginate",
      api + "?per_page=100",
      "--jq",
      #".[] | select(.tag_name | startswith("nightly-")) | {tag_name, draft, prerelease, assets:[.assets[] | {name,state,size}]} | @json"#,
    ])
    return try (stable, records.split(separator: 10).map { try decoder.decode(Self.self, from: Data($0)) })
  }

  func uploadedSize(_ name: String) -> Int? {
    assets.first { $0.name == name && $0.state == "uploaded" && $0.size > 0 }?.size
  }

  func validate(_ feed: Appcast) throws -> Update {
    let item = try feed.single(tagName)
    guard
      !draft,
      prerelease == item.nightly,
      uploadedSize("appcast.xml") == feed.data.count,
      uploadedSize(item.asset) == item.length
    else { throw ReleaseError("Incomplete or mismatched release assets for \(tagName)") }
    return item
  }
}
