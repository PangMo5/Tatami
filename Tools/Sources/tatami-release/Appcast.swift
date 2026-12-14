// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

// MARK: - ReleaseError

struct ReleaseError: Error, CustomStringConvertible {
  init(_ description: String) {
    self.description = description
  }

  let description: String
}

// MARK: - Update

struct Update: Equatable {

  // MARK: Lifecycle

  init(_ item: XMLElement) throws {
    func value(_ key: String) -> String? {
      let nodes = item.elements(forName: "sparkle:" + key)
      return nodes.count == 1 && nodes[0].uri == Self.namespace ? nodes[0].stringValue : nil
    }
    let channels = item.elements(forName: "sparkle:channel")
    guard
      channels.isEmpty || value("channel") == "nightly",
      let number = value("version"),
      let build = Int(number),
      build > 0,
      String(build) == number,
      let version = value("shortVersionString"),
      ReleasePlan.validVersion(version),
      let enclosure = item.elements(forName: "enclosure").first,
      item.elements(forName: "enclosure").count == 1,
      let attribute = enclosure.attribute(forName: "sparkle:edSignature"),
      attribute.uri == Self.namespace,
      let signature = attribute.stringValue,
      Data(base64Encoded: signature)?.count == 64,
      let length = Int(enclosure.attribute(forName: "length")?.stringValue ?? ""),
      length > 0
    else { throw ReleaseError("Invalid channel, version or signed enclosure in the Tatami appcast") }
    self.build = build
    nightly = !channels.isEmpty
    self.version = version
    self.signature = signature
    self.length = length
    let url = "https://github.com/PangMo5/Tatami/releases/download/\(tag)/\(asset)"
    guard enclosure.attribute(forName: "url")?.stringValue == url else {
      throw ReleaseError("Unexpected download URL for \(tag)")
    }
  }

  // MARK: Internal

  static let namespace = "http://www.andymatuschak.org/xml-namespaces/sparkle"

  let build: Int
  let nightly: Bool
  let version: String
  let signature: String
  let length: Int

  var tag: String {
    nightly ? "nightly-\(build)" : "v\(version)"
  }

  var asset: String {
    nightly ? "Tatami-Nightly-\(build).dmg" : "Tatami-\(version).dmg"
  }

}

// MARK: - Appcast

/// A GitHub release carries one signed update. Only the site feed combines them.
/// The stable item stays untagged so every Sparkle client can see it.
struct Appcast {

  // MARK: Lifecycle

  init(_ data: Data) throws {
    // FoundationXML can recover a truncated document on Linux. Never publish
    // the original bytes unless they are themselves well formed.
    let parser = XMLParser(data: data)
    parser.shouldResolveExternalEntities = false
    guard parser.parse(), parser.parserError == nil else { throw ReleaseError("Malformed update XML") }
    let document = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
    guard
      let rss = document.rootElement(),
      rss.name == "rss",
      rss.namespace(forPrefix: "sparkle")?.stringValue == Update.namespace,
      rss.elements(forName: "channel").count == 1,
      let channel = rss.elements(forName: "channel").first
    else { throw ReleaseError("Malformed Sparkle RSS feed") }
    self.data = data
    updates = try channel.elements(forName: "item").map(Update.init)
    guard (1...2).contains(updates.count), Set(updates.map(\.nightly)).count == updates.count else {
      throw ReleaseError("Expected one item per update channel")
    }
  }

  // MARK: Internal

  let data: Data
  let updates: [Update]

  func single(_ tag: String) throws -> Update {
    guard updates.count == 1, let item = updates.first, item.tag == tag else {
      throw ReleaseError("Release appcast does not match \(tag)")
    }
    return item
  }

  func adding(_ preview: Appcast) throws -> Appcast {
    guard
      updates.count == 1,
      let stable = updates.first,
      !stable.nightly,
      preview.updates.count == 1,
      let nightly = preview.updates.first,
      nightly.nightly,
      nightly.build > stable.build
    else { throw ReleaseError("Only a newer, explicitly tagged nightly may be added to the stable feed") }
    // Keep the generated enclosures and localized release notes byte-for-byte.
    // Parse again after composition to verify both channels and their signatures.
    var feed = String(decoding: data, as: UTF8.self)
    let source = String(decoding: preview.data, as: UTF8.self)
    guard
      let start = source.range(of: "<item>"),
      let end = source.range(of: "</item>", options: .backwards),
      start.upperBound <= end.lowerBound,
      let insertion = feed.range(of: "</channel>", options: .backwards)
    else { throw ReleaseError("Missing appcast item or channel") }
    feed.insert(contentsOf: source[start.lowerBound..<end.upperBound] + "\n", at: insertion.lowerBound)
    let result = try Appcast(Data(feed.utf8))
    guard result.updates == [stable, nightly] else { throw ReleaseError("Appcast composition changed update metadata") }
    return result
  }

}
