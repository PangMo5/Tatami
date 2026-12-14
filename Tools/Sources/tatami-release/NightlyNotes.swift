// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

extension Appcast {
  /// Nightlies have no stable changelog entry. Link the exact commits instead
  /// of showing the notes for a previously released marketing version.
  func withNightlyNotes(tag: String, stable: String, commit: String) throws -> Appcast {
    let update = try single(tag)
    guard
      update.nightly,
      stable.hasPrefix("v"),
      ReleasePlan.validVersion(String(stable.dropFirst())),
      commit.range(of: #"^[a-f0-9]{40}$"#, options: .regularExpression) != nil
    else { throw ReleaseError("Invalid Nightly release references") }
    let document = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
    guard let item = try document.nodes(forXPath: "/rss/channel/item").first as? XMLElement else {
      throw ReleaseError("Missing Nightly appcast item")
    }
    let title = "Tatami Nightly \(update.build)"
    item.elements(forName: "title").first?.stringValue = title
    let url = "https://github.com/\(Repository.name)/compare/\(stable)...\(commit)"
    let notes = [
      ("en", "This preview may be unstable.", "Changes since \(stable)"),
      ("ko", "시험 중인 기능이 있어 동작이 불안정할 수 있어요.", "\(stable) 이후 변경 사항"),
      ("ja", "テスト中の機能が含まれるため、動作が不安定な場合があります。", "\(stable) からの変更点"),
      ("zh-Hans", "此版本含有实验性功能，运行可能不稳定。", "查看自 \(stable) 以来的更改"),
      ("zh-Hant", "此版本包含實驗性功能，執行時可能不穩定。", "查看自 \(stable) 以來的變更"),
    ]
    for node in item.elements(forName: "description") { node.detach() }
    for (locale, warning, link) in notes {
      let html = "<h3>\(title)</h3><p>\(warning)</p><p><a href=\"\(url)\">\(link)</a></p>"
      let node = XMLElement(name: "description", stringValue: html)
      node.addAttribute(XMLNode.attribute(withName: "xml:lang", stringValue: locale) as! XMLNode)
      item.addChild(node)
    }
    let result = try Appcast(document.xmlData)
    guard result.updates == updates else { throw ReleaseError("Notes changed the signed update metadata") }
    return result
  }
}
