// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import DemoAppKit
import SwiftUI

// MARK: - CanvasView

struct CanvasView: View {

  // MARK: Internal

  let context: DemoRenderContext

  var body: some View {
    DemoWindow {
      Image(systemName: "safari").foregroundStyle(.secondary)
      Text(verbatim: "localhost:4321/walks/07")
        .font(.system(size: 12, weight: .medium, design: .monospaced))
        .truncationMode(.middle)
        .lineLimit(1)
        .padding(.horizontal, 14).padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.06), in: .capsule)
      Button("Export") { exportPreview() }.accessibilityIdentifier("canvas.export")
      ForEach(["cobalt", "sand", "forest"], id: \.self) { theme in
        Button { session.update { $0.designTheme = theme } } label: {
          Circle().fill(theme == "cobalt" ? Color.blue : theme == "sand" ? Color.orange : Color.green)
            .frame(width: 15, height: 15)
            .padding(3).overlay { Circle().strokeBorder(
              Color.primary.opacity(session.story.designTheme == theme ? 0.6 : 0),
              lineWidth: 1.5,
            ) }
        }.buttonStyle(.plain)
          .accessibilityLabel(Text(DemoTheme.name(theme)))
          .accessibilityIdentifier("canvas.\(theme)")
          .help(Text(DemoTheme.name(theme)))
      }
    } content: {
      ScrollView {
        PagePreview(headline: session.story.headline, bodyText: session.story.body, theme: session.story.designTheme)
      }.background(Color(red: 0.08, green: 0.09, blue: 0.13))
    } status: {
      StoryStatus("Linked to the saved draft", error: session.error)
      Spacer()
      Text("\(String(localized: DemoTheme.name(session.story.designTheme))) · Revision \(session.story.revision)")
    }.onAppear { session.start() }
  }

  // MARK: Private

  @State private var session = StorySession()

  private func exportPreview() {
    let renderer = ImageRenderer(content: PagePreview(
      headline: session.story.headline,
      bodyText: session.story.body,
      theme: session.story.designTheme,
    ).frame(width: 1280).background(Color(red: 0.08, green: 0.09, blue: 0.13)))
    guard
      let image = renderer.nsImage,
      let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(
        using: .png,
        properties: [:],
      )
    else { session.error = String(localized: "Could not render the preview")
      return
    }
    do {
      try png.write(to: DemoControl.directory.appendingPathComponent("launch-preview.png"), options: .atomic)
      session.update { story in story.exported = true
        if let index = story.tasks.firstIndex(where: { $0.id == 2 }) {
          story.tasks[index].done = true
        }
      }
    } catch { session.error = String(describing: error) }
  }

}

// MARK: - PagePreview

private struct PagePreview: View {
  let headline: String
  let bodyText: String
  let theme: String

  var tint: Color {
    switch theme {
    case "sand": Color(red: 0.91, green: 0.80, blue: 0.59)
    case "forest": Color(red: 0.44, green: 0.76, blue: 0.62)
    default: Color(red: 0.47, green: 0.60, blue: 1.0)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("FIELD CLUB", systemImage: "aperture")
          .font(.system(size: 15, weight: .bold, design: .rounded))
        Spacer()
        Text("RIVER SERIES   /   07")
          .font(.system(size: 12, weight: .medium, design: .monospaced))
      }
      .foregroundStyle(.white)
      .padding(.horizontal, 28)
      .padding(.vertical, 18)

      VStack(alignment: .leading, spacing: 0) {
        RiverPrint(theme: theme).aspectRatio(2, contentMode: .fit)
        VStack(alignment: .leading, spacing: 15) {
          HStack {
            Label("PHOTO WALK", systemImage: "camera.aperture").tracking(1)
            Spacer()
            Text("One hour")
          }.font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
          Text(headline).font(.system(size: 45, weight: .bold, design: .serif)).tracking(-1.4)
            .lineLimit(3).minimumScaleFactor(0.65).foregroundStyle(.white)
          Text(bodyText).font(.system(size: 19)).lineSpacing(5).foregroundStyle(.white.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 670, alignment: .leading)
          Label("Join the walk", systemImage: "arrow.up.right")
            .font(.system(size: 16, weight: .semibold)).foregroundStyle(.black)
            .padding(.horizontal, 21).padding(.vertical, 12).background(tint, in: Capsule()).padding(.top, 4)
        }.padding(29)
      }
      .background(Color.white.opacity(0.045))
      .clipShape(.rect(cornerRadius: 19))
      .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(.white.opacity(0.12)) }
      .padding(.horizontal, 24)
      HStack(spacing: 28) {
        PreviewDetail("mappin.and.ellipse", "Meet", "North footbridge")
        PreviewDetail("camera", "Bring", "Camera or phone")
      }.padding(30)
    }.frame(maxWidth: 940, alignment: .leading).frame(maxWidth: .infinity)
  }
}

// MARK: - PreviewDetail

private struct PreviewDetail: View {
  init(_ number: String, _ title: LocalizedStringResource, _ description: LocalizedStringResource) {
    self.number = number
    self.title = title
    self.description = description
  }

  let number: String
  let title: LocalizedStringResource
  let description: LocalizedStringResource

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Image(systemName: number).font(.system(size: 16)).foregroundStyle(.white.opacity(0.4))
      Text(title).font(.system(size: 18, weight: .medium)).foregroundStyle(.white)
      Text(description).font(.system(size: 14)).foregroundStyle(.white.opacity(0.55))
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
