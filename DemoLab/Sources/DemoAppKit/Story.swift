// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Observation

// MARK: - StoryTask

public struct StoryTask: Codable, Identifiable, Equatable, Sendable {
  public init(id: Int, text: String, done: Bool) {
    self.id = id
    self.text = text
    self.done = done
  }

  public let id: Int
  public var text: String
  public var done: Bool
}

// MARK: - StoryMessage

public struct StoryMessage: Codable, Identifiable, Equatable, Sendable {
  public init(id: Int, author: String, text: String) {
    self.id = id
    self.author = author
    self.text = text
  }

  public let id: Int
  public let author: String
  public let text: String
}

// MARK: - CopyCheck

public struct CopyCheck: Codable, Identifiable, Equatable, Sendable {
  public let id: String
  public let title: String
  public let passed: Bool
}

// MARK: - LaunchStory

public struct LaunchStory: Codable, Equatable, Sendable {

  // MARK: Lifecycle

  public init(locale: DemoLocale = .selected) {
    self.locale = locale
    headline = locale.string("A Saturday afternoon photo walk along the river")
    body = locale
      .string(
        "Meet at the north footbridge. Bring a camera or your phone and spend an hour chasing the afternoon light."
      )
    tasks = [
      StoryTask(id: 1, text: locale.string("Confirm the meeting point"), done: false),
      StoryTask(id: 2, text: locale.string("Export the poster"), done: false),
    ]
    messages = [
      StoryMessage(
        id: 1,
        author: "Mina",
        text: locale.string("I just walked the route. The path along the river is open again!"),
      ),
      StoryMessage(id: 2, author: "You", text: locale.string("I’ll update the poster. What time did we agree on?")),
      StoryMessage(id: 3, author: "Mina", text: locale.string("Saturday at 3 PM. Let’s meet at the north footbridge.")),
    ]
  }

  // MARK: Public

  public let locale: DemoLocale
  public var headline: String
  public var body: String
  public var designTheme = "cobalt"
  public var exported = false
  public var revision = 1
  public var approved = false
  public var reviewComment = ""
  public var checks = [CopyCheck]()
  public var tasks: [StoryTask]
  public var messages: [StoryMessage]

  public func evaluateCopy() -> [CopyCheck] {
    [
      CopyCheck(
        id: "headline",
        title: locale.string("Title includes the start time"),
        passed: headline.contains(locale.string("3 PM")),
      ),
      CopyCheck(id: "body", title: locale.string("The invitation includes a description"), passed: body.count >= 20),
      CopyCheck(
        id: "meetingPoint",
        title: locale.string("Meeting point included"),
        passed: body.localizedCaseInsensitiveContains(locale.string("North footbridge")),
      ),
    ]
  }

}

// MARK: - StoryRepository

public struct StoryRepository: Sendable {

  // MARK: Lifecycle

  public init(file: URL = DemoControl.directory.appendingPathComponent("launch-story.json")) {
    self.file = file
  }

  // MARK: Public

  public static let changed = Notification.Name("dev.PangMo5.DemoLab.storyChanged")

  public let file: URL

  public func load() throws -> LaunchStory {
    guard FileManager.default.fileExists(atPath: file.path) else { return LaunchStory() }
    return try JSONDecoder().decode(LaunchStory.self, from: Data(contentsOf: file))
  }

  public func write(_ story: LaunchStory) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(story).write(to: file, options: .atomic)
    DistributedNotificationCenter.default().postNotificationName(
      Self.changed,
      object: nil,
      userInfo: nil,
      deliverImmediately: true,
    )
  }

}

// MARK: - StorySession

/// Shared persisted work, observed across the eight independent app processes.
@MainActor @Observable
public final class StorySession {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  public var story = LaunchStory()
  public var error = ""

  public func start() {
    refresh()
    guard observation == nil else { return }
    observation = DistributedNotificationCenter.default().addObserver(
      forName: StoryRepository.changed,
      object: nil,
      queue: .main,
    ) { [weak self] _ in
      Task { @MainActor in self?.refresh() }
    }
  }

  public func refresh() {
    do { story = try repository.load()
      error = ""
    } catch { self.error = String(describing: error) }
  }

  public func update(_ change: (inout LaunchStory) -> Void) {
    do {
      var latest = try repository.load()
      change(&latest)
      try repository.write(latest)
      story = latest
      error = ""
    } catch { self.error = String(describing: error) }
  }

  // MARK: Private

  @ObservationIgnored private var observation: NSObjectProtocol?
  @ObservationIgnored private let repository = StoryRepository()

}
