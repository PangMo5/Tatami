// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Hummingbird
import HummingbirdTesting
import Testing
@testable import TatamiToolsKit

@Test
func `the local provider only answers anonymous requests about the fixture apps`() async throws {
  let plan = try JSON.parse(#"{"workspaces":[{"name":"Write","bundleIdentifiers":["dev.PangMo5.DemoLab.Editor"]}]}"#)
  let example = ExampleRecommendation(plan: plan)
  try await example.application { _ in }.test(.router) { client in
    let body = ByteBuffer(
      string: #"{"model":"tatami-example","stream":true,"input":"Help me configure Tatami dev.PangMo5.DemoLab.Editor"}"#
    )
    try await client.execute(uri: "/v1/responses", method: .post, body: body) { response in
      #expect(response.status == .ok)
      #expect(response.headers[.contentType] == "text/event-stream")
      let payload = String(decoding: response.body.readableBytesView, as: UTF8.self)
      let events = try payload.components(separatedBy: "\n").filter { $0.hasPrefix("data: ") }.map {
        try JSON.parse(String($0.dropFirst(6)))
      }
      let last = try #require(events.last)
      #expect(last["type"].str == "response.completed")
      let reply = try #require(last["response"]["output"].array.first?["content"].array.first?["text"].string)
      #expect(try JSON.parse(reply) == plan)
    }
    try await client.execute(uri: "/v1/responses", method: .post, headers: [.authorization: "test"], body: body) {
      #expect($0.status == .forbidden)
    }
    try await client.execute(uri: "/v1/responses", method: .post, body: .init(string: "{}")) {
      #expect($0.status == .badRequest)
    }
  }
}

@Test
func `example provider scopes the temporary CLI home to a single take`() async throws {
  let plan = try JSON.parse(#"{"workspaces":[{"name":"Write","bundleIdentifiers":["dev.PangMo5.DemoLab.Editor"]}]}"#)
  try await ExampleRecommendation(plan: plan).record { environment in
    let path = try #require(environment["CODEX_HOME"])
    let port = try #require(environment["DEMOLAB_CODEX_EXAMPLE_PORT"].flatMap(UInt16.init))
    #expect(port > 0)
    #expect(FileManager.default.fileExists(atPath: path))
    #expect(path.contains("tatami-example-"))
  }
}
