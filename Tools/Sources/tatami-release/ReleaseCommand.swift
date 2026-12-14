// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

@main
enum ReleaseCommand {
  static func main() {
    do {
      try run(Array(CommandLine.arguments.dropFirst()))
    } catch {
      FileHandle.standardError.write(Data("Release failed: \(error)\n".utf8))
      exit(1)
    }
  }

  static func run(_ args: [String]) throws {
    switch args.first {
    case "plan":
      let env = ProcessInfo.processInfo.environment
      guard
        let ref = env["GITHUB_REF"],
        let number = env["GITHUB_RUN_NUMBER"],
        let build = Int(number),
        let output = env["GITHUB_OUTPUT"]
      else { throw ReleaseError("Expected the release workflow environment") }
      let plan = try PublishedReleases().plan(ref: ref, build: build)
      let lines = plan.outputs.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)\n" }.joined()
      let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: output))
      defer { try? handle.close() }
      try handle.seekToEnd()
      try handle.write(contentsOf: Data(lines.utf8))
      print(plan.skip ?? "Build \(plan.tag)")
      if plan.skip != nil, plan.deploy {
        print("Resume site publication without rebuilding the app")
      }

    case "site-feed" where args.count == 3:
      let releases = try PublishedReleases()
      guard releases.stable.version == args[1] else {
        throw ReleaseError("Site build was superseded by \(releases.stable.tag)")
      }
      let same = try releases.preview != nil && Repository.sameProduct(
        Repository.fetch("refs/heads/main"),
        Repository.fetch("refs/tags/" + releases.stable.tag),
      )
      let feed = try releases.feed(mainMatchesStable: same)
      let output = URL(fileURLWithPath: args[2])
      try feed.data.write(to: output, options: .atomic)
      print("Site feed: \(feed.updates.map(\.tag).joined(separator: ", "))")

    case "nightly-notes" where args.count == 5:
      let file = URL(fileURLWithPath: args[1])
      let feed = try Appcast(Data(contentsOf: file))
      let result = try feed.withNightlyNotes(tag: args[2], stable: args[3], commit: args[4])
      try result.data.write(to: file, options: .atomic)

    case "verify" where args.count == 5:
      let feed = try Appcast(Data(contentsOf: URL(fileURLWithPath: args[1])))
      let update = try feed.single(args[2])
      guard update.version == args[3], String(update.build) == args[4] else {
        throw ReleaseError("Appcast version or build does not match the release")
      }
      print("Verified \(update.tag) build \(update.build)")

    default:
      throw ReleaseError(
        "Expected plan, site-feed VERSION PATH, nightly-notes PATH TAG STABLE SHA, or verify PATH TAG VERSION BUILD"
      )
    }
  }
}
