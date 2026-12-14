// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

// MARK: - OnboardingTourScene

public enum OnboardingTourScene: Hashable, Sendable {
  case writing
  case planning
  case autoTile
  case split
  case cycleWindow
  case directionalFocus
  case windowGesture
  case followAppFocus
  case cyclingRules
  case recentWorkspace
  case borrowFocus
  case exercise(OnboardingLiveExercise)
  case continuing

  // MARK: Public

  public var duration: Double {
    switch self {
    case .writing,
         .continuing: 2.55
    case .autoTile: 4.3
    case .exercise(.stackGroups): 5.0
    case .split,
         .exercise(.resize),
         .exercise(.keepPosition),
         .exercise(.alwaysOnTop),
         .exercise(.switchProfile): 3.75
    case .exercise(.zoom),
         .exercise(.scratchpad),
         .exercise(.drag): 3.45
    case .exercise(.balance),
         .exercise(.resetLayout): 2.6
    case .exercise(.workspaceChain): 5.1
    case .exercise(.borrow),
         .exercise(.automaticProfile),
         .exercise(.commandLine),
         .exercise(.hook): 3.0
    default: 2.6
    }
  }

  public var inputTime: Double {
    switch self {
    case .autoTile: 0.78
    case .exercise(.stackGroups): 0.70
    case .exercise(.workspaceChain): 0.95
    case .split,
         .exercise(.resize),
         .exercise(.keepPosition),
         .exercise(.alwaysOnTop),
         .exercise(.switchProfile): 0.90
    default: 0.62
    }
  }

  /// A second visible action within the same scene, after preparing its windows.
  public var secondInputTime: Double? {
    switch self {
    case .autoTile: 1.75
    case .split,
         .exercise(.resize),
         .exercise(.keepPosition),
         .exercise(.alwaysOnTop),
         .exercise(.switchProfile): 1.65
    default: nil
    }
  }

  public var actionTime: Double {
    switch self {
    case .autoTile: 2.35
    case .exercise(.stackGroups): 1.55
    case .exercise(.workspaceChain): 2.25
    case .split,
         .exercise(.resize),
         .exercise(.keepPosition),
         .exercise(.alwaysOnTop),
         .exercise(.switchProfile): 2.20
    case .exercise(.drag): OnboardingTourDrag.releaseTime
    case .exercise(.focusFollowsMouse): 1.27
    case .cycleWindow: 1.30
    default: 1.08
    }
  }

  public var returnTime: Double? {
    switch self {
    case .exercise(.stackGroups): 3.35
    case .exercise(.zoom),
         .exercise(.scratchpad): 2.50
    default: nil
    }
  }

  public var tracksPointer: Bool {
    self == .exercise(.drag) || self == .exercise(.focusFollowsMouse)
  }
}

// MARK: - OnboardingTourChapter

public enum OnboardingTourChapter: CaseIterable, Sendable {
  case contexts
  case tiling
  case focus
  case borrow
  case windowRules
  case displays
  case controls

  // MARK: Public

  public var title: LocalizedStringResource {
    switch self {
    case .contexts: "Workspaces"
    case .tiling: "Tiling"
    case .focus: "Focus & Mouse"
    case .borrow: "Borrow"
    case .windowRules: "Window Rules"
    case .displays: "Displays & Profiles"
    case .controls: "Controls & Automation"
    }
  }

  public var scenes: [OnboardingTourScene] {
    switch self {
    case .contexts:
      [.writing, .planning, .followAppFocus, .recentWorkspace, .cyclingRules]

    case .tiling:
      [
        .autoTile,
        .exercise(.stackGroups),
        .split,
        .exercise(.swap),
        .exercise(.drag),
        .exercise(.resize),
        .exercise(.balance),
        .exercise(.resetLayout),
        .exercise(.zoom),
      ]

    case .focus:
      [.cycleWindow, .directionalFocus, .windowGesture] + exercises(.focusAndCycling)

    case .borrow:
      [.exercise(.borrow), .borrowFocus, .exercise(.returnBorrow), .exercise(.scratchpad)]

    case .windowRules:
      exercises(.floating)

    case .displays:
      [.exercise(.switchProfile), .exercise(.automaticProfile), .exercise(.workspaceChain), .exercise(.focusDisplay)]

    case .controls:
      [.exercise(.commandLine), .exercise(.hook), .continuing]
    }
  }

  // MARK: Private

  private func exercises(_ step: OnboardingStep) -> [OnboardingTourScene] {
    OnboardingLiveExercise.exercises(for: step).map(OnboardingTourScene.exercise)
  }
}

// MARK: - OnboardingTourTimeline

/// One timeline supplies chapter selection, discrete scene phases and seeking.
public struct OnboardingTourTimeline: Sendable {

  // MARK: Lifecycle

  public init(includeWindowGesture: Bool = true) {
    var position = 0.0
    var entries = [Entry]()
    for chapter in OnboardingTourChapter.allCases {
      for scene in chapter.scenes where includeWindowGesture || scene != .windowGesture {
        entries.append(Entry(chapter: chapter, scene: scene, start: position))
        position += scene.duration
      }
    }
    self.entries = entries
    duration = position
    milestones = entries.flatMap { entry in
      let scene = entry.scene
      return [
        0,
        scene.inputTime,
        scene.secondInputTime.map { _ in scene.inputTime + 0.24 },
        scene.secondInputTime,
        scene.actionTime,
        scene.returnTime.map { $0 - 0.33 },
        scene.returnTime,
      ]
      .compactMap { $0.map { entry.start + $0 } }.sorted()
    } + [position]
  }

  // MARK: Public

  public struct Entry: Sendable {
    public let chapter: OnboardingTourChapter
    public let scene: OnboardingTourScene
    public let start: Double
  }

  public struct Moment: Sendable {

    // MARK: Public

    public let entry: Entry

    public var scene: OnboardingTourScene {
      entry.scene
    }

    public var elapsed: Double {
      min(scene.duration, position - entry.start)
    }

    public var showsInput: Bool {
      reached(scene.inputTime)
    }

    public var showsSecondInput: Bool {
      scene.secondInputTime.map(reached) ?? false
    }

    public var showsOutcome: Bool {
      reached(scene.actionTime)
    }

    public var hasReturned: Bool {
      scene.returnTime.map(reached) ?? false
    }

    public var pressesInput: Bool {
      if let returnTime = scene.returnTime, reached(returnTime - 0.33) {
        return !hasReturned
      }
      if scene.secondInputTime != nil, !showsSecondInput {
        return showsInput && !reached(scene.inputTime + 0.24)
      }
      return showsInput && !showsOutcome
    }

    // MARK: Internal

    let position: Double

    // MARK: Private

    private func reached(_ time: Double) -> Bool {
      position >= entry.start + time
    }

  }

  public let entries: [Entry]
  public let duration: Double
  public let milestones: [Double]

  public func position(in chapter: OnboardingTourChapter) -> Double {
    entries.first(where: { $0.chapter == chapter })?.start ?? 0
  }

  public func moment(at position: Double) -> Moment {
    let bounded = min(max(position, 0), duration)
    // The first entry always starts at zero.
    guard let entry = entries.last(where: { $0.start <= bounded }) else {
      preconditionFailure("The Welcome tour requires an opening scene")
    }
    return Moment(entry: entry, position: bounded)
  }

}
