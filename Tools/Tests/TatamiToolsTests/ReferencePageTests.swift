// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import TatamiToolsKit

@Test
func `guide headings, aliases and mobile column labels work before scripts run`() throws {
  let renderer = ReferencePages(workspace: testWorkspace, locale: "ko")
  let guide = try renderer.guide("""
    <!-- LANGUAGE-LINKS:START -->
    [English](../CLI.md)
    <!-- LANGUAGE-LINKS:END -->
    # 명령줄
    <a id="old"></a>
    <a id="starting"></a>
    ## 시작

    [참고](CONFIGURATION.md#hooks) · [시연](https://tatami.pangmo5.dev/ko/#demo-cli)

    | 명령 | 용도 |
    | --- | --- |
    | `tatami workspace activate <name>` | 전환 |
    | `checkForUpdatesAutomatically` | `someValue` |

    <script>window.bad = true</script>

    ```html
    <a id="literal"></a>
    ```
    """, anchors: ["cli", "starting"])
  let body = guide.body.map { $0.render() }.joined()
  #expect(body.contains(#"<h2 id="starting">시작</h2>"#))
  #expect(body.contains(#"id="old""#))
  #expect(body.contains(#"data-label="용도""#))
  #expect(body.contains("activate &lt;name&gt;"))
  #expect(body.contains("<code>check<wbr>For<wbr>Updates<wbr>Automatically</code>"))
  #expect(body.contains("<code>someValue</code>"))
  #expect(body.replacing("<wbr>", with: "").contains("<code>checkForUpdatesAutomatically</code>"))
  #expect(body.contains(#"&lt;a id="literal"&gt;"#))
  #expect(body.contains(#"href="./configuration.html#hooks""#))
  #expect(body.contains(#"href="../ko/#demo-cli""#))
  #expect(!body.contains("window.bad"))
  #expect(!body.contains("English"))
  #expect(guide.navigation.count == 1)
  #expect(guide.navigation.first?.render().contains("href=\"#starting\"") == true)
  #expect(throws: (any Error).self) { try renderer.guide("# 글", anchors: []) }
}

@Test
func `release notes use only stable headings outside code blocks`() throws {
  let renderer = ReferencePages(workspace: testWorkspace, locale: "ja")
  let entries = try renderer.releases("""
    ## Unreleased
    Pending
    ## 2.0.0 (2026-06-08)
    このバージョンの変更点
    ```sh
    ## 2.1.0
    ```
    ## Nightly
    Private preview
    ## v1.9.0
    Stable
    """)
  #expect(entries.count == 2)
  let html = entries.map { $0.render() }.joined()
  #expect(html.contains("このバージョンの変更点"))
  #expect(html.contains("releases/tag/v2.0.0"))
  #expect(html.contains("datetime=\"2026-06-08\""))
  #expect(!html.contains("releases/tag/v2.1.0"))
  #expect(!html.contains("Private preview"))
  #expect(!html.contains("Pending"))
}

@Test(arguments: locales)
func `all web references include the published text and links`(locale: String) throws {
  let renderer = ReferencePages(workspace: testWorkspace, locale: locale)
  let builder = DocumentBuilder(workspace: testWorkspace)
  for page in SiteBuilder.pages where page != "index.html" {
    let document = try translationTree(testWorkspace.root.at("web/" + page).text())
    try renderer.populate(document, page: page)
    let html = document.render()
    #expect(!html.contains("cdn.jsdelivr.net"))
    // A localized suffix immediately after a punctuated button name can
    // leave both emphasis delimiters visible. Ignore literal code samples.
    document.walk { element in
      guard ["p", "li", "td"].contains(element.tag) else { return }
      for text in element.children.compactMap(\.text) where text.contains("**") {
        Issue.record("Unrendered emphasis in \(locale)/\(page): \(text)")
      }
    }
    if let name = ReferencePages.guides[page] {
      let ids = try builder.headings(testWorkspace.root.at("docs/" + name).text())
      for id in ids {
        #expect(html.components(separatedBy: "id=\"\(id)\"").count == 2, "\(page) / \(locale) / \(id)")
      }
      #expect(html.contains("<table"))
      #expect(html.contains("data-label="))
    } else {
      let changelog = try builder.destination("CHANGELOG.md", locale).text()
      let version = try #require(matches(#"(?m)^## v?(\d+\.\d+\.\d+)"#, changelog).first?[1])
      #expect(html.contains("releases/tag/v" + version))
    }
  }
}
