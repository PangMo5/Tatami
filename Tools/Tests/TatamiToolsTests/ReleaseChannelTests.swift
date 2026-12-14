// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import tatami_release

private func releaseXML(nightly: Bool, build: Int = 55, version: String = "1.16.1") -> String {
  let tag = nightly ? "nightly-\(build)" : "v\(version)"
  let file = nightly ? "Tatami-Nightly-\(build).dmg" : "Tatami-\(version).dmg"
  let signature = Data(repeating: UInt8(truncatingIfNeeded: build), count: 64).base64EncodedString()
  return """
    <?xml version="1.0"?><rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
      <channel><title>Tatami</title><item>
        <title>\(version)</title>
        \(nightly ? "<sparkle:channel>nightly</sparkle:channel>" : "")
        <sparkle:version>\(build)</sparkle:version>
        <sparkle:shortVersionString>\(version)</sparkle:shortVersionString>
        <enclosure url="https://github.com/PangMo5/Tatami/releases/download/\(tag)/\(file)" length="1000" sparkle:edSignature="\(signature)"/>
        <description xml:lang="ko">&lt;p&gt;안정 버전 &amp; 기능&lt;/p&gt;</description>
      </item></channel>
    </rss>
    """
}

private func feed(nightly: Bool, build: Int) throws -> Appcast {
  try Appcast(Data(releaseXML(nightly: nightly, build: build).utf8))
}

// MARK: - ReleaseChannelTests

struct ReleaseChannelTests {

  // MARK: Internal

  @Test
  func `nightly compares the product tree even across cherry-picks and reversions`() throws {
    let fixture = try TemporaryFixture()
    defer { fixture.remove() }
    let root = fixture.directory
    let git = ["git", "-C", root.path]
    _ = try Repository.output(git + ["init", "--quiet"])
    func tree() throws -> String {
      _ = try Repository.output(git + ["add", "--force", "--all"])
      return try Repository.text(git + ["write-tree"])
    }
    func write(_ path: String, _ contents: String) throws {
      let file = root.appendingPathComponent(path)
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(contents.utf8).write(to: file)
    }
    let file = "TatamiKit/Sources/Updater.swift"
    try write(file, "stable")
    let stable = try tree()
    for path in [
      "web/index.html",
      "docs/ko/README.md",
      "TatamiTests/Sources/Checks.swift",
      "DemoLab/scenes/settings.json",
      "TatamiCLIProtocol/Sources/TatamiVersion.swift",
    ] {
      try write(path, "changed")
    }
    #expect(try Repository.sameProduct(stable, tree(), checkout: root.path))
    try write(file, "nightly")
    let nightly = try tree()
    #expect(try !Repository.sameProduct(stable, nightly, checkout: root.path))
    try write(file, "stable")
    #expect(try Repository.sameProduct(stable, tree(), checkout: root.path))
    for path in [
      "Tatami/Resources/Localizable.xcstrings",
      "TatamiCLI/Sources/TatamiCLI.swift",
      "TatamiCLIProtocol/Sources/CLIMessage.swift",
      "Tools/Sources/TatamiToolsKit/ProductBuilder.swift",
      "Package.resolved",
      ".xcode-version",
    ] {
      let before = try tree()
      try write(path, "product input")
      #expect(try !Repository.sameProduct(before, tree(), checkout: root.path), "\(path)")
    }
  }

  @Test
  func `signed items stay separate and preview notes identify the exact source`() throws {
    let stable = try feed(nightly: false, build: 54)
    let original = try feed(nightly: true, build: 55)
    let commit = String(repeating: "a", count: 40)
    let preview = try original.withNightlyNotes(tag: "nightly-55", stable: "v1.16.1", commit: commit)
    let update = try preview.single("nightly-55")
    #expect(update.nightly)
    #expect(update.asset == "Tatami-Nightly-55.dmg")
    #expect(preview.updates == original.updates)
    let result = try stable.adding(preview)
    let xml = String(decoding: result.data, as: UTF8.self)
    #expect(result.updates == stable.updates + preview.updates)
    #expect(xml.contains("안정 버전 &amp; 기능"))
    #expect(xml.contains("Tatami Nightly 55"))
    #expect(xml.contains("/compare/v1.16.1...\(commit)"))
    #expect(xml.components(separatedBy: "<description ").count == 7)
    #expect(throws: ReleaseError.self) { try result.single("nightly-55") }
    #expect(throws: ReleaseError.self) { try original.withNightlyNotes(tag: "nightly-55", stable: "v1.16.1", commit: "<script>") }
  }

  @Test
  func `a preview cannot become stable by losing a channel or changing a download URL`() throws {
    let stable = try feed(nightly: false, build: 54)
    let preview = try feed(nightly: true, build: 55)
    #expect(throws: ReleaseError.self) { try stable.single("nightly-55") }
    #expect(throws: ReleaseError.self) { try preview.single("v1.16.1") }
    #expect(throws: ReleaseError.self) { try stable.adding(stable) }
    #expect(throws: ReleaseError.self) { try stable.adding(feed(nightly: true, build: 54)) }
    #expect(throws: ReleaseError.self) { try stable.adding(feed(nightly: true, build: 53)) }
    let xml = releaseXML(nightly: true)
    for broken in [
      xml.replacing("</rss>", with: ""),
      xml.replacing("<item>", with: "<item xmlns:sparkle=\"urn:other\">"),
      xml.replacing("<sparkle:channel>nightly</sparkle:channel>", with: ""),
      xml.replacing(">nightly<", with: ">Nightly<"),
      xml.replacing("<item>", with: "<item><sparkle:channel>nightly</sparkle:channel>"),
      xml.replacing("sparkle:edSignature", with: "signature"),
      xml.replacing("github.com", with: "downloads.invalid"),
      xml.replacing("Tatami-Nightly-55.dmg", with: "Tatami-1.16.1.dmg"),
      xml.replacing("length=\"1000\"", with: "length=\"0\""),
    ] {
      #expect(broken != xml)
      #expect(throws: ReleaseError.self) { try Appcast(Data(broken.utf8)) }
    }
  }

  @Test
  func `the highest published preview must be newer than stable`() {
    var candidates = ["rc-1", "nightly-99", "nightly-123", "nightly-105", "nightly-+500", "nightly-0555", "v2.0.0"].map {
      GitHubRelease(tagName: $0, prerelease: true, draft: false, assets: [])
    }
    candidates.append(.init(tagName: "nightly-124", prerelease: true, draft: true, assets: []))
    candidates.append(.init(tagName: "nightly-125", prerelease: false, draft: false, assets: []))
    #expect(GitHubRelease.latestNightly(in: candidates, after: 54)?.nightlyBuild == 123)
    #expect(GitHubRelease.latestNightly(in: candidates, after: 123) == nil)
    #expect(GitHubRelease.latestNightly(in: [], after: 54) == nil)
  }

  @Test
  func `only completed uploads matching both signed assets qualify`() throws {
    let cast = try feed(nightly: true, build: 55)
    let item = try cast.single("nightly-55")
    let xml = GitHubRelease.Asset(name: "appcast.xml", state: "uploaded", size: cast.data.count)
    let dmg = GitHubRelease.Asset(name: item.asset, state: "uploaded", size: item.length)
    func check(_ assets: [GitHubRelease.Asset], draft: Bool = false, preview: Bool = true) throws -> Update {
      try GitHubRelease(tagName: item.tag, prerelease: preview, draft: draft, assets: assets).validate(cast)
    }
    #expect(try check([xml, dmg]) == item)
    #expect(throws: ReleaseError.self) { try check([xml]) }
    #expect(throws: ReleaseError.self) { try check([dmg]) }
    #expect(throws: ReleaseError.self) { try check([xml, dmg], draft: true) }
    #expect(throws: ReleaseError.self) { try check([xml, dmg], preview: false) }
    #expect(throws: ReleaseError.self) { try check([xml, .init(name: item.asset, state: "uploaded", size: 5)]) }
    #expect(throws: ReleaseError.self) { try check([xml, .init(name: item.asset, state: "starter", size: item.length)]) }
  }

  @Test
  func `confirmed missing feeds can be restored while API failures stop publication`() throws {
    let expected = Data("test-feed".utf8)
    #expect(try Repository.matchesLiveFeed(expected, response: Data("test-feed200".utf8)))
    #expect(try !Repository.matchesLiveFeed(expected, response: Data("stale200".utf8)))
    #expect(try !Repository.matchesLiveFeed(expected, response: Data("missing404".utf8)))
    for status in ["401", "403", "500", "000", ""] {
      #expect(throws: ReleaseError.self) { try Repository.matchesLiveFeed(expected, response: Data(status.utf8)) }
    }
  }

  @Test(arguments: ["v1.16.1", "nightly-55"])
  func `matching stable or latest nightly skips macOS even when the feed needs repair`(match: String) throws {
    for current in [true, false] {
      let plan = try makePlan(match: match, current: current)
      #expect(plan.skip != nil)
      #expect(plan.outputs["build"] == "false")
      #expect(plan.deploy == !current)
    }
  }

  @Test
  func `only new product contents create a new preview and stable always advances`() throws {
    let plan = try makePlan()
    #expect(plan.skip == nil && plan.deploy)
    #expect(plan.outputs["asset"] == "Tatami-Nightly-56.dmg")
    #expect(plan.outputs["channel"] == "nightly")
    #expect(plan.tag == "nightly-56")
    let stable = try makePlan(ref: "refs/tags/v1.16.2", version: "1.16.2", match: "nightly-55")
    #expect(stable.skip == nil && stable.deploy)
    #expect(stable.outputs["asset"] == "Tatami-1.16.2.dmg")
    #expect(stable.outputs["channel"] == "stable")
    let retry = try makePlan(ref: "refs/tags/v1.16.1", build: 54)
    #expect(retry.skip != nil && retry.deploy)
    let nightlyRetry = try makePlan(build: 55, match: "nightly-55")
    #expect(nightlyRetry.skip != nil && !nightlyRetry.deploy)
  }

  @Test
  func `non-main dispatches, mismatched versions and stale jobs cannot publish`() throws {
    #expect(throws: ReleaseError.self) { try makePlan(ref: "refs/heads/feature") }
    #expect(throws: ReleaseError.self) { try makePlan(ref: "refs/tags/v1.16.2") }
    #expect(throws: ReleaseError.self) { try makePlan(ref: "refs/tags/v1.15.0", version: "1.15.0") }
    #expect(throws: ReleaseError.self) { try makePlan(build: 53) }
    #expect(throws: ReleaseError.self) { try makePlan(build: 55) }
    #expect(throws: ReleaseError.self) { try makePlan(ref: "refs/tags/v1.16.1") }
  }

  // MARK: Private

  private func makePlan(
    ref: String = "refs/heads/main",
    version: String = "1.16.1",
    build: Int = 56,
    match: String? = nil,
    current: Bool = true,
  ) throws -> ReleasePlan {
    try ReleasePlan(
      ref: ref,
      version: version,
      build: build,
      stable: feed(nightly: false, build: 54).single("v1.16.1"),
      preview: feed(nightly: true, build: 55).single("nightly-55"),
      sameAs: { $0 == match },
      feedIsCurrent: { current },
    )
  }

}
