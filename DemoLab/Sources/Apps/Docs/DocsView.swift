// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import DemoAppKit
import SwiftUI

// MARK: - DocsView

struct DocsView: View {

  // MARK: Internal

  let context: DemoRenderContext

  var body: some View {
    DemoWindow {
      DemoTitle("Field notes", symbol: "book.closed", accent: .teal, subtitle: "Reference")
      Spacer()
      TextField("Search notes", text: $query).textFieldStyle(.roundedBorder).frame(maxWidth: 170)
        .accessibilityIdentifier("docs.search")
    } content: {
      HStack(spacing: 0) {
        BriefSidebar(page: $page)
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 24) {
            if
              !query.isEmpty,
              !String(localized: "title headline poster content route invitation")
                .localizedCaseInsensitiveContains(query)
            {
              StoryHeading("SEARCH", "No matches.", "Try “title” or “poster”.")
            } else if page == "brief", query.isEmpty {
              RiverPrint(theme: "forest").frame(height: 144).clipShape(.rect(cornerRadius: 10))
              StoryHeading(
                "FIELD CLUB / ROUTE",
                "Photo walk",
                "Walk along the river with a camera. Stop for coffee on the way back.",
              )
              BriefSection(
                "01",
                "Who can join?",
                "A photo walk for anyone who wants to see a familiar street in a new light.",
              )
              BriefSection(
                "02",
                "What should I bring?",
                "Any camera will do. Bring a phone if you like. We’ll swap our favorite shots over coffee.",
              )
              BriefSection(
                "03",
                "Which way are we going?",
                "Walk downstream past the small bookshop. We’ll finish at the café under the arches.",
              )
            } else {
              StoryHeading(
                "POSTER / COPY",
                "Invitation to the photo walk",
                "The poster needs a time, a meeting point and a short invitation.",
              )
              BriefSection(
                "01",
                "Lead with the time",
                "Use the meeting time as the title. Keep it under 40 characters.",
              )
              VStack(alignment: .leading, spacing: 12) {
                Text("POSTER TITLE").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Text("Saturday at 3 PM").font(.system(size: 27, weight: .semibold))
              }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.teal.opacity(0.08), in: .rect(cornerRadius: 12))
              BriefSection(
                "02",
                "Poster artwork",
                "Leave the river and the bridge in the frame. We need room for the title above them.",
              )
              BriefSection("03", "Final check", "Check the time with Mina, then send the print file to the team.")
            }
          }.padding(30)
        }.accessibilityIdentifier("docs.article").background(Color(nsColor: .textBackgroundColor))
      }
    } status: {
      StoryStatus("Shared with the photo club")
      Spacer()
      Text(page == "brief" && query.isEmpty ? LocalizedStringResource("Overview") : LocalizedStringResource("Copy notes"))
    }.onAppear {
      if context.ordinal % 2 == 1 {
        page = "content"
      }
    }
  }

  // MARK: Private

  @State private var page = "brief"
  @State private var query = ""

}

// MARK: - BriefSidebar

private struct BriefSidebar: View {
  @Binding var page: String

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("PROJECT").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 8)
      Button { page = "brief" } label: { Label("Overview", systemImage: "doc.text") }
        .padding(.vertical, 8)
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(page == "brief" ? Color.teal.opacity(0.14) : .clear, in: .rect(cornerRadius: 7))
        .accessibilityIdentifier("docs.overview")
      Button { page = "content" } label: { Label("Poster copy", systemImage: "text.alignleft") }
        .padding(.vertical, 8)
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(page == "content" ? Color.teal.opacity(0.14) : .clear, in: .rect(cornerRadius: 7))
        .accessibilityIdentifier("docs.content")
      Spacer()
    }.buttonStyle(.plain).font(.system(size: 14)).padding(15)
      .frame(width: 136).frame(maxHeight: .infinity).background(.quaternary.opacity(0.4))
  }
}

// MARK: - BriefSection

private struct BriefSection: View {

  // MARK: Lifecycle

  init(_ number: String, _ title: LocalizedStringResource, _ text: LocalizedStringResource) {
    self.number = number
    self.title = title
    self.text = text
  }

  // MARK: Internal

  let number: String
  let title: LocalizedStringResource
  let text: LocalizedStringResource

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Text(number).font(.system(size: 14, weight: .semibold, design: .monospaced)).foregroundStyle(.teal)
          .padding(7).background(Color.teal.opacity(0.11), in: .rect(cornerRadius: 6))
        Text(title)
      }.font(.system(size: 19, weight: .semibold))
      Text(text).font(.system(size: 16)).foregroundStyle(.secondary).lineSpacing(5)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

}
