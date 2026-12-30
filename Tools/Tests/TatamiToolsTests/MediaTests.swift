// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import TatamiToolsKit

var testWorkspace: Workspace {
  Workspace(root: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent())
}

// MARK: - TemporaryFixture

struct TemporaryFixture {
  init() throws {
    directory = fm.temporaryDirectory.at("tatami-tools-test-" + UUID().uuidString)
    try directory.makeDirectory()
  }

  let directory: URL

  func remove() {
    try? fm.removeItem(at: directory)
  }
}

@Test
func `localized scenes still match accepted scene data`() throws {
  for (file, text) in try SceneLocalizer(workspace: testWorkspace).outputs() { #expect(
    try JSON.read(file) == JSON.parse(text),
    "\(file.path)",
  ) }
}

@Test(arguments: locales)
func `every published walkthrough follows its localized captions and video clock`(locale: String) throws {
  let (_, manifest) = try SiteBuilder(workspace: testWorkspace).localeManifest(locale)
  for asset in manifest["assets"].array {
    let scene = try JSON.read(testWorkspace.scene(asset.merging([("locale", .string(locale))])))
    let captions = scene["steps"].array.filter { $0["kind"].str == "caption" && !$0["text"].str.isEmpty }
    let steps = asset["steps"].array
    let label = locale + "/" + asset["scene"].str
    #expect(!steps.isEmpty, "\(label)")
    #expect(steps.map { $0["text"].str } == captions.map { $0["text"].str }, "\(label)")
    var previous: Double = -1
    for step in steps {
      let start = step["start"].double
      #expect(start >= 0 && start > previous && start < asset["durationSeconds"].double, "\(label)")
      previous = start
    }
  }
}

@Test(arguments: Array(locales.dropFirst()))
func `example replies use the same translated workspace names as their UI checks`(locale: String) throws {
  let directory = testWorkspace.lab.at("scenes/" + locale)
  let cli = try JSON.read(directory.at("ai-start.json"))
  let paste = try JSON.read(directory.at("ai-draft.json"))
  let sample = try #require(paste["steps"].array.first { $0["kind"].str == "clipboard" })
  let plan = try JSON.parse(sample["text"].str)
  let names = Set(cli["exampleRecommendation"]["workspaces"].array.map { $0["name"].str })
  #expect(names.count == 2)
  #expect(names.isSubset(of: Set(plan["workspaces"].array.map { $0["name"].str })))
  #expect(!names.contains("Writing"))
  let checks = cli["steps"].array.filter { $0["kind"].str == "expectAssignment" && $0["present"].boolean }
  #expect(Set(checks.map { $0["workspace"].str }) == names)
  for scene in [cli, paste] {
    let assertions = scene["steps"].array.filter { $0["kind"].str == "expectValue" }
    #expect(!assertions.isEmpty)
    for item in assertions {
      #expect(names.contains(item["value"].str))
      #expect(item["identifier"].str == "text:" + item["value"].str)
    }
  }
}

@Test(arguments: locales)
func `the first AI draft covers only the selected apps and keeps the comparison beside a separate task`(locale: String) throws {
  let folder = testWorkspace.lab.at(locale == "en" ? "scenes" : "scenes/" + locale)
  let scene = try JSON.read(folder.at("ai-start.json"))
  let steps = scene["steps"].array
  let request = try #require(steps.firstIndex {
    $0["kind"].str == "click" && $0["identifier"].str == "workspaces.ai.ask.codex"
  })
  let clicks = steps[..<request].filter { $0["kind"].str == "click" }.map { $0["identifier"].str }
  let apps = scene["openingApps"].array.map(\.str)
  let picked = clicks.compactMap { id in
    apps.first { id == "button:" + $0 }.map { "dev.PangMo5.DemoLab." + $0 }
  }
  #expect(apps.count == 3)
  #expect(picked.count == apps.count)
  let groups = scene["exampleRecommendation"]["workspaces"].array
  let members = groups.map { $0["bundleIdentifiers"].array.map(\.str) }
  #expect(members.map(\.count).sorted() == [1, 2])
  #expect(picked.sorted() == members.flatMap { $0 }.sorted())
  #expect(members.contains(["dev.PangMo5.DemoLab.Editor", "dev.PangMo5.DemoLab.Docs"]))
  #expect(members.contains(["dev.PangMo5.DemoLab.Canvas"]))
  #expect(groups.allSatisfy { $0["stackGroups"].array.isEmpty && $0["floatingBundleIdentifiers"].array.isEmpty })
  let verified = steps.filter { $0["kind"].str == "expectAssignment" && $0["present"].boolean }
  #expect(verified.map { "dev.PangMo5.DemoLab." + $0["app"].str }.sorted() == picked.sorted())
}

@Test
func `narration edits preserve input and clock`() throws {
  let fixture = try TemporaryFixture()
  defer { fixture.remove() }
  let movie = fixture.directory.at("demo.mov")
  let current = fixture.directory.at("current.json")
  var scene = try JSON
    .parse(
      #"{"name":"demo","title":"Title","steps":[{"kind":"caption","text":"Old words"},{"kind":"key","chord":"cmd - n"},{"kind":"beat","ms":1200},{"kind":"typeText","app":"Docs","text":"Actual input"}]}"#
    )
  try scene.write(movie.replacingExtension("scene.json"))
  let record = try JSON.object([("sceneSHA256", .string(sha(movie.replacingExtension("scene.json"))))])
  let timeline = try JSON
    .parse(
      #"{"events":[{"track":"caption","text":"Old words","start":0.2,"end":3},{"track":"keys","text":"cmd - n","start":0.8,"end":2}]}"#
    )
  try timeline.write(movie.replacingExtension("timeline.json"))
  scene["steps"][0]["text"] = .string("New words")
  try scene.write(current)
  let narration = Narration(workspace: testWorkspace)
  let revised = try narration.revisedTimeline(movie: movie, asset: .object([]), record: record, current: current)
  #expect(revised["events"][0] == timeline["events"][0].merging([("text", .string("New words"))]))
  #expect(revised["events"][1] == timeline["events"][1])
  for (index, field, value) in [
    (1, "chord", JSON.string("cmd - w")),
    (2, "ms", .integer(1500)),
    (3, "text", .string("Different input")),
  ] {
    var changed = scene
    changed["steps"][index][field] = value
    try changed.write(current)
    #expect(throws: (any Error).self) { try narration.revisedTimeline(
      movie: movie,
      asset: .object([]),
      record: record,
      current: current,
    ) }
  }
  try scene.write(current)
  try movie.replacingExtension("rejected.json").write("{}")
  #expect(throws: (any Error).self) { try narration.verifiedScenes(
    movie: movie,
    asset: .object([]),
    record: record,
    current: current,
  ) }
  try fm.removeItem(at: movie.replacingExtension("rejected.json"))
  try movie.replacingExtension("scene.json").write("{}")
  #expect(throws: (any Error).self) { try narration.verifiedScenes(
    movie: movie,
    asset: .object([]),
    record: record,
    current: current,
  ) }
}

@Test
func `revised subtitles keep actual keycasts`() throws {
  let key = "Dialogue: 1,0:00:00.80,0:00:02.00,Keys,,0,0,0,,⌘N"
  let original = "Dialogue: 0,0:00:00.20,0:00:03.00,Caption,,0,0,0,,Old words\n" + key
  let timeline = try JSON.parse(#"{"events":[{"track":"caption","text":"새 창이 열려요.","start":0.2,"end":3}]}"#)
  let output = try Narration.reviseASS(original, timeline: timeline)
  #expect(output.contains(key))
  #expect(!output.contains("Old words"))
  #expect(output.contains("새 창이 열려요."))
  #expect(Narration.escaped(#"{x}\N"#) == #"｛x｝\{}N"#)
}

@Test(arguments: locales)
func `narration and shortcuts have a dedicated band outside both capture formats`(locale: String) throws {
  let styles = ["Caption", "Chapter", "Keys"].lazy.map { name in
    "Style: " + [
      name,
      "Helvetica Neue",
      "36",
      "&HFFFFFF",
      "&HFFFFFF",
      "&HFF000000",
      "&HFF000000",
      "0",
      "0",
      "0",
      "0",
      "100",
      "100",
      "0",
      "0",
      "1",
      "0",
      "0",
      "1",
      "128",
      "530",
      "24",
      "1",
    ].joined(separator: ",")
  }.joined(separator: "\n")
  let film = try FilmPresentation(workspace: testWorkspace)
  for dual in [false, true] {
    let height = dual ? 768 : 1368
    let result = try film.restyle("PlayResY: 1200\n" + styles, locale: locale, dual: dual)
    #expect(result.hasPrefix("PlayResY: \(height)\n"))
    let rows = lines(result).dropFirst().map { String($0.dropFirst(7)).components(separatedBy: ",") }
    let top = try #require(Int(rows[1][21]))
    #expect((36...41).contains(top))
    #expect(Array(rows[0][18..<22]) == ["7", "50", "460", String(top + 40)])
    #expect(Array(rows[1][18..<21]) == ["7", "50", "460"])
    #expect(Array(rows[2][18..<22]) == ["9", "1460", "50", "51"])
    #expect(rows.allSatisfy { $0[15] == "1" && $0[16] == "0" })
    #expect(film.videoFilter(dual: dual).contains("pad=1920:\(height):0:168"))
  }
}

@Test
func `accessible steps preserve real shortcut order and exclude clear events`() throws {
  let timeline = try JSON.parse(#"""
    {"events":[
      {"track":"caption","text":"Switch & return","start":0.12,"end":3},
      {"track":"keys","text":"ctrl + alt - h","start":1},
      {"track":"keys","text":"","start":2},
      {"track":"caption","text":"<Back>","start":3,"end":4},
      {"track":"keys","text":"cmd - a","start":3}
    ]}
    """#)
  let steps = Narration.steps(in: timeline)
  #expect(steps.array.map { $0["shortcuts"].array.map(\.str) } == [["ctrl + alt - h"], ["cmd - a"]])
  let asset = JSON.object([
    ("locale", .string("ko")),
    ("video", .string("../media/ko/tour.mp4")),
    ("sha256", .string("0123456789abcdef")),
    ("steps", steps),
  ])
  let html = try VideoGallery(workspace: testWorkspace).walkthrough(asset)
  #expect(html.contains("../media/ko/tour.mp4?v=0123456789ab#t=0.12"))
  #expect(html.contains("<kbd>ctrl + alt - h</kbd>"))
  #expect(html.contains("영상을 불러오지 못했어요."))
  #expect(html.contains(#"class="demo-retry">다시 시도</button>"#))
  #expect(html.contains(#"<span class="step-text">&lt;Back&gt;</span>"#))
  #expect(!html.contains("<Back>"))
}

@Test
func `walkthrough links have a keyframe no later than the caption`() throws {
  let steps = try JSON.parse(#"[{"start":0.12},{"start":4.64},{"start":5.91},{"start":8}]"#)
  #expect(try VideoExporter.seekFrames(steps: steps, duration: 11.8) == [139, 177, 240])
  let short = try JSON.parse(#"[{"start":0.12}]"#)
  #expect(try VideoExporter.seekFrames(steps: short, duration: 2).isEmpty)
  for invalid in [#"{}"#, #"{"start":-1}"#, #"{"start":3}"#, #"{"start":0.1}"#] {
    let invalidSteps = try JSON.parse(#"[{"start":0.12},\#(invalid)]"#)
    #expect(throws: ToolError.self) { try VideoExporter.seekFrames(steps: invalidSteps, duration: 3) }
  }
}

@Test
func `fonts must match and cover every caption glyph`() async throws {
  await #expect(throws: (any Error).self) { try await FilmPresentation.requireFont(
    "zh-Hant",
    texts: ["視窗"],
    resolved: "Verdana\n20-7e\n",
  ) }
  await #expect(throws: (any Error).self) { try await FilmPresentation.requireFont(
    "zh-Hant",
    texts: ["視窗"],
    resolved: "Heiti TC\n20-7e\n",
  ) }
  try await FilmPresentation.requireFont("en", texts: ["A window"], resolved: "Helvetica Neue\n20-7e\n")
}

@Test
func `export rejects unaccepted captures`() async throws {
  let fixture = try TemporaryFixture()
  defer { fixture.remove() }
  let movie = fixture.directory.at("tour.mov")
  let asset = try JSON.parse(#"{"scene":"tour","maxSeconds":48}"#)
  try copy(testWorkspace.scene(asset), movie.replacingExtension("scene.json"))
  var record = try JSON
    .parse(#"{"schemaVersion":2,"status":"passed","scene":"tour","overlay":"off","frames":1800,"droppedFrames":0}"#)
  record["sceneSHA256"] = .string(try sha(testWorkspace.scene(asset)))
  let timeline = try JSON.parse(#"{"durationSeconds":30,"events":[{"track":"caption","text":"Start","start":0.1,"end":30}]}"#)
  let info = try JSON.parse(#"{"format":{"duration":"30.1"},"streams":[{"codec_type":"video","width":1920,"height":1200}]}"#)
  try record.write(movie.replacingExtension("take.json"))
  try timeline.write(movie.replacingExtension("timeline.json"))
  let exporter = VideoExporter(workspace: testWorkspace)
  #expect(try await exporter.validateTake(movie: movie, asset: asset, info: info).1 == 30.1)
  for (key, value) in [
    ("status", JSON.string("failed")),
    ("sceneSHA256", .string("stale")),
    ("overlay", .string("keys")),
    ("droppedFrames", .integer(25)),
  ] {
    try record.merging([(key, value)]).write(movie.replacingExtension("take.json"))
    await #expect(throws: (any Error).self) { try await exporter.validateTake(movie: movie, asset: asset, info: info) }
  }
  try record.write(movie.replacingExtension("take.json"))
  try timeline.merging([("durationSeconds", .integer(26))]).write(movie.replacingExtension("timeline.json"))
  await #expect(throws: (any Error).self) { try await exporter.validateTake(movie: movie, asset: asset, info: info) }
  var late = timeline
  late["events"][0]["start"] = .decimal(1.5)
  try late.write(movie.replacingExtension("timeline.json"))
  await #expect(throws: (any Error).self) { try await exporter.validateTake(movie: movie, asset: asset, info: info) }
  try timeline.write(movie.replacingExtension("timeline.json"))
  var long = info
  long["format"]["duration"] = .string("60")
  await #expect(throws: (any Error).self) { try await exporter.validateTake(movie: movie, asset: asset, info: long) }
}

@Test
func `process arguments remain literal and failures propagate`() async throws {
  let literal = #"spaces; $(not-a-command) `unchanged`"#
  #expect(try await runProcess(["/bin/echo", literal], capture: true) == literal + "\n")
  await #expect(throws: (any Error).self) { try await runProcess(["/usr/bin/false"], capture: true) }
}

@Test
func `cancelled subprocess does not outlive its task`() async throws {
  let started = ContinuousClock.now
  let child = Task { try await runProcess(["/bin/sleep", "30"], capture: true) }
  try await Task.sleep(for: .milliseconds(100))
  child.cancel()
  await #expect(throws: (any Error).self) { try await child.value }
  #expect(started.duration(to: .now) < .seconds(5))
}

@Test
func `incomplete publication cannot become an empty successful batch`() throws {
  let fixture = try TemporaryFixture()
  defer { fixture.remove() }
  let workspace = Workspace(root: fixture.directory)
  let file = fixture.directory.at("DemoLab/publication.json")
  for invalid in [#"{}"#, #"{"assets":[]}"#, #"{"assets":[{"scene":"demo"}]}"#] {
    try file.write(invalid)
    #expect(throws: (any Error).self) { try workspace.assets }
  }
}

@Test
func `invalid copy cannot remove an existing artifact`() throws {
  let fixture = try TemporaryFixture()
  defer { fixture.remove() }
  let artifact = fixture.directory.at("accepted.json")
  try artifact.write("accepted evidence")
  #expect(throws: (any Error).self) { try copy(artifact, artifact) }
  #expect(throws: (any Error).self) { try copy(fixture.directory.at("missing.json"), artifact) }
  #expect(try artifact.text() == "accepted evidence")
}

@Test
func `replacing poster changes its cache key without changing the video URL`() throws {
  let fixture = try TemporaryFixture()
  defer { fixture.remove() }
  let poster = fixture.directory.at("borrow.jpg")
  try poster.write("first poster")
  let asset = try JSON
    .parse(
      #"{"scene":"borrow","locale":"en","title":"Borrow","description":"Borrow","video":"borrow.mp4","poster":"borrow.jpg","sha256":"0123456789abcdef","durationSeconds":14,"width":1920,"height":1200}"#
    )
  let gallery = try VideoGallery(workspace: testWorkspace)
  let first = try gallery.collection("borrow", assets: [asset], mediaDirectory: fixture.directory)
  try poster.write("updated poster")
  let second = try gallery.collection("borrow", assets: [asset], mediaDirectory: fixture.directory)
  #expect(first.contains("aspect-ratio: 1920 / 1200;"))
  var incomplete = asset
  incomplete.remove("height")
  #expect(throws: (any Error).self) {
    try gallery.collection("borrow", assets: [incomplete], mediaDirectory: fixture.directory)
  }
  #expect(first != second)
  #expect(first.contains("borrow.mp4?v=0123456789ab"))
  #expect(second.contains("borrow.mp4?v=0123456789ab"))
  #expect(try second.contains("borrow.jpg?v=" + sha(poster).prefix(12)))
  #expect(!second.contains(" poster="))
  #expect(second.contains("loading=\"lazy\""))
  #expect(try second.contains("--film-cover: url('borrow.jpg?v=" + sha(poster).prefix(12)))
}

@Test
func `a poster can follow a localized caption without landing on a fade`() throws {
  let timeline = try JSON.parse(#"""
    {"events":[
      {"track":"caption","text":"At the desk","start":0.17,"end":2.55},
      {"track":"caption","text":"Switch profiles","start":2.55,"end":4.6}
    ]}
    """#)
  for time in [2.48, 2.6] {
    #expect(throws: ToolError.self) {
      try VideoExporter.posterTime(asset: .object([("posterSeconds", .decimal(time))]), timeline: timeline, duration: 4.6)
    }
  }
  let asset = JSON.object([("posterCaptionIndex", .integer(1))])
  let time = try VideoExporter.posterTime(asset: asset, timeline: timeline, duration: 4.6)
  #expect(abs(time - 2.85) < 0.001)
}

@Test
func `poster selection uses the configured time and rejects invalid frames`() throws {
  let asset = try JSON.parse(#"{"posterSeconds":5}"#)
  #expect(try VideoExporter.posterTime(asset: asset, timeline: .object([]), duration: 14) == 5)
  for second in [-1, 14, 20] {
    #expect(throws: (any Error).self) {
      try VideoExporter.posterTime(asset: .object([("posterSeconds", .integer(second))]), timeline: .object([]), duration: 14)
    }
  }
  #expect(throws: (any Error).self) {
    try VideoExporter.posterTime(asset: asset.merging([("posterCaptionIndex", .integer(0))]), timeline: .object([]), duration: 14)
  }
}
