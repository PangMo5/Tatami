// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import DemoAppKit
import SwiftUI

// MARK: - NotesView

struct NotesView: View {

  // MARK: Internal

  let context: DemoRenderContext

  var body: some View {
    DemoWindow {
      DemoTitle("To-do list", symbol: "checklist", accent: .orange, subtitle: "Notes")
      Spacer()
    } content: {
      ScrollView {
        VStack(alignment: .leading, spacing: 28) {
          StoryHeading("SATURDAY", "Photo walk", "A short list for the team.")
          ProgressView(value: Double(session.story.tasks.filter(\.done).count), total: Double(max(1, session.story.tasks.count)))
            .tint(.orange)
          VStack(spacing: 18) {
            ForEach(session.story.tasks) { item in
              ChecklistRow(item: item) {
                session.update { story in
                  guard let index = story.tasks.firstIndex(where: { $0.id == item.id }) else { return }
                  story.tasks[index].done.toggle()
                }
              }
            }
          }
          Divider()
          HStack(alignment: .top) {
            Image(systemName: "plus.circle").foregroundStyle(.orange).padding(.top, 5)
            TextField("Add a task", text: $newTask).textFieldStyle(.plain)
              .font(.system(size: 17)).accessibilityIdentifier("notes.newTask")
              .onSubmit { addTask() }
            Button("Add") { addTask() }.disabled(newTask.trimmingCharacters(in: .whitespaces).isEmpty)
              .accessibilityIdentifier("notes.add")
          }.padding(13).background(Color.orange.opacity(0.055), in: .rect(cornerRadius: 10))
          Text("Before we head out, check that everyone has the route.").font(.system(size: 14)).foregroundStyle(.secondary)
        }.padding(26).frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
      }.background(Color(nsColor: .textBackgroundColor))
    } status: {
      StoryStatus("Saved locally", error: session.error)
      Spacer()
      Text("\(session.story.tasks.filter(\.done).count) of \(session.story.tasks.count) done")
    }.onAppear { session.start() }
  }

  // MARK: Private

  @State private var session = StorySession()
  @State private var newTask = ""

  private func addTask() {
    let text = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    session.update { story in
      story.tasks.append(StoryTask(id: (story.tasks.map(\.id).max() ?? 0) + 1, text: text, done: false))
    }
    newTask = ""
  }

}

// MARK: - ChecklistRow

private struct ChecklistRow: View {
  let item: StoryTask
  let toggle: () -> Void

  var body: some View {
    Button(action: toggle) {
      HStack(alignment: .top, spacing: 12) {
        Image(systemName: item.done ? "checkmark.circle.fill" : "circle").foregroundStyle(item.done
          ? Color.orange
          : Color.secondary)
        Text(item.text).strikethrough(item.done).foregroundStyle(item.done ? Color.secondary : Color.primary)
        Spacer(minLength: 0)
      }.font(.system(size: 19)).frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(Color.orange.opacity(item.done ? 0.03 : 0.085), in: .rect(cornerRadius: 9))
    }.buttonStyle(.plain).accessibilityIdentifier("notes.task.\(item.id)")
  }
}
