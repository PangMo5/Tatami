// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import cmark_gfm
import cmark_gfm_extensions
import Foundation

// MARK: - ReferencePages

/// Render the reviewed documents in the same build as the videos. A link from
/// a paused demo can land on the relevant heading before any script has run.
struct ReferencePages {

  // MARK: Internal

  static let guides = ["cli.html": "CLI.md", "configuration.html": "CONFIGURATION.md"]

  let workspace: Workspace
  let locale: String

  func populate(_ pageTree: HTMLNode, page: String) throws {
    if let name = Self.guides[page] {
      let path = "docs/" + name
      let builder = DocumentBuilder(workspace: workspace)
      let source = try builder.destination(path, locale).text()
      let anchors = try builder.headings(workspace.root.at(path).text())
      let guide = try guide(source, anchors: anchors)
      try replaceContent(in: pageTree, id: "content", children: guide.body)
      try replaceContent(in: pageTree, id: "side-nav", children: guide.navigation)
    } else if page == "releases.html" {
      let file = DocumentBuilder(workspace: workspace).destination("CHANGELOG.md", locale)
      try replaceContent(in: pageTree, id: "list", children: releases(file.text()))
    }
  }

  func guide(_ source: String, anchors: [String]) throws -> (body: [HTMLChild], navigation: [HTMLChild]) {
    let (blocks, markers) = try Self.blocks(source)
    var navigation = [HTMLChild]()
    var heading = 0
    var content = [HTMLChild]()
    for block in blocks {
      if let node = block.node {
        switch node.tag {
        case "h1",
             "h2",
             "h3",
             "h4",
             "h5",
             "h6":
          try require(anchors.indices.contains(heading), "Unexpected reference heading: \(node.label)")
          let id = anchors[heading]
          for alias in markers[heading, default: []] where alias != id {
            content.append(.node(HTMLNode("span", [("id", alias), ("class", "guide-anchor")])))
          }
          node["id"] = id
          heading += 1
          if node.tag == "h2" || node.tag == "h3" {
            let attrs = [("href", "#" + id), ("class", node.tag == "h2" ? "lvl-2" : "lvl-3")]
            navigation.append(.node(HTMLNode("a", attrs, [.text(node.label)])))
          }

        case "table":
          try Self.labelTable(node)
          content.append(.node(HTMLNode("div", [("class", "doc-table")], [block])))

        default: break
        }
        node.walk { element in
          if element.tag == "a", let href = element["href"] {
            element["href"] = localLink(href)
          }
        }
        if node.tag == "table" {
          continue
        }
      }
      content.append(block)
    }
    try require(heading == anchors.count, "Reference heading count changed for \(locale)")
    return (content, navigation)
  }

  func releases(_ source: String) throws -> [HTMLChild] {
    let (blocks, _) = try Self.blocks(source)
    var entries = [HTMLChild]()
    var body: HTMLNode?
    let input = DateFormatter()
    input.locale = Foundation.Locale(identifier: "en_US_POSIX")
    input.dateFormat = "yyyy-MM-dd"
    input.timeZone = TimeZone(secondsFromGMT: 0)
    let output = DateFormatter()
    output.locale = Foundation.Locale(identifier: locale)
    output.dateStyle = .long
    output.timeZone = input.timeZone

    for block in blocks {
      guard let title = block.node, title.tag == "h2" else {
        body?.children.append(block)
        continue
      }
      body = nil
      guard let match = matches(#"^v?(\d+\.\d+\.\d+)(?:\s+\((\d{4}-\d{2}-\d{2})\))?$"#, title.label).first else { continue }
      let version = match[1]
      let tag = "v" + version
      let link = HTMLNode("a", [
        ("class", "release-tag"),
        ("href", "https://github.com/PangMo5/Tatami/releases/tag/" + tag),
      ], [.text(tag)])
      let header = HTMLNode("div", [("class", "release-top")], [
        .node(HTMLNode("h2", [], [.text(version)])),
        .node(link),
      ])
      if let date = input.date(from: match[2]) {
        header.children.append(.node(HTMLNode("time", [("class", "release-date"), ("datetime", match[2])], [
          .text(output.string(from: date))
        ])))
      }
      let notes = HTMLNode("div", [("class", "md")])
      entries.append(.node(HTMLNode("article", [("class", "release"), ("id", tag)], [.node(header), .node(notes)])))
      body = notes
    }
    try require(!entries.isEmpty, "No stable release notes for \(locale)")
    return entries
  }

  // MARK: Private

  private static func blocks(_ source: String) throws -> ([HTMLChild], [Int: [String]]) {
    let text = replacing(DocumentBuilder.navigationPattern, in: source) { _ in "" }
    let structure = MarkdownStructure(text)
    let headings = Set(structure.headingLines)
    var markers = [Int: [String]]()
    var heading = 0
    var markdown = [String]()
    for (number, line) in lines(text).enumerated() {
      if headings.contains(number) {
        heading += 1
      }
      if !structure.codeLines.contains(number), let marker = matches(#"^<a id="([\w-]+)"></a>$"#, line).first {
        markers[heading, default: []].append(marker[1])
      } else {
        markdown.append(line)
      }
    }
    // GFM's safe rendering mode preserves literal <arguments> in command
    // examples. Only the explicit heading markers above are reintroduced.
    let body = markdown.joined(separator: "\n")
    cmark_gfm_core_extensions_ensure_registered()
    guard let parser = cmark_parser_new(0) else { throw ToolError("Markdown parser unavailable") }
    defer { cmark_parser_free(parser) }
    guard let tables = cmark_find_syntax_extension("table"), cmark_parser_attach_syntax_extension(parser, tables) != 0
    else { throw ToolError("Markdown table support unavailable") }
    cmark_parser_feed(parser, body, body.utf8.count)
    guard let document = cmark_parser_finish(parser) else { throw ToolError("Markdown parsing failed") }
    defer { cmark_node_free(document) }
    guard let html = cmark_render_html(document, 0, cmark_parser_get_syntax_extensions(parser))
    else { throw ToolError("Markdown rendering failed") }
    defer { free(html) }
    return try (translationTree(String(cString: html)).children, markers)
  }

  private static func labelTable(_ table: HTMLNode) throws {
    var labels = [String]()
    table["role"] = "table"
    try table.walk { element in
      if element.tag == "th" {
        labels.append(element.label)
        element["scope"] = "col"
      }
      if element.tag == "tr" {
        element["role"] = "row"
        let cells = element.children.compactMap(\.node).filter { $0.tag == "td" }
        guard !cells.isEmpty else { return }
        try require(cells.count == labels.count, "Mismatched table headers")
        for (cell, label) in zip(cells, labels) {
          cell["role"] = "cell"
          cell["data-label"] = label
        }
        cells.first?.walk(wrapSettingName)
      }
    }
  }

  /// Give narrow tables word boundaries without adding spaces to copied keys.
  private static func wrapSettingName(_ node: HTMLNode) {
    guard
      node.tag == "code",
      node.children.count == 1,
      let name = node.children.first?.text,
      fullMatch("[a-z][a-zA-Z0-9]+", name)
    else { return }
    var parts = [HTMLChild]()
    var start = name.startIndex
    for i in name.indices.dropFirst() where name[i].isUppercase && name[name.index(before: i)].isLowercase {
      parts.append(.text(String(name[start..<i])))
      parts.append(.node(HTMLNode("wbr")))
      start = i
    }
    parts.append(.text(String(name[start...])))
    node.children = parts
  }

  private func replaceContent(in document: HTMLNode, id: String, children: [HTMLChild]) throws {
    var targets = [HTMLNode]()
    document.walk {
      if $0["id"] == id {
        targets.append($0)
      }
    }
    try require(targets.count == 1, "Expected one reference container: \(id)")
    targets[0].children = children
  }

  private func localLink(_ href: String) -> String {
    guard var parts = URLComponents(string: href) else { return href }
    if parts.host == "tatami.pangmo5.dev", parts.scheme == "https" {
      // Keep previews and deployed sites on their own origin.
      let suffix = href.dropFirst("https://tatami.pangmo5.dev/".count)
      return (locale == "en" ? "./" : "../") + suffix
    }
    if
      parts.scheme == nil,
      parts.host == nil,
      let page = Self.guides.first(where: { $0.value == parts.path })?.key
    {
      parts.path = "./" + page
      return parts.string ?? href
    }
    return href
  }

}

extension HTMLNode {
  fileprivate var label: String {
    children.map { $0.text ?? $0.node?.label ?? "" }.joined()
  }
}
