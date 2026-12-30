// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Hummingbird
import ServiceLifecycle

/// Exercise the real Tatami → Codex → draft path with a labeled, fixed answer.
/// No inference, API keys, recorded user prompts, or provider accounts are needed.
struct ExampleRecommendation: Sendable {
  let plan: JSON

  func events() throws -> String {
    let text = try JSON.quote(plan.rendered())
    let response = #""id":"resp_example","object":"response","model":"tatami-example","created_at":0"#
    let item = #""id":"msg_example","type":"message","role":"assistant""#
    let message = #"{\#(item),"status":"completed","content":[{"type":"output_text","annotations":[],"text":\#(text)}]}"#
    let events = [
      ("created", #""response":{\#(response),"status":"in_progress","output":[]}"#),
      ("output_item.added", #""output_index":0,"item":{\#(item),"status":"in_progress","content":[]}"#),
      ("output_text.delta", #""output_index":0,"content_index":0,"item_id":"msg_example","delta":\#(text)"#),
      ("output_item.done", #""output_index":0,"item":\#(message)"#),
      ("completed", #""response":{\#(response),"status":"completed","output":[\#(message)]}"#),
    ]
    return events.enumerated().map { index, event in
      let type = "response." + event.0
      return "event: \(type)\ndata: {\"sequence_number\":\(index),\"type\":\"\(type)\",\(event.1)}\n\n"
    }.joined()
  }

  func application(ready: @escaping @Sendable (Int) -> Void) throws -> some ApplicationProtocol {
    let router = Router()
    let output = try events()
    let ids = plan["workspaces"].array.flatMap { $0["bundleIdentifiers"].array.map(\.str) }
    try require(!ids.isEmpty && ids.allSatisfy { $0.hasPrefix("dev.PangMo5.DemoLab.") }, "Expected Demo Lab apps only")
    router.post("/v1/responses") { request, _ -> Response in
      guard request.headers[.authorization] == nil else { throw HTTPError(.forbidden) }
      let body = try await request.body.collect(upTo: 1_048_576)
      let json = try JSON.parse(String(decoding: body.readableBytesView, as: UTF8.self))
      let input = try json["input"].rendered()
      guard
        json["model"].str == "tatami-example",
        json["stream"].boolean,
        input.contains("Help me configure Tatami"),
        ids.allSatisfy(input.contains)
      else { throw HTTPError(.badRequest) }
      return Response(
        status: .ok,
        headers: [.contentType: "text/event-stream", .cacheControl: "no-store"],
        body: .init(byteBuffer: .init(string: output)),
      )
    }
    return Application(
      router: router,
      configuration: .init(address: .hostname("127.0.0.1", port: 0)),
      onServerRunning: { channel in ready(channel.localAddress?.port ?? 0) },
    )
  }

  func record(_ take: @escaping @Sendable ([String: String]) async throws -> Void) async throws {
    let home = fm.temporaryDirectory.at("tatami-example-" + UUID().uuidString)
    try home.makeDirectory()
    defer { try? fm.removeItem(at: home) }
    let (ports, listener) = AsyncStream<Int>.makeStream()
    let app = try application { listener.yield($0) }
    let server = ServiceGroup(services: [app])
    try await withThrowingTaskGroup(of: Void.self) { group in
      group.addTask {
        defer { listener.finish() }
        try await server.run()
      }
      var iterator = ports.makeAsyncIterator()
      guard let port = await iterator.next(), port > 0 else {
        await server.triggerGracefulShutdown()
        try await group.waitForAll()
        throw ToolError("No example provider port")
      }
      do {
        try await take([
          "CODEX_HOME": home.path,
          "DEMOLAB_CODEX_EXAMPLE_PORT": String(port),
          "NO_PROXY": "localhost,127.0.0.1",
          "HTTP_PROXY": "http://127.0.0.1:9",
          "HTTPS_PROXY": "http://127.0.0.1:9",
        ])
      } catch {
        await server.triggerGracefulShutdown()
        try await group.waitForAll()
        throw error
      }
      await server.triggerGracefulShutdown()
      try await group.waitForAll()
    }
  }
}
