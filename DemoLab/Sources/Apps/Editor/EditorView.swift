// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import DemoAppKit
import SwiftUI

// MARK: - EditorView

struct EditorView: View {

  // MARK: Internal

  let context: DemoRenderContext

  var body: some View {
    DemoWindow {
      DemoTitle("Editor / Draft", symbol: "chevron.left.forwardslash.chevron.right", accent: .blue)
      Spacer()
      Button("Save") {
        session.update { story in
          story.headline = headline
          story.body = description
          story.revision += 1
          story.approved = false
          story.checks = []
        }
      }.keyboardShortcut("s").accessibilityIdentifier("editor.save")
    } content: {
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          Image(systemName: "doc.richtext").foregroundStyle(mark)
          Text(verbatim: "photo-walk.md").fontWeight(.semibold)
          if headline != session.story.headline || description != session.story.body {
            Circle().fill(mark).frame(width: 8, height: 8)
          }
          Spacer()
          Image(systemName: "point.3.connected.trianglepath.dotted")
          Text(verbatim: "feat/river-walk")
        }.font(.system(size: 14, design: .monospaced))
          .padding(.horizontal, 20).padding(.vertical, 14)
          .foregroundStyle(.white.opacity(0.9))
          .background(Color.white.opacity(0.065))
        ScrollView {
          VStack(alignment: .leading, spacing: 19) {
            Text(verbatim: "field-club   /   content   /   walks   /   07")
              .font(.system(size: 15, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
            DraftFields(headline: $headline, description: $description)
            HStack {
              Image(systemName: "bolt.fill")
              Text("The title and description appear on the poster as soon as you save.")
            }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.73))
          }.padding(24)
        }
      }.background(Color(red: 0.091, green: 0.117, blue: 0.17))
    } status: {
      StoryStatus(
        headline == session.story.headline && description == session.story.body
          ? "All changes saved"
          : "Unsaved changes",
        error: session.error,
      )
      Spacer()
      Text("Revision \(session.story.revision)")
    }
    .onAppear {
      session.start()
      headline = session.story.headline
      description = session.story.body
    }
  }

  // MARK: Private

  @State private var session = StorySession()
  @State private var headline = LaunchStory().headline
  @State private var description = LaunchStory().body

}

private let mark = Color(red: 0.46, green: 0.8, blue: 0.94)

// MARK: - DraftFields

private struct DraftFields: View {

  // MARK: Internal

  @Binding var headline: String
  @Binding var description: String

  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      row(1) { Text(verbatim: "---").foregroundStyle(mark) }
      row(2) {
        Text(verbatim: "title:").foregroundStyle(mark)
        TextField("Headline", text: $headline, axis: .vertical)
          .textFieldStyle(.plain).foregroundStyle(value)
          .accessibilityIdentifier("editor.headline")
          .tint(.white)
      }
      row(3) { pair("series:", "field-club") }
      row(4) { pair("cover:", "/images/river.svg") }
      row(5) { pair("draft:", "true") }
      row(6) { Text(verbatim: "---").foregroundStyle(mark) }
      row(7) { Text(verbatim: "## ").foregroundStyle(mark)
        Text("Invite the photo club").foregroundStyle(paper).fontWeight(.semibold)
      }
      row(8) {
        TextEditor(text: $description)
          .scrollContentBackground(.hidden)
          .foregroundStyle(paper).lineSpacing(6).tint(.white)
          .frame(minHeight: 128).accessibilityIdentifier("editor.description")
      }
      row(9) {
        Text("Open to everyone").foregroundStyle(.white.opacity(0.65)).font(.callout)
        Spacer()
        Text("\(headline.count) / 40").foregroundStyle(headline.count > 40 ? Color.orange : value).font(.callout)
      }
    }.font(.system(size: 19, design: .monospaced))
      .environment(\.colorScheme, .dark)
  }

  // MARK: Private

  private let paper = Color(white: 0.93)
  private let value = Color(red: 0.67, green: 0.87, blue: 0.68)

  private func pair(_ key: String, _ text: String) -> some View {
    HStack {
      Text(verbatim: key).foregroundStyle(mark)
      Text(verbatim: text).foregroundStyle(value)
    }
  }

  private func row(_ index: Int, @ContentBuilder content: () -> some View) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 11) {
      Text(verbatim: String(index)).font(.system(size: 15, design: .monospaced))
        .foregroundStyle(.white.opacity(0.47)).frame(width: 21, alignment: .trailing)
      content()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

}
