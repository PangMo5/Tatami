// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import TatamiKit

// MARK: - OnboardingWorkspaceTour

struct OnboardingWorkspaceTour: View {

  // MARK: Internal

  let config: AppConfig
  let shortcutFor: (HotKeyAction) -> HotKey?

  var body: some View {
    let moment = timeline.moment(at: position)
    let input = cue(for: moment)
    VStack(spacing: 10) {
      HStack(spacing: 8) {
        Label(moment.scene.context(at: moment), systemImage: "rectangle.on.rectangle")
          .font(.caption.weight(.semibold))
        Spacer()
        Text("Sample Desktop")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .padding(.horizontal, 4)

      TimelineView(.animation(minimumInterval: 1.0 / 60, paused: anchor == nil || !moment.scene.tracksPointer)) { _ in
        WorkspaceTourStage(
          moment: moment,
          sceneTime: moment.scene.tracksPointer ? elapsed(in: moment.entry) : moment.elapsed,
          marker: config.settings.marker,
          speed: speed,
          isSeeking: resumesAfterScrub != nil,
          input: input,
          followsWindowGesture: windowGesture != nil,
        )
      }
      .aspectRatio(2.15, contentMode: .fit)
      .clipShape(.rect(cornerRadius: 9))
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(moment.scene.title))
      .accessibilityValue(Text(moment.scene.caption))
      .accessibilityHint(Text(moment.scene.beat(at: moment, followsWindowGesture: windowGesture != nil)))

      ZStack {
        let showsChain = moment.scene == .exercise(.workspaceChain)
        OnboardingInputDesk(cue: input, pressed: moment.pressesInput, speed: speed)
          .opacity(moment.scene.showsAutomation || showsChain ? 0 : 1)
          .accessibilityHidden(showsChain)
        if moment.scene.showsAutomation {
          let isHook = moment.scene == .exercise(.hook)
          OnboardingAutomationTrace(
            command: isHook
              ? OnboardingPracticeHook.displayCommand
              : "tatami workspace activate '" + String(localized: "References") + "'",
            target: isHook ? String(localized: "Planning") : String(localized: "References"),
            isHook: isHook,
            completed: moment.showsOutcome,
          )
        } else if showsChain {
          WorkspaceChainCue(selected: moment.showsInput, opened: moment.showsOutcome, speed: speed)
        }
      }
      .padding(.top, 2)

      VStack(spacing: 8) {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
          // The stage already announces these labels. Keep its playback
          // controls reachable for people navigating the tour by chapter.
          Label(moment.scene.title, systemImage: moment.scene.symbol)
            .font(.callout.weight(.semibold))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHidden(true)
          Text(moment.scene.beat(at: moment, followsWindowGesture: windowGesture != nil))
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .accessibilityHidden(true)
          Spacer(minLength: 8)
          speedPicker
          chapterPicker
        }

        HStack(spacing: 8) {
          OnboardingHUDIconButton(
            anchor == nil ? "Play Preview" : "Pause Preview",
            symbol: anchor == nil ? "play.fill" : "pause.fill",
            action: togglePlayback,
          )
          OnboardingHUDIconButton("Replay Preview", symbol: "arrow.counterclockwise") { seek(to: 0, playing: true) }
          progress
            .frame(minWidth: 120, maxWidth: .infinity)
            .layoutPriority(1)
        }
      }
      .padding(.horizontal, 4)
    }
    .padding(12)
    .background(Color.primary.opacity(0.035), in: .rect(cornerRadius: 16))
    .overlay {
      RoundedRectangle(cornerRadius: 16)
        .strokeBorder(Color.primary.opacity(0.09))
        .allowsHitTesting(false)
    }
    .transaction {
      if resumesAfterScrub != nil {
        $0.disablesAnimations = true
      }
    }
    .onChange(of: timeline.duration) { _, _ in
      seek(to: playbackPosition(), playing: anchor != nil)
    }
    .task(id: anchor) {
      guard let anchor else { return }
      do {
        for point in timeline.milestones where point > anchor.position {
          try await ContinuousClock().sleep(until: anchor.instant.advanced(by: .seconds((point - anchor.position) / speed)))
          guard self.anchor == anchor, !Task.isCancelled else { return }
          position = max(point, playbackPosition())
        }
        seek(to: timeline.duration, playing: false)
      } catch { }
    }
  }

  // MARK: Private

  private struct Anchor: Equatable {
    let position: Double
    let instant: ContinuousClock.Instant
  }

  private static let fullTour = OnboardingTourTimeline()
  private static let tourWithoutWindowGesture = OnboardingTourTimeline(includeWindowGesture: false)
  private static let speeds = [0.5, 0.75, 1, 1.25, 1.5, 2]

  @State private var position = 0.0
  @State private var anchor: Anchor? = Anchor(position: 0, instant: .now)
  @State private var speed = 1.0
  @State private var resumesAfterScrub: Bool?
  @State private var showsChapters = false

  private var timeline: OnboardingTourTimeline {
    windowGesture == nil ? Self.tourWithoutWindowGesture : Self.fullTour
  }

  private var windowGesture: TrackpadGesture? {
    config.settings.gestures.binding(for: .cycleNextWindow) ?? config.settings.gestures.binding(for: .cyclePreviousWindow)
  }

  private var chapterPicker: some View {
    OnboardingHUDIconButton("Choose a Chapter", symbol: "list.bullet") {
      showsChapters.toggle()
    }
    .popover(isPresented: $showsChapters, arrowEdge: .bottom) {
      VStack(alignment: .leading, spacing: 3) {
        ForEach(OnboardingTourChapter.allCases, id: \.self) { chapter in
          let selected = chapter == timeline.moment(at: position).entry.chapter
          Button {
            showsChapters = false
            seek(to: timeline.position(in: chapter), playing: anchor != nil)
          } label: {
            HStack(spacing: 8) {
              Image(systemName: "checkmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .opacity(selected ? 1 : 0)
                .accessibilityHidden(true)
              Text(chapter.title)
              Spacer(minLength: 10)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: .rect(cornerRadius: 6))
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selected ? [.isSelected] : [])
        }
      }
      .frame(minWidth: 168)
      .padding(7)
    }
  }

  private var speedPicker: some View {
    Menu {
      ForEach(Self.speeds, id: \.self) { rate in
        Button {
          let time = playbackPosition()
          speed = rate
          seek(to: time, playing: anchor != nil)
        } label: {
          if rate == speed {
            Label(speedLabel(rate), systemImage: "checkmark")
          } else {
            Text(speedLabel(rate))
          }
        }
      }
    } label: {
      Text(speedLabel(speed))
        .monospacedDigit()
        .font(.caption.weight(.semibold))
    }
    .menuStyle(.borderlessButton)
    .fixedSize()
    .accessibilityLabel(Text("Playback Speed"))
    .accessibilityValue(Text(speedLabel(speed)))
    .help("Playback Speed")
  }

  private var progress: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: anchor == nil)) { _ in
      Slider(value: Binding(
        get: { playbackPosition() / timeline.duration },
        set: { seek(to: $0 * timeline.duration, playing: anchor != nil && resumesAfterScrub == nil) },
      ), onEditingChanged: { editing in
        if editing {
          resumesAfterScrub = anchor != nil
          seek(to: playbackPosition(), playing: false)
        } else if let resume = resumesAfterScrub {
          resumesAfterScrub = nil
          seek(to: position, playing: resume)
        }
      }) {
        Text("Preview Position")
      }
      .labelsHidden()
      .controlSize(.small)
    }
  }

  private func speedLabel(_ rate: Double) -> String {
    rate.formatted(.number.precision(.fractionLength(0 ... 2))) + "×"
  }

  private func playbackPosition() -> Double {
    guard let anchor else { return position }
    let time = anchor.instant.duration(to: .now).components
    let elapsed = (Double(time.seconds) + Double(time.attoseconds) / 1e18) * speed
    return min(timeline.duration, max(position, anchor.position + elapsed))
  }

  private func elapsed(in entry: OnboardingTourTimeline.Entry) -> Double {
    min(entry.scene.duration, max(0, playbackPosition() - entry.start))
  }

  private func togglePlayback() {
    let time = playbackPosition()
    seek(to: time >= timeline.duration ? 0 : time, playing: anchor == nil)
  }

  private func seek(to time: Double, playing: Bool) {
    position = min(max(time, 0), timeline.duration)
    anchor = playing && position < timeline.duration ? Anchor(position: position, instant: .now) : nil
  }

  private func cue(for moment: OnboardingTourTimeline.Moment) -> OnboardingInputCue? {
    func shortcut(_ action: HotKeyAction) -> OnboardingInputCue? {
      shortcutFor(action).map { .keyboard($0.symbols) }
    }
    func layoutCue(_ action: HotKeyAction) -> OnboardingInputCue {
      shortcut(action) ?? config.settings.gestures.practiceGesture(for: action).map(OnboardingInputCue.trackpad) ?? .click
    }
    let gestures = config.settings.gestures
    switch moment.scene {
    case .planning,
         .followAppFocus: return .click

    case .autoTile: return moment.showsSecondInput ? .keyboard("⌘N") : .click

    case .exercise(.stackGroups):
      return moment.showsOutcome ? (shortcut(.cycleNextWindow) ?? .click) : .click

    case .recentWorkspace: return shortcut(.switchToRecentWorkspace) ?? .click

    case .cyclingRules: return gestures.binding(for: .nextWorkspace).map(OnboardingInputCue.trackpad)
      ?? shortcut(.switchToNextWorkspace) ?? .click

    case .split: return moment.showsSecondInput ? shortcut(.toggleOrientation) : .click

    case .cycleWindow,
         .exercise(.mouseFollowsFocus): return shortcut(.cycleNextWindow)

    case .directionalFocus: return shortcut(.focusLeft)

    case .windowGesture: return windowGesture.map(OnboardingInputCue.trackpad)

    case .exercise(.swap): return shortcut(.swapUp)

    case .exercise(.drag): return .drag

    case .exercise(.resize): return layoutCue(moment.showsSecondInput ? .resizeGrow : .toggleOrientation)

    case .exercise(.balance): return layoutCue(.balance)

    case .exercise(.resetLayout): return layoutCue(.resetLayout)

    case .exercise(.zoom),
         .exercise(.unzoom): return shortcut(.toggleFullscreen)

    case .exercise(.focusDisplay): return shortcut(.focusNextDisplay)

    case .exercise(.focusFollowsMouse): return .point

    case .exercise(.keepPosition): return moment.showsSecondInput ? shortcut(.toggleOrientation) : .click

    case .exercise(.returnBorrow): return shortcut(.dismissBorrow) ?? .click

    case .exercise(.alwaysOnTop):
      return moment.showsSecondInput ? .click : (shortcut(.toggleFloating) ?? .click)

    case .exercise(.borrow),
         .exercise(.scratchpad),
         .exercise(.sharedApps),
         .exercise(.switchProfile),
         .exercise(.workspaceChain),
         .borrowFocus,
         .continuing: return .click

    default: return nil
    }
  }

}

extension OnboardingTourScene {
  fileprivate var showsAutomation: Bool {
    self == .exercise(.commandLine) || self == .exercise(.hook)
  }

  fileprivate var title: LocalizedStringResource {
    switch self {
    case .writing: "Workspaces"
    case .continuing: "Resume Your Work"
    case .planning: "Switch Workspaces"
    case .autoTile: "Automatic Tiling"
    case .split: "Flip split"
    case .cycleWindow: "Next window"
    case .directionalFocus: "Directional Focus"
    case .windowGesture: "Window Cycling"
    case .followAppFocus: "Open an App’s Workspace"
    case .cyclingRules: "Next workspace"
    case .recentWorkspace: "Jump Back to a Recent Workspace"
    case .borrowFocus: "Focus Across Workspaces"
    case .exercise(let exercise): exercise.title
    }
  }

  fileprivate var symbol: String {
    switch self {
    case .writing,
         .continuing: "pencil.line"
    case .planning,
         .followAppFocus,
         .cyclingRules: "square.on.square"
    case .recentWorkspace: "arrow.uturn.backward"
    case .autoTile,
         .split: "rectangle.split.2x1"
    case .cycleWindow: "keyboard"
    case .directionalFocus: "arrow.right.square"
    case .windowGesture: "hand.draw"
    case .borrowFocus: "cursorarrow"
    case .exercise(.alwaysOnTop): "pin.fill"
    case .exercise(.keepPosition): "rectangle.dashed"
    case .exercise(.drag): "cursorarrow.rays"
    case .exercise(let exercise): exercise.symbol
    }
  }

  fileprivate var caption: LocalizedStringResource {
    switch self {
    case .writing: "Keep the draft and outline together in Writing."
    case .planning: "Switch to Planning to check your calendar and reminders."
    case .autoTile: "Open a window and Tatami makes room for it in the layout."
    case .split: "Flip the split to arrange the same windows one above the other."
    case .cycleWindow: "Cycle through the windows in the current workspace."
    case .directionalFocus: "Focus the window to the left"
    case .windowGesture: "Use a trackpad gesture to move focus to the next window."
    case .followAppFocus: "Focus an app to bring its workspace along."
    case .cyclingRules: "Continue to the next workspace"
    case .recentWorkspace: "Jump back to the workspace you used most recently."
    case .borrowFocus: "Click a Writing window to bring keyboard focus back."
    case .exercise(.shortcut): "Press the shortcut to open the next workspace."
    case .exercise(.gesture): "Swipe on the trackpad."
    case .exercise(.commandLine): "Run the command in Terminal"
    case .exercise(let exercise): exercise.explanation
    case .continuing: "Draft and Outline keep their layout"
    }
  }

  fileprivate func context(at moment: OnboardingTourTimeline.Moment) -> LocalizedStringResource {
    let after = moment.showsOutcome
    return switch self {
    case .planning,
         .exercise(.sharedApps): after ? "Planning" : "Writing"
    case .followAppFocus: after ? "References" : "Planning"
    case .recentWorkspace: after ? "Planning" : "References"
    case .cyclingRules: after ? "Writing" : "Planning"
    case .exercise(.switchProfile): after ? "Writing" : "Planning"
    case .exercise(.automaticProfile): after ? "Desk Setup" : "Writing"
    case .exercise(.workspaceChain),
         .exercise(.focusDisplay),
         .exercise(.commandLine),
         .exercise(.hook),
         .continuing:
      "Desk Setup"
    default: "Writing"
    }
  }

  fileprivate func beat(at moment: OnboardingTourTimeline.Moment, followsWindowGesture: Bool) -> LocalizedStringResource {
    let after = moment.showsOutcome
    return switch self {
    case .writing: "Draft and Outline"

    case .planning: after ? "Calendar and Reminders" : "Open Planning"

    case .followAppFocus: after ? "References opens with Safari" : "Select Safari in the Dock"

    case .recentWorkspace: after ? "Back to Planning" : "Return to the last workspace"

    case .cyclingRules: after ? "Back to Writing" : "Continue to the next workspace"

    case .autoTile:
      if after {
        "Outline 2 splits the Outline tile"
      } else {
        moment.showsSecondInput ? "Open a second Outline window" : "Focus Outline"
      }

    case .exercise(.stackGroups):
      if moment.hasReturned {
        "Stacked windows switch in place"
      } else if after {
        moment.pressesInput ? "Switch to the stacked window behind" : "Outline windows share one tile"
      } else {
        "Group Outline windows"
      }

    case .split:
      if after {
        "Same windows, stacked"
      } else {
        moment.showsSecondInput ? "Flip the remaining split" : "Close Outline 2"
      }

    case .cycleWindow: after ? "Outline is focused" : "Choose Outline in the switcher"

    case .directionalFocus: after ? "Draft is focused" : "Focus the window to the left"

    case .windowGesture: after ? "Outline is focused" : "Swipe to switch windows"

    case .borrowFocus: after ? "Focus returns to Writing" : "Click a Writing window"

    case .exercise(.swap): after ? "Outline moves above Draft" : "Swap Outline with Draft"

    case .exercise(.drag): after ? "Draft lands to the left" : "Drag Draft to the left of Outline"

    case .exercise(.resize):
      if after {
        "Draft has more room"
      } else {
        moment.showsSecondInput ? "Grow Draft" : "Flip the split"
      }

    case .exercise(.balance): after ? "Both rows are equal again" : "Balance the split"

    case .exercise(.resetLayout): after ? "Draft and Outline are side by side again" : "Reset the split"

    case .exercise(.zoom):
      if moment.hasReturned {
        "Original layout restored"
      } else {
        after ? "Restore the tiled layout" : "Zoom Draft"
      }

    case .exercise(.unzoom):
      after ? "Original layout restored" : "Restore the tiled layout"

    case .exercise(.mouseFollowsFocus):
      if after {
        "The pointer follows the focus"
      } else {
        followsWindowGesture ? "Switch to Draft" : "Focus Outline"
      }

    case .exercise(.focusFollowsMouse):
      if after {
        "Focus follows the pointer"
      } else {
        followsWindowGesture ? "Move the pointer onto Outline" : "Move the pointer onto Draft"
      }

    case .exercise(.borrow): after ? "References opens beside Writing" : "Borrow References"

    case .exercise(.returnBorrow): after ? "Writing fills the display again" : "Return References"

    case .exercise(.scratchpad):
      if moment.hasReturned {
        "Original layout restored"
      } else {
        after ? "Close Scratchpad" : "Open Scratchpad"
      }

    case .exercise(.keepPosition):
      if after {
        "Notes stays where it was"
      } else {
        moment.showsInput ? "Flip the tiles around Notes" : "Open Notes from the Dock"
      }

    case .exercise(.alwaysOnTop):
      if after {
        "Notes stays above the other windows"
      } else {
        moment.showsInput ? "Focus Outline" : "Keep Notes above other windows"
      }

    case .exercise(.sharedApps): after ? "Notes comes along" : "Open Planning with Notes still visible"

    case .exercise(.switchProfile):
      if after {
        "Writing opens in the laptop profile"
      } else {
        moment.showsInput ? "Select the laptop profile" : "Close Notes"
      }

    case .exercise(.automaticProfile): after ? "The desk profile activates" : "Connect a second display"

    case .exercise(.workspaceChain): after ? "Both displays switch together" : "Choose Writing once"

    case .exercise(.focusDisplay): after ? "Focus moves to the second display" : "Focus the next display"

    case .exercise(.commandLine): after ? "References opens on the second display" : "Run the command in Terminal"

    case .exercise(.hook): after ? "The hook prints its result" : "Open Planning to run the hook"

    case .continuing: after ? "Draft and Outline keep their layout" : "Return to Writing"

    case .exercise: caption
    }
  }
}

// MARK: - WorkspaceChainCue

private struct WorkspaceChainCue: View {

  // MARK: Internal

  let selected: Bool
  let opened: Bool
  let speed: Double

  var body: some View {
    HStack(spacing: 12) {
      workspace("Writing", role: "You choose", symbol: "cursorarrow.click", accent: selected ? .accentColor : nil)
      Image(systemName: "arrow.right")
        .font(.callout.weight(.semibold))
        .foregroundStyle(opened ? Color.accentColor : .secondary)
        .accessibilityHidden(true)
      workspace(
        "Planning",
        role: "Also opens automatically",
        symbol: opened ? "checkmark.circle.fill" : "link",
        accent: opened ? .green : nil,
      )
    }
    .frame(maxWidth: 432)
    .accessibilityElement(children: .combine)
    .animation(reduceMotion ? nil : OnboardingMotion.transition.speed(speed), value: selected)
    .animation(reduceMotion ? nil : OnboardingMotion.transition.speed(speed), value: opened)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private func workspace(
    _ name: LocalizedStringResource,
    role: LocalizedStringResource,
    symbol: String,
    accent: Color?,
  ) -> some View {
    HStack(spacing: 9) {
      Image(systemName: symbol)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(accent ?? .secondary)
        .frame(width: 19)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(role).font(.caption).foregroundStyle(.secondary)
        Text(name).font(.callout.weight(.semibold))
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(accent?.opacity(0.11) ?? Color.primary.opacity(0.045), in: .rect(cornerRadius: 9))
  }

}

// MARK: - OnboardingWorkspaceTab

struct OnboardingWorkspaceTab: View {
  let title: String
  let icon: String
  var shortcut: String?
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Image(systemName: icon)
        Text(title)
          .lineLimit(1)
        if let shortcut {
          Text(shortcut)
            .font(.caption.monospaced())
            .foregroundStyle(.secondary)
        }
      }
      .font(.callout.weight(isSelected ? .semibold : .regular))
      .padding(.horizontal, 11)
      .padding(.vertical, 7)
      .background(
        isSelected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.045),
        in: .rect(cornerRadius: 8),
      )
      .overlay {
        RoundedRectangle(cornerRadius: 8)
          .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08))
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

// MARK: - OnboardingPreviewSurface

struct OnboardingPreviewSurface<Content: View>: View {
  let title: String
  let status: LocalizedStringResource
  @ContentBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 7) {
        Image(systemName: "macwindow")
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        Text(title)
          .fontWeight(.semibold)
          .lineLimit(1)
        Spacer()
        Text(status)
          .foregroundStyle(.secondary)
      }
      .font(.callout)

      content
    }
    .padding(13)
    .background {
      RoundedRectangle(cornerRadius: 16)
        .fill(.background)
        .overlay {
          RoundedRectangle(cornerRadius: 16)
            .fill(.linearGradient(
              colors: [Color.accentColor.opacity(0.09), Color.primary.opacity(0.025)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing,
            ))
        }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 16)
        .strokeBorder(Color.primary.opacity(0.12))
        .allowsHitTesting(false)
    }
  }
}

// MARK: - OnboardingPreviewWindow

struct OnboardingPreviewWindow<Content: View>: View {
  let title: String
  let tint: Color
  var isFocused = false
  @ContentBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        HStack(spacing: 4) {
          Circle().fill(.red.opacity(0.65)).frame(width: 6, height: 6)
          Circle().fill(.yellow.opacity(0.65)).frame(width: 6, height: 6)
          Circle().fill(.green.opacity(0.65)).frame(width: 6, height: 6)
        }
        .accessibilityHidden(true)
        Text(title)
          .font(.caption.weight(.medium))
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 9)
      .frame(height: 25)
      .background(tint.opacity(0.10))

      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(.background, in: .rect(cornerRadius: 9))
    .clipShape(.rect(cornerRadius: 9))
    .overlay {
      RoundedRectangle(cornerRadius: 9)
        .strokeBorder(isFocused ? tint.opacity(0.92) : Color.primary.opacity(0.12), lineWidth: isFocused ? 2 : 1)
        .animation(nil, value: isFocused)
    }
    .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isFocused ? .isSelected : [])
  }
}

// MARK: - WelcomeSampleWindow

struct WelcomeSampleWindow: View {

  // MARK: Internal

  enum Kind: Hashable {
    case draft
    case outline
    case outlineSecond
    case calendar
    case reminders
    case reference
    case researchNotes

    // MARK: Internal

    var title: LocalizedStringResource {
      switch self {
      case .draft: "Draft"
      case .outline: "Outline"
      case .outlineSecond: "Outline 2"
      case .calendar: "Calendar"
      case .reminders: "Reminders"
      case .reference: "Reference Page"
      case .researchNotes: "Notes"
      }
    }

    var tint: Color {
      switch self {
      case .draft,
           .outline,
           .outlineSecond: .indigo
      case .calendar,
           .reminders: .orange
      case .reference,
           .researchNotes: .teal
      }
    }
  }

  let kind: Kind
  var isFocused = false

  var body: some View {
    OnboardingPreviewWindow(title: String(localized: kind.title), tint: kind.tint, isFocused: isFocused) {
      Group {
        switch kind {
        case .draft:
          document(icon: "pencil.line", widths: [112, 104, 78, 116, 58])

        case .outline:
          checklist(symbol: "circle.fill", widths: [77, 98, 66], completesFirstItem: false)

        case .outlineSecond:
          checklist(symbol: "circle.fill", widths: [92, 68, 84], completesFirstItem: true)

        case .calendar:
          calendar

        case .reminders:
          checklist(symbol: "circle", widths: [88, 70, 104], completesFirstItem: true)

        case .reference:
          document(icon: "safari", widths: [70, 82, 54])

        case .researchNotes:
          checklist(symbol: "circle.fill", widths: [59, 77], completesFirstItem: false)
        }
      }
      .padding(10)
      .accessibilityHidden(true)
    }
  }

  // MARK: Private

  private var calendar: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: 7), spacing: 5) {
      ForEach(11...24, id: \.self) { date in
        Text(date.formatted(.number.grouping(.never)))
          .font(.caption2.monospacedDigit())
          .frame(maxWidth: .infinity, minHeight: 23)
          .background(
            kind.tint.opacity([14, 19, 22].contains(date) ? 0.26 : 0.05),
            in: .rect(cornerRadius: 5),
          )
      }
    }
    .frame(maxWidth: 202)
  }

  private func document(icon: String, widths: [CGFloat]) -> some View {
    VStack(alignment: .leading, spacing: kind == .reference ? 5 : 9) {
      Image(systemName: icon)
        .font(kind == .reference ? .callout : .title2)
        .foregroundStyle(kind.tint)
      line(60, color: kind.tint.opacity(0.4))
      ForEach(widths, id: \.self) { width in
        line(width)
      }
    }
  }

  private func checklist(symbol: String, widths: [CGFloat], completesFirstItem: Bool) -> some View {
    VStack(alignment: .leading, spacing: kind == .researchNotes ? 7 : 14) {
      ForEach(widths, id: \.self) { width in
        HStack(spacing: 7) {
          Image(systemName: completesFirstItem && width == widths.first ? "checkmark.circle.fill" : symbol)
            .font(.system(size: symbol == "circle.fill" ? 5 : 10))
            .foregroundStyle(kind.tint.opacity(0.72))
            .frame(width: 12)
          line(width)
        }
      }
    }
  }

  private func line(_ width: CGFloat, color: Color = Color.secondary.opacity(0.19)) -> some View {
    Capsule()
      .fill(color)
      .frame(maxWidth: width)
      .frame(height: 4)
  }

}

// MARK: - OnboardingSetupSummary

struct OnboardingSetupSummary: View {
  let workspaces: [Workspace]
  let sharedApps: [MacApp]
  let switchModifiers: String
  let borrowModifiers: String
  let onEdit: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Your Workspaces")
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        Spacer()
        Button("Edit Workspaces", action: onEdit)
      }

      ForEach(workspaces) { workspace in
        Divider()
        OnboardingWorkspaceSummaryRow(
          title: workspace.name,
          icon: workspace.symbolIconName ?? "square.stack.3d.up",
          apps: workspace.apps.map(\.app),
          shortcut: workspace.keyEquivalent.map {
            (workspace.kind == .scratchpad ? borrowModifiers : switchModifiers) + $0.uppercased()
          },
        )
      }

      if !sharedApps.isEmpty {
        Divider()
        OnboardingWorkspaceSummaryRow(
          title: String(localized: "Shared Apps"),
          icon: "square.on.square",
          apps: sharedApps,
        )
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.background, in: .rect(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(Color.primary.opacity(0.09))
        .allowsHitTesting(false)
    }
  }
}

// MARK: - OnboardingWorkspaceSummaryRow

private struct OnboardingWorkspaceSummaryRow: View {
  let title: String
  let icon: String
  let apps: [MacApp]
  var shortcut: String?

  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: icon)
        .foregroundStyle(.tint)
        .frame(width: 24)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(title)
          .font(.callout.weight(.semibold))
        if apps.isEmpty {
          Text("No apps assigned yet")
            .font(.caption)
            .foregroundStyle(.secondary)
        } else {
          Text(apps.map(\.name).formatted(.list(type: .and)))
            .font(.callout)
            .foregroundStyle(.secondary)
        }
      }
      Spacer()
      if let shortcut {
        Text(shortcut)
          .font(.callout.monospaced())
          .foregroundStyle(.secondary)
      }
    }
  }
}
