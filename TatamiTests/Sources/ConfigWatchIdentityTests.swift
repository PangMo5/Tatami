// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Darwin
import Foundation
import Sharing
import Testing
@testable import TatamiKit

@MainActor
struct ConfigWatchIdentityTests {
  @Test(.timeLimit(.minutes(1)))
  func `in-place edits and symlink replacement survive sibling atomic writes`() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let firstURL = directory.appendingPathComponent("one.toml")
    let secondURL = directory.appendingPathComponent("two.toml")
    let link = directory.appendingPathComponent("config.toml")
    let nextLink = directory.appendingPathComponent("replacement")
    let sibling = directory.appendingPathComponent("layouts.json")
    let profile = Profile(name: "ABC")
    var config = AppConfig(profiles: [profile])
    let original = try encodeTatamiConfig(config)
    try original.write(to: firstURL)
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: firstURL)

    let store = AsyncConfigStore(url: link)
    let shared = Shared(wrappedValue: config, TatamiConfigKey(
      base: .fileStorage(link, decode: decodeTatamiConfig, encode: encodeTatamiConfig),
      store: store,
    ))
    try await shared.load()
    let events = AsyncStream<Result<AppConfig?, any Error>>.makeStream()
    let subscription = store.subscribe(SharedSubscriber(callback: { events.continuation.yield($0) }))
    defer {
      subscription.cancel()
      events.continuation.finish()
    }
    await store.flush()
    var iterator = events.stream.makeAsyncIterator()
    for name in ["DEF", "GHI", "JKL"] {
      try Data("layout".utf8).write(to: sibling, options: .atomic)
      config.mutateProfile(profile.id) { $0.name = name }
      let updated = try encodeTatamiConfig(config)
      #expect(updated.count == original.count)
      if name == "GHI" {
        try updated.write(to: secondURL)
        try FileManager.default.createSymbolicLink(at: nextLink, withDestinationURL: secondURL)
        try #require(rename(nextLink.path, link.path) == 0)
      } else {
        let handle = try FileHandle(forWritingTo: link)
        try handle.write(contentsOf: updated)
        try handle.close()
      }
      let event = try #require(await iterator.next())
      let result = try event.get()
      #expect(result?.profiles.first?.name == name)
    }
  }
}
