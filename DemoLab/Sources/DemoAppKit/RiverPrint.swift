// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

// MARK: - RiverPrint

/// The event artwork shared by the organizer's brief and the live website preview.
public struct RiverPrint: View {

  // MARK: Lifecycle

  public init(theme: String = "sand") {
    self.theme = theme
  }

  // MARK: Public

  public var body: some View {
    Canvas { context, size in
      let scale = max(size.width / 1000, size.height / 500)
      context.translateBy(x: (size.width - 1000 * scale) / 2, y: (size.height - 500 * scale) / 2)
      context.scaleBy(x: scale, y: scale)
      let warm = theme == "sand"
      let forest = theme == "forest"
      let sky = Color(rgb: warm ? 0xf8e0b0 : forest ? 0xffedc4 : 0xb5d5ec)
      let water = Color(rgb: warm ? 0x387879 : forest ? 0x388b7c : 0x377ab2)
      let distant = Color(rgb: warm ? 0xbd9b73 : forest ? 0xa0b78b : 0x859ec7)
      let mid = Color(rgb: warm ? 0x637b68 : forest ? 0x478067 : 0x536ca3)
      let hill = Color(rgb: warm ? 0x2f5551 : forest ? 0x1a554d : 0x264d78)
      let shade = Color(rgb: warm ? 0x143c38 : forest ? 0x093f3c : 0x182e51)
      let ink = Color(rgb: 0x102b39)
      let paper = Color(rgb: 0xfff3d7)
      let orange = Color(rgb: warm ? 0xe96937 : forest ? 0xe99540 : 0xe7543f)
      let gold = Color(rgb: 0xffc867)
      func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
      }
      func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
        context.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c))
      }
      func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: Color) {
        context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(c))
      }
      func polygon(_ points: [(CGFloat, CGFloat)], _ color: Color) {
        var shape = Path()
        shape.addLines(points.map { point($0.0, $0.1) })
        shape.closeSubpath()
        context.fill(shape, with: .color(color))
      }
      func line(_ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ width: CGFloat, _ c: Color) {
        var shape = Path()
        shape.move(to: point(x, y))
        shape.addLine(to: point(x2, y2))
        context.stroke(shape, with: .color(c), style: StrokeStyle(lineWidth: width, lineCap: .round))
      }
      box(0, 0, 1000, 500, sky)
      dot(700, 134, 97, warm ? orange : gold)
      for (x, y, w) in [(65, 96, 180), (173, 112, 165), (513, 126, 110), (560, 134, 144), (805, 67, 140), (664, 166, 112)] {
        line(CGFloat(x), CGFloat(y), CGFloat(x + w), CGFloat(y), 6, paper.opacity(0.62))
      }
      for (x, y) in [(405, 70), (452, 97), (375, 114), (785, 120)] {
        let a = CGFloat(x)
        let b = CGFloat(y)
        var bird = Path()
        bird.move(to: point(a - 15, b - 6))
        bird.addQuadCurve(to: point(a, b), control: point(a - 6, b - 7))
        bird.addQuadCurve(to: point(a + 14, b - 10), control: point(a + 3, b - 9))
        context.stroke(bird, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
      }
      polygon(
        [(0, 213), (110, 132), (230, 190), (370, 166), (433, 184), (512, 151), (586, 190), (662, 171), (790, 200), (950, 128), (
          1000,
          143,
        ), (1000, 330), (0, 330)],
        distant,
      )
      polygon(
        [(0, 206), (95, 159), (255, 180), (310, 195), (456, 217), (580, 197), (680, 239), (840, 157), (900, 179), (1000, 123), (
          1000,
          331,
        ), (0, 331)],
        mid,
      )
      for i in 0..<23 {
        let x = CGFloat(i) * 43 + 3
        let y = 245 - CGFloat(i * 47 % 62)
        let width = CGFloat(29 + i * 9 % 15)
        box(x, y, width, 64, paper)
        box(x + width * 0.68, y, width * 0.32, 64, distant)
        polygon([(x - 3, y), (x + width * 0.4, y - 15), (x + width + 3, y)], i % 4 == 1 ? orange : hill)
        for j in 0..<2 { box(x + 5 + CGFloat(j) * 10, y + 6, 5, 8, hill) }
      }
      box(0, 282, 1000, 220, water)
      for i in 0..<48 {
        let y = CGFloat(288 + i * 37 % 210)
        let x = CGFloat(174 + i * 157 % 822)
        let l = CGFloat(4 + i * 137 % 89)
        line(x, y, x + l, y, i % 3 == 0 ? 4 : 2, (i % 2 == 0 ? sky : shade).opacity(0.32))
      }
      for i in 0..<16 {
        let x = CGFloat(613 + i * 43 % 89)
        let y = CGFloat(320 + i * 12)
        line(x, y, x + CGFloat(42 + i * 23 % 100), y, CGFloat(i % 4 + 2), gold.opacity(0.75))
      }
      polygon([(0, 194), (120, 218), (252, 236), (483, 289), (538, 311), (375, 323), (275, 380), (0, 460)], hill)
      polygon([(0, 290), (190, 314), (392, 329), (285, 378), (0, 456)], shade)
      // A line of masonry arches with open river visible between the piers.
      let deck: CGFloat = 236
      for i in 0..<5 {
        let x = CGFloat(i) * 164 + 228
        var arch = Path()
        arch.move(to: point(x, deck))
        arch.addLine(to: point(x + 166, deck))
        arch.addLine(to: point(x + 166, 337))
        arch.addLine(to: point(x + 153, 337))
        arch.addCurve(to: point(x + 13, 337), control1: point(x + 153, 241), control2: point(x + 13, 241))
        arch.addLine(to: point(x, 337))
        arch.closeSubpath()
        context.fill(arch.offsetBy(dx: -7, dy: 5), with: .color(ink))
        context.fill(arch, with: .color(paper))
        box(x - 13, 330, 28, 12, shade)
        line(x - 12, 346, x + 21, 346, 4, distant)
      }
      box(221, deck - 3, 789, 9, ink)
      line(228, deck - 14, 1000, deck - 14, 3, ink)
      for i in 0..<39 { box(CGFloat(224 + i * 21), deck - 14, 2, 12, ink) }
      // A passing tram gives the route a recognizable landmark.
      for car in 0..<2 {
        let x = CGFloat(441 + car * 93)
        box(x, 196, 90, 36, orange)
        box(x + 3, 192, 84, 5, ink)
        box(x, 201, 90, 17, paper)
        for i in 0..<6 { box(x + 5 + CGFloat(i * 14), 203, 10, 13, shade) }
        box(x + 2, 220, 86, 3, gold)
        dot(x + 15, 232, 5, ink)
        dot(x + 74, 232, 5, ink)
      }
      line(491, 192, 510, 178, 3, ink)
      line(510, 178, 536, 192, 3, ink)
      line(268, 177, 990, 177, 1, shade)
      for x in [332, 652, 922] { box(CGFloat(x), 168, 3, 67, shade) }
      func tree(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ c: Color) {
        box(x - 2, y - h, 4, h, ink)
        let r = h * 0.156
        for i in 0..<4 {
          let u = CGFloat(i)
          dot(x + (i % 2 == 0 ? -1 : 1) * r * 0.6, y - h + r * 0.7 + u * r * 0.93, r * (1 - u * 0.06), c)
        }
        line(x, y - h * 0.22, x, y - h * 0.92, max(2, h / 63), ink)
        line(x, y - h * 0.4, x - r * 0.77, y - h * 0.64, max(2, h / 70), ink)
      }
      for i in 0..<9 {
        tree(CGFloat(30 + i * 40), CGFloat(328 - i * 3), CGFloat(148 - i * 10), i % 3 == 2 ? orange : shade)
      }
      polygon([(1000, 283), (919, 300), (816, 361), (904, 375), (1000, 370)], hill)
      for i in 0..<6 { tree(CGFloat(866 + i * 30), 329, CGFloat(86 + i * 17), i % 3 == 0 ? mid : shade) }
      polygon([(0, 358), (175, 331), (415, 347), (323, 385), (230, 426), (212, 500), (0, 500)], gold)
      polygon([(0, 367), (126, 346), (372, 347), (299, 363), (181, 381), (116, 413), (0, 465)], paper)
      tree(70, 389, 267, shade)
      tree(133, 356, 183, hill)
      polygon([(452, 401), (528, 401), (511, 416), (467, 416)], paper)
      box(489, 354, 3, 47, shade)
      polygon([(485, 355), (485, 397), (458, 397)], paper)
      polygon([(497, 366), (497, 397), (522, 397)], orange)
      line(393, 421, 516, 421, 2, paper)
      line(467, 431, 531, 431, 3, shade.opacity(0.5))
      for i in 0..<15 {
        let x = CGFloat(729 + i * 22)
        dot(x, 528 - CGFloat(i * 6), CGFloat(48 + i % 4 * 11), i % 2 == 0 ? hill : shade)
      }
      for i in 0..<9 { dot(CGFloat(i * 43 - 20), 518 - CGFloat((8 - i) * 5), CGFloat(36 + i % 3 * 16), i % 3 == 0 ? orange : ink)
      }
    }
    .clipped()
    .accessibilityHidden(true)
  }

  // MARK: Private

  private let theme: String

}

extension Color {
  fileprivate init(rgb: Int) {
    self.init(
      .sRGB,
      red: Double((rgb >> 16) & 0xff) / 255,
      green: Double((rgb >> 8) & 0xff) / 255,
      blue: Double(rgb & 0xff) / 255,
    )
  }
}
