// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import DemoAppKit
import SwiftUI

// MARK: - ReviewView

struct ReviewView: View {

  // MARK: Internal

  let context: DemoRenderContext

  var body: some View {
    DemoWindow {
      DemoTitle("Print review", symbol: "checkmark.bubble", accent: .purple, subtitle: "Review / Poster")
      Spacer()
      Button("Run checks") { session.update { $0.checks = $0.evaluateCopy() } }
        .accessibilityIdentifier("review.check")
      Button {
        session.update { $0.approved = true }
      } label: { Text(session.story.approved ? LocalizedStringResource("Approved") : LocalizedStringResource("Approve")) }
        .disabled(session.story.checks.isEmpty || session.story.checks.contains { !$0.passed } || session.story.approved)
        .accessibilityIdentifier("review.approve")
    } content: {
      ScrollView {
        VStack(alignment: .leading, spacing: 26) {
          StoryHeading(
            "FIELD CLUB / PRINT",
            "Ready for Saturday?",
            "Compare the saved invitation with our field notes.",
          )
          DraftPreview(headline: session.story.headline, description: session.story.body)
          if session.story.headline != LaunchStory().headline {
            VStack(alignment: .leading, spacing: 0) {
              diff("−", LaunchStory().headline, Color.red)
              diff("+", session.story.headline, Color.green)
            }.clipShape(.rect(cornerRadius: 9))
          }
          if !session.story.checks.isEmpty {
            CopyChecksView(session.story.checks)
          }
          Divider()
          Text("COMMENTS").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
          if !session.story.reviewComment.isEmpty {
            Label(session.story.reviewComment, systemImage: "bubble.left.fill")
              .font(.system(size: 17)).padding(16).frame(maxWidth: .infinity, alignment: .leading)
              .background(Color.purple.opacity(0.06), in: .rect(cornerRadius: 10))
          }
          HStack {
            TextField("Write a comment", text: $comment).textFieldStyle(.roundedBorder)
              .accessibilityIdentifier("review.comment")
              .onSubmit { submit() }
            Button("Comment") { submit() }.disabled(comment.trimmingCharacters(in: .whitespaces).isEmpty)
              .accessibilityIdentifier("review.submit")
          }.controlSize(.large)
        }.padding(32)
      }.background(Color(nsColor: .textBackgroundColor))
    } status: {
      StoryStatus(
        session.story.approved ? "Approved for print" : "Reviewing revision \(session.story.revision)",
        error: session.error,
      )
      Spacer()
      Text("Print proof")
    }.onAppear { session.start() }
  }

  // MARK: Private

  @State private var session = StorySession()
  @State private var comment = ""

  private func diff(_ prefix: String, _ text: String, _ accent: Color) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(verbatim: prefix).foregroundStyle(accent)
      Text(text)
    }.font(.system(size: 16, design: .monospaced))
      .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(accent.opacity(0.08))
  }

  private func submit() {
    let text = comment.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    session.update { $0.reviewComment = text }
    comment = ""
  }

}

// MARK: - DraftPreview

private struct DraftPreview: View {
  let headline: String
  let description: String

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text("POSTER PREVIEW").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
      Text(headline).font(.system(size: 32, weight: .bold)).tracking(-0.6)
      Text(description).font(.system(size: 18)).foregroundStyle(.secondary).lineSpacing(5)
    }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.purple.opacity(0.045), in: .rect(cornerRadius: 14))
  }
}
