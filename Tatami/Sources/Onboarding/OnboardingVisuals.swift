// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import TatamiKit

// MARK: - OnboardingMonitorShell

/// The same monitor silhouette frames the Welcome canvas and actual practice measurements.
struct OnboardingMonitorShell: View {
  let screen: CGRect
  var focused = false
  var compact = false

  var body: some View {
    let rim: CGFloat = compact ? 2 : 4
    let bezel = screen.insetBy(dx: -rim, dy: -rim)
    let crown: CGFloat = compact ? 6 : 11
    ZStack {
      RoundedRectangle(cornerRadius: 2)
        .fill(Color.primary.opacity(0.18))
        .frame(width: compact ? 8 : 14, height: compact ? 6 : 12)
        .position(x: bezel.midX, y: bezel.maxY + (compact ? 2 : 5))
      Capsule()
        .fill(Color.primary.opacity(0.20))
        .frame(width: compact ? 25 : 47, height: compact ? 2 : 4)
        .position(x: bezel.midX, y: bezel.maxY + (compact ? 5 : 11))
      RoundedRectangle(cornerRadius: crown)
        .fill(Color.primary.opacity(0.12))
        .overlay {
          RoundedRectangle(cornerRadius: crown)
            .strokeBorder(
              focused ? Color.accentColor.opacity(0.74) : Color.primary.opacity(0.23),
              lineWidth: focused ? 1.5 : 1,
            )
        }
        .frame(width: bezel.width, height: bezel.height)
        .position(x: bezel.midX, y: bezel.midY)
      RoundedRectangle(cornerRadius: max(3, crown - rim))
        .fill(Color(nsColor: .windowBackgroundColor))
        .frame(width: screen.width, height: screen.height)
        .position(x: screen.midX, y: screen.midY)
    }
    .accessibilityHidden(true)
  }
}

// MARK: - OnboardingInputCue

enum OnboardingInputCue: Equatable {
  case keyboard(String)
  case trackpad(TrackpadGesture)
  case click
  case point
  case drag
}

// MARK: - OnboardingInputDesk

struct OnboardingInputDesk: View {

  // MARK: Internal

  let cue: OnboardingInputCue?
  var pressed = false
  var compact = false
  var speed = 1.0

  var body: some View {
    let keyboardWidth: CGFloat = compact ? 204 : 308
    let trackpadWidth: CGFloat = compact ? 68 : 112
    let spacing: CGFloat = compact ? 10 : 14
    let captionHeight: CGFloat = compact ? 18 : 22

    VStack(spacing: compact ? 5 : 7) {
      HStack(alignment: .center, spacing: spacing) {
        OnboardingMacBookKeyboard(
          selectedKeys: selectedKeys,
          pressed: pressed,
          width: keyboardWidth,
          speed: speed,
        )
        .frame(width: keyboardWidth)

        trackpad
          .frame(width: trackpadWidth)
      }

      HStack(spacing: spacing) {
        ZStack {
          if case .keyboard(let chord) = cue {
            keyboardBadge(chord)
          }
        }
        .frame(width: keyboardWidth, height: captionHeight)

        ZStack {
          if case .trackpad(let gesture) = cue {
            Text("\(gesture.fingerCount) fingers")
              .font(.system(size: compact ? 10 : 11, weight: .medium))
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        .frame(width: trackpadWidth, height: captionHeight)
      }
    }
    .fixedSize()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityHidden(cue == nil)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var accessibilityLabel: Text {
    switch cue {
    case .keyboard(let keys): Text(keys)
    case .trackpad(let gesture): Text(gesture.direction.title) + Text(verbatim: " · ") + Text("\(gesture.fingerCount) fingers")
    case .click: Text("Click")
    case .point: Text("Move the Pointer")
    case .drag: Text("Drag a Window")
    case nil: Text("")
    }
  }

  private var selectedKeys: Set<String> {
    guard case .keyboard(let chord) = cue else { return [] }
    let modifiers = chord.prefix { "⌃⌥⇧⌘".contains($0) }
    let rawKey = String(chord.dropFirst(modifiers.count)).uppercased()
    let key = rawKey == "⏎" ? "↩" : rawKey
    return Set(modifiers.map(String.init) + (key == "⌦" ? ["fn", "⌫"] : [key]))
  }

  private var trackpad: some View {
    ZStack {
      if case .trackpad(let gesture) = cue {
        HStack(spacing: 3) {
          ForEach(0 ..< gesture.fingerCount, id: \.self) { _ in
            Circle().fill(Color.accentColor.opacity(pressed ? 0.90 : 0.45))
              .frame(width: compact ? 5 : 7, height: compact ? 5 : 7)
          }
        }
        .offset(swipeOffset(gesture.direction))
        .animation(reduceMotion ? nil : OnboardingMotion.transition.speed(speed), value: pressed)
        Image(systemName: gesture.direction.symbolName)
          .font(.system(size: 9, weight: .semibold))
          .foregroundStyle(Color.accentColor)
          .offset(y: compact ? 13 : 17)
      } else if cue == .click || cue == .point || cue == .drag {
        Image(systemName: cue == .click ? "cursorarrow.click" : "cursorarrow.motionlines")
          .font(.system(size: compact ? 14 : 16, weight: .medium))
          .foregroundStyle(Color.accentColor)
          .scaleEffect(pressed && !reduceMotion ? 0.85 : 1)
          .animation(reduceMotion ? nil : OnboardingMotion.interaction.speed(speed), value: pressed)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(height: compact ? 48 : 74)
    .background(device)
  }

  private var device: some View {
    RoundedRectangle(cornerRadius: 6)
      .fill(Color(nsColor: .controlBackgroundColor))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.21)))
  }

  private func keyboardBadge(_ chord: String) -> some View {
    let tokens = chordTokens(chord)
    let radius: CGFloat = compact ? 4 : 5
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    let textColor: Color = pressed ? .white : .primary.opacity(0.85)
    let fillColor: Color = pressed ? .accentColor : .primary.opacity(0.08)
    let borderColor: Color = pressed ? .accentColor : .primary.opacity(0.14)
    let keySize: CGFloat = compact ? 16 : 20
    return HStack(spacing: compact ? 2.5 : 3.5) {
      ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
        Text(verbatim: token)
          .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .rounded))
          .foregroundStyle(textColor)
          .padding(.horizontal, compact ? 4.5 : 6)
          .frame(minWidth: keySize, minHeight: keySize)
          .background(fillColor, in: shape)
          .overlay {
            shape.strokeBorder(borderColor, lineWidth: 0.75)
          }
      }
    }
    .animation(reduceMotion ? nil : OnboardingMotion.interaction.speed(speed), value: pressed)
  }

  private func chordTokens(_ chord: String) -> [String] {
    let modifiers = chord.prefix { "⌃⌥⇧⌘".contains($0) }.map(String.init)
    let key = String(chord.dropFirst(modifiers.count))
    return key.isEmpty ? modifiers : modifiers + [key]
  }

  private func swipeOffset(_ direction: GestureDirection) -> CGSize {
    guard pressed, !reduceMotion else { return .zero }
    switch direction {
    case .left: return CGSize(width: -12, height: -3)
    case .right: return CGSize(width: 12, height: -3)
    case .up: return CGSize(width: 0, height: -11)
    case .down: return CGSize(width: 0, height: 10)
    }
  }

}

// MARK: - OnboardingMacBookKeyboard

private struct OnboardingMacBookKeyboard: View {

  // MARK: Internal

  let selectedKeys: Set<String>
  let pressed: Bool
  let width: CGFloat
  let speed: Double

  var body: some View {
    VStack(spacing: gap) {
      ForEach(Self.rows, id: \.first?.input) { row in
        HStack(spacing: gap) {
          ForEach(row, id: \.input) { key in keycap(key) }
        }
      }
      HStack(alignment: .bottom, spacing: gap) {
        ForEach(Self.bottomRow, id: \.input) { key in keycap(key) }
        keycap(Key("←"), height: halfKey)
        VStack(spacing: gap) {
          keycap(Key("↑"), height: halfKey)
          keycap(Key("↓"), height: halfKey)
        }
        keycap(Key("→"), height: halfKey)
      }
    }
    .padding(unit * 0.16)
    .background(.black.opacity(0.93), in: .rect(cornerRadius: unit * 0.27))
    .overlay {
      RoundedRectangle(cornerRadius: unit * 0.27)
        .strokeBorder(.white.opacity(0.12))
    }
  }

  // MARK: Private

  private struct Key {
    init(_ input: String, width: CGFloat = 1, legend: String? = nil, upperLegend: String? = nil, symbol: String? = nil) {
      self.input = input
      self.width = width
      self.legend = legend ?? input
      self.upperLegend = upperLegend
      self.symbol = symbol
    }

    let input: String
    let width: CGFloat
    let legend: String
    let upperLegend: String?
    let symbol: String?
  }

  /// The 16-inch MacBook Pro's ANSI deck is 14.5 key pitches wide. Each row
  /// uses the same grid so legends and highlights never shift the key positions.
  private static let rows = [
    [
      Key("⎋", width: 1.5, legend: "esc"),
      Key("F1", symbol: "sun.min"),
      Key("F2", symbol: "sun.max"),
      Key("F3", symbol: "rectangle.3.group"),
      Key("F4", symbol: "magnifyingglass"),
      Key("F5", symbol: "mic"),
      Key("F6", symbol: "moon"),
      Key("F7", symbol: "backward.fill"),
      Key("F8", symbol: "playpause.fill"),
      Key("F9", symbol: "forward.fill"),
      Key("F10", symbol: "speaker.slash"),
      Key("F11", symbol: "speaker.wave.1"),
      Key("F12", symbol: "speaker.wave.3"),
      Key("touch-id", legend: ""),
    ],
    [
      Key("`", upperLegend: "~"),
      Key("1", upperLegend: "!"),
      Key("2", upperLegend: "@"),
      Key("3", upperLegend: "#"),
      Key("4", upperLegend: "$"),
      Key("5", upperLegend: "%"),
      Key("6", upperLegend: "^"),
      Key("7", upperLegend: "&"),
      Key("8", upperLegend: "*"),
      Key("9", upperLegend: "("),
      Key("0", upperLegend: ")"),
      Key("-", upperLegend: "_"),
      Key("=", upperLegend: "+"),
      Key("⌫", width: 1.5),
    ],
    [
      Key("⇥", width: 1.5),
      Key("Q"),
      Key("W"),
      Key("E"),
      Key("R"),
      Key("T"),
      Key("Y"),
      Key("U"),
      Key("I"),
      Key("O"),
      Key("P"),
      Key("[", upperLegend: "{"),
      Key("]", upperLegend: "}"),
      Key("\\", upperLegend: "|"),
    ],
    [
      Key("⇪", width: 1.75),
      Key("A"),
      Key("S"),
      Key("D"),
      Key("F"),
      Key("G"),
      Key("H"),
      Key("J"),
      Key("K"),
      Key("L"),
      Key(";", upperLegend: ":"),
      Key("'", upperLegend: "\""),
      Key("↩", width: 1.75),
    ],
    [
      Key("⇧", width: 2.25),
      Key("Z"),
      Key("X"),
      Key("C"),
      Key("V"),
      Key("B"),
      Key("N"),
      Key("M"),
      Key(",", upperLegend: "<"),
      Key(".", upperLegend: ">"),
      Key("/", upperLegend: "?"),
      Key("right-shift", width: 2.25, legend: "⇧"),
    ],
  ]

  private static let bottomRow = [
    Key("fn", symbol: "globe"),
    Key("⌃"),
    Key("⌥"),
    Key("⌘", width: 1.25),
    Key("SPACE", width: 5, legend: ""),
    Key("right-command", width: 1.25, legend: "⌘"),
    Key("right-option", legend: "⌥"),
  ]

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var unit: CGFloat {
    width / 14.7
  }

  private var gap: CGFloat {
    unit * 0.12
  }

  private var keyHeight: CGFloat {
    unit * 0.88
  }

  private var halfKey: CGFloat {
    (keyHeight - gap) / 2
  }

  private func keycap(_ key: Key, height: CGFloat? = nil) -> some View {
    let selected = selectedKeys.contains(key.input)
    let shape = RoundedRectangle(cornerRadius: unit * 0.11)
    return keyLegend(key, halfHeight: height != nil, selected: selected)
      .frame(width: key.width * unit - gap, height: height ?? keyHeight)
      .foregroundStyle(.white.opacity(selected ? 1 : 0.83))
      .background(selected ? Color.accentColor.opacity(pressed ? 0.95 : 0.55) : .white.opacity(0.13), in: shape)
      .overlay(shape.strokeBorder(.white.opacity(selected ? 0.78 : 0.12), lineWidth: selected ? 0.8 : 0.5))
      .overlay(alignment: .bottom) {
        if key.input == "F" || key.input == "J" {
          Capsule()
            .fill(.white.opacity(0.3))
            .frame(width: unit * 0.21, height: 0.6)
            .padding(.bottom, unit * 0.09)
        }
      }
      .overlay(alignment: .topLeading) {
        if key.input == "⇪" {
          Circle()
            .fill(.white.opacity(0.32))
            .frame(width: unit * 0.10, height: unit * 0.10)
            .padding(unit * 0.13)
        }
      }
      .scaleEffect(selected && pressed && !reduceMotion ? 0.9 : 1)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction.speed(speed), value: pressed)
  }

  @ContentBuilder
  private func keyLegend(_ key: Key, halfHeight: Bool, selected: Bool) -> some View {
    if key.input == "touch-id" {
      Circle()
        .strokeBorder(.white.opacity(0.4), lineWidth: 0.7)
        .frame(width: unit * 0.55, height: unit * 0.55)
    } else if let symbol = key.symbol {
      VStack(spacing: unit * 0.04) {
        Image(systemName: symbol).font(.system(size: unit * 0.32, weight: .medium))
        Text(key.legend).font(.system(size: unit * 0.25, weight: .medium))
      }
    } else if let upperLegend = key.upperLegend {
      VStack(spacing: 0) {
        Text(upperLegend).font(.system(size: unit * 0.28))
        Text(key.legend).font(.system(size: unit * 0.37, weight: selected ? .bold : .medium))
      }
    } else {
      Text(key.legend)
        .font(.system(size: unit * (halfHeight ? 0.29 : 0.44), weight: selected ? .bold : .medium))
    }
  }

}

// MARK: - OnboardingAutomationTrace

struct OnboardingAutomationTrace: View {

  // MARK: Internal

  let command: String
  let target: String
  var isHook = false
  var completed = false

  var body: some View {
    HStack(spacing: 8) {
      if isHook {
        workspace
        Image(systemName: "arrow.forward").foregroundStyle(.secondary)
        terminal
      } else {
        terminal
        Image(systemName: "arrow.forward").foregroundStyle(.secondary)
        workspace
      }
    }
    .font(.caption)
  }

  // MARK: Private

  private var terminal: some View {
    HStack(spacing: 5) {
      Image(systemName: completed && isHook ? "checkmark.circle.fill" : "terminal")
        .foregroundStyle(completed && isHook ? .green : .secondary)
      VStack(alignment: .leading, spacing: 3) {
        Text(command).font(.caption.monospaced()).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
        if completed, isHook {
          Text(OnboardingPracticeHook.stdout).font(.caption.monospaced()).foregroundStyle(.green)
        }
      }
    }
    .padding(7)
    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 6))
  }

  private var workspace: some View {
    Label(target, systemImage: completed ? "checkmark.rectangle" : "macwindow")
      .foregroundStyle(completed ? Color.green : .accentColor)
      .lineLimit(1)
  }

}

// MARK: - OnboardingWindowMarkerKind

enum OnboardingWindowMarkerKind: Hashable {
  case fullscreen
  case floating
  case borrowed(symbol: String)
  case shared
  case stacked

  // MARK: Internal

  func resolved(using marker: AppSettings.Marker) -> (color: Color, scale: CGFloat, symbol: String?)? {
    switch self {
    case .fullscreen:
      guard marker.fullscreenEnabled, let color = Color(hex: marker.fullscreenColorHex) else { return nil }
      return (color, 1, nil)

    case .floating:
      guard marker.floatingEnabled, let color = Color(hex: marker.floatingColorHex) else { return nil }
      return (color, 1, nil)

    case .borrowed(let symbol):
      guard marker.borrowEnabled, let color = Color(hex: marker.borrowColorHex) else { return nil }
      return (color, 2, symbol)

    case .shared:
      guard marker.sharedEnabled, let color = Color(hex: marker.sharedColorHex) else { return nil }
      return (color, 1.4, "person.2.fill")

    case .stacked:
      guard marker.stackEnabled, let color = Color(hex: marker.stackColorHex) else { return nil }
      return (color, 1.4, "rectangle.stack.fill")
    }
  }
}

// MARK: - OnboardingWindowMarkers

/// Renders Tatami's real corner window marker strip at the canvas's preview scale.
struct OnboardingWindowMarkers: View {

  // MARK: Internal

  let kinds: [OnboardingWindowMarkerKind]
  let marker: AppSettings.Marker
  let scale: CGFloat

  var body: some View {
    let badges = kinds.compactMap { kind in
      kind.resolved(using: marker).map { (kind: kind, spec: $0) }
    }
    if !badges.isEmpty {
      HStack(spacing: max(2, 4 * scale)) {
        ForEach(badges, id: \.kind) { entry in
          let diameter = max(5, marker.size * entry.spec.scale * scale)
          Circle()
            .fill(entry.spec.color)
            .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 0.75))
            .overlay {
              if let symbol = entry.spec.symbol {
                Image(systemName: symbol)
                  .font(.system(size: diameter * 0.56, weight: .semibold))
                  .foregroundStyle(foreground(for: entry.spec.color))
              }
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
        }
      }
      .padding(max(3, 10 * scale))
      .accessibilityHidden(true)
    }
  }

  // MARK: Private

  private func foreground(for color: Color) -> Color {
    let rgb = NSColor(color).usingColorSpace(.sRGB)
    func linear(_ value: CGFloat) -> Double {
      let value = Double(value)
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    guard let rgb else { return .primary }
    let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
    return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) ? .black : .white
  }

}

extension MarkerCorner {
  var onboardingAlignment: Alignment {
    switch self {
    case .topLeading: .topLeading
    case .topTrailing: .topTrailing
    case .bottomLeading: .bottomLeading
    case .bottomTrailing: .bottomTrailing
    }
  }
}
