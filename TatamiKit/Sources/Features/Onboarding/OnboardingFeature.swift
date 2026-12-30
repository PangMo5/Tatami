// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation
import IdentifiedCollections

// MARK: - OnboardingStep

public enum OnboardingStep: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case welcome
  case environment
  case workspaces
  case switching
  case tiling
  case borrow
  case floating
  case focusAndCycling
  case finish
  case controlsAndAutomation

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var title: LocalizedStringResource {
    switch self {
    case .welcome: "Welcome"
    case .environment: "This Mac"
    case .workspaces: "Workspaces"
    case .switching: "Switching"
    case .tiling: "Tiling"
    case .borrow: "Borrow"
    case .floating: "Float & Ignore"
    case .focusAndCycling: "Focus & Cycling"
    case .finish: "Finish"
    case .controlsAndAutomation: "Controls & Automation"
    }
  }

  public var icon: String {
    switch self {
    case .welcome: "sparkles"
    case .environment: "macbook.and.iphone"
    case .workspaces: "square.stack.3d.up"
    case .switching: "keyboard"
    case .tiling: "rectangle.split.2x2"
    case .borrow: "rectangle.righthalf.inset.filled"
    case .floating: "rectangle.on.rectangle"
    case .focusAndCycling: "cursorarrow.motionlines"
    case .finish: "checkmark.circle"
    case .controlsAndAutomation: "keyboard"
    }
  }
}

// MARK: - OnboardingLiveLayoutRequest

public struct OnboardingLiveLayoutRequest: Hashable, Sendable {
  public init(workspaceID: Workspace.ID, tree: BSPNode<WindowKey>) {
    self.workspaceID = workspaceID
    self.tree = tree
  }

  public let workspaceID: Workspace.ID
  public let tree: BSPNode<WindowKey>
}

// MARK: - OnboardingLiveLayoutSample

public struct OnboardingLiveLayoutSample: Equatable, Sendable {
  public let request: OnboardingLiveLayoutRequest
  public let frames: [WindowKey: CGRect]

  public func showsChangedFrames(from previous: Self) -> Bool {
    guard
      request.workspaceID == previous.request.workspaceID,
      frames.count >= 2,
      frames.keys == previous.frames.keys
    else { return false }
    return frames.contains { key, frame in
      guard let before = previous.frames[key] else { return false }
      return abs(frame.minX - before.minX) > 2 || abs(frame.minY - before.minY) > 2
        || abs(frame.width - before.width) > 2 || abs(frame.height - before.height) > 2
    }
  }
}

// MARK: - OnboardingPractice

public enum OnboardingPractice: String, Codable, Hashable, Sendable {
  case balance
  case resetLayout
  case borrow
  case borrowDismiss
  case cycle
  case floating
  case focus
  case fullscreen
  case focusFollowsMouse
  case gesture
  case ignore
  case mouseFollowsFocus
  case orientation
  case resize
  case swap
  case tiledHandling
  case windowGesture
  case workspaceGesture
  case workspaceSwitch
}

// MARK: - OnboardingWorkflowRole

public enum OnboardingWorkflowRole: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case developer
  case designer
  case product
  case writer
  case creator
  case general

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .developer: "Development"
    case .designer: "Design"
    case .product: "Product & Planning"
    case .writer: "Writing & Research"
    case .creator: "Media & Creative"
    case .general: "Everyday Work"
    }
  }

  public var icon: String {
    switch self {
    case .developer: "hammer"
    case .designer: "paintbrush"
    case .product: "checklist"
    case .writer: "doc.text"
    case .creator: "play.rectangle"
    case .general: "briefcase"
    }
  }

  public var defaultActivities: Set<OnboardingWorkflowActivity> {
    switch self {
    case .developer: [.coding, .design, .communication, .planning]
    case .designer: [.design, .research, .communication, .planning]
    case .product: [.writing, .planning, .research, .communication]
    case .writer: [.writing, .research, .planning]
    case .creator: [.design, .media, .communication]
    case .general: [.research, .writing, .communication, .planning]
    }
  }

  // MARK: Internal

  var promptLabel: String {
    let localized = String(localized: displayName)
    let english =
      switch self {
      case .developer: "Software Development"
      case .designer: "Design"
      case .product: "Product & Planning"
      case .writer: "Writing & Research"
      case .creator: "Media & Creative"
      case .general: "General Knowledge Work"
      }
    return localized == english ? localized : "\(localized) (\(english))"
  }
}

// MARK: - OnboardingWorkflowActivity

public enum OnboardingWorkflowActivity: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case coding
  case design
  case writing
  case research
  case communication
  case planning
  case aiAssistant
  case media

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .coding: "Coding & Debugging"
    case .design: "Design & Review"
    case .writing: "Docs & Notes"
    case .research: "Web & Research"
    case .communication: "Team Chat & Mail"
    case .planning: "Calendar & Tasks"
    case .aiAssistant: "AI Tools"
    case .media: "Audio & Video"
    }
  }

  public var icon: String {
    switch self {
    case .coding: "chevron.left.forwardslash.chevron.right"
    case .design: "paintbrush"
    case .writing: "doc.text"
    case .research: "globe"
    case .communication: "bubble.left.and.bubble.right"
    case .planning: "calendar"
    case .aiAssistant: "sparkles"
    case .media: "play.rectangle"
    }
  }

  // MARK: Internal

  var promptDescription: String {
    let localized = String(localized: displayName)
    let hint =
      switch self {
      case .coding: "coding-ide, terminal, simulator, ai-assistant"
      case .design: "design, document-viewer, web-browser"
      case .writing: "notes-docs, document-viewer"
      case .research: "web-browser, notes-docs, ai-assistant"
      case .communication: "team-messaging, messaging, email"
      case .planning: "calendar-tasks, notes-docs"
      case .aiAssistant: "ai-assistant, web-browser"
      case .media: "media-editing, audio-video"
      }
    return "\(localized) (\(hint))"
  }
}

// MARK: - OnboardingWorkflowHabit

public enum OnboardingWorkflowHabit: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case keepMainAppLarge
  case stackSimilarCompanions
  case stackAppWindows
  case chatAsScratchpad
  case separateTeamAndPersonalChat
  case aiBesideMain
  case aiAsScratchpad
  case browserWithMain
  case browserAsSharedApp
  case notesAlwaysOnTop
  case notesAsScratchpad
  case splitAcrossDisplays
  case pinReferenceOnSecondaryDisplay
  case linkDisplaysTogether

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .keepMainAppLarge: "Give my main app most of the screen"
    case .stackSimilarCompanions: "Flip between helper apps in one spot"
    case .stackAppWindows: "Stack multiple windows of an app in one spot"
    case .chatAsScratchpad: "Peek at chat only when needed"
    case .separateTeamAndPersonalChat: "Keep work chat and personal chat apart"
    case .aiBesideMain: "Keep AI open beside my main work"
    case .aiAsScratchpad: "Call up AI only when I ask"
    case .browserWithMain: "Keep my browser next to my main work"
    case .browserAsSharedApp: "Keep my browser with me everywhere"
    case .notesAlwaysOnTop: "Keep quick notes floating on top"
    case .notesAsScratchpad: "Glance at notes or calendar briefly"
    case .splitAcrossDisplays: "Split workspaces across my displays"
    case .pinReferenceOnSecondaryDisplay: "Keep chat or reference on my secondary display"
    case .linkDisplaysTogether: "Switch my displays together"
    }
  }

  public var icon: String {
    switch self {
    case .keepMainAppLarge: "rectangle.leftthird.inset.filled"
    case .stackSimilarCompanions: "rectangle.stack"
    case .stackAppWindows: "square.stack.3d.down.right"
    case .chatAsScratchpad: "rectangle.righthalf.inset.filled"
    case .separateTeamAndPersonalChat: "bubble.left.and.bubble.right"
    case .aiBesideMain: "sparkles"
    case .aiAsScratchpad: "rectangle.righthalf.inset.filled"
    case .browserWithMain: "globe"
    case .browserAsSharedApp: "square.on.square"
    case .notesAlwaysOnTop: "macwindow.on.rectangle"
    case .notesAsScratchpad: "calendar"
    case .splitAcrossDisplays: "rectangle.on.rectangle"
    case .pinReferenceOnSecondaryDisplay: "display.2"
    case .linkDisplaysTogether: "link"
    }
  }

  // MARK: Internal

  var requiresScratchpads: Bool {
    switch self {
    case .chatAsScratchpad,
         .aiAsScratchpad,
         .notesAsScratchpad:
      true
    default:
      false
    }
  }

  var promptInstruction: String {
    switch self {
    case .keepMainAppLarge:
      "Put the primary app first in each main workspace and stack 2+ secondary companion apps together in `stackGroups` so the main app stays large on screen."
    case .stackSimilarCompanions:
      "Use Stack Groups (`stackGroups`) to stack similar or peer companion apps into one shared tile instead of shrinking every window."
    case .stackAppWindows:
      "Create single-app Stack Groups (`stackGroups: [[\"bundle.id\"]]`) for multi-window apps (like IDEs, browsers, terminals, or notes) so multiple windows of the same app share one tile instead of splitting the screen."
    case .chatAsScratchpad:
      "Put a primary messaging app in a borrow-only scratchpad (`isScratchpad: true`) so it slides beside any workspace."
    case .separateTeamAndPersonalChat:
      "Keep team messaging in a communication workspace, and keep personal messaging separate as a borrow-only scratchpad."
    case .aiBesideMain:
      "Pair the AI assistant app directly inside the primary work workspace instead of isolating it in a separate workspace."
    case .aiAsScratchpad:
      "Put the AI assistant app in a single-app borrow-only scratchpad (`isScratchpad: true`) so it can be summoned beside any workspace."
    case .browserWithMain:
      "Place the main web browser inside the primary work workspace alongside primary work tools."
    case .browserAsSharedApp:
      "Put the main web browser into `sharedBundleIdentifiers` as a Shared App so it stays available across every workspace."
    case .notesAlwaysOnTop:
      "Include the quick notes app in `floatingBundleIdentifiers` so it floats Always on Top above tiled windows."
    case .notesAsScratchpad:
      "Use a borrow-only scratchpad (`isScratchpad: true`) for quick calendar or notes checks when screen space allows."
    case .splitAcrossDisplays:
      "Assign workspaces across the connected displays (`displayName`) so each display owns distinct task contexts."
    case .pinReferenceOnSecondaryDisplay:
      "Place primary deep-focus workspaces on the primary display and place communication, docs, calendar, or reference workspaces on the secondary display (`displayName`)."
    case .linkDisplaysTogether:
      "Include a `workspaceChains` entry linking a primary-display workspace with a companion secondary-display workspace so switching one switches both displays together."
    }
  }
}

// MARK: - OnboardingContextStyle

public enum OnboardingContextStyle: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case focused
  case balanced
  case compact

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .focused: "Focused"
    case .balanced: "Balanced"
    case .compact: "Compact"
    }
  }

  public var detail: LocalizedStringResource {
    switch self {
    case .focused: "More precise contexts; group only apps that always travel together."
    case .balanced: "A moderate number of activity-based contexts."
    case .compact: "Fewer broad contexts with more apps in each."
    }
  }

  // MARK: Internal

  var promptDescription: String {
    switch self {
    case .focused: "Focused (4–6 tighter task contexts, 1–3 apps each; group only apps that always travel together)."
    case .balanced: "Balanced (3–4 everyday activity contexts, 2–3 apps each)."
    case .compact: "Compact (2–3 broader contexts, 2–4 apps each)."
    }
  }
}

// MARK: - OnboardingDemoCommand

public enum OnboardingDemoCommand: Hashable, Sendable {
  case balance
  case resetLayout
  case cycle(CycleDirection)
  case focus(BSPDirection)
  case fullscreen
  case orientation
  case resize(delta: CGFloat)
  case swap(BSPDirection)
}

// MARK: - OnboardingDemoPoint

public struct OnboardingDemoPoint: Codable, Equatable, Sendable {
  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }

  public var x: Double
  public var y: Double
}

// MARK: - OnboardingDemoBlock

public enum OnboardingDemoBlock: String, Codable, Equatable, Sendable {
  case host
  case borrowed
}

// MARK: - OnboardingMode

public enum OnboardingMode: String, Codable, Hashable, Sendable {
  case fresh
  case review
}

// MARK: - OnboardingAppDestination

public enum OnboardingAppDestination: Hashable, Sendable {
  case shared
  case unassigned
  case workspace(Workspace.ID)
}

// MARK: - OnboardingRecommendationResponse

public enum OnboardingRecommendationResponse: Equatable, Sendable {
  case failure(String)
  case success(OnboardingRecommendation)
}

// MARK: - OnboardingRecommendationChange

public struct OnboardingRecommendationChange: Equatable, Identifiable, Sendable {
  public init(app: MacApp, destinationName: String) {
    self.app = app
    self.destinationName = destinationName
  }

  public var app: MacApp
  public var destinationName: String

  public var id: String {
    app.bundleIdentifier
  }
}

// MARK: - OnboardingWorkspaceAppGroup

public struct OnboardingWorkspaceAppGroup: Equatable, Identifiable, Sendable {
  public init(workspace: Workspace, apps: [MacApp]) {
    self.workspace = workspace
    self.apps = apps
  }

  public var workspace: Workspace
  public var apps: [MacApp]

  public var id: Workspace.ID {
    workspace.id
  }
}

// MARK: - OnboardingConfigSnapshot

public struct OnboardingConfigSnapshot: Codable, Equatable, Sendable {
  public init(_ config: AppConfig) {
    self.config = config
    activeProfileId = config.activeProfileId
  }

  public var config: AppConfig
  public var activeProfileId: Profile.ID?

  public var restored: AppConfig {
    var result = config
    result.activeProfileId = activeProfileId
    return result
  }
}

// MARK: - OnboardingProgress

public struct OnboardingProgress: Codable, Equatable, Sendable {

  // MARK: Lifecycle

  public init(
    baseline: OnboardingConfigSnapshot,
    demoActiveWorkspaceID: Workspace.ID?,
    demoBorrowed: Bool,
    demoFullscreenZoomed: [Workspace.ID: Set<SlotID>],
    demoLayoutMode: LayoutMode,
    demoLayoutTree: BSPNode<SlotID>?,
    draft: OnboardingConfigSnapshot,
    liveSetupRequested: Bool? = nil,
    contextStyle: OnboardingContextStyle,
    practices: Set<OnboardingPractice>,
    prefersScratchpads: Bool,
    recurringWork: String,
    roleDescription: String,
    selectedWorkflowRoles: Set<OnboardingWorkflowRole>? = nil,
    selectedWorkflowActivities: Set<OnboardingWorkflowActivity>? = nil,
    selectedWorkflowHabits: Set<OnboardingWorkflowHabit>? = nil,
    selectedRecommendationAppIDs: Set<String>? = nil,
    customLocalAIAgentPaths: [OnboardingLocalAIAgent: String]? = nil,
    customLocalAIAgentModels: [OnboardingLocalAIAgent: String]? = nil,
    customLocalAIAgentEfforts: [OnboardingLocalAIAgent: String]? = nil,
    guidedPracticeExerciseIndex: Int? = nil,
    pausedGuidedPracticeExerciseIndex: Int? = nil,
    completedLiveExercises: Set<OnboardingLiveExercise>? = nil,
    step: OnboardingStep,
  ) {
    self.baseline = baseline
    self.demoActiveWorkspaceID = demoActiveWorkspaceID
    self.demoBorrowed = demoBorrowed
    demoFullscreenSlot = demoActiveWorkspaceID.flatMap { workspaceID in
      demoLayoutTree?.windows.first(where: {
        demoFullscreenZoomed[workspaceID]?.contains($0) == true
      })
    }
    self.demoFullscreenZoomed = demoFullscreenZoomed
    self.demoLayoutMode = demoLayoutMode
    self.demoLayoutTree = demoLayoutTree
    self.draft = draft
    self.liveSetupRequested = liveSetupRequested
    self.contextStyle = contextStyle
    self.practices = practices
    self.prefersScratchpads = prefersScratchpads
    self.recurringWork = recurringWork
    self.roleDescription = roleDescription
    self.selectedWorkflowRoles = selectedWorkflowRoles
    self.selectedWorkflowActivities = selectedWorkflowActivities
    self.selectedWorkflowHabits = selectedWorkflowHabits
    self.selectedRecommendationAppIDs = selectedRecommendationAppIDs
    self.customLocalAIAgentPaths = customLocalAIAgentPaths
    self.customLocalAIAgentModels = customLocalAIAgentModels
    self.customLocalAIAgentEfforts = customLocalAIAgentEfforts
    self.guidedPracticeExerciseIndex = guidedPracticeExerciseIndex
    self.pausedGuidedPracticeExerciseIndex = pausedGuidedPracticeExerciseIndex
    guidedLesson = guidedPracticeExerciseIndex.flatMap(Self.exercise(at:))
    pausedLesson = pausedGuidedPracticeExerciseIndex.flatMap(Self.exercise(at:))
    self.completedLiveExercises = completedLiveExercises
    self.step = step
  }

  // MARK: Public

  public var baseline: OnboardingConfigSnapshot
  public var demoActiveWorkspaceID: Workspace.ID?
  public var demoBorrowed: Bool
  /// Legacy single-window field retained so v1 progress snapshots still decode.
  public var demoFullscreenSlot: SlotID?
  public var demoFullscreenZoomed: [Workspace.ID: Set<SlotID>]?
  public var demoLayoutMode: LayoutMode
  public var demoLayoutTree: BSPNode<SlotID>?
  public var liveSetupRequested: Bool?
  public var draft: OnboardingConfigSnapshot
  public var contextStyle: OnboardingContextStyle
  public var practices: Set<OnboardingPractice>
  public var prefersScratchpads: Bool
  public var recurringWork: String
  public var roleDescription: String
  public var selectedWorkflowRoles: Set<OnboardingWorkflowRole>?
  public var selectedWorkflowActivities: Set<OnboardingWorkflowActivity>?
  public var selectedWorkflowHabits: Set<OnboardingWorkflowHabit>?
  public var selectedRecommendationAppIDs: Set<String>?
  public var customLocalAIAgentPaths: [OnboardingLocalAIAgent: String]?
  public var customLocalAIAgentModels: [OnboardingLocalAIAgent: String]?
  public var customLocalAIAgentEfforts: [OnboardingLocalAIAgent: String]?
  public var guidedPracticeExerciseIndex: Int?
  public var pausedGuidedPracticeExerciseIndex: Int?
  public var completedLiveExercises: Set<OnboardingLiveExercise>?
  public var step: OnboardingStep

  public var restoredDemoFullscreenZoomed: [Workspace.ID: Set<SlotID>] {
    if let demoFullscreenZoomed {
      return demoFullscreenZoomed
    }
    guard let demoActiveWorkspaceID, let demoFullscreenSlot else { return [:] }
    return [demoActiveWorkspaceID: [demoFullscreenSlot]]
  }

  // MARK: Internal

  var restoredGuidedPracticeIndex: Int? {
    Self.restoreIndex(guidedLesson, legacyIndex: guidedPracticeExerciseIndex)
  }

  var restoredPausedPracticeIndex: Int? {
    Self.restoreIndex(pausedLesson, legacyIndex: pausedGuidedPracticeExerciseIndex)
  }

  // MARK: Private

  /// Save lesson identity as well as the legacy indices. Inserting Reset
  /// after Balance must not resume a previously paused lesson one step early.
  private var guidedLesson: OnboardingLiveExercise?
  private var pausedLesson: OnboardingLiveExercise?

  private static func exercise(at index: Int) -> OnboardingLiveExercise? {
    let sequence = OnboardingLiveExercise.guidedSequence
    return sequence.indices.contains(index) ? sequence[index] : nil
  }

  private static func restoreIndex(_ lesson: OnboardingLiveExercise?, legacyIndex: Int?) -> Int? {
    let sequence = OnboardingLiveExercise.guidedSequence
    if let lesson {
      return sequence.firstIndex(of: lesson)
    }
    guard let legacyIndex else { return nil }
    let previous = sequence.filter { $0 != .resetLayout }
    guard previous.indices.contains(legacyIndex) else { return nil }
    return sequence.firstIndex(of: previous[legacyIndex])
  }

}

// MARK: - OnboardingTrialTemporaryRestore

/// Tracks temporary configuration adjustments applied solely so the user can
/// practice a live exercise immediately, and restores them cleanly on exit.
public struct OnboardingTrialTemporaryRestore: Equatable, Sendable {
  public struct TemporaryStackGroup: Equatable, Sendable {
    public var workspaceID: Workspace.ID
    public var groupID: StackGroup.ID
  }

  public struct TemporaryWindowLayoutRule: Equatable, Sendable {
    public var workspaceID: Workspace.ID
    public var bundleID: String
    public var originalLayout: LayoutMode
  }

  public var exercise: OnboardingLiveExercise
  public var mouseFollowsFocus: Bool?
  public var focusFollowsMouse: Bool?
  public var gestures: AppSettings.Gestures?
  public var hud: AppSettings.HUD?
  public var shortcuts: AppSettings.Shortcuts?
  public var temporaryStackGroup: TemporaryStackGroup?
  public var temporaryWindowLayoutRule: TemporaryWindowLayoutRule?

  public var hasPendingChanges: Bool {
    mouseFollowsFocus != nil
      || focusFollowsMouse != nil
      || gestures != nil
      || hud != nil
      || shortcuts != nil
      || temporaryStackGroup != nil
      || temporaryWindowLayoutRule != nil
  }
}

// MARK: - OnboardingPreparation

public struct OnboardingPreparation: Equatable, Sendable {
  var apps: [MacApp]
  var config: AppConfig
  var displays: [DisplayName]
  var hasAccessibility: Bool
  var hasScreenRecording: Bool
  var mode: OnboardingMode
  var progress: OnboardingProgress?
  var requestsPresentation: Bool
}

// MARK: - OnboardingFeature

@Reducer
public struct OnboardingFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init() { }

    // MARK: Public

    @Shared(.tatamiConfig) public var config
    @Presents public var alert: AlertState<Action.Alert>?
    public var suppressConfirmation = false
    public var aiRecommendation: OnboardingRecommendation?
    public var aiRecommendationAvailability = OnboardingRecommendationAvailability.unavailable(
      "Checking Apple Intelligence…"
    )
    public var localAIAgentStatuses: [OnboardingLocalAIAgentStatus] = OnboardingLocalAIAgent.allCases.map {
      OnboardingLocalAIAgentStatus(agent: $0)
    }

    public var customLocalAIAgentPaths = [OnboardingLocalAIAgent: String]()
    public var customLocalAIAgentModels = [OnboardingLocalAIAgent: String]()
    public var customLocalAIAgentEfforts = [OnboardingLocalAIAgent: String]()
    public var activeLocalAIAgent: OnboardingLocalAIAgent?
    public var openWindowCountsByBundleID = [String: Int]()
    public var openWindowsByBundleID = [String: [OnboardingOpenWindowInfo]]()
    public var guidedPracticeExerciseIndex: Int?
    public var pausedGuidedPracticeExerciseIndex: Int?
    public var temporaryTrialRestore: OnboardingTrialTemporaryRestore?
    public var aiRecommendationError: String?
    public var baseline = AppConfig()
    public var configurationConflict = false
    public var conflictingConfig: AppConfig?
    public var contextStyle = OnboardingContextStyle.focused
    public var demoActionResult: String?
    public var demoActiveWorkspaceID: Workspace.ID?
    public var demoBorrowEdge: BorrowEdge?
    public var demoBorrowPendingWorkspaceID: Workspace.ID?
    public var demoBorrowWorkspaceID: Workspace.ID?
    public var demoBorrowed = false
    public var demoBorrowLayoutTree: BSPNode<SlotID>?
    public var demoBorrowSelectedSlot: SlotID?
    public var demoFocusedBlock = OnboardingDemoBlock.host
    public var demoFullscreenZoomed = [Workspace.ID: Set<SlotID>]()
    public var demoLastGesture: TrackpadGesture?
    public var demoLastShortcut: HotKeyAction?
    public var demoLayoutMode = LayoutMode.tiled
    public var demoLayoutTree: BSPNode<SlotID>?
    public var demoPreviousWorkspaceID: Workspace.ID?
    public var demoGestureWindowIndex = 0
    public var demoPointerLocation: OnboardingDemoPoint?
    public var demoPointerBlock = OnboardingDemoBlock.host
    public var demoFocusSettingsOverride: AppSettings.Focus?
    public var liveTrial: OnboardingLiveTrial?
    public var demoSelectedSlot: SlotID?
    public var demoWindowMRU = [Workspace.ID: [SlotID]]()
    public var dismissalRequest = 0
    public var displays = [DisplayName]()
    public var draft = AppConfig()
    public var externalAIPromptCopied = false
    public var hasAccessibility = true
    public var didRequestAccessibility = false
    public var hasScreenRecording = true
    public var isApplying = false
    public var isGeneratingRecommendation = false
    public var isPresented = false
    public var liveSetupRequested = false
    public var liveLayoutSample: OnboardingLiveLayoutSample?
    public var practice = OnboardingPracticeSession()
    public var completedLiveExercises = Set<OnboardingLiveExercise>()
    public var mode = OnboardingMode.fresh
    public var practices = Set<OnboardingPractice>()
    public var prefersScratchpads = true
    public var presentationRequest = 0
    public var recurringWork = ""
    public var roleDescription = ""
    public var selectedWorkflowRoles = Set<OnboardingWorkflowRole>()
    public var selectedWorkflowActivities = Set<OnboardingWorkflowActivity>()
    public var selectedWorkflowHabits = Set<OnboardingWorkflowHabit>()
    public var selectedRecommendationAppIDs = Set<String>()
    public var suggestedAppDecisions = [OnboardingAppDecision]()
    public var selectedAppDecisionIDs = Set<String>()
    public var isSuggestingAppDecisions = false
    public var runningApps = [MacApp]()
    public var chosenApps = [MacApp]()
    public var step = OnboardingStep.welcome

    public var isFindingLocalAgents: Bool {
      localAgentDiscovery == .searching
    }

    public var hasCheckedLocalAgents: Bool {
      localAgentDiscovery == .finished
    }

    public var demoBorrowFullscreenSlots: Set<SlotID> {
      guard let demoBorrowWorkspaceID else { return [] }
      return demoFullscreenZoomed[demoBorrowWorkspaceID] ?? []
    }

    public var demoFullscreenSlots: Set<SlotID> {
      guard let demoActiveWorkspaceID else { return [] }
      return demoFullscreenZoomed[demoActiveWorkspaceID] ?? []
    }

    public var activeProfile: Profile? {
      draft.activeProfile
    }

    public var activeProfileID: Profile.ID? {
      draft.activeProfileId ?? draft.profiles.first?.id
    }

    public var normalWorkspaces: [Workspace] {
      activeProfile?.workspaces.filter { $0.kind == .normal } ?? []
    }

    public var scratchpads: [Workspace] {
      activeProfile?.workspaces.filter { $0.kind == .scratchpad } ?? []
    }

    public var activeWorkspaces: [Workspace] {
      activeProfile?.workspaces.elements ?? []
    }

    public var validationMessage: String? {
      guard !normalWorkspaces.isEmpty else { return "Add at least one workspace." }
      if normalWorkspaces.contains(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
        return "Give every workspace a name."
      }
      let keys = normalWorkspaces.compactMap(\.keyEquivalent)
      if Set(keys).count != keys.count {
        return "Workspace keys must be unique."
      }
      return nil
    }

    public var canApply: Bool {
      validationMessage == nil && !configurationConflict
    }

    public var isLiveSetup: Bool {
      liveSetupRequested && hasAccessibility
    }

    public var canRunLiveCommands: Bool {
      isPresented && isLiveSetup && !configurationConflict
        && (step == .switching || step == .workspaces || liveTrial != nil)
        && draft.hasSamePersistedContent(as: baseline)
    }

    public var pausedGuidedPracticeExercise: OnboardingLiveExercise? {
      pausedGuidedPracticeExerciseIndex.flatMap { index in
        OnboardingLiveExercise.guidedSequence.indices.contains(index)
          ? OnboardingLiveExercise.guidedSequence[index]
          : nil
      }
    }

    public var canRequestAIRecommendation: Bool {
      // Closing a selected app must never expand the prompt to all apps.
      guard selectedRecommendationAppIDs.isEmpty || !recommendationAppsForPrompt.isEmpty else { return false }
      return !selectedWorkflowRoles.isEmpty
        || !selectedWorkflowActivities.isEmpty
        || !selectedWorkflowHabits.isEmpty
        || !selectedAppDecisionIDs.isEmpty
        || !selectedRecommendationAppIDs.isEmpty
        || !roleDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || !recurringWork.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var visibleWorkflowActivities: [OnboardingWorkflowActivity] {
      guard !selectedWorkflowRoles.isEmpty || !selectedRecommendationAppIDs.isEmpty || !selectedWorkflowActivities.isEmpty else {
        return []
      }
      var allowed = selectedWorkflowActivities
      for role in selectedWorkflowRoles {
        allowed.formUnion(role.defaultActivities)
      }
      if !selectedRecommendationAppIDs.isEmpty {
        let selectedApps = allKnownApps.filter { selectedRecommendationAppIDs.contains($0.bundleIdentifier) }
        for app in selectedApps {
          switch semanticRoleHint(for: app) {
          case "coding-ide",
               "terminal":
            allowed.insert(.coding)
          case "design",
               "document-viewer":
            allowed.insert(.design)
          case "team-messaging",
               "messaging",
               "email":
            allowed.insert(.communication)
          case "notes-docs":
            allowed.insert(.writing)
          case "calendar-tasks":
            allowed.insert(.planning)
          case "web-browser":
            allowed.insert(.research)
          case "ai-assistant":
            allowed.insert(.aiAssistant)
          case "media-editing":
            allowed.insert(.media)
          default:
            break
          }
        }
      }
      return OnboardingWorkflowActivity.allCases.filter { allowed.contains($0) }
    }

    public var visibleWorkflowHabits: [OnboardingWorkflowHabit] {
      guard
        !selectedWorkflowRoles.isEmpty
        || !selectedRecommendationAppIDs.isEmpty
        || !selectedWorkflowActivities.isEmpty
        || !selectedWorkflowHabits.isEmpty
      else {
        return []
      }
      let relevantApps = selectedRecommendationAppIDs.isEmpty
        ? recommendationAppChoices
        : allKnownApps.filter { selectedRecommendationAppIDs.contains($0.bundleIdentifier) }
      let roles = relevantApps.compactMap { semanticRoleHint(for: $0) }
      let roleSet = Set(roles)
      let messagingCount = roles.count { $0 == "team-messaging" || $0 == "messaging" }

      let hasChat = selectedWorkflowActivities.contains(.communication)
        || roleSet.contains("team-messaging")
        || roleSet.contains("messaging")
      let hasMultiChat = messagingCount >= 2
      let hasAI = selectedWorkflowActivities.contains(.aiAssistant)
        || roleSet.contains("ai-assistant")
      let hasBrowser = selectedWorkflowActivities.contains(.research)
        || roleSet.contains("web-browser")
      let hasNotesOrCalendar = selectedWorkflowActivities.contains(.writing)
        || selectedWorkflowActivities.contains(.planning)
        || roleSet.contains("notes-docs")
        || roleSet.contains("calendar-tasks")
      let hasManyApps = relevantApps.count >= 4 || selectedWorkflowActivities.count >= 3
      let hasMultiWindowApps = roleSet.contains("coding-ide")
        || roleSet.contains("terminal")
        || roleSet.contains("web-browser")
        || roleSet.contains("notes-docs")
        || roleSet.contains("design")
        || selectedWorkflowActivities.contains(.coding)
        || selectedWorkflowActivities.contains(.research)
        || selectedWorkflowActivities.contains(.design)

      var result: [OnboardingWorkflowHabit] = [.keepMainAppLarge]
      if hasManyApps || roles.count >= 3 {
        result.append(.stackSimilarCompanions)
      }
      if hasMultiWindowApps {
        result.append(.stackAppWindows)
      }
      if displays.count > 1 {
        result.append(.splitAcrossDisplays)
        result.append(.pinReferenceOnSecondaryDisplay)
        result.append(.linkDisplaysTogether)
      }
      if hasChat {
        result.append(.chatAsScratchpad)
      }
      if hasMultiChat {
        result.append(.separateTeamAndPersonalChat)
      }
      if hasAI {
        result.append(.aiBesideMain)
        result.append(.aiAsScratchpad)
      }
      if hasBrowser {
        result.append(.browserWithMain)
        result.append(.browserAsSharedApp)
      }
      if hasNotesOrCalendar {
        result.append(.notesAlwaysOnTop)
        result.append(.notesAsScratchpad)
      }
      for habit in OnboardingWorkflowHabit.allCases where selectedWorkflowHabits.contains(habit) && !result.contains(habit) {
        result.append(habit)
      }
      return result
    }

    public var availableLocalAIAgentStatuses: [OnboardingLocalAIAgentStatus] {
      localAIAgentStatuses.filter { $0.isAvailable && $0.customPath == customLocalAIAgentPaths[$0.agent] }
    }

    public var aiRecommendationSharedApps: [MacApp] {
      guard let recommendation = aiRecommendation else { return [] }
      let byID = Dictionary(uniqueKeysWithValues: allKnownApps.map { ($0.bundleIdentifier, $0) })
      return recommendation.sharedBundleIdentifiers.compactMap { byID[$0] }
    }

    public var recommendationAppChoices: [MacApp] {
      let chosenIDs = Set(chosenApps.map(\.bundleIdentifier))
      return allKnownApps.filter { app in
        selectedRecommendationAppIDs.contains(app.bundleIdentifier)
          || chosenIDs.contains(app.bundleIdentifier)
          || !ambientSystemNoiseBundleIDs.contains(app.bundleIdentifier)
      }
    }

    public var recommendationAppsForPrompt: [MacApp] {
      guard !selectedRecommendationAppIDs.isEmpty else { return allKnownApps }
      return allKnownApps.filter { selectedRecommendationAppIDs.contains($0.bundleIdentifier) }
    }

    public var demoApps: [MacApp] {
      let byID = Dictionary(uniqueKeysWithValues: allKnownApps
        .map { ($0.bundleIdentifier, $0) })
      return (demoLayoutTree?.windows ?? []).compactMap { byID[$0.bundleId] }
    }

    public var demoAppBySlot: [SlotID: MacApp] {
      let byID = Dictionary(uniqueKeysWithValues: allKnownApps
        .map { ($0.bundleIdentifier, $0) })
      return Dictionary(uniqueKeysWithValues: (demoLayoutTree?.windows ?? []).compactMap { slot in
        byID[slot.bundleId].map { (slot, $0) }
      })
    }

    public var demoBorrowAppBySlot: [SlotID: MacApp] {
      let byID = Dictionary(uniqueKeysWithValues: allKnownApps
        .map { ($0.bundleIdentifier, $0) })
      return Dictionary(uniqueKeysWithValues: (demoBorrowLayoutTree?.windows ?? []).compactMap { slot in
        byID[slot.bundleId].map { (slot, $0) }
      })
    }

    public var demoPrimarySlot: SlotID? {
      demoSelectedSlot ?? demoLayoutTree?.windows.first
    }

    public var activeDemoWorkspace: Workspace? {
      guard let demoActiveWorkspaceID else { return normalWorkspaces.first }
      return activeWorkspaces.first { $0.id == demoActiveWorkspaceID }
    }

    public var activeDemoApps: [MacApp] {
      activeDemoWorkspace.map { apps(in: $0.id) } ?? []
    }

    public var gestureDemoApps: [MacApp] {
      Array(activeDemoApps.prefix(3))
    }

    public var demoBorrowWorkspace: Workspace? {
      guard let demoBorrowWorkspaceID else {
        return scratchpads.first ?? normalWorkspaces.first(where: { $0.id != demoActiveWorkspaceID })
      }
      return activeWorkspaces.first { $0.id == demoBorrowWorkspaceID }
    }

    public var demoBorrowApps: [MacApp] {
      demoBorrowWorkspace.map { apps(in: $0.id) } ?? []
    }

    public var demoEffectiveBorrowEdge: BorrowEdge {
      demoBorrowEdge
        ?? demoBorrowWorkspace?.borrowEdge
        ?? draft.settings.switching.borrowDefaultEdge
        ?? .right
    }

    public var demoEffectiveBorrowFraction: Double {
      demoBorrowWorkspace?.borrowFraction ?? draft.settings.switching.borrowFraction
    }

    public var workspaceAppGroups: [OnboardingWorkspaceAppGroup] {
      activeWorkspaces.map { workspace in
        OnboardingWorkspaceAppGroup(workspace: workspace, apps: apps(in: workspace.id))
      }
    }

    public var unassignedApps: [MacApp] {
      allKnownApps.filter { destination(for: $0.bundleIdentifier) == .unassigned }
    }

    public var sharedKnownApps: [MacApp] {
      allKnownApps.filter { destination(for: $0.bundleIdentifier) == .shared }
    }

    public var aiRecommendationChanges: [OnboardingRecommendationChange] {
      guard let aiRecommendation else { return [] }
      let appByID = Dictionary(uniqueKeysWithValues: allKnownApps.map { ($0.bundleIdentifier, $0) })
      return aiRecommendation.assignments.compactMap { assignment in
        guard
          let app = appByID[assignment.bundleIdentifier],
          let workspaceName = assignment.workspaceName
        else { return nil }
        return OnboardingRecommendationChange(app: app, destinationName: workspaceName)
      }
    }

    public var allKnownApps: [MacApp] {
      var result = [MacApp]()
      var seen = Set<String>()
      let configured = draft.profiles.flatMap(\.workspaces).flatMap(\.apps).map(\.app)
        + draft.sharedApps.map(\.app)
      for app in runningApps + chosenApps + configured
        where seen.insert(app.bundleIdentifier).inserted
        && !MacApp.isTatami(app.bundleIdentifier)
      {
        result.append(app)
      }
      return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public var appDestinations: [String: OnboardingAppDestination] {
      Dictionary(uniqueKeysWithValues: allKnownApps.map { ($0.bundleIdentifier, destination(for: $0.bundleIdentifier)) })
    }

    public var demoFocusSettings: AppSettings.Focus {
      demoFocusSettingsOverride ?? draft.settings.focus
    }

    public func canNavigate(to step: OnboardingStep) -> Bool {
      if isLiveSetup {
        return true
      }
      switch step {
      case .welcome,
           .workspaces:
        return true
      case .environment:
        return liveSetupRequested && !hasAccessibility
      case .switching,
           .tiling,
           .borrow,
           .floating,
           .focusAndCycling,
           .finish,
           .controlsAndAutomation:
        return false
      }
    }

    public func apps(in workspaceID: Workspace.ID) -> [MacApp] {
      let members = Set(activeProfile?.workspaces[id: workspaceID]?.apps.map(\.bundleIdentifier) ?? [])
      return allKnownApps.filter { members.contains($0.bundleIdentifier) }
    }

    public func destination(for bundleID: String) -> OnboardingAppDestination {
      if draft.sharedApps.contains(where: { $0.bundleIdentifier == bundleID }) {
        return .shared
      }
      for workspace in activeProfile?.workspaces ?? []
        where workspace.apps.contains(where: { $0.bundleIdentifier == bundleID })
      {
        return .workspace(workspace.id)
      }
      return .unassigned
    }

    public func workspaceName(_ id: Workspace.ID) -> String {
      draft.workspace(id: id)?.name ?? String(localized: "Workspace")
    }

    public func shortcut(for action: HotKeyAction) -> HotKey? {
      draft.hotKeyBindings.first { $0.action == action }?.hotKey
    }

    // MARK: Internal

    enum LocalAgentDiscovery: Equatable {
      case pending
      case searching
      case finished
    }

    /// AppFeature observes this revision to commit edits in the same reducer
    /// turn without comparing the draft on unrelated window-manager events.
    var liveDraftRevision: UInt64 = 0

    var confirmationDraft: AppConfig?
    var localAgentDiscovery = LocalAgentDiscovery.pending
    var localAgentSearchID = 0

    var appDecisionRequestID = 0
    var isShortcutRecording = false
    var isPracticeHUDCentered = false

    var shouldSuspendGlobalHotKeys: Bool {
      isShortcutRecording || isPracticeHUDCentered
    }

  }

  public enum Action: BindableAction {
    case alert(PresentationAction<Alert>)
    case confirmationSuppressionChanged(Bool)
    case accessibilityChanged
    case screenRecordingChanged
    case addProfileButtonTapped
    case addScratchpadButtonTapped
    case addWorkspaceButtonTapped
    case appDecisionToggled(String)
    case appDecisionsFailed(Int)
    case appDecisionsResponse(Int, [OnboardingAppDecision])
    case appDestinationChanged(String, OnboardingAppDestination, from: Workspace.ID? = nil)
    case appStarted(config: AppConfig, hasExistingConfig: Bool)
    case aiRecommendationApplyButtonTapped
    case aiRecommendationButtonTapped
    case aiRecommendationCancelButtonTapped
    case aiRecommendationDismissButtonTapped
    case aiRecommendationResponse(OnboardingRecommendationResponse)
    case localAIAgentRecommendationButtonTapped(OnboardingLocalAIAgent)
    case localAIAgentStatusesUpdated(Int, [OnboardingLocalAIAgentStatus])
    case localAIAgentInspected(Int, OnboardingLocalAIAgentStatus)
    case openWindowCountsUpdated([String: Int])
    case openWindowsUpdated(Int, [String: [OnboardingOpenWindowInfo]])
    case localAIAgentPathChanged(OnboardingLocalAIAgent, String)
    case localAIAgentModelChanged(OnboardingLocalAIAgent, String?)
    case localAIAgentEffortChanged(OnboardingLocalAIAgent, String?)
    case chooseLocalAIAgentBinaryButtonTapped(OnboardingLocalAIAgent)
    case chosenLocalAIAgentBinaryResponse(OnboardingLocalAIAgent, String?)
    case resetLocalAIAgentPathButtonTapped(OnboardingLocalAIAgent)
    case guidedPracticeStarted
    case guidedPracticeNext
    case guidedPracticePrevious
    case guidedPracticeSkipped
    case editWorkspacesFromPracticeTapped
    case resumeGuidedPracticeButtonTapped
    case applyButtonTapped
    case backButtonTapped
    case beginLiveSetupButtonTapped
    case binding(BindingAction<State>)
    case chooseAppButtonTapped(workspaceID: Workspace.ID?)
    case chooseRecommendationAppButtonTapped
    case chosenAppResponse(MacApp?, workspaceID: Workspace.ID?)
    case chosenRecommendationAppResponse(MacApp?)
    case clearRecommendationAppsButtonTapped
    case configurationApplied
    case liveConfigurationCommitted
    case liveLayoutSampleRequested(OnboardingLiveLayoutRequest)
    case liveLayoutSampleResolved(OnboardingLiveLayoutSample)
    case liveSplitTapped(Workspace.ID)
    case liveLayoutLessonEnded
    case liveNextWindowTapped(Workspace.ID)
    case liveWorkspaceSelected(Workspace.ID, setFocus: Bool = true)
    case liveTrialWorkspacePlaced(Workspace.ID, DisplayName)
    case liveBorrowTapped(workspaceID: Workspace.ID, hostID: Workspace.ID)
    case liveReturnTapped(hostID: Workspace.ID)
    case liveTrialOpened(OnboardingLiveExercise)
    case liveTrialClosed
    case liveTrialArmed
    case liveTrialObservationStarted(UUID, read: @MainActor @Sendable () async -> Bool)
    case liveTrialRetryButtonTapped(UUID)
    case liveTrialBorrowSelectionChanged(UUID, Workspace.ID?)
    case liveTrialCommandCopyButtonTapped(UUID)
    case liveTrialReadRequested(UUID)
    case liveTrialRead(UUID, OnboardingExerciseSnapshot)
    case liveTrialPrimaryTapped
    case liveTrialLayoutExampleTapped
    case liveTrialBorrowTapped(Workspace.ID, BorrowEdge)
    case liveTrialProfileSelected(Profile.ID)
    case liveTrialHookFinished(UUID, Bool)
    case liveTrialWindowRuleApplied
    case liveTrialStackGroupApplied
    case liveTrialStackGroupReverted(Workspace.ID, StackGroup.ID)
    case liveTrialChainCreated(Workspace.ID, Workspace.ID)
    case liveTrialConfigurationRefreshed(AppConfig)
    case liveTrialKeepTemporarySettingToggled(Bool)
    case finishLiveSetupButtonTapped
    case configurationConflictDetected(AppConfig)
    case deleteProfileButtonTapped(Profile.ID)
    case deleteWorkspaceButtonTapped(Workspace.ID)
    case demoCommandTapped(OnboardingDemoCommand)
    case demoDividerResized([BSPSide], CGFloat)
    case demoGestureEnabledChanged(Bool)
    case demoGesturePerformed(TrackpadGesture)
    case demoFocusSettingsChanged(mouseFollowsFocus: Bool, focusFollowsMouse: Bool)
    case applyDemoFocusSettingsButtonTapped
    case demoLayoutModeChanged(LayoutMode)
    case demoPointerHovered(OnboardingDemoBlock, SlotID, OnboardingDemoPoint)
    case demoShortcutPerformed(HotKeyAction)
    case demoTileMoved(source: [BSPSide], target: [BSPSide], zone: DropZone)
    case demoTileTapped(OnboardingDemoBlock, SlotID)
    case demoBorrowButtonTapped
    case demoBorrowCancelButtonTapped
    case demoBorrowChordKey(BorrowChordKey)
    case demoBorrowDirectionTapped(BorrowEdge)
    case demoBorrowWorkspaceTapped(Workspace.ID)
    case demoWorkspaceSelectionChanged(Workspace.ID)
    case demoWorkspaceTapped(Workspace.ID)
    case displayTopologyChanged
    case externalAIPromptCopyButtonTapped
    case externalAIResponsePasteButtonTapped
    case grantAccessibilityButtonTapped
    case grantScreenRecordingButtonTapped
    case nextButtonTapped
    case preparationResponse(OnboardingPreparation)
    case profileNameChanged(Profile.ID, String)
    case reloadConfigurationButtonTapped
    case relaunchButtonTapped
    case resetButtonTapped
    case shortcutChanged(HotKeyAction, HotKey?)
    case shortcutRecordingChanged(Bool)
    case practice(OnboardingPracticeSession.Action)
    case practiceHUDCenteredChanged(Bool)
    case skipSetupButtonTapped
    case startRequested(config: AppConfig)
    case stepSelected(OnboardingStep)
    case viewAppeared
    case viewDisappeared
    case workflowActivityToggled(OnboardingWorkflowActivity)
    case workflowHabitToggled(OnboardingWorkflowHabit)
    case workflowRoleTapped(OnboardingWorkflowRole)
    case recommendationAppToggled(String)
    case workspaceDisplayChanged(Workspace.ID, DisplayName?)
    case workspaceKeyChanged(Workspace.ID, String)
    case workspaceNameChanged(Workspace.ID, String)
    case delegate(Delegate)

    // MARK: Public

    public enum Alert: Equatable {
      case confirmReset
      case confirmReload
      case confirmApply
      case confirmRecommendation
      case confirmDeleteWorkspace(Workspace.ID)
      case confirmDeleteProfile(Profile.ID)

      var confirmationKind: ConfirmationKind {
        switch self {
        case .confirmReset: .resetSetup
        case .confirmReload: .reloadSetup
        case .confirmApply: .applySetup
        case .confirmRecommendation: .applySetupRecommendation
        case .confirmDeleteWorkspace: .deleteSetupWorkspace
        case .confirmDeleteProfile: .deleteSetupProfile
        }
      }
    }

    public enum Delegate {
      case applyRequested(baseline: AppConfig, draft: AppConfig)
      case gesturePreviewChanged(enabled: Bool, threshold: Double)
      case gesturePreviewEnded
      case launchGuideSkipped
      case borrowChordPreviewChanged(Bool)
      case shortcutPreviewChanged(AppConfig)
      case shortcutPreviewEnded
      case shortcutRecordingChanged(Bool)
    }
  }

  public var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
      switch action {
      case .confirmationSuppressionChanged(let suppressed):
        state.suppressConfirmation = suppressed
        return .none

      case .alert(.dismiss):
        state.suppressConfirmation = false
        state.confirmationDraft = nil
        return .none

      case .appStarted(let config, let hasExistingConfig):
        return prepare(
          config: config,
          mode: hasExistingConfig ? .review : .fresh,
          autoPresent: true,
          gate: .appLaunch(hasExistingConfig: hasExistingConfig),
        )

      case .startRequested(let config):
        return prepare(config: config, mode: .review, autoPresent: true, gate: .always)

      case .preparationResponse(let preparation):
        state.liveTrial = nil
        state.demoFocusSettingsOverride = nil
        let matchingProgress = preparation.progress.flatMap {
          $0.baseline.restored.hasSamePersistedContent(as: preparation.config) ? $0 : nil
        }
        state.baseline = matchingProgress?.baseline.restored ?? preparation.config
        state.draft = matchingProgress?.draft.restored
          ?? makeDraft(from: preparation.config, displays: preparation.displays)
        if isFreshSetup(preparation.config) {
          seedRecommendedShortcuts(in: &state.draft.settings.shortcuts)
          seedRecommendedGestures(in: &state.draft.settings.gestures)
        }
        state.externalAIPromptCopied = false
        state.hasAccessibility = preparation.hasAccessibility
        state.hasScreenRecording = preparation.hasScreenRecording
        state.liveSetupRequested = matchingProgress?.liveSetupRequested ?? false
        state.practice = OnboardingPracticeSession()
        state.didRequestAccessibility = false
        state.step = matchingProgress?.step ?? .welcome
        if state.liveSetupRequested && state.step == .environment && state.hasAccessibility {
          state.step = state.normalWorkspaces.contains { !$0.apps.isEmpty } ? .switching : .workspaces
        } else if !state.canNavigate(to: state.step) {
          state.step = state.liveSetupRequested && !state.hasAccessibility ? .environment : .workspaces
        }
        state.demoActiveWorkspaceID = matchingProgress?.demoActiveWorkspaceID
          ?? state.normalWorkspaces.first?.id
        state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
        state.demoBorrowed = matchingProgress?.demoBorrowed ?? false
        state.demoFullscreenZoomed = matchingProgress?.restoredDemoFullscreenZoomed ?? [:]
        state.demoLayoutMode = matchingProgress?.demoLayoutMode ?? .tiled
        state.demoLayoutTree = restoredDemoLayoutTree(
          matchingProgress?.demoLayoutTree,
          workspaceID: state.demoActiveWorkspaceID,
          config: state.draft,
          includesAllAssignments: state.step == .floating || state.step == .focusAndCycling,
        )
        state.demoSelectedSlot = state.demoLayoutTree?.windows.first
        syncDemoBorrowLayout(state: &state)
        state.demoFocusedBlock = state.demoBorrowed ? .borrowed : .host
        state.demoPointerBlock = state.demoFocusedBlock
        state.displays = preparation.displays
        state.contextStyle = matchingProgress?.contextStyle ?? .focused
        state.mode = preparation.mode
        state.practices = matchingProgress?.practices ?? []
        state.prefersScratchpads = matchingProgress?.prefersScratchpads ?? true
        state.recurringWork = matchingProgress?.recurringWork ?? ""
        state.roleDescription = matchingProgress?.roleDescription ?? ""
        state.selectedWorkflowRoles = matchingProgress?.selectedWorkflowRoles ?? []
        state.selectedWorkflowActivities = matchingProgress?.selectedWorkflowActivities ?? []
        state.selectedWorkflowHabits = matchingProgress?.selectedWorkflowHabits ?? []
        state.selectedRecommendationAppIDs = matchingProgress?.selectedRecommendationAppIDs ?? []
        state.customLocalAIAgentPaths = (matchingProgress?.customLocalAIAgentPaths ?? [:]).compactMapValues {
          let path = $0.trimmingCharacters(in: .whitespacesAndNewlines)
          return path.isEmpty ? nil : path
        }
        state.customLocalAIAgentModels = matchingProgress?.customLocalAIAgentModels ?? [:]
        state.customLocalAIAgentEfforts = matchingProgress?.customLocalAIAgentEfforts ?? [:]
        state.completedLiveExercises = matchingProgress?.completedLiveExercises ?? []
        state.pausedGuidedPracticeExerciseIndex = matchingProgress?.restoredPausedPracticeIndex
        state.temporaryTrialRestore = nil
        if
          state.isLiveSetup,
          state.step == .switching,
          let savedIndex = matchingProgress?.restoredGuidedPracticeIndex
        {
          state.guidedPracticeExerciseIndex = savedIndex
        } else {
          state.guidedPracticeExerciseIndex = nil
        }
        state.runningApps = preparation.apps
        state.chosenApps = []
        state.aiRecommendation = nil
        state.aiRecommendationAvailability = onboardingRecommendations.availability()
        state.aiRecommendationError = nil
        state.isGeneratingRecommendation = false
        state.activeLocalAIAgent = nil
        state.suggestedAppDecisions = []
        state.selectedAppDecisionIDs = []
        state.isSuggestingAppDecisions = false
        state.configurationConflict = false
        state.conflictingConfig = nil
        state.isApplying = false
        state.isPresented = preparation.requestsPresentation
        let discovery: Effect<Action>
        if preparation.requestsPresentation {
          state.presentationRequest += 1
          discovery = discoverTools(state: &state, refreshPaths: true)
        } else {
          discovery = stopDiscovery(state: &state)
        }
        if
          preparation.requestsPresentation,
          state.isLiveSetup,
          state.step == .switching,
          let savedIndex = state.guidedPracticeExerciseIndex,
          OnboardingLiveExercise.guidedSequence.indices.contains(savedIndex)
        {
          return .merge(
            discovery,
            persist(state),
            .send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[savedIndex])),
          )
        }
        return .merge(discovery, persist(state))

      case .viewAppeared:
        state.isPresented = true
        state.hasAccessibility = accessibility.isTrusted()
        state.hasScreenRecording = screenRecording.isGranted()
        state.runningApps = runningApps.current()
        state.displays = displayClient.all()
        state.aiRecommendationAvailability = onboardingRecommendations.availability()
        var effects: [Effect<Action>] = [
          persist(state),
          state.localAgentDiscovery == .pending ? discoverTools(state: &state, refreshPaths: true) : .none,
          .send(.delegate(.gesturePreviewChanged(
            enabled: state.draft.settings.gestures.enabled,
            threshold: state.draft.settings.gestures.threshold,
          ))),
          .send(.delegate(.shortcutPreviewChanged(state.draft))),
          .send(.delegate(.borrowChordPreviewChanged(
            state.demoBorrowPendingWorkspaceID != nil
          ))),
          .run { [accessibility] send in
            for await _ in accessibility.changes() {
              await send(.accessibilityChanged)
            }
          }
          .cancellable(id: CancelID.permissionChanges, cancelInFlight: true),
          .run { [screenRecording] send in
            for await _ in screenRecording.changes() {
              await send(.screenRecordingChanged)
            }
          }
          .cancellable(id: CancelID.screenRecordingChanges, cancelInFlight: true),
        ]
        if
          state.isLiveSetup,
          state.step == .switching,
          state.liveTrial == nil,
          let savedIndex = state.guidedPracticeExerciseIndex,
          OnboardingLiveExercise.guidedSequence.indices.contains(savedIndex)
        {
          effects.append(.send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[savedIndex])))
        }
        return .merge(effects)

      case .viewDisappeared:
        restoreTemporaryTrialOverrides(state: &state)
        state.liveTrial = nil
        state.liveLayoutSample = nil
        state.practice = OnboardingPracticeSession()
        state.didRequestAccessibility = false
        state.isSuggestingAppDecisions = false
        state.isGeneratingRecommendation = false
        state.activeLocalAIAgent = nil
        state.isShortcutRecording = false
        state.isPracticeHUDCentered = false
        // Successful Apply already completed and cleared the saved draft.
        // Only a user closing an unfinished guide should save progress here.
        let saveProgress = state.isPresented ? persist(state) : .none
        state.isPresented = false
        return .merge(
          saveProgress,
          stopDiscovery(state: &state),
          .cancel(id: CancelID.aiRecommendation),
          .cancel(id: CancelID.appDecisionSuggestions),
          .cancel(id: CancelID.permissionChanges),
          .cancel(id: CancelID.screenRecordingChanges),
          .send(.delegate(.gesturePreviewEnded)),
          .send(.delegate(.shortcutPreviewEnded)),
          .send(.delegate(.shortcutRecordingChanged(false))),
          .send(.delegate(.borrowChordPreviewChanged(false))),
        )

      case .accessibilityChanged:
        state.hasAccessibility = accessibility.isTrusted()
        state.hasScreenRecording = screenRecording.isGranted()
        refreshRunningAppsIfAvailable(state: &state)
        if state.isLiveSetup, state.step == .environment {
          let destination: OnboardingStep = state.normalWorkspaces.contains { !$0.apps.isEmpty }
            ? .switching
            : .workspaces
          selectStep(destination, state: &state)
        } else if !state.canNavigate(to: state.step) {
          let fallback: OnboardingStep = state.liveSetupRequested && !state.hasAccessibility
            ? .environment
            : .workspaces
          selectStep(fallback, state: &state)
        }
        return persist(state)

      case .screenRecordingChanged:
        state.hasScreenRecording = screenRecording.isGranted()
        return persist(state)

      case .displayTopologyChanged:
        state.displays = displayClient.all()
        return .none

      case .grantAccessibilityButtonTapped:
        if state.liveSetupRequested, state.step == .environment, !state.hasAccessibility {
          state.didRequestAccessibility = true
        }
        let progress = makeProgress(state)
        return .run { [accessibility, onboardingProgress] _ in
          // System Settings can terminate and reopen Tatami itself after a
          // TCC change, bypassing our explicit relaunch button.
          await onboardingProgress.save(progress)
          await onboardingProgress.requestResumeAfterRelaunch()
          await accessibility.requestAccess()
          await accessibility.openSettings()
        }

      case .grantScreenRecordingButtonTapped:
        if state.liveTrial?.exercise == .alwaysOnTop {
          state.liveTrial?.permissionRequested = true
        }
        let progress = makeProgress(state)
        return .run { [onboardingProgress, screenRecording] _ in
          // Persist progress before prompting because macOS may own the
          // subsequent Quit & Reopen transaction and terminate this process.
          await onboardingProgress.save(progress)
          await onboardingProgress.requestResumeAfterRelaunch()
          await screenRecording.requestAccess()
          await screenRecording.openSettings()
        }

      case .relaunchButtonTapped:
        let progress = makeProgress(state)
        return .run { [accessibility, onboardingProgress] _ in
          await onboardingProgress.save(progress)
          await onboardingProgress.requestResumeAfterRelaunch()
          await accessibility.relaunch()
        }

      case .beginLiveSetupButtonTapped:
        guard state.isPresented else { return .none }
        refreshRunningAppsIfAvailable(state: &state)
        state.liveSetupRequested = true
        let hasWorkspaceWithApps = state.normalWorkspaces.contains { !$0.apps.isEmpty }
        let destination: OnboardingStep =
          if !state.hasAccessibility {
            .environment
          } else if hasWorkspaceWithApps {
            .switching
          } else {
            .workspaces
          }
        selectStep(destination, state: &state)
        return persistAndSyncBorrowChord(state)

      case .liveConfigurationCommitted:
        return persist(state)

      case .liveTrialOpened(let exercise):
        let allowedForStep = OnboardingLiveExercise.exercises(for: state.step).contains(exercise)
          || (
            state.step == .switching
              && state.guidedPracticeExerciseIndex != nil
              && OnboardingLiveExercise.guidedSequence.contains(exercise)
          )
        guard
          state.canApply,
          state.isPresented,
          state.isLiveSetup,
          allowedForStep
        else { return .none }
        refreshRunningAppsIfAvailable(state: &state)
        if state.temporaryTrialRestore?.exercise != exercise {
          restoreTemporaryTrialOverrides(state: &state)
        }
        state.practice = OnboardingPracticeSession()
        state.liveTrial = OnboardingLiveTrial(id: uuid(), exercise: exercise)
        prepareTemporaryTrialOverrides(for: exercise, state: &state)
        return persist(state)

      case .liveTrialClosed:
        restoreTemporaryTrialOverrides(state: &state)
        state.liveTrial = nil
        if state.guidedPracticeExerciseIndex != nil {
          state.guidedPracticeExerciseIndex = nil
          state.pausedGuidedPracticeExerciseIndex = nil
          state.step = .finish
        }
        return persist(state)

      case .liveTrialObservationStarted(let id, let read):
        guard state.liveTrial?.id == id, state.isPresented, state.isLiveSetup else { return .none }
        return .run { [clock] _ in
          while !Task.isCancelled, await read() {
            try await clock.sleep(for: .milliseconds(350))
          }
        }
        .cancellable(id: CancelID.trialObservation, cancelInFlight: true)

      case .liveTrialRetryButtonTapped(let id):
        guard
          state.canRunLiveCommands,
          let trial = state.liveTrial,
          trial.id == id,
          trial.completed,
          let before = trial.before,
          let after = trial.latest
        else { return .none }
        let restart = Effect<Action>.send(.liveTrialOpened(trial.exercise))
        switch trial.exercise {
        case .stackGroups:
          if let workspace = before.workspace, let group = trial.createdStackGroupID {
            return .concatenate(restart, .send(.liveTrialStackGroupReverted(workspace, group)))
          }

        case .borrow,
             .scratchpad:
          if let host = after.workspace {
            return .concatenate(restart, .send(.liveReturnTapped(hostID: host)))
          }

        case .returnBorrow:
          if let borrowed = before.borrowed, let host = after.workspace {
            return .concatenate(restart, .send(.liveBorrowTapped(workspaceID: borrowed, hostID: host)))
          }

        default: break
        }
        return restart

      case .liveTrialBorrowSelectionChanged(let id, let workspace):
        guard
          let trial = state.liveTrial,
          trial.id == id,
          trial.exercise == .borrow || trial.exercise == .scratchpad,
          let before = trial.before,
          let workspace,
          state.trialBorrowTargets(in: before, for: trial.exercise).contains(where: { $0.id == workspace })
        else { return .none }
        state.liveTrial?.selectedBorrowWorkspace = workspace
        return .none

      case .liveTrialCommandCopyButtonTapped(let id):
        guard
          state.isPresented,
          let trial = state.liveTrial,
          trial.id == id,
          trial.exercise == .commandLine,
          let target = state.trialCommandTarget
        else { return .none }
        state.liveTrial?.copiedCommand = clipboard.writeString(cliInstaller.workspaceActivationCommand(target.id))
        return .none

      case .liveTrialArmed:
        guard state.canStartLiveTrial, state.liveTrial?.before == nil, let latest = state.liveTrial?.latest else { return .none }
        let expectedLayout = state.liveLayoutLesson?.after
        state.liveTrial?.expectedLayout = expectedLayout
        state.liveTrial?.before = latest
        return .none

      case .liveTrialRead(let id, let snapshot):
        guard state.liveTrial?.id == id, state.liveTrial?.completed != true else { return .none }
        if
          let trial = state.liveTrial,
          let before = trial.before,
          let expected = trial.expectedLayout,
          snapshot.workspace != before.workspace || snapshot.zoomed != before.zoomed
          || (snapshot.layout != before.layout && (snapshot.layout != expected || !trial.observedInput))
        {
          // Another edit invalidated the armed baseline. Keep the intended
          // command armed while its tree is ready but native frames catch up.
          state.liveTrial?.before = nil
          state.liveTrial?.expectedLayout = nil
          state.liveTrial?.observedInput = false
          state.liveTrial?.didAutoPrepareLayout = false
        }
        state.liveTrial?.latest = snapshot
        if let trial = state.liveTrial, trial.completed {
          state.completedLiveExercises.insert(trial.exercise)
          return persist(state)
        }
        return .none

      case .liveTrialHookFinished(let id, let succeeded):
        guard state.liveTrial?.id == id else { return .none }
        state.liveTrial?.hookSucceeded = succeeded
        state.liveTrial?.hookFailed = !succeeded
        return .none

      case .liveTrialConfigurationRefreshed(let config):
        guard
          state.draft.hasSamePersistedContent(as: state.baseline),
          config.hasSamePersistedContent(as: state.baseline)
        else { return .none }
        state.draft = config
        state.baseline = config
        return persist(state)

      case .liveTrialKeepTemporarySettingToggled(let keep):
        guard let exercise = state.liveTrial?.exercise else { return .none }
        switch exercise {
        case .gesture:
          if keep {
            state.draft.settings.gestures.enabled = true
            if OnboardingLiveExercise.trialGesture(in: state.draft.settings.gestures) == nil {
              state.draft.settings.gestures.fourFinger.left = AppSettings.Gestures.recommended.fourFinger.left
            }
            state.temporaryTrialRestore?.gestures = nil
          } else {
            var restored = state.draft.settings.gestures
            restored.enabled = false
            var restore = state.temporaryTrialRestore ?? OnboardingTrialTemporaryRestore(exercise: .gesture)
            restore.gestures = restored
            state.temporaryTrialRestore = restore
          }

        case .mouseFollowsFocus:
          if keep {
            state.draft.settings.focus.mouseFollowsFocus = true
            state.temporaryTrialRestore?.mouseFollowsFocus = nil
          } else {
            var restore = state.temporaryTrialRestore ?? OnboardingTrialTemporaryRestore(exercise: .mouseFollowsFocus)
            restore.mouseFollowsFocus = false
            state.temporaryTrialRestore = restore
          }

        case .focusFollowsMouse:
          if keep {
            state.draft.settings.focus.focusFollowsMouse = true
            state.temporaryTrialRestore?.focusFollowsMouse = nil
          } else {
            var restore = state.temporaryTrialRestore ?? OnboardingTrialTemporaryRestore(exercise: .focusFollowsMouse)
            restore.focusFollowsMouse = false
            state.temporaryTrialRestore = restore
          }

        default:
          break
        }
        if state.temporaryTrialRestore?.hasPendingChanges == false {
          state.temporaryTrialRestore = nil
        }
        return persist(state)

      case .liveTrialChainCreated(let source, let companion):
        guard
          state.liveTrial?.exercise == .workspaceChain,
          state.canRunLiveCommands,
          state.displays.count >= 2,
          let profile = state.activeProfile
        else { return .none }
        let members = [source, companion]
        let connectedPins = members.compactMap { id in
          profile.workspaces[id: id]?.displayHint.flatMap { hint in
            state.displays.first { $0.matches(hint) }.map { (id, $0) }
          }
        }
        // Keep distinct connected pins. When the pins collide or a monitor is
        // absent, allow the chain to use another display without rewriting the
        // ordinary workspace placement.
        let dynamic = Set(connectedPins.map(\.1)).count == members.count
          ? []
          : members.filter { profile.workspaces[id: $0]?.displayHint != nil }
        var edited = profile
        let chain = WorkspaceChain(id: uuid(), workspaceIDs: members, dynamicWorkspaceIDs: dynamic)
        edited.workspaceChains.append(chain)
        guard edited.validateWorkspaceChains().validChains.contains(where: { $0.id == chain.id }) else { return .none }
        state.draft.mutateProfile(profile.id) { $0.workspaceChains = edited.workspaceChains }
        return persist(state)

      case .liveTrialWorkspacePlaced(let id, let display):
        guard
          state.canRunLiveCommands,
          let trial = state.liveTrial,
          trial.exercise == .focusDisplay,
          trial.before == nil,
          let sample = trial.latest,
          state.displays.contains(where: { $0.matches(display) }),
          !sample.activeWorkspaces.keys.contains(where: { $0.matches(display) }),
          !sample.activeWorkspaces.values.contains(id),
          let workspace = state.normalWorkspaces.first(where: { $0.id == id && !$0.apps.isEmpty })
        else { return .none }
        if workspace.displayHint.map(display.matches) == true {
          return .send(.liveWorkspaceSelected(id, setFocus: false))
        }
        state.draft.mutateWorkspace(id) { $0.displayHint = display }
        return persist(state)

      case .liveTrialWindowRuleApplied:
        guard
          state.canRunLiveCommands,
          let trial = state.liveTrial,
          trial.exercise == .alwaysOnTop || trial.exercise == .keepPosition,
          trial.exercise != .alwaysOnTop || state.hasScreenRecording,
          let before = trial.before,
          let workspaceID = before.workspace,
          let bundle = before.focused?.bundleId
        else { return .none }
        var originalLayout: LayoutMode?
        state.draft.mutateWorkspace(workspaceID) { workspace in
          guard let index = workspace.apps.firstIndex(where: { $0.bundleIdentifier == bundle }) else { return }
          originalLayout = workspace.apps[index].layout
          workspace.apps[index].layout = trial.exercise == .alwaysOnTop ? .floating : .unmanaged
        }
        if let originalLayout, state.guidedPracticeExerciseIndex != nil {
          var restore = state.temporaryTrialRestore ?? OnboardingTrialTemporaryRestore(exercise: trial.exercise)
          if restore.temporaryWindowLayoutRule == nil {
            restore.temporaryWindowLayoutRule = .init(
              workspaceID: workspaceID,
              bundleID: bundle,
              originalLayout: originalLayout,
            )
          }
          state.temporaryTrialRestore = restore
        }
        return persist(state)

      case .liveTrialStackGroupApplied:
        guard
          state.canRunLiveCommands,
          let trial = state.liveTrial,
          trial.exercise == .stackGroups,
          let before = trial.before,
          let workspaceID = before.workspace,
          let layout = before.layout,
          let workspace = state.draft.workspace(id: workspaceID)
        else { return .none }
        let tiledBundleIDs = Set(workspace.apps.filter { $0.layout == .tiled }.map(\.bundleIdentifier))
        let pair = OnboardingLiveTrial.distinctLeafWindowPair(in: layout, preferredBundles: tiledBundleIDs)
        var targetBundles = [String]()
        for key in pair where !targetBundles.contains(key.bundleId) {
          targetBundles.append(key.bundleId)
        }
        if targetBundles.isEmpty {
          for key in layout.windows where tiledBundleIDs.contains(key.bundleId) {
            if !targetBundles.contains(key.bundleId) {
              targetBundles.append(key.bundleId)
            }
            if targetBundles.count == 2 {
              break
            }
          }
        }
        guard !targetBundles.isEmpty else { return .none }
        let targetSet = Set(targetBundles)
        let groupName = targetBundles
          .compactMap { id in workspace.apps.first { $0.bundleIdentifier == id }?.name }
          .formatted(.list(type: .and))
        let groupID = uuid()
        let newGroup = StackGroup(
          id: groupID,
          name: groupName.isEmpty ? String(localized: "Stack Groups") : groupName,
          bundleIdentifiers: targetBundles,
        )
        let sourceGroups = Dictionary(uniqueKeysWithValues: workspace.stackGroups.flatMap { existing in
          existing.bundleIdentifiers.filter(targetSet.contains).map { ($0, existing.id) }
        })
        var saved = false
        state.draft.mutateWorkspace(workspaceID) { edited in
          edited.stackAllAssignedApps = false
          let affected = edited.stackGroups.save(
            newGroup,
            movingFrom: sourceGroups,
            availableBundleIds: tiledBundleIDs,
          )
          saved = !affected.isEmpty
        }
        guard saved else { return .none }
        state.liveTrial?.observedInput = true
        state.liveTrial?.createdStackGroupID = groupID
        if state.guidedPracticeExerciseIndex != nil {
          var restore = state.temporaryTrialRestore ?? OnboardingTrialTemporaryRestore(exercise: .stackGroups)
          restore.temporaryStackGroup = .init(workspaceID: workspaceID, groupID: groupID)
          state.temporaryTrialRestore = restore
        }
        return persist(state)

      case .liveTrialStackGroupReverted(let workspaceID, let groupID):
        guard state.isPresented, state.isLiveSetup, !state.configurationConflict else { return .none }
        state.draft.mutateWorkspace(workspaceID) { edited in
          _ = edited.stackGroups.remove(id: groupID)
        }
        if state.temporaryTrialRestore?.temporaryStackGroup?.groupID == groupID {
          state.temporaryTrialRestore?.temporaryStackGroup = nil
          if state.temporaryTrialRestore?.hasPendingChanges == false {
            state.temporaryTrialRestore = nil
          }
        }
        return persist(state)

      case .liveTrialReadRequested,
           .liveTrialPrimaryTapped,
           .liveTrialLayoutExampleTapped,
           .liveTrialBorrowTapped,
           .liveTrialProfileSelected:
        return .none

      case .practice(let action):
        guard state.isPresented, state.isLiveSetup, state.step == .switching, state.liveTrial == nil else { return .none }
        if case .snapshotChanged = action, !state.practice.isTrying {
          return .none
        }
        var session = state.practice
        let effect = session.handle(action, onboarding: state)
        state.practice = session
        return effect

      case .liveLayoutLessonEnded:
        state.liveLayoutSample = nil
        return .none

      case .liveLayoutSampleResolved(let sample):
        guard state.canRunLiveCommands, state.step == .switching else { return .none }
        state.liveLayoutSample = sample
        return .none

      case .liveWorkspaceSelected,
           .liveLayoutSampleRequested,
           .liveSplitTapped,
           .liveNextWindowTapped,
           .liveBorrowTapped,
           .liveReturnTapped:
        // Live commands are authorized and routed by AppFeature against
        // the live configuration and the activation engine's current state.
        return .none

      case .skipSetupButtonTapped:
        guard state.isPresented, state.step == .welcome else { return .none }
        return completeSetup(state: &state)

      case .finishLiveSetupButtonTapped:
        guard state.isPresented, state.isLiveSetup, state.canApply else { return .none }
        return completeSetup(state: &state)

      case .binding(let bindingAction):
        state.externalAIPromptCopied = false
        if state.temporaryTrialRestore != nil {
          if bindingAction.keyPath == \State.draft.settings.focus.mouseFollowsFocus {
            state.temporaryTrialRestore?.mouseFollowsFocus = nil
          } else if bindingAction.keyPath == \State.draft.settings.focus.focusFollowsMouse {
            state.temporaryTrialRestore?.focusFollowsMouse = nil
          } else if
            bindingAction.keyPath == \State.draft.settings.hud.enabled
            || bindingAction.keyPath == \State.draft.settings.hud.workspaceSwitch
          {
            state.temporaryTrialRestore?.hud = nil
          } else if
            bindingAction.keyPath == \State.draft.settings.gestures
            || bindingAction.keyPath == \State.draft.settings.gestures.enabled
          {
            state.temporaryTrialRestore?.gestures = nil
          }
          if state.temporaryTrialRestore?.hasPendingChanges == false {
            state.temporaryTrialRestore = nil
          }
        }
        return persist(state)

      case .editWorkspacesFromPracticeTapped:
        guard state.canNavigate(to: .workspaces) else { return .none }
        if let currentIndex = state.guidedPracticeExerciseIndex {
          state.pausedGuidedPracticeExerciseIndex = currentIndex
        }
        restoreTemporaryTrialOverrides(state: &state)
        state.guidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        selectStep(.workspaces, state: &state)
        return persistAndSyncBorrowChord(state)

      case .resumeGuidedPracticeButtonTapped:
        guard
          state.isLiveSetup,
          state.canNavigate(to: .switching),
          let pausedIndex = state.pausedGuidedPracticeExerciseIndex,
          OnboardingLiveExercise.guidedSequence.indices.contains(pausedIndex)
        else { return .none }
        refreshRunningAppsIfAvailable(state: &state)
        selectStep(.switching, state: &state)
        state.guidedPracticeExerciseIndex = pausedIndex
        state.pausedGuidedPracticeExerciseIndex = nil
        return .merge(
          persistAndSyncBorrowChord(state),
          .send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[pausedIndex])),
        )

      case .stepSelected(let step):
        guard state.canNavigate(to: step) else { return .none }
        if step == .workspaces, let currentIndex = state.guidedPracticeExerciseIndex {
          state.pausedGuidedPracticeExerciseIndex = currentIndex
        } else if step == .finish {
          state.pausedGuidedPracticeExerciseIndex = nil
        }
        restoreTemporaryTrialOverrides(state: &state)
        if
          step == .switching,
          state.isLiveSetup,
          let pausedIndex = state.pausedGuidedPracticeExerciseIndex,
          OnboardingLiveExercise.guidedSequence.indices.contains(pausedIndex)
        {
          refreshRunningAppsIfAvailable(state: &state)
          selectStep(.switching, state: &state)
          state.guidedPracticeExerciseIndex = pausedIndex
          state.pausedGuidedPracticeExerciseIndex = nil
          return .merge(
            persistAndSyncBorrowChord(state),
            .send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[pausedIndex])),
          )
        }
        state.guidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        if step == .switching {
          refreshRunningAppsIfAvailable(state: &state)
        }
        selectStep(step, state: &state)
        return persistAndSyncBorrowChord(state)

      case .backButtonTapped:
        guard let previous = state.step.previous, state.canNavigate(to: previous) else { return .none }
        if previous == .workspaces, let currentIndex = state.guidedPracticeExerciseIndex {
          state.pausedGuidedPracticeExerciseIndex = currentIndex
        }
        restoreTemporaryTrialOverrides(state: &state)
        state.guidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        selectStep(previous, state: &state)
        return persistAndSyncBorrowChord(state)

      case .nextButtonTapped:
        guard let next = state.step.next, state.canNavigate(to: next) else { return .none }
        restoreTemporaryTrialOverrides(state: &state)
        if
          next == .switching,
          state.isLiveSetup,
          let pausedIndex = state.pausedGuidedPracticeExerciseIndex,
          OnboardingLiveExercise.guidedSequence.indices.contains(pausedIndex)
        {
          refreshRunningAppsIfAvailable(state: &state)
          selectStep(.switching, state: &state)
          state.guidedPracticeExerciseIndex = pausedIndex
          state.pausedGuidedPracticeExerciseIndex = nil
          return .merge(
            persistAndSyncBorrowChord(state),
            .send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[pausedIndex])),
          )
        }
        state.guidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        if next == .switching {
          refreshRunningAppsIfAvailable(state: &state)
        }
        selectStep(next, state: &state)
        return persistAndSyncBorrowChord(state)

      case .addWorkspaceButtonTapped:
        guard let profileID = state.activeProfileID else { return .none }
        let existingKeys = Set(state.normalWorkspaces.compactMap(\.keyEquivalent))
        let key = Self.starterKeys.first { !existingKeys.contains($0) }
        let workspace = Workspace(
          id: uuid(),
          name: "Workspace \(state.normalWorkspaces.count + 1)",
          displayHint: state.displays.first,
          symbolIconName: "square.stack.3d.up",
          keyEquivalent: key,
        )
        state.draft.mutateProfile(profileID) { $0.workspaces.append(workspace) }
        if state.demoActiveWorkspaceID == nil {
          state.demoActiveWorkspaceID = workspace.id
        }
        if state.demoBorrowWorkspaceID == nil {
          state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
        }
        state.aiRecommendation = nil
        return persistAndRefreshShortcuts(state)

      case .deleteWorkspaceButtonTapped(let id):
        return requestConfirmation(
          .confirmDeleteWorkspace(id),
          title: "Delete this workspace?",
          message: state.isLiveSetup
            ? "Remove this workspace and its app assignments from your saved setup."
            :
            "Delete this workspace and its assignments from the saved Guided Setup draft. Your live configuration is unchanged.",
          state: &state,
        )

      case .alert(.presented(.confirmDeleteWorkspace(let id))):
        guard acceptConfirmation(.deleteSetupWorkspace, state: &state, applying: false) else { return .none }
        guard
          let workspace = state.activeProfile?.workspaces[id: id],
          workspace.kind == .scratchpad || state.normalWorkspaces.count > 1
        else {
          return .none
        }
        state.draft.removeWorkspace(id)
        if state.demoActiveWorkspaceID == id {
          state.demoActiveWorkspaceID = state.normalWorkspaces.first?.id
          syncDemoLayout(state: &state)
        }
        if state.demoBorrowWorkspaceID == id {
          state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
        }
        state.aiRecommendation = nil
        return persistAndRefreshShortcuts(state)

      case .workspaceNameChanged(let id, let name):
        state.draft.mutateWorkspace(id) { $0.name = name }
        state.aiRecommendation = nil
        return persist(state)

      case .workspaceKeyChanged(let id, let key):
        let normalized = key.lowercased().first.map(String.init)
        state.draft.mutateWorkspace(id) { $0.keyEquivalent = normalized }
        return persistAndRefreshShortcuts(state)

      case .workspaceDisplayChanged(let id, let display):
        state.draft.mutateWorkspace(id) { $0.displayHint = display }
        return persist(state)

      case .appDestinationChanged(let bundleID, let destination, let source):
        guard assignApp(bundleID, to: destination, from: source, state: &state) else { return .none }
        syncDemoLayout(state: &state)
        state.aiRecommendation = nil
        return persist(state)

      case .chooseAppButtonTapped(let workspaceID):
        return .run { [appChooser] send in
          await send(.chosenAppResponse(await appChooser.choose(), workspaceID: workspaceID))
        }

      case .chooseRecommendationAppButtonTapped:
        return .run { [appChooser] send in
          await send(.chosenRecommendationAppResponse(await appChooser.choose()))
        }

      case .chosenAppResponse(let app, let workspaceID):
        guard state.isPresented, let app, !MacApp.isTatami(app.bundleIdentifier) else { return .none }
        state.chosenApps.removeAll { $0.bundleIdentifier == app.bundleIdentifier }
        state.chosenApps.append(app)
        if
          let workspaceID,
          state.activeWorkspaces.contains(where: { $0.id == workspaceID }),
          assignApp(app.bundleIdentifier, to: .workspace(workspaceID), state: &state)
        {
          state.aiRecommendation = nil
        }
        syncDemoLayout(state: &state)
        return persist(state)

      case .chosenRecommendationAppResponse(let app):
        guard state.isPresented, let app, !MacApp.isTatami(app.bundleIdentifier) else { return .none }
        state.chosenApps.removeAll { $0.bundleIdentifier == app.bundleIdentifier }
        state.chosenApps.append(app)
        state.selectedRecommendationAppIDs.insert(app.bundleIdentifier)
        state.externalAIPromptCopied = false
        state.aiRecommendationError = nil
        return .merge(
          persist(state),
          scheduleAppDecisionSuggestions(state: &state),
        )

      case .recommendationAppToggled(let bundleID):
        state.externalAIPromptCopied = false
        state.aiRecommendationError = nil
        if state.selectedRecommendationAppIDs.contains(bundleID) {
          state.selectedRecommendationAppIDs.remove(bundleID)
        } else {
          state.selectedRecommendationAppIDs.insert(bundleID)
        }
        pruneStaleAppDecisions(state: &state)
        return .merge(
          persist(state),
          scheduleAppDecisionSuggestions(state: &state),
        )

      case .clearRecommendationAppsButtonTapped:
        state.externalAIPromptCopied = false
        state.selectedRecommendationAppIDs.removeAll()
        state.suggestedAppDecisions = []
        state.selectedAppDecisionIDs = []
        state.isSuggestingAppDecisions = false
        return .merge(
          persist(state),
          .cancel(id: CancelID.appDecisionSuggestions),
        )

      case .workflowRoleTapped(let role):
        state.externalAIPromptCopied = false
        state.aiRecommendationError = nil
        let didSelect: Bool
        if state.selectedWorkflowRoles.contains(role) {
          state.selectedWorkflowRoles.remove(role)
          didSelect = false
        } else {
          state.selectedWorkflowRoles.insert(role)
          didSelect = true
        }
        if state.selectedWorkflowRoles.isEmpty, state.selectedRecommendationAppIDs.isEmpty {
          state.suggestedAppDecisions = []
          state.selectedAppDecisionIDs = []
          state.isSuggestingAppDecisions = false
          return .merge(persist(state), .cancel(id: CancelID.appDecisionSuggestions))
        }
        return .merge(
          persist(state),
          didSelect ? scheduleAppDecisionSuggestions(state: &state) : .none,
        )

      case .workflowActivityToggled(let activity):
        state.externalAIPromptCopied = false
        state.aiRecommendationError = nil
        if state.selectedWorkflowActivities.contains(activity) {
          state.selectedWorkflowActivities.remove(activity)
        } else {
          state.selectedWorkflowActivities.insert(activity)
        }
        return .merge(
          persist(state),
          scheduleAppDecisionSuggestions(state: &state),
        )

      case .workflowHabitToggled(let habit):
        state.externalAIPromptCopied = false
        state.aiRecommendationError = nil
        let didSelect: Bool
        if state.selectedWorkflowHabits.contains(habit) {
          state.selectedWorkflowHabits.remove(habit)
          didSelect = false
        } else {
          state.selectedWorkflowHabits.insert(habit)
          if habit.requiresScratchpads {
            state.prefersScratchpads = true
          }
          didSelect = true
        }
        return .merge(
          persist(state),
          didSelect ? scheduleAppDecisionSuggestions(state: &state) : .none,
        )

      case .appDecisionToggled(let id):
        state.externalAIPromptCopied = false
        state.aiRecommendationError = nil
        let didSelect: Bool
        if state.selectedAppDecisionIDs.contains(id) {
          state.selectedAppDecisionIDs.remove(id)
          didSelect = false
        } else {
          state.selectedAppDecisionIDs.insert(id)
          if state.suggestedAppDecisions.first(where: { $0.id == id })?.kind == .makeScratchpad {
            state.prefersScratchpads = true
          }
          didSelect = true
        }
        return didSelect ? scheduleAppDecisionSuggestions(state: &state) : .none

      case .appDecisionsResponse(let requestID, let decisions):
        guard state.appDecisionRequestID == requestID else { return .none }
        state.isSuggestingAppDecisions = false
        var seenIDs = Set(state.suggestedAppDecisions.map(\.id))
        for decision in decisions where state.suggestedAppDecisions.count < 6 && seenIDs.insert(decision.id).inserted {
          state.suggestedAppDecisions.append(decision)
        }
        return .none

      case .appDecisionsFailed(let requestID):
        guard state.appDecisionRequestID == requestID else { return .none }
        state.isSuggestingAppDecisions = false
        return .none

      case .externalAIPromptCopyButtonTapped:
        guard state.canRequestAIRecommendation else {
          state.aiRecommendationError = String(localized: "Select a role or at least one activity first.")
          return .none
        }
        let prompt = onboardingRecommendations.makeExternalPrompt(
          state.recommendationAppsForPrompt,
          recommendationContext(from: state),
        )
        guard clipboard.writeString(prompt) else {
          state.externalAIPromptCopied = false
          state.aiRecommendationError = String(localized: "Tatami could not write the prompt to the clipboard.")
          return .none
        }
        state.externalAIPromptCopied = true
        state.aiRecommendationError = nil
        return .none

      case .externalAIResponsePasteButtonTapped:
        guard let response = clipboard.readString(), !response.isEmpty else {
          state.aiRecommendationError = String(localized: "Copy the AI's JSON result, then try Paste Result again.")
          return .none
        }
        do {
          state.aiRecommendation = try onboardingRecommendations.parseExternalResponse(
            response,
            state.recommendationAppsForPrompt,
          )
          state.aiRecommendationError = nil
        } catch {
          state.aiRecommendation = nil
          state
            .aiRecommendationError =
            String(
              localized: "That result did not match Tatami's workspace format. Ask the AI to answer with only the requested JSON, then copy it again."
            )
        }
        return .none

      case .localAIAgentStatusesUpdated(let requestID, let statuses):
        guard state.localAgentSearchID == requestID, state.isFindingLocalAgents else { return .none }
        state.localAgentDiscovery = .finished
        state.localAIAgentStatuses = statuses
        return .none

      case .localAIAgentInspected(let requestID, let status):
        guard state.localAgentSearchID == requestID, state.hasCheckedLocalAgents else { return .none }
        guard let index = state.localAIAgentStatuses.firstIndex(where: {
          $0.agent == status.agent && $0.effectivePath == status.effectivePath
        }) else { return .none }
        state.localAIAgentStatuses[index] = status
        return .none

      case .openWindowCountsUpdated(let counts):
        state.openWindowCountsByBundleID = counts
        return .none

      case .openWindowsUpdated(let generation, let windows):
        guard generation == state.localAgentSearchID else { return .none }
        state.openWindowsByBundleID = windows
        state.openWindowCountsByBundleID = windows.mapValues(\.count)
        return .none

      case .localAIAgentPathChanged(let agent, let path):
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (state.customLocalAIAgentPaths[agent] ?? "") != trimmed else { return .none }
        if trimmed.isEmpty {
          state.customLocalAIAgentPaths.removeValue(forKey: agent)
        } else {
          state.customLocalAIAgentPaths[agent] = trimmed
        }
        return .merge(
          persist(state),
          discoverTools(state: &state),
        )

      case .localAIAgentModelChanged(let agent, let model):
        let trimmed = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
          state.customLocalAIAgentModels.removeValue(forKey: agent)
        } else {
          state.customLocalAIAgentModels[agent] = trimmed
        }
        return persist(state)

      case .localAIAgentEffortChanged(let agent, let effort):
        let trimmed = effort?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
          state.customLocalAIAgentEfforts.removeValue(forKey: agent)
        } else {
          state.customLocalAIAgentEfforts[agent] = trimmed
        }
        return persist(state)

      case .guidedPracticeStarted:
        restoreTemporaryTrialOverrides(state: &state)
        state.pausedGuidedPracticeExerciseIndex = nil
        guard let first = OnboardingLiveExercise.guidedSequence.first else {
          state.step = .finish
          return persist(state)
        }
        state.guidedPracticeExerciseIndex = 0
        return .merge(
          persist(state),
          .send(.liveTrialOpened(first)),
        )

      case .guidedPracticeNext:
        restoreTemporaryTrialOverrides(state: &state)
        guard let currentIndex = state.guidedPracticeExerciseIndex else {
          state.liveTrial = nil
          state.pausedGuidedPracticeExerciseIndex = nil
          state.step = .finish
          return persist(state)
        }
        let nextIndex = currentIndex + 1
        if OnboardingLiveExercise.guidedSequence.indices.contains(nextIndex) {
          state.guidedPracticeExerciseIndex = nextIndex
          return .merge(
            persist(state),
            .send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[nextIndex])),
          )
        }
        state.guidedPracticeExerciseIndex = nil
        state.pausedGuidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        state.step = .finish
        return persist(state)

      case .guidedPracticePrevious:
        restoreTemporaryTrialOverrides(state: &state)
        guard let currentIndex = state.guidedPracticeExerciseIndex else { return .none }
        if currentIndex > 0 {
          let previousIndex = currentIndex - 1
          state.guidedPracticeExerciseIndex = previousIndex
          return .merge(
            persist(state),
            .send(.liveTrialOpened(OnboardingLiveExercise.guidedSequence[previousIndex])),
          )
        }
        state.guidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        return persist(state)

      case .guidedPracticeSkipped:
        restoreTemporaryTrialOverrides(state: &state)
        state.guidedPracticeExerciseIndex = nil
        state.pausedGuidedPracticeExerciseIndex = nil
        state.liveTrial = nil
        state.step = .finish
        return persist(state)

      case .chooseLocalAIAgentBinaryButtonTapped(let agent):
        let current = state.customLocalAIAgentPaths[agent]
          ?? state.localAIAgentStatuses.first { $0.agent == agent }?.detectedPath
        return .run { [onboardingRecommendations] send in
          let picked = await onboardingRecommendations.chooseLocalAgentExecutable(agent, current)
          await send(.chosenLocalAIAgentBinaryResponse(agent, picked))
        }

      case .chosenLocalAIAgentBinaryResponse(let agent, let path):
        guard let path else { return .none }
        state.customLocalAIAgentPaths[agent] = path
        return .merge(
          persist(state),
          discoverTools(state: &state),
        )

      case .resetLocalAIAgentPathButtonTapped(let agent):
        state.customLocalAIAgentPaths.removeValue(forKey: agent)
        return .merge(
          persist(state),
          discoverTools(state: &state),
        )

      case .aiRecommendationCancelButtonTapped:
        state.isGeneratingRecommendation = false
        state.activeLocalAIAgent = nil
        return .cancel(id: CancelID.aiRecommendation)

      case .localAIAgentRecommendationButtonTapped(let agent):
        guard !state.isGeneratingRecommendation, !state.isFindingLocalAgents else { return .none }
        if state.hasCheckedLocalAgents, !state.availableLocalAIAgentStatuses.contains(where: { $0.agent == agent }) {
          state.aiRecommendationError = OnboardingRecommendationError.cliNotInstalled(agent: agent).localizedDescription
          return .none
        }
        guard state.canRequestAIRecommendation else {
          state.aiRecommendationError = String(localized: "Select a role or at least one activity first.")
          return .none
        }
        state.isGeneratingRecommendation = true
        state.activeLocalAIAgent = agent
        state.aiRecommendation = nil
        state.aiRecommendationError = nil
        let apps = state.recommendationAppsForPrompt
        let context = recommendationContext(from: state)
        let override = OnboardingLocalAIAgentOverride(
          binaryPath: state.customLocalAIAgentPaths[agent],
          model: state.customLocalAIAgentModels[agent],
          effort: state.customLocalAIAgentEfforts[agent],
        )
        return .run { [onboardingRecommendations] send in
          do {
            let recommendation = try await onboardingRecommendations.recommendWithLocalAgent(
              agent,
              override.isEmpty ? nil : override,
              apps,
              context,
            )
            await send(.aiRecommendationResponse(.success(recommendation)))
          } catch is CancellationError {
            return
          } catch {
            let message = (error as? LocalizedError)?.errorDescription
              ?? String(localized: "\(agent.displayName) could not finish this recommendation. Try again or pick another AI.")
            await send(.aiRecommendationResponse(.failure(message)))
          }
        }
        .cancellable(id: CancelID.aiRecommendation, cancelInFlight: true)

      case .aiRecommendationButtonTapped:
        guard !state.isGeneratingRecommendation else { return .none }
        guard state.canRequestAIRecommendation else {
          state.aiRecommendationError = String(localized: "Select a role or at least one activity first.")
          return .none
        }
        state.isGeneratingRecommendation = true
        state.activeLocalAIAgent = nil
        state.aiRecommendation = nil
        state.aiRecommendationError = nil
        let apps = state.recommendationAppsForPrompt
        let context = recommendationContext(from: state)
        return .run { [onboardingRecommendations] send in
          do {
            let recommendation = try await onboardingRecommendations.recommend(apps, context)
            await send(.aiRecommendationResponse(.success(recommendation)))
          } catch is CancellationError {
            return
          } catch {
            await send(.aiRecommendationResponse(.failure(
              String(localized: "Apple Intelligence could not finish this recommendation. Try again in a moment.")
            )))
          }
        }
        .cancellable(id: CancelID.aiRecommendation, cancelInFlight: true)

      case .aiRecommendationResponse(.success(let recommendation)):
        state.isGeneratingRecommendation = false
        state.activeLocalAIAgent = nil
        state.aiRecommendation = recommendation
        return .none

      case .aiRecommendationResponse(.failure(let message)):
        state.isGeneratingRecommendation = false
        state.activeLocalAIAgent = nil
        state.aiRecommendationError = message
        return .none

      case .aiRecommendationApplyButtonTapped:
        guard state.aiRecommendation != nil else { return .none }
        return requestConfirmation(
          .confirmRecommendation,
          title: "Apply this recommendation?",
          message: state.isLiveSetup
            ? "Replace the workspaces in this profile and open the first suggested workspace."
            :
            "Replace the workspace map in your saved Guided Setup draft with this recommendation. Your live configuration is unchanged.",
          state: &state,
        )

      case .alert(.presented(.confirmRecommendation)):
        guard acceptConfirmation(.applySetupRecommendation, state: &state, applying: false) else { return .none }
        guard
          let recommendation = state.aiRecommendation,
          let profileID = state.activeProfileID
        else { return .none }
        let fallbackDisplay = state.displays.first
        var workspaceIDByName = [String: Workspace.ID]()
        let workspaces = recommendation.workspaces.enumerated().map { index, suggestion in
          let id = uuid()
          workspaceIDByName[normalizedWorkspaceName(suggestion.name)] = id
          let resolvedDisplay: DisplayName? =
            if suggestion.kind == .scratchpad {
              fallbackDisplay
            } else if
              let requestedName = suggestion.displayName,
              let matched = state.displays.first(where: {
                $0.name.caseInsensitiveCompare(requestedName) == .orderedSame
              })
            {
              matched
            } else {
              fallbackDisplay
            }
          return Workspace(
            id: id,
            name: suggestion.name,
            displayHint: resolvedDisplay,
            symbolIconName: suggestion.symbolIconName ?? suggestedWorkspaceSymbol(for: suggestion.name),
            kind: suggestion.kind,
            keyEquivalent: Self.starterKeys.indices.contains(index)
              ? Self.starterKeys[index]
              : nil,
            borrowEdge: suggestion.kind == .scratchpad ? .right : nil,
          )
        }
        let resolvedChains: [WorkspaceChain] =
          if state.displays.count > 1 {
            recommendation.workspaceChains.compactMap { memberNames in
              let ids = memberNames.compactMap { workspaceIDByName[normalizedWorkspaceName($0)] }
              guard ids.count >= 2 else { return nil }
              return WorkspaceChain(id: uuid(), workspaceIDs: ids)
            }
          } else {
            []
          }
        // The draft may be the only place an app that isn't running is known.
        let knownApps = Dictionary(uniqueKeysWithValues: state.allKnownApps.map { ($0.bundleIdentifier, $0) })
        state.draft.mutateProfile(profileID) { profile in
          profile.workspaces = IdentifiedArray(uniqueElements: workspaces)
          profile.workspaceChains = resolvedChains
        }
        var assignedScratchpads = Set<Workspace.ID>()
        for assignment in recommendation.assignments {
          let workspaceID = assignment.workspaceName
            .flatMap { workspaceIDByName[normalizedWorkspaceName($0)] }
          let destination: OnboardingAppDestination =
            if
              let workspaceID,
              state.draft.workspace(id: workspaceID)?.kind == .scratchpad
            {
              assignedScratchpads.insert(workspaceID).inserted
                ? .workspace(workspaceID)
                : .unassigned
            } else {
              workspaceID.map(OnboardingAppDestination.workspace) ?? .unassigned
            }
          if let app = knownApps[assignment.bundleIdentifier] {
            _ = assignApp(app, to: destination, state: &state)
          }
        }
        for sharedBundleID in recommendation.sharedBundleIdentifiers {
          if let app = knownApps[sharedBundleID] {
            _ = assignApp(app, to: .shared, state: &state)
          }
        }
        for suggestion in recommendation.workspaces {
          guard let workspaceID = workspaceIDByName[normalizedWorkspaceName(suggestion.name)] else { continue }
          let floatingSet = Set(suggestion.floatingBundleIdentifiers)
          let stackGroups = suggestion.stackGroups
          state.draft.mutateWorkspace(workspaceID) { workspace in
            for index in workspace.apps.indices where floatingSet.contains(workspace.apps[index].bundleIdentifier) {
              workspace.apps[index].layout = .floating
            }
            let tiledBundleIDs = Set(workspace.apps.filter { $0.layout == .tiled }.map(\.bundleIdentifier))
            for rawGroup in stackGroups {
              let validStacked = rawGroup.filter { tiledBundleIDs.contains($0) }
              guard !validStacked.isEmpty else { continue }
              let groupName = validStacked
                .compactMap { id in workspace.apps.first { $0.bundleIdentifier == id }?.name }
                .formatted(.list(type: .and))
              let group = StackGroup(
                id: uuid(),
                name: groupName.isEmpty ? String(localized: "Stack Groups") : groupName,
                bundleIdentifiers: validStacked,
              )
              _ = workspace.stackGroups.save(
                group,
                movingFrom: [:],
                availableBundleIds: tiledBundleIDs,
              )
            }
          }
        }
        state.demoActiveWorkspaceID = state.normalWorkspaces.first?.id
        state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
        syncDemoLayout(state: &state)
        state.aiRecommendation = nil
        state.aiRecommendationError = nil
        return persistAndRefreshShortcuts(state)

      case .aiRecommendationDismissButtonTapped:
        state.aiRecommendation = nil
        state.aiRecommendationError = nil
        return .none

      case .demoWorkspaceTapped(let id):
        guard activateDemoWorkspace(id, state: &state) else { return .none }
        state.practices.insert(.workspaceSwitch)
        return persist(state)

      case .demoWorkspaceSelectionChanged(let id):
        guard state.activeWorkspaces.contains(where: { $0.id == id }) else { return .none }
        if state.demoActiveWorkspaceID != id {
          state.demoPreviousWorkspaceID = state.demoActiveWorkspaceID
        }
        state.demoActiveWorkspaceID = id
        state.demoGestureWindowIndex = 0
        if state.demoBorrowWorkspaceID == id {
          state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
          dismissDemoBorrow(state: &state)
          syncDemoBorrowLayout(state: &state)
        }
        state.demoBorrowPendingWorkspaceID = nil
        syncDemoLayout(state: &state)
        state.demoFocusedBlock = .host
        if let selected = state.demoSelectedSlot {
          focusDemoWindow(selected, in: .host, state: &state)
        }
        followDemoFocusIfEnabled(state: &state)
        return persistAndSyncBorrowChord(state)

      case .demoBorrowWorkspaceTapped(let id):
        guard
          state.activeWorkspaces.contains(where: { $0.id == id }),
          id != state.demoActiveWorkspaceID
        else { return .none }
        state.demoBorrowWorkspaceID = id
        state.demoBorrowLayoutTree = nil
        state.demoBorrowSelectedSlot = nil
        dismissDemoBorrow(state: &state)
        syncDemoBorrowLayout(state: &state)
        return persistAndSyncBorrowChord(state)

      case .demoGestureEnabledChanged(let enabled):
        state.draft.settings.gestures.enabled = enabled
        state.demoLastGesture = nil
        return .merge(
          persist(state),
          .send(.delegate(.gesturePreviewChanged(
            enabled: enabled,
            threshold: state.draft.settings.gestures.threshold,
          ))),
        )

      case .demoGesturePerformed(let gesture):
        state.demoLastGesture = gesture
        state.practices.insert(.gesture)
        let action = state.draft.settings.gestures.action(for: gesture)
        switch action {
        case .nextWorkspace:
          _ = switchDemoWorkspace(offset: 1, state: &state)
          state.practices.insert(.workspaceGesture)
          state.practices.insert(.workspaceSwitch)

        case .previousWorkspace:
          _ = switchDemoWorkspace(offset: -1, state: &state)
          state.practices.insert(.workspaceGesture)
          state.practices.insert(.workspaceSwitch)

        case .cycleNextWindow:
          if state.step.index >= OnboardingStep.tiling.index {
            _ = applyDemoCommand(.cycle(.next), state: &state)
          } else {
            guard state.gestureDemoApps.count > 1 else { return persist(state) }
            cycleGestureWindow(offset: 1, state: &state)
          }
          state.practices.insert(.windowGesture)

        case .cyclePreviousWindow:
          if state.step.index >= OnboardingStep.tiling.index {
            _ = applyDemoCommand(.cycle(.previous), state: &state)
          } else {
            guard state.gestureDemoApps.count > 1 else { return persist(state) }
            cycleGestureWindow(offset: -1, state: &state)
          }
          state.practices.insert(.windowGesture)

        case .balanceLayout,
             .resetLayout:
          if let shortcut = action.hotKeyAction {
            _ = applyDemoShortcut(shortcut, state: &state)
          }

        default:
          break
        }
        return persist(state)

      case .demoBorrowButtonTapped:
        guard let id = state.demoBorrowWorkspaceID ?? state.demoBorrowWorkspace?.id else {
          return .none
        }
        guard beginDemoBorrow(workspaceID: id, state: &state) else { return .none }
        return persistAndSyncBorrowChord(state)

      case .demoBorrowDirectionTapped(let edge):
        guard let id = state.demoBorrowPendingWorkspaceID else { return .none }
        performDemoBorrow(workspaceID: id, edge: edge, state: &state)
        return persistAndSyncBorrowChord(state)

      case .demoBorrowChordKey(.edge(let edge)):
        guard let id = state.demoBorrowPendingWorkspaceID else { return .none }
        performDemoBorrow(workspaceID: id, edge: edge, state: &state)
        return persistAndSyncBorrowChord(state)

      case .demoBorrowChordKey(.cancel):
        guard state.demoBorrowPendingWorkspaceID != nil else { return .none }
        state.demoBorrowPendingWorkspaceID = nil
        state.demoActionResult = String(localized: "Borrow cancelled")
        return persistAndSyncBorrowChord(state)

      case .demoBorrowCancelButtonTapped:
        guard state.demoBorrowPendingWorkspaceID != nil else { return .none }
        state.demoBorrowPendingWorkspaceID = nil
        state.demoActionResult = String(localized: "Borrow cancelled")
        return persistAndSyncBorrowChord(state)

      case .demoLayoutModeChanged(let mode):
        setDemoLayoutMode(mode, state: &state)
        return persist(state)

      case .demoFocusSettingsChanged(let mouseFollowsFocus, let focusFollowsMouse):
        guard state.step == .focusAndCycling else { return .none }
        var preview = state.draft.settings.focus
        preview.mouseFollowsFocus = mouseFollowsFocus
        preview.focusFollowsMouse = focusFollowsMouse
        state.demoFocusSettingsOverride = preview
        state.demoActionResult = nil
        return .none

      case .applyDemoFocusSettingsButtonTapped:
        guard state.step == .focusAndCycling, let preview = state.demoFocusSettingsOverride else { return .none }
        state.draft.settings.focus.mouseFollowsFocus = preview.mouseFollowsFocus
        state.draft.settings.focus.focusFollowsMouse = preview.focusFollowsMouse
        state.demoFocusSettingsOverride = nil
        return persist(state)

      case .demoTileTapped(let block, let slot):
        guard demoTree(for: block, state: state)?.windows.contains(slot) == true else {
          return .none
        }
        focusDemoWindow(slot, in: block, state: &state)
        state.demoPointerBlock = block
        state.demoPointerLocation = demoPointerTarget(for: slot, in: block, state: state)
        state.practices.insert(.focus)
        return persist(state)

      case .demoPointerHovered(let block, let slot, let location):
        guard demoTree(for: block, state: state)?.windows.contains(slot) == true else {
          return .none
        }
        state.demoPointerBlock = block
        state.demoPointerLocation = location
        guard
          state.demoFocusSettings.focusFollowsMouse,
          state.demoFocusedBlock != block || demoSelection(in: block, state: state) != slot
        else { return .none }
        focusDemoWindow(slot, in: block, state: &state)
        state.practices.insert(.focusFollowsMouse)
        state.demoActionResult = String(
          localized: "FFM focused \(demoAppName(for: slot, in: block, state: state))"
        )
        return persist(state)

      case .demoDividerResized(let path, let ratio):
        guard let tree = state.demoLayoutTree else { return .none }
        let updated = tree.applying(.setRatio(path: path, ratio: ratio))
        guard updated != tree else { return .none }
        state.demoLayoutTree = updated
        state.practices.insert(.resize)
        return persist(state)

      case .demoTileMoved(let source, let target, let zone):
        guard let tree = state.demoLayoutTree else { return .none }
        let updated = tree.applying(.relocate(source: source, target: target, zone: zone))
        guard updated != tree else { return .none }
        state.demoLayoutTree = updated
        state.practices.insert(zone == .swap ? .swap : .resize)
        return persist(state)

      case .demoCommandTapped(let command):
        guard applyDemoCommand(command, state: &state) else { return .none }
        return persist(state)

      case .demoShortcutPerformed(let shortcut):
        let recognizedShortcut = recognizedDemoShortcut(shortcut, state: state)
        guard applyDemoShortcut(shortcut, state: &state) else { return .none }
        state.demoLastShortcut = recognizedShortcut
        return persistAndSyncBorrowChord(state)

      case .addScratchpadButtonTapped:
        guard state.scratchpads.isEmpty, let profileID = state.activeProfileID else { return .none }
        let displayHint = state.displays.first
        let id = uuid()
        state.draft.mutateProfile(profileID) { profile in
          profile.workspaces.append(Workspace(
            id: id,
            name: String(localized: "Scratchpad"),
            displayHint: displayHint,
            symbolIconName: "tray.full",
            kind: .scratchpad,
            keyEquivalent: "q",
            borrowFraction: 0.4,
          ))
        }
        state.demoBorrowWorkspaceID = id
        state.practices.insert(.borrow)
        return persistAndRefreshShortcuts(state)

      case .addProfileButtonTapped:
        guard let source = state.activeProfile else { return .none }
        var workspaceIDMap = [Workspace.ID: Workspace.ID]()
        var workspaces: IdentifiedArrayOf<Workspace> = []
        for var workspace in source.workspaces {
          let sourceID = workspace.id
          workspace.id = uuid()
          workspaceIDMap[sourceID] = workspace.id
          workspaces.append(workspace)
        }
        let workspaceChains: [WorkspaceChain] = source.workspaceChains.compactMap { sourceChain in
          var chain = sourceChain
          chain.id = uuid()
          let workspaceIDs = sourceChain.workspaceIDs.compactMap { workspaceIDMap[$0] }
          guard workspaceIDs.count == sourceChain.workspaceIDs.count else { return nil }
          chain.workspaceIDs = workspaceIDs
          let dynamicWorkspaceIDs = sourceChain.dynamicWorkspaceIDs.compactMap {
            workspaceIDMap[$0]
          }
          guard dynamicWorkspaceIDs.count == sourceChain.dynamicWorkspaceIDs.count else {
            return nil
          }
          chain.dynamicWorkspaceIDs = dynamicWorkspaceIDs
          return chain
        }
        let profile = Profile(
          id: uuid(),
          name: state.displays.count > 1 ? String(localized: "Desk") : String(localized: "Another Setup"),
          symbolIconName: "display.2",
          autoActivation: ProfileActivation(displayCount: .atLeast(2)),
          workspaceChains: workspaceChains,
          workspaces: workspaces,
        )
        if
          let sourceIndex = state.draft.profiles.firstIndex(where: { $0.id == source.id }),
          state.draft.profiles[sourceIndex].autoActivation == nil
        {
          state.draft.profiles[sourceIndex].autoActivation = ProfileActivation(displayCount: .atMost(1))
        }
        state.draft.profiles.append(profile)
        return persist(state)

      case .deleteProfileButtonTapped(let id):
        return requestConfirmation(
          .confirmDeleteProfile(id),
          title: "Delete this profile?",
          message: state.isLiveSetup
            ? "Remove this profile and its workspaces from your saved setup."
            : "Delete this profile and its workspaces from the saved Guided Setup draft. Your live configuration is unchanged.",
          state: &state,
        )

      case .alert(.presented(.confirmDeleteProfile(let id))):
        guard acceptConfirmation(.deleteSetupProfile, state: &state, applying: false) else { return .none }
        guard state.draft.profiles.count > 1 else { return .none }
        state.draft.profiles.removeAll { $0.id == id }
        if state.draft.activeProfileId == id {
          state.draft.activeProfileId = state.draft.profiles.first?.id
        }
        return persist(state)

      case .profileNameChanged(let id, let name):
        state.draft.mutateProfile(id) { $0.name = name }
        return persist(state)

      case .applyButtonTapped:
        guard !state.liveSetupRequested, state.canApply, !state.isApplying else { return .none }
        if state.mode == .fresh, isFreshSetup(state.baseline) {
          return applyDraft(state: &state)
        }
        return requestConfirmation(
          .confirmApply,
          title: "Apply this configuration?",
          message: "Replace the saved configuration with this Guided Setup draft. This can remove existing workspaces, assignments, and settings.",
          state: &state,
        )

      case .alert(.presented(.confirmApply)):
        guard acceptConfirmation(.applySetup, state: &state, applying: true) else { return .none }
        return applyDraft(state: &state)

      case .configurationConflictDetected(let latest):
        state.configurationConflict = true
        state.conflictingConfig = latest
        state.isApplying = false
        return .none

      case .reloadConfigurationButtonTapped:
        guard state.conflictingConfig != nil else { return .none }
        return requestConfirmation(
          .confirmReload,
          title: "Reload configuration?",
          message: "Discard the current Guided Setup draft and load the latest configuration.",
          state: &state,
        )

      case .alert(.presented(.confirmReload)):
        guard acceptConfirmation(.reloadSetup, state: &state, applying: false) else { return .none }
        guard var latest = state.conflictingConfig else { return .none }
        latest.settings.confirmations = state.config.settings.confirmations
        state.baseline = latest
        state.draft = makeDraft(from: latest, displays: state.displays)
        state.configurationConflict = false
        state.conflictingConfig = nil
        state.demoActiveWorkspaceID = state.normalWorkspaces.first?.id
        state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
        syncDemoLayout(state: &state)
        state.aiRecommendation = nil
        return persistAndRefreshShortcuts(state)

      case .configurationApplied:
        state.baseline = state.draft
        return completeSetup(state: &state)

      case .resetButtonTapped:
        guard !state.liveSetupRequested else { return .none }
        return requestConfirmation(
          .confirmReset,
          title: "Start over?",
          message: "Discard your saved Guided Setup draft and progress. Your live configuration is unchanged.",
          state: &state,
        )

      case .alert(.presented(.confirmReset)):
        guard acceptConfirmation(.resetSetup, state: &state, applying: false) else { return .none }
        state.draft = makeDraft(from: state.baseline, displays: state.displays)
        state.contextStyle = .focused
        state.prefersScratchpads = true
        state.recurringWork = ""
        state.roleDescription = ""
        state.step = .welcome
        state.practice = OnboardingPracticeSession()
        state.didRequestAccessibility = false
        state.practices = []
        state.demoActiveWorkspaceID = state.normalWorkspaces.first?.id
        state.demoPreviousWorkspaceID = nil
        state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
        state.demoBorrowed = false
        state.demoBorrowLayoutTree = nil
        state.demoBorrowSelectedSlot = nil
        state.demoBorrowEdge = nil
        state.demoBorrowPendingWorkspaceID = nil
        state.demoFocusedBlock = .host
        state.demoFullscreenZoomed = [:]
        state.demoLastGesture = nil
        state.demoLastShortcut = nil
        state.demoActionResult = nil
        state.demoLayoutMode = .tiled
        state.demoPointerBlock = .host
        state.demoPointerLocation = nil
        state.demoWindowMRU = [:]
        state.demoGestureWindowIndex = 0
        syncDemoLayout(state: &state)
        syncDemoBorrowLayout(state: &state)
        state.aiRecommendation = nil
        state.aiRecommendationError = nil
        state.guidedPracticeExerciseIndex = nil
        state.pausedGuidedPracticeExerciseIndex = nil
        state.completedLiveExercises = []
        state.temporaryTrialRestore = nil
        state.configurationConflict = false
        state.conflictingConfig = nil
        return .merge(
          persistAndRefreshShortcuts(state),
          .send(.delegate(.borrowChordPreviewChanged(false))),
        )

      case .shortcutChanged(let action, let hotKey):
        guard setShortcut(action, hotKey: hotKey, state: &state) else { return .none }
        if action == .switchToNextWorkspace {
          state.temporaryTrialRestore?.shortcuts = nil
          if state.temporaryTrialRestore?.hasPendingChanges == false {
            state.temporaryTrialRestore = nil
          }
        }
        state.demoLastShortcut = nil
        return persistAndRefreshShortcuts(state)

      case .shortcutRecordingChanged(let recording):
        let previous = state.shouldSuspendGlobalHotKeys
        state.isShortcutRecording = recording
        let current = state.shouldSuspendGlobalHotKeys
        return current == previous ? .none : .send(.delegate(.shortcutRecordingChanged(current)))

      case .practiceHUDCenteredChanged(let centered):
        let previous = state.shouldSuspendGlobalHotKeys
        state.isPracticeHUDCentered = centered
        let current = state.shouldSuspendGlobalHotKeys
        return current == previous ? .none : .send(.delegate(.shortcutRecordingChanged(current)))

      case .delegate:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
  }

  // MARK: Internal

  @Dependency(\.accessibility) var accessibility
  @Dependency(\.appChooser) var appChooser
  @Dependency(\.cliInstaller) var cliInstaller
  @Dependency(\.clipboard) var clipboard
  @Dependency(\.continuousClock) var clock
  @Dependency(\.displays) var displayClient
  @Dependency(\.onboardingRecommendations) var onboardingRecommendations
  @Dependency(\.onboardingProgress) var onboardingProgress
  @Dependency(\.runningApps) var runningApps
  @Dependency(\.screenRecording) var screenRecording
  @Dependency(\.uuid) var uuid

  static func preferredWorkspace(
    for exercise: OnboardingLiveExercise,
    in config: AppConfig,
    runningApps: [MacApp] = [],
    preferredWorkspaceID: Workspace.ID? = nil,
    tilingTrees: [Workspace.ID: BSPNode<WindowKey>] = [:],
  ) -> Workspace? {
    let candidates = config.activeProfile?.workspaces.filter {
      $0.kind == .normal && !$0.apps.isEmpty
    } ?? []
    guard !candidates.isEmpty else { return nil }
    let needsTwoTiles =
      switch exercise {
      case .stackGroups,
           .swap,
           .resize,
           .drag,
           .zoom,
           .unzoom,
           .balance,
           .resetLayout,
           .mouseFollowsFocus,
           .focusFollowsMouse,
           .alwaysOnTop,
           .keepPosition:
        true
      default:
        false
      }
    if needsTwoTiles {
      let leafCount: (Workspace) -> Int = { workspace in
        tilingTrees[workspace.id].map { OnboardingLiveTrial.leafCount(in: $0) } ?? 0
      }
      let tiledWindowCount: (Workspace) -> Int = { workspace in
        tilingTrees[workspace.id]?.windows.count ?? 0
      }
      if exercise == .stackGroups {
        if
          let preferredWorkspaceID,
          let preferred = candidates.first(where: { $0.id == preferredWorkspaceID }),
          tilingTrees[preferred.id]?.hasAutomaticStacks == true || !preferred.stackGroups.isEmpty
        {
          return preferred
        }
        if let stackedWorkspace = candidates.first(where: {
          tilingTrees[$0.id]?.hasAutomaticStacks == true || !$0.stackGroups.isEmpty
        }) {
          return stackedWorkspace
        }
        if
          let preferredWorkspaceID,
          let preferred = candidates.first(where: { $0.id == preferredWorkspaceID }),
          leafCount(preferred) >= 2
        {
          return preferred
        }
        if let multiLeaf = candidates.first(where: { leafCount($0) >= 2 }) {
          return multiLeaf
        }
      } else {
        if
          let preferredWorkspaceID,
          let preferred = candidates.first(where: { $0.id == preferredWorkspaceID }),
          tiledWindowCount(preferred) >= 2
        {
          return preferred
        }
        if let multiWindow = candidates.first(where: { tiledWindowCount($0) >= 2 }) {
          return multiWindow
        }
      }
    }
    return firstWorkspaceToActivate(
      in: config,
      runningApps: runningApps,
      preferredWorkspaceID: preferredWorkspaceID,
    )
  }

  static func firstWorkspaceToActivate(
    in config: AppConfig,
    runningApps: [MacApp] = [],
    preferredWorkspaceID: Workspace.ID? = nil,
  ) -> Workspace? {
    let candidates = config.activeProfile?.workspaces.filter {
      $0.kind == .normal && !$0.apps.isEmpty
    } ?? []
    guard !candidates.isEmpty else { return nil }
    let runningBundleIDs = Set(runningApps.map(\.bundleIdentifier))
    let tiledRunningCount: (Workspace) -> Int = { workspace in
      workspace.apps.count {
        $0.layout == .tiled && runningBundleIDs.contains($0.bundleIdentifier)
      }
    }
    if !runningBundleIDs.isEmpty {
      if
        let preferredWorkspaceID,
        let preferred = candidates.first(where: { $0.id == preferredWorkspaceID }),
        tiledRunningCount(preferred) >= 2
      {
        return preferred
      }
      if let multiRunning = candidates.first(where: { tiledRunningCount($0) >= 2 }) {
        return multiRunning
      }
      if
        let preferredWorkspaceID,
        let preferred = candidates.first(where: { $0.id == preferredWorkspaceID }),
        preferred.apps.contains(where: { runningBundleIDs.contains($0.bundleIdentifier) })
      {
        return preferred
      }
      if let anyRunning = candidates.first(where: { workspace in
        workspace.apps.contains { runningBundleIDs.contains($0.bundleIdentifier) }
      }) {
        return anyRunning
      }
    }
    if
      let preferredWorkspaceID,
      let preferred = candidates.first(where: { $0.id == preferredWorkspaceID })
    {
      return preferred
    }
    return candidates.first(where: { $0.apps.count(where: { $0.layout == .tiled }) >= 2 })
      ?? candidates.first
  }

  // MARK: Private

  private enum CancelID {
    case aiRecommendation
    case appDecisionSuggestions
    case localAIAgentDetection
    case permissionChanges
    case screenRecordingChanges
    case trialObservation
    case saveProgress
  }

  private enum PreparationGate: Sendable {
    case always
    case appLaunch(hasExistingConfig: Bool)
  }

  private static let starterKeys = ["1", "2", "3", "4", "5", "6", "7", "8"]
  private static let demoWorkArea = CGRect(x: 0, y: 0, width: 1200, height: 720)

  private func stopDiscovery(state: inout State) -> Effect<Action> {
    guard state.localAgentDiscovery != .pending else { return .none }
    state.localAgentSearchID &+= 1
    state.localAgentDiscovery = .pending
    return .cancel(id: CancelID.localAIAgentDetection)
  }

  private func discoverTools(state: inout State, refreshPaths: Bool = false) -> Effect<Action> {
    if refreshPaths {
      state.localAIAgentStatuses = []
      state.openWindowsByBundleID = [:]
      state.openWindowCountsByBundleID = [:]
      onboardingRecommendations.refreshAgentSearchPaths()
    }
    state.localAgentSearchID &+= 1
    let requestID = state.localAgentSearchID
    state.localAgentDiscovery = .searching
    let paths = state.customLocalAIAgentPaths
    return .run { [onboardingRecommendations] send in
      async let windows = onboardingRecommendations.openWindows()
      let statuses = await onboardingRecommendations.detectLocalAgentStatuses(paths)
      guard !Task.isCancelled else { return }
      await send(.localAIAgentStatusesUpdated(requestID, statuses))
      await send(.openWindowsUpdated(requestID, await windows))
      await withTaskGroup(of: OnboardingLocalAIAgentStatus.self) { group in
        for status in statuses where status.isAvailable {
          group.addTask { await onboardingRecommendations.inspectLocalAgent(status) }
        }
        for await status in group {
          guard !Task.isCancelled else { return }
          await send(.localAIAgentInspected(requestID, status))
        }
      }
    }
    .cancellable(id: CancelID.localAIAgentDetection, cancelInFlight: true)
  }

  private func refreshRunningAppsIfAvailable(state: inout State) {
    let current = runningApps.current()
    if !current.isEmpty {
      state.runningApps = current
    }
  }

  private func completeSetup(state: inout State) -> Effect<Action> {
    restoreTemporaryTrialOverrides(state: &state)
    state.guidedPracticeExerciseIndex = nil
    state.pausedGuidedPracticeExerciseIndex = nil
    state.liveTrial = nil
    state.isApplying = false
    state.isPresented = false
    state.liveSetupRequested = false
    state.dismissalRequest += 1
    return .concatenate(
      stopDiscovery(state: &state),
      .cancel(id: CancelID.saveProgress),
      .run { [onboardingProgress] _ in await onboardingProgress.complete() },
    )
  }

  private func applyDraft(state: inout State) -> Effect<Action> {
    state.isApplying = true
    return .send(.delegate(.applyRequested(
      baseline: state.baseline,
      draft: state.draft,
    )))
  }

  private func requestConfirmation(
    _ action: Action.Alert,
    title: LocalizedStringResource,
    message: LocalizedStringResource,
    state: inout State,
  ) -> Effect<Action> {
    state.suppressConfirmation = false
    state.confirmationDraft = state.draft
    state.alert = AlertState { TextState(title) } actions: {
      ButtonState(role: .destructive, action: action) { TextState("Continue") }
      ButtonState(role: .cancel) { TextState("Cancel") }
    } message: { TextState(message) }
    return state.config.settings.confirmations[action.confirmationKind] ? .none : .send(.alert(.presented(action)))
  }

  private func acceptConfirmation(_ kind: ConfirmationKind, state: inout State, applying: Bool) -> Bool {
    defer { state.confirmationDraft = nil
      state.suppressConfirmation = false
    }
    guard let draft = state.confirmationDraft, draft.hasSamePersistedContent(as: state.draft) else { return false }
    guard state.suppressConfirmation else { return true }
    state.draft.settings.confirmations[kind] = false
    if !applying {
      state.$config.withLock { $0.settings.confirmations[kind] = false }
      state.baseline.settings.confirmations[kind] = false
    }
    return true
  }

  private func recommendationContext(from state: State) -> OnboardingRecommendationContext {
    var roleParts = OnboardingWorkflowRole.allCases
      .filter { state.selectedWorkflowRoles.contains($0) }
      .map(\.promptLabel)
    let trimmedRole = state.roleDescription.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedRole.isEmpty {
      roleParts.append(trimmedRole)
    }

    var workParts = [String]()
    let activityDescriptions = OnboardingWorkflowActivity.allCases
      .filter { state.selectedWorkflowActivities.contains($0) }
      .map(\.promptDescription)
    if !activityDescriptions.isEmpty {
      workParts.append("Selected recurring activities: \(activityDescriptions.joined(separator: "; "))")
    }
    let habitDescriptions = OnboardingWorkflowHabit.allCases
      .filter { state.selectedWorkflowHabits.contains($0) }
      .map(\.promptInstruction)
    if !habitDescriptions.isEmpty {
      workParts.append("Layout habits: \(habitDescriptions.joined(separator: " "))")
    }
    let appNameByID = Dictionary(uniqueKeysWithValues: state.allKnownApps.map { ($0.bundleIdentifier, $0.name) })
    let selectedDecisions = state.suggestedAppDecisions
      .filter { state.selectedAppDecisionIDs.contains($0.id) }
    let selectedDecisionInstructions = selectedDecisions
      .map { $0.promptInstruction(appNameByID: appNameByID) }
    if !selectedDecisionInstructions.isEmpty {
      workParts.append("MUST FOLLOW specific app placement decisions: \(selectedDecisionInstructions.joined(separator: " "))")
    }
    let trimmedNote = state.recurringWork.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedNote.isEmpty {
      workParts.append(trimmedNote)
    }

    return OnboardingRecommendationContext(
      role: roleParts.joined(separator: " — "),
      recurringWork: workParts.joined(separator: "\n"),
      contextStyle: state.contextStyle,
      prefersScratchpads: state.prefersScratchpads,
      displays: recommendationDisplays(),
      userSelectedApps: !state.selectedRecommendationAppIDs.isEmpty,
      selectedDecisions: selectedDecisions,
      selectedHabits: state.selectedWorkflowHabits,
      openWindowCountsByBundleID: state.openWindowCountsByBundleID,
      openWindowsByBundleID: state.openWindowsByBundleID,
    )
  }

  private func pruneStaleAppDecisions(state: inout State) {
    let validIDs = Set(state.recommendationAppsForPrompt.map(\.bundleIdentifier))
    state.suggestedAppDecisions.removeAll { decision in
      !decision.bundleIdentifiers.allSatisfy(validIDs.contains)
    }
    let remaining = Set(state.suggestedAppDecisions.map(\.id))
    state.selectedAppDecisionIDs.formIntersection(remaining)
  }

  private func scheduleAppDecisionSuggestions(state: inout State) -> Effect<Action> {
    guard state.aiRecommendationAvailability == .available else { return .none }
    guard state.suggestedAppDecisions.count < 6 else { return .none }
    let apps = state.recommendationAppsForPrompt
    let hasEnoughSignal = state.selectedRecommendationAppIDs.count >= 2
      || (!state.selectedWorkflowRoles.isEmpty && apps.count >= 2)
    guard hasEnoughSignal else {
      state.isSuggestingAppDecisions = false
      return .cancel(id: CancelID.appDecisionSuggestions)
    }
    state.appDecisionRequestID &+= 1
    let requestID = state.appDecisionRequestID
    state.isSuggestingAppDecisions = true

    let selectedRoles = OnboardingWorkflowRole.allCases
      .filter { state.selectedWorkflowRoles.contains($0) }
      .map(\.promptLabel)
      .joined(separator: ", ")
    let selectedActivities = OnboardingWorkflowActivity.allCases
      .filter { state.selectedWorkflowActivities.contains($0) }
      .map(\.promptDescription)
    let selectedHabits = OnboardingWorkflowHabit.allCases
      .filter { state.selectedWorkflowHabits.contains($0) }
      .map(\.promptInstruction)
    let request = OnboardingAppDecisionRequest(
      role: selectedRoles.isEmpty ? state.roleDescription : selectedRoles,
      selectedActivities: selectedActivities,
      selectedHabits: selectedHabits,
      selectedHabitSet: state.selectedWorkflowHabits,
      apps: apps,
      displays: recommendationDisplays(),
      existingDecisionIDs: state.suggestedAppDecisions.map(\.id),
    )
    return .run { [clock, onboardingRecommendations] send in
      do {
        try await clock.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let decisions = try await onboardingRecommendations.suggestAppDecisions(request)
        guard !Task.isCancelled else { return }
        await send(.appDecisionsResponse(requestID, decisions))
      } catch {
        guard !Task.isCancelled else { return }
        await send(.appDecisionsFailed(requestID))
      }
    }
    .cancellable(id: CancelID.appDecisionSuggestions, cancelInFlight: true)
  }

  private func recommendationDisplays() -> [OnboardingRecommendationDisplay] {
    let displays = displayClient.all()
    let primary = displayClient.primary()
    return displays.enumerated().map { index, display in
      let workArea = displayClient.workArea(display)
      let hasUsableArea = workArea.width > 0 && workArea.height > 0
      return OnboardingRecommendationDisplay(
        name: display.name,
        usableWidth: hasUsableArea ? Int(workArea.width.rounded()) : nil,
        usableHeight: hasUsableArea ? Int(workArea.height.rounded()) : nil,
        isPrimary: primary.map { display.matches($0) } ?? (index == 0),
      )
    }
  }

  private func prepare(
    config: AppConfig,
    mode: OnboardingMode,
    autoPresent: Bool,
    gate: PreparationGate,
  ) -> Effect<Action> {
    .run {
      [accessibility, displayClient, onboardingProgress, runningApps, screenRecording]
      send in
      switch gate {
      case .always:
        break

      case .appLaunch(let hasExistingConfig):
        let shouldResume = await onboardingProgress.consumeResumeAfterRelaunch()
        if !shouldResume {
          let didComplete = hasExistingConfig ? true : await onboardingProgress.hasCompleted()
          if didComplete {
            await send(.delegate(.launchGuideSkipped))
            return
          }
        }
      }
      let progress = await onboardingProgress.load()
      let environment = await MainActor.run {
        (
          runningApps.current(),
          displayClient.all(),
          accessibility.isTrusted(),
          screenRecording.isGranted(),
        )
      }
      await send(.preparationResponse(OnboardingPreparation(
        apps: environment.0,
        config: config,
        displays: environment.1,
        hasAccessibility: environment.2,
        hasScreenRecording: environment.3,
        mode: mode,
        progress: progress,
        requestsPresentation: autoPresent,
      )))
    }
  }

  private func makeProgress(_ state: State) -> OnboardingProgress {
    OnboardingProgress(
      baseline: OnboardingConfigSnapshot(state.baseline),
      demoActiveWorkspaceID: state.demoActiveWorkspaceID,
      demoBorrowed: state.demoBorrowed,
      demoFullscreenZoomed: state.demoFullscreenZoomed,
      demoLayoutMode: state.demoLayoutMode,
      demoLayoutTree: state.demoLayoutTree,
      draft: OnboardingConfigSnapshot(state.draft),
      liveSetupRequested: state.liveSetupRequested,
      contextStyle: state.contextStyle,
      practices: state.practices,
      prefersScratchpads: state.prefersScratchpads,
      recurringWork: state.recurringWork,
      roleDescription: state.roleDescription,
      selectedWorkflowRoles: state.selectedWorkflowRoles,
      selectedWorkflowActivities: state.selectedWorkflowActivities,
      selectedWorkflowHabits: state.selectedWorkflowHabits,
      selectedRecommendationAppIDs: state.selectedRecommendationAppIDs,
      customLocalAIAgentPaths: state.customLocalAIAgentPaths,
      customLocalAIAgentModels: state.customLocalAIAgentModels,
      customLocalAIAgentEfforts: state.customLocalAIAgentEfforts,
      guidedPracticeExerciseIndex: state.guidedPracticeExerciseIndex,
      pausedGuidedPracticeExerciseIndex: state.pausedGuidedPracticeExerciseIndex,
      completedLiveExercises: state.completedLiveExercises,
      step: state.step,
    )
  }

  private func persist(_ state: State) -> Effect<Action> {
    let progress = makeProgress(state)
    return .run { [onboardingProgress] _ in await onboardingProgress.save(progress) }
      .cancellable(id: CancelID.saveProgress, cancelInFlight: true)
  }

  private func prepareTemporaryTrialOverrides(
    for exercise: OnboardingLiveExercise,
    state: inout State,
  ) {
    guard state.isLiveSetup else { return }
    var restore = OnboardingTrialTemporaryRestore(exercise: exercise)

    switch exercise {
    case .mouseFollowsFocus:
      if !state.draft.settings.focus.mouseFollowsFocus {
        restore.mouseFollowsFocus = false
        state.draft.settings.focus.mouseFollowsFocus = true
      }

    case .focusFollowsMouse:
      if !state.draft.settings.focus.focusFollowsMouse {
        restore.focusFollowsMouse = false
        state.draft.settings.focus.focusFollowsMouse = true
      }

    case .gesture:
      let switchableCount = state.normalWorkspaces.count(where: { !$0.apps.isEmpty })
      if switchableCount >= 2, OnboardingLiveExercise.trialGesture(in: state.draft.settings.gestures) == nil {
        restore.gestures = state.draft.settings.gestures
        state.draft.settings.gestures.enabled = true
        state.draft.settings.gestures.fourFinger.left = AppSettings.Gestures.recommended.fourFinger.left
      }

    case .feedback:
      if !state.draft.settings.hud.enabled || !state.draft.settings.hud.workspaceSwitch {
        restore.hud = state.draft.settings.hud
        state.draft.settings.hud.enabled = true
        state.draft.settings.hud.workspaceSwitch = true
      }

    case .shortcut:
      let switchableCount = state.normalWorkspaces.count(where: { !$0.apps.isEmpty })
      if switchableCount >= 2, state.shortcut(for: .switchToNextWorkspace) == nil {
        restore.shortcuts = state.draft.settings.shortcuts
        state.draft.settings.shortcuts.switchToNextWorkspace = HotKey(parsing: "ctrl + alt + shift - .")
      }

    default:
      break
    }

    state.temporaryTrialRestore = restore.hasPendingChanges ? restore : nil
  }

  private func restoreTemporaryTrialOverrides(state: inout State) {
    guard let restore = state.temporaryTrialRestore else { return }
    state.temporaryTrialRestore = nil

    if let mouseFollowsFocus = restore.mouseFollowsFocus {
      state.draft.settings.focus.mouseFollowsFocus = mouseFollowsFocus
    }
    if let focusFollowsMouse = restore.focusFollowsMouse {
      state.draft.settings.focus.focusFollowsMouse = focusFollowsMouse
    }
    if let gestures = restore.gestures {
      state.draft.settings.gestures = gestures
    }
    if let hud = restore.hud {
      state.draft.settings.hud = hud
    }
    if let shortcuts = restore.shortcuts {
      state.draft.settings.shortcuts = shortcuts
    }
    if let stackGroup = restore.temporaryStackGroup {
      state.draft.mutateWorkspace(stackGroup.workspaceID) { edited in
        _ = edited.stackGroups.remove(id: stackGroup.groupID)
      }
    }
    if let rule = restore.temporaryWindowLayoutRule {
      state.draft.mutateWorkspace(rule.workspaceID) { edited in
        if let index = edited.apps.firstIndex(where: { $0.bundleIdentifier == rule.bundleID }) {
          edited.apps[index].layout = rule.originalLayout
        }
      }
    }
  }

  private func persistAndRefreshShortcuts(_ state: State) -> Effect<Action> {
    .merge(
      persist(state),
      .send(.delegate(.shortcutPreviewChanged(state.draft))),
    )
  }

  private func persistAndSyncBorrowChord(_ state: State) -> Effect<Action> {
    .merge(
      persist(state),
      .send(.delegate(.borrowChordPreviewChanged(
        state.demoBorrowPendingWorkspaceID != nil
      ))),
    )
  }

  private func makeDraft(
    from config: AppConfig,
    displays: [DisplayName],
  ) -> AppConfig {
    var draft = config
    let isFreshSetup = isFreshSetup(config)
    if isFreshSetup {
      seedRecommendedShortcuts(in: &draft.settings.shortcuts)
      seedRecommendedGestures(in: &draft.settings.gestures)
    }
    if draft.profiles.isEmpty {
      draft.profiles = [Profile(id: uuid(), name: Profile.defaultName)]
    }
    guard draft.profiles.allSatisfy({ $0.workspaces.isEmpty }) else { return draft }

    let workspaces = [
      Workspace(
        id: uuid(),
        name: "Primary",
        displayHint: displays.first,
        symbolIconName: "square.stack.3d.up",
        keyEquivalent: "1",
      ),
      Workspace(
        id: uuid(),
        name: "Secondary",
        displayHint: displays.first,
        symbolIconName: "rectangle.stack",
        keyEquivalent: "2",
      ),
    ]
    let profileID = draft.activeProfileId ?? draft.profiles.first!.id
    draft.activeProfileId = profileID
    draft.mutateProfile(profileID) { profile in
      profile.workspaces = IdentifiedArray(uniqueElements: workspaces)
      profile.workspaceChains = []
    }
    return draft
  }

  private func isFreshSetup(_ config: AppConfig) -> Bool {
    config.profiles.allSatisfy(\.workspaces.isEmpty) && config.sharedApps.isEmpty
  }

  /// Onboarding uses the same starter scheme as Tatami's persisted fresh-install
  /// config. Existing or already-recorded values win; only missing bindings and
  /// untouched modifier defaults are filled.
  private func seedRecommendedShortcuts(in shortcuts: inout AppSettings.Shortcuts) {
    let defaults = AppSettings.Shortcuts()
    let recommended = AppSettings.Shortcuts.recommended
    let hotKeyPaths: [WritableKeyPath<AppSettings.Shortcuts, HotKey?>] = [
      \.focusLeft,
      \.focusRight,
      \.focusUp,
      \.focusDown,
      \.switchToNextWorkspace,
      \.switchToPreviousWorkspace,
      \.switchToRecentWorkspace,
      \.moveToNextWorkspace,
      \.moveToPreviousWorkspace,
      \.focusNextDisplay,
      \.focusPreviousDisplay,
      \.cycleNextWindow,
      \.cyclePreviousWindow,
      \.resizeGrow,
      \.resizeShrink,
      \.swapLeft,
      \.swapRight,
      \.swapUp,
      \.swapDown,
      \.toggleOrientation,
      \.toggleFullscreen,
      \.balance,
      \.resetLayout,
      \.toggleFloating,
      \.toggleSharedFloating,
      \.toggleSpaceActivated,
      \.toggleFocusedAppInActiveWorkspace,
      \.toggleAppInSharedApps,
      \.assignRecentWorkspace,
      \.assignNextWorkspace,
      \.assignPreviousWorkspace,
      \.borrowRecentWorkspace,
      \.borrowNextWorkspace,
      \.borrowPreviousWorkspace,
      \.dismissBorrow,
    ]
    for keyPath in hotKeyPaths where shortcuts[keyPath: keyPath] == nil {
      shortcuts[keyPath: keyPath] = recommended[keyPath: keyPath]
    }

    let workspaceKeyPaths: [WritableKeyPath<AppSettings.Shortcuts, String?>] = [
      \.recentWorkspaceKey,
      \.nextWorkspaceKey,
      \.previousWorkspaceKey,
    ]
    for keyPath in workspaceKeyPaths where shortcuts[keyPath: keyPath] == nil {
      shortcuts[keyPath: keyPath] = recommended[keyPath: keyPath]
    }

    if shortcuts.keyEquivalentModifiers == defaults.keyEquivalentModifiers {
      shortcuts.keyEquivalentModifiers = recommended.keyEquivalentModifiers
    }
    if shortcuts.assignModifiers == defaults.assignModifiers {
      shortcuts.assignModifiers = recommended.assignModifiers
    }
    if shortcuts.borrowModifiers == defaults.borrowModifiers {
      shortcuts.borrowModifiers = recommended.borrowModifiers
    }
  }

  /// Tatami's historical config default used three fingers for workspace
  /// switching. Guided Setup teaches the more deliberate current scheme:
  /// three fingers cycle local windows and four fingers change context.
  /// Only the untouched historical mapping is migrated; custom bindings win.
  private func seedRecommendedGestures(in gestures: inout AppSettings.Gestures) {
    let historical = AppSettings.Gestures()
    guard
      gestures.threeFinger == historical.threeFinger,
      gestures.fourFinger == historical.fourFinger
    else { return }
    gestures.threeFinger = AppSettings.Gestures.recommended.threeFinger
    gestures.fourFinger = AppSettings.Gestures.recommended.fourFinger
  }

  private func normalizedWorkspaceName(_ value: String) -> String {
    value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  private func suggestedWorkspaceSymbol(for name: String) -> String {
    let value = name.lowercased()
    if
      value.contains("code") || value.contains("develop") || value.contains("build")
      || value.contains("개발") || value.contains("코딩") || value.contains("빌드")
    {
      return "hammer"
    }
    if value.contains("terminal") || value.contains("ops") || value.contains("서버") || value.contains("터미널") {
      return "terminal"
    }
    if value.contains("design") || value.contains("ui") || value.contains("디자인") {
      return "paintbrush"
    }
    if
      value.contains("research") || value.contains("browse") || value.contains("web")
      || value.contains("리서치") || value.contains("조사") || value.contains("웹")
    {
      return "globe"
    }
    if
      value.contains("write") || value.contains("document") || value.contains("note")
      || value.contains("문서") || value.contains("글") || value.contains("메모") || value.contains("작성")
    {
      return "doc.text"
    }
    if
      value.contains("chat") || value.contains("communicat") || value.contains("team") || value.contains("social")
      || value.contains("소통") || value.contains("채팅") || value.contains("메시지") || value.contains("협업")
    {
      return "bubble.left.and.bubble.right"
    }
    if value.contains("calendar") || value.contains("schedule") || value.contains("일정") {
      return "calendar"
    }
    if
      value.contains("plan") || value.contains("manage") || value.contains("task")
      || value.contains("계획") || value.contains("할 일") || value.contains("관리")
    {
      return "checklist"
    }
    return "square.stack.3d.up"
  }

  private func makeDemoLayoutTree(
    workspaceID: Workspace.ID?,
    config: AppConfig,
    includesAllAssignments: Bool = false,
  ) -> BSPNode<SlotID>? {
    guard let workspaceID, let workspace = config.workspace(id: workspaceID) else { return nil }
    let bundleIDs =
      if includesAllAssignments {
        workspace.apps.map(\.bundleIdentifier)
      } else {
        tiledLayoutBundleIds(workspace: workspace, sharedApps: config.sharedApps)
      }
    return BSPNode<SlotID>.synthesizedTemplate(tiledBundleIds: Array(bundleIDs))
  }

  private func restoredDemoLayoutTree(
    _ restored: BSPNode<SlotID>?,
    workspaceID: Workspace.ID?,
    config: AppConfig,
    includesAllAssignments: Bool = false,
  ) -> BSPNode<SlotID>? {
    let fresh = makeDemoLayoutTree(
      workspaceID: workspaceID,
      config: config,
      includesAllAssignments: includesAllAssignments,
    )
    guard
      let restored,
      Set(restored.windows) == Set(fresh?.windows ?? [])
    else { return fresh }
    return restored
  }

  private func syncDemoLayout(state: inout State) {
    state.demoLayoutTree = restoredDemoLayoutTree(
      state.demoLayoutTree,
      workspaceID: state.demoActiveWorkspaceID,
      config: state.draft,
      includesAllAssignments: state.step == .floating || state.step == .focusAndCycling,
    )
    if
      let selected = state.demoSelectedSlot,
      state.demoLayoutTree?.windows.contains(selected) == true
    {
      // Preserve the focused tile while the selected workspace's app set is unchanged.
    } else {
      state.demoSelectedSlot = state.demoLayoutTree?.windows.first
    }
    pruneDemoFullscreenSlots(
      workspaceID: state.demoActiveWorkspaceID,
      tree: state.demoLayoutTree,
      state: &state,
    )
    syncDemoLayoutMode(state: &state)
  }

  private func syncDemoBorrowLayout(state: inout State) {
    state.demoBorrowLayoutTree = restoredDemoLayoutTree(
      state.demoBorrowLayoutTree,
      workspaceID: state.demoBorrowWorkspaceID,
      config: state.draft,
      includesAllAssignments: true,
    )
    if
      let selected = state.demoBorrowSelectedSlot,
      state.demoBorrowLayoutTree?.windows.contains(selected) == true
    {
      // Preserve the visitor's focused tile while its app set is unchanged.
    } else {
      state.demoBorrowSelectedSlot = state.demoBorrowLayoutTree?.windows.first
    }
    pruneDemoFullscreenSlots(
      workspaceID: state.demoBorrowWorkspaceID,
      tree: state.demoBorrowLayoutTree,
      state: &state,
    )
  }

  private func pruneDemoFullscreenSlots(
    workspaceID: Workspace.ID?,
    tree: BSPNode<SlotID>?,
    state: inout State,
  ) {
    guard let workspaceID else { return }
    var fullscreen = state.demoFullscreenZoomed[workspaceID] ?? []
    fullscreen.formIntersection(Set(tree?.windows ?? []))
    state.demoFullscreenZoomed[workspaceID] = fullscreen.isEmpty ? nil : fullscreen
  }

  private func demoTree(
    for block: OnboardingDemoBlock,
    state: State,
  ) -> BSPNode<SlotID>? {
    switch block {
    case .host:
      state.demoLayoutTree
    case .borrowed:
      state.demoBorrowed ? state.demoBorrowLayoutTree : nil
    }
  }

  private func demoSelection(
    in block: OnboardingDemoBlock,
    state: State,
  ) -> SlotID? {
    switch block {
    case .host:
      state.demoSelectedSlot
    case .borrowed:
      state.demoBorrowSelectedSlot
    }
  }

  private func setDemoSelection(
    _ slot: SlotID,
    in block: OnboardingDemoBlock,
    state: inout State,
  ) {
    switch block {
    case .host:
      state.demoSelectedSlot = slot
      syncDemoLayoutMode(state: &state)

    case .borrowed:
      state.demoBorrowSelectedSlot = slot
    }
  }

  private func focusDemoWindow(
    _ slot: SlotID,
    in block: OnboardingDemoBlock,
    state: inout State,
  ) {
    setDemoSelection(slot, in: block, state: &state)
    state.demoFocusedBlock = block
    guard let workspaceID = demoWorkspaceID(for: block, state: state) else { return }
    var recent = state.demoWindowMRU[workspaceID] ?? []
    recent.removeAll { $0 == slot }
    recent.insert(slot, at: 0)
    let live = Set(demoTree(for: block, state: state)?.windows ?? [])
    state.demoWindowMRU[workspaceID] = recent.filter { live.contains($0) }
  }

  private func demoWorkspaceID(
    for block: OnboardingDemoBlock,
    state: State,
  ) -> Workspace.ID? {
    switch block {
    case .host:
      state.demoActiveWorkspaceID
    case .borrowed:
      state.demoBorrowWorkspaceID
    }
  }

  private func setDemoTree(
    _ tree: BSPNode<SlotID>,
    in block: OnboardingDemoBlock,
    state: inout State,
  ) {
    switch block {
    case .host:
      state.demoLayoutTree = tree
    case .borrowed:
      state.demoBorrowLayoutTree = tree
    }
  }

  private func demoFullscreenSlots(
    in block: OnboardingDemoBlock,
    state: State,
  ) -> Set<SlotID> {
    guard let workspaceID = demoWorkspaceID(for: block, state: state) else { return [] }
    return state.demoFullscreenZoomed[workspaceID] ?? []
  }

  private func setDemoFullscreenSlots(
    _ slots: Set<SlotID>,
    in block: OnboardingDemoBlock,
    state: inout State,
  ) {
    guard let workspaceID = demoWorkspaceID(for: block, state: state) else { return }
    state.demoFullscreenZoomed[workspaceID] = slots.isEmpty ? nil : slots
  }

  private func demoAppName(
    for slot: SlotID,
    in block: OnboardingDemoBlock,
    state: State,
  ) -> String {
    switch block {
    case .host:
      state.demoAppBySlot[slot]?.name ?? String(localized: "the hovered window")
    case .borrowed:
      state.demoBorrowAppBySlot[slot]?.name ?? String(localized: "the hovered window")
    }
  }

  private func syncDemoLayoutMode(state: inout State) {
    guard
      let workspaceID = state.demoActiveWorkspaceID,
      let bundleID = state.demoPrimarySlot?.bundleId,
      let assignment = state.draft.workspace(id: workspaceID)?.apps.first(where: {
        $0.bundleIdentifier == bundleID
      })
    else {
      state.demoLayoutMode = .tiled
      return
    }
    state.demoLayoutMode = assignment.layout
  }

  private func setDemoLayoutMode(_ mode: LayoutMode, state: inout State) {
    state.demoLayoutMode = mode
    switch mode {
    case .tiled: state.practices.insert(.tiledHandling)
    case .floating: state.practices.insert(.floating)
    case .unmanaged: state.practices.insert(.ignore)
    }
    guard
      let workspaceID = state.demoActiveWorkspaceID,
      let bundleID = state.demoPrimarySlot?.bundleId
    else { return }
    state.draft.mutateWorkspace(workspaceID) { workspace in
      guard let index = workspace.apps.firstIndex(where: { $0.bundleIdentifier == bundleID })
      else { return }
      workspace.apps[index].layout = mode
    }
  }

  private func preferredBorrowWorkspaceID(state: State) -> Workspace.ID? {
    state.scratchpads.first?.id
      ?? state.normalWorkspaces.first(where: { $0.id != state.demoActiveWorkspaceID })?.id
  }

  private func selectStep(_ step: OnboardingStep, state: inout State) {
    if step != state.step {
      state.practice = OnboardingPracticeSession()
      state.didRequestAccessibility = false
    }
    state.liveLayoutSample = nil
    state.liveTrial = nil
    state.demoFocusSettingsOverride = nil
    state.step = step
    state.demoLastShortcut = nil
    state.demoActionResult = nil
    state.demoBorrowPendingWorkspaceID = nil
    if
      step == .switching || step == .borrow || step == .focusAndCycling || step == .controlsAndAutomation,
      state.activeDemoWorkspace?.kind != .normal
    {
      state.demoActiveWorkspaceID = state.normalWorkspaces.first?.id
    }
    if
      step == .tiling || step == .focusAndCycling,
      state.activeDemoApps.count < 2,
      let practiceWorkspace = state.normalWorkspaces.max(by: {
        state.apps(in: $0.id).count < state.apps(in: $1.id).count
      }),
      state.apps(in: practiceWorkspace.id).count >= 2
    {
      state.demoActiveWorkspaceID = practiceWorkspace.id
      state.demoGestureWindowIndex = 0
      syncDemoLayout(state: &state)
    }
    if state.demoBorrowWorkspaceID == state.demoActiveWorkspaceID {
      state.demoBorrowWorkspaceID = preferredBorrowWorkspaceID(state: state)
    }
    if
      step == .tiling || step == .floating || step == .switching || step == .focusAndCycling
      || step == .controlsAndAutomation
    {
      syncDemoLayout(state: &state)
    }
    if step == .focusAndCycling {
      syncDemoBorrowLayout(state: &state)
      let block = state.demoBorrowed ? state.demoFocusedBlock : .host
      if let slot = demoSelection(in: block, state: state) {
        state.demoPointerBlock = block
        state.demoPointerLocation = demoPointerTarget(for: slot, in: block, state: state)
      }
    }
  }

  private func setShortcut(
    _ action: HotKeyAction,
    hotKey: HotKey?,
    state: inout State,
  ) -> Bool {
    switch action {
    case .activateWorkspace(let id):
      guard state.draft.workspace(id: id) != nil else { return false }
      state.draft.mutateWorkspace(id) { $0.activateShortcut = hotKey }

    case .assignFocusedAppToWorkspace(let id):
      guard state.draft.workspace(id: id) != nil else { return false }
      state.draft.mutateWorkspace(id) { $0.assignAppShortcut = hotKey }

    case .borrowWorkspace(let id):
      guard state.draft.workspace(id: id) != nil else { return false }
      state.draft.mutateWorkspace(id) { $0.borrowShortcut = hotKey }

    case .focusRight:
      state.draft.settings.shortcuts.focusRight = hotKey

    case .focusNextDisplay:
      state.draft.settings.shortcuts.focusNextDisplay = hotKey

    case .switchToNextWorkspace:
      state.draft.settings.shortcuts.switchToNextWorkspace = hotKey

    case .switchToPreviousWorkspace:
      state.draft.settings.shortcuts.switchToPreviousWorkspace = hotKey

    case .swapLeft:
      state.draft.settings.shortcuts.swapLeft = hotKey

    case .swapRight:
      state.draft.settings.shortcuts.swapRight = hotKey

    case .swapUp:
      state.draft.settings.shortcuts.swapUp = hotKey

    case .swapDown:
      state.draft.settings.shortcuts.swapDown = hotKey

    case .resizeGrow:
      state.draft.settings.shortcuts.resizeGrow = hotKey

    case .resizeShrink:
      state.draft.settings.shortcuts.resizeShrink = hotKey

    case .cycleNextWindow:
      state.draft.settings.shortcuts.cycleNextWindow = hotKey

    case .dismissBorrow:
      state.draft.settings.shortcuts.dismissBorrow = hotKey

    case .toggleOrientation:
      state.draft.settings.shortcuts.toggleOrientation = hotKey

    case .toggleFullscreen:
      state.draft.settings.shortcuts.toggleFullscreen = hotKey

    case .balance:
      state.draft.settings.shortcuts.balance = hotKey

    case .resetLayout:
      state.draft.settings.shortcuts.resetLayout = hotKey

    case .toggleFloating:
      state.draft.settings.shortcuts.toggleFloating = hotKey

    default:
      return false
    }
    return true
  }

  private func applyDemoShortcut(_ shortcut: HotKeyAction, state: inout State) -> Bool {
    // Labs are cumulative: once a family has been introduced, its real
    // shortcut keeps controlling the same virtual environment in every later
    // step. This lets users build muscle memory instead of losing earlier
    // commands whenever they press Continue.
    if state.step.index >= OnboardingStep.switching.index {
      switch shortcut {
      case .activateWorkspace(let id):
        if state.draft.workspace(id: id)?.kind == .scratchpad {
          guard state.step.index >= OnboardingStep.borrow.index else { return false }
          return beginDemoBorrow(workspaceID: id, state: &state)
        }
        guard activateDemoWorkspace(id, state: &state) else { return false }
        state.practices.insert(.workspaceSwitch)
        return true

      case .switchToNextWorkspace:
        _ = switchDemoWorkspace(offset: 1, state: &state)
        state.practices.insert(.workspaceSwitch)
        return true

      case .switchToPreviousWorkspace:
        _ = switchDemoWorkspace(offset: -1, state: &state)
        state.practices.insert(.workspaceSwitch)
        return true

      case .switchToRecentWorkspace:
        guard
          let recent = state.demoPreviousWorkspaceID,
          activateDemoWorkspace(recent, state: &state)
        else {
          state.demoActionResult = String(localized: "No recent workspace yet")
          return true
        }
        state.practices.insert(.workspaceSwitch)
        return true

      default:
        break
      }
    }

    if
      state.step.index >= OnboardingStep.tiling.index,
      let command = demoTilingCommand(for: shortcut)
    {
      return applyDemoCommand(command, state: &state)
    }

    if state.step.index >= OnboardingStep.borrow.index {
      switch shortcut {
      case .borrowWorkspace(let id):
        return beginDemoBorrow(workspaceID: id, state: &state)

      case .borrowNextWorkspace:
        guard
          let id = adjacentDemoWorkspaceID(offset: 1, state: state),
          beginDemoBorrow(workspaceID: id, state: &state)
        else {
          state.demoActionResult = String(localized: "No eligible next workspace to borrow")
          return true
        }
        return true

      case .borrowPreviousWorkspace:
        guard
          let id = adjacentDemoWorkspaceID(offset: -1, state: state),
          beginDemoBorrow(workspaceID: id, state: &state)
        else {
          state.demoActionResult = String(localized: "No eligible previous workspace to borrow")
          return true
        }
        return true

      case .borrowRecentWorkspace:
        guard
          let id = state.demoPreviousWorkspaceID,
          beginDemoBorrow(workspaceID: id, state: &state)
        else {
          state.demoActionResult = String(localized: "No recent workspace to borrow")
          return true
        }
        return true

      case .dismissBorrow:
        guard state.demoBorrowed else {
          state.demoActionResult = String(localized: "Nothing is borrowed on this display")
          return true
        }
        dismissDemoBorrow(state: &state)
        state.practices.insert(.borrowDismiss)
        state.demoActionResult = String(localized: "Borrow dismissed · host restored")
        return true

      default:
        break
      }
    }

    if
      state.step.index >= OnboardingStep.floating.index,
      shortcut == .toggleFloating,
      state.demoPrimarySlot != nil
    {
      toggleDemoFloating(state: &state)
      return true
    }
    return false
  }

  private func recognizedDemoShortcut(
    _ shortcut: HotKeyAction,
    state: State,
  ) -> HotKeyAction {
    if
      case .activateWorkspace(let id) = shortcut,
      state.step.index >= OnboardingStep.borrow.index,
      state.draft.workspace(id: id)?.kind == .scratchpad
    {
      return .borrowWorkspace(id)
    }
    return shortcut
  }

  private func applyDemoCommand(
    _ command: OnboardingDemoCommand,
    state: inout State,
  ) -> Bool {
    let block = state.demoBorrowed ? state.demoFocusedBlock : .host
    guard let tree = demoTree(for: block, state: state), !tree.windows.isEmpty else {
      return false
    }
    let slots = tree.windows
    let selected = demoSelection(in: block, state: state)
      .flatMap { slots.contains($0) ? $0 : nil } ?? slots[0]
    switch command {
    case .balance,
         .resetLayout:
      let area: CGRect
      if state.demoBorrowed {
        let regions = demoBorrowedFrames(state: state)
        area = block == .host ? regions.host : regions.visitor
      } else {
        let gap = CGFloat(state.draft.settings.layout.gapOuter)
        area = Self.demoWorkArea.insetBy(dx: gap, dy: gap)
      }
      guard demoFullscreenSlots(in: block, state: state).isDisjoint(with: slots) else {
        state.demoActionResult = String(localized: "Exit zoom before practicing layout changes.")
        return true
      }
      guard let lesson = OnboardingLayoutLesson(
        exercise: command == .balance ? .balance : .resetLayout,
        tree: tree,
        area: area,
        settings: state.draft.settings.layout,
        bundleID: \.bundleId,
      ) else {
        state.demoActionResult = String(localized: "These tiles have no room to resize. Try another workspace.")
        return true
      }
      guard lesson.preparation == nil else {
        state.demoActionResult = command == .balance
          ? String(localized: "Resize a tile first, then balance the layout.")
          : String(localized: "Flip a split first, then reset the layout.")
        return true
      }
      setDemoTree(lesson.after, in: block, state: &state)
      state.practices.insert(command == .balance ? .balance : .resetLayout)
      state.demoActionResult = command == .balance ? String(localized: "Layout Balanced") : String(localized: "Layout Reset")

    case .cycle(let direction):
      let candidates = cycleCandidates(
        byWindow: state.draft.settings.switching.cycleSameAppWindows,
        focusedBlock: block,
        state: state,
      )
      guard candidates.count > 1 else {
        state.demoActionResult = String(localized: "Cycle needs at least two apps or windows")
        return true
      }
      let currentIndex = candidates.firstIndex(where: {
        $0.block == block
          && (state.draft.settings.switching.cycleSameAppWindows
            ? $0.slot == selected
            : $0.slot.bundleId == selected.bundleId)
      }) ?? -1
      let step = direction == .next ? 1 : -1
      let next = ((currentIndex + step) % candidates.count + candidates.count) % candidates.count
      let target = candidates[next]
      focusDemoWindow(target.slot, in: target.block, state: &state)
      followDemoFocusIfEnabled(state: &state)
      state.practices.insert(.cycle)
      state.demoActionResult = direction == .next
        ? String(localized: "Cycled to the next window")
        : String(localized: "Cycled to the previous window")

    case .focus(let direction):
      guard
        let target = tree.directionalNeighbor(
          of: selected,
          direction: direction,
          in: Self.demoWorkArea,
          gap: CGFloat(state.draft.settings.layout.gapInner),
          focusOrder: slots,
        )
      else {
        if
          let crossBlock = crossDemoBlockFocus(
            from: selected,
            in: block,
            direction: direction,
            state: state,
          )
        {
          focusDemoWindow(crossBlock.slot, in: crossBlock.block, state: &state)
          followDemoFocusIfEnabled(state: &state)
          state.practices.insert(.focus)
          let appName = demoAppName(
            for: crossBlock.slot,
            in: crossBlock.block,
            state: state,
          )
          state.demoActionResult = String(
            localized: "Focused across the Borrow boundary to \(appName)"
          )
          return true
        }
        state.demoActionResult = String(
          localized:
          "No window lies \(String(localized: direction.displayName).lowercased()) of the focused tile"
        )
        return true
      }
      focusDemoWindow(target, in: block, state: &state)
      followDemoFocusIfEnabled(state: &state)
      state.practices.insert(.focus)
      state.demoActionResult = String(
        localized: "Focused the \(String(localized: direction.displayName).lowercased()) neighbour"
      )

    case .fullscreen:
      var fullscreen = demoFullscreenSlots(in: block, state: state)
      let zoomingIn = !fullscreen.contains(selected)
      if zoomingIn {
        fullscreen.insert(selected)
      } else {
        fullscreen.remove(selected)
      }
      setDemoFullscreenSlots(fullscreen, in: block, state: &state)
      state.practices.insert(.fullscreen)
      state.demoActionResult =
        if zoomingIn {
          String(localized: "Zoomed the focused window")
        } else if fullscreen.isEmpty {
          String(localized: "Restored the split tree")
        } else {
          String(localized: "Restored the focused window")
        }

    case .orientation:
      let updated = tree.togglingSplit(at: selected)
      guard updated != tree else {
        state.demoActionResult = String(
          localized: "A single root tile has no parent split to flip"
        )
        return true
      }
      setDemoTree(updated, in: block, state: &state)
      state.practices.insert(.orientation)
      state.demoActionResult = String(localized: "Flipped the focused tile's parent split")

    case .resize(let delta):
      let updated = tree.resizing(window: selected, delta: delta)
      guard updated != tree else {
        state.demoActionResult = String(localized: "No vertical split owns the focused tile")
        return true
      }
      setDemoTree(updated, in: block, state: &state)
      state.practices.insert(.resize)
      state.demoActionResult = delta > 0
        ? String(localized: "Grew the focused window by one step")
        : String(localized: "Shrank the focused window by one step")

    case .swap(let direction):
      let hadNeighbor = tree.directionalNeighbor(
        of: selected,
        direction: direction,
        in: Self.demoWorkArea,
        gap: CGFloat(state.draft.settings.layout.gapInner),
        focusOrder: slots,
      ) != nil
      let updated = tree.applyingDirectionalSwap(
        window: selected,
        direction: direction,
        in: Self.demoWorkArea,
        gap: CGFloat(state.draft.settings.layout.gapInner),
        focusOrder: slots,
      )
      guard updated != tree else {
        state.demoActionResult = tree.windows.count <= 1
          ? String(localized: "A single root tile cannot swap or warp")
          : String(
            localized:
            "No neighbour there · the parent split already points \(String(localized: direction.displayName).lowercased())"
          )
        return true
      }
      setDemoTree(updated, in: block, state: &state)
      setDemoSelection(selected, in: block, state: &state)
      followDemoFocusIfEnabled(state: &state)
      state.practices.insert(.swap)
      state.demoActionResult = hadNeighbor
        ? String(
          localized:
          "Swapped with the \(String(localized: direction.displayName).lowercased()) neighbour"
        )
        : String(
          localized:
          "No neighbour there · warped the parent split \(String(localized: direction.displayName).lowercased())"
        )
    }
    return true
  }

  private func demoTilingCommand(for shortcut: HotKeyAction) -> OnboardingDemoCommand? {
    switch shortcut {
    case .focusLeft: .focus(.west)
    case .focusRight: .focus(.east)
    case .focusUp: .focus(.north)
    case .focusDown: .focus(.south)
    case .cycleNextWindow: .cycle(.next)
    case .cyclePreviousWindow: .cycle(.previous)
    case .swapLeft: .swap(.west)
    case .swapRight: .swap(.east)
    case .swapUp: .swap(.north)
    case .swapDown: .swap(.south)
    case .resizeGrow: .resize(delta: 0.05)
    case .resizeShrink: .resize(delta: -0.05)
    case .toggleOrientation: .orientation
    case .toggleFullscreen: .fullscreen
    case .balance: .balance
    case .resetLayout: .resetLayout
    default: nil
    }
  }

  private func cycleCandidates(
    byWindow: Bool,
    focusedBlock: OnboardingDemoBlock,
    state: State,
  ) -> [(block: OnboardingDemoBlock, slot: SlotID)] {
    let blocks: [OnboardingDemoBlock] = state.demoBorrowed
      ? [.host, .borrowed]
      : [focusedBlock]
    let windows = blocks.flatMap { block in
      (demoTree(for: block, state: state)?.windows ?? []).map {
        (block: block, slot: $0)
      }
    }
    guard !byWindow else { return windows }
    var seen = Set<String>()
    let representatives = windows.filter { seen.insert($0.slot.bundleId).inserted }
    return representatives.map { representative in
      guard
        let workspaceID = demoWorkspaceID(for: representative.block, state: state),
        let tree = demoTree(for: representative.block, state: state)
      else { return representative }
      let recent = state.demoWindowMRU[workspaceID] ?? []
      let slot = recent.first(where: {
        $0.bundleId == representative.slot.bundleId && tree.windows.contains($0)
      }) ?? representative.slot
      return (block: representative.block, slot: slot)
    }
  }

  private func crossDemoBlockFocus(
    from slot: SlotID,
    in block: OnboardingDemoBlock,
    direction: BSPDirection,
    state: State,
  ) -> (block: OnboardingDemoBlock, slot: SlotID)? {
    guard state.demoBorrowed else { return nil }
    let directionEdge: BorrowEdge =
      switch direction {
      case .east: .right
      case .west: .left
      case .north: .top
      case .south: .bottom
      }
    let targetBlock: OnboardingDemoBlock
    switch block {
    case .host:
      guard directionEdge == state.demoEffectiveBorrowEdge else { return nil }
      targetBlock = .borrowed

    case .borrowed:
      guard directionEdge == state.demoEffectiveBorrowEdge.opposite else { return nil }
      targetBlock = .host
    }
    guard
      let sourceTree = demoTree(for: block, state: state),
      let targetTree = demoTree(for: targetBlock, state: state),
      !targetTree.windows.isEmpty
    else { return nil }

    let frames = demoBorrowedFrames(state: state)
    let sourceRect = block == .host ? frames.host : frames.visitor
    let targetRect = targetBlock == .host ? frames.host : frames.visitor
    let gap = CGFloat(state.draft.settings.layout.gapInner)
    let sourceCenter = sourceTree.frames(in: sourceRect, gap: gap)[slot]
      .map { CGPoint(x: $0.midX, y: $0.midY) }
      ?? CGPoint(x: sourceRect.midX, y: sourceRect.midY)
    let target = targetTree.frames(in: targetRect, gap: gap).min {
      hypot($0.value.midX - sourceCenter.x, $0.value.midY - sourceCenter.y)
        < hypot($1.value.midX - sourceCenter.x, $1.value.midY - sourceCenter.y)
    }?.key
    return target.map { (targetBlock, $0) }
  }

  private func demoBorrowedFrames(
    state: State
  ) -> (host: CGRect, visitor: CGRect) {
    let bounds = Self.demoWorkArea
    let gap = CGFloat(state.draft.settings.layout.gapInner)
    let fraction = CGFloat(min(0.7, max(0.3, state.demoEffectiveBorrowFraction)))
    switch state.demoEffectiveBorrowEdge {
    case .left:
      let visitorWidth = (bounds.width - gap) * fraction
      return (
        CGRect(
          x: bounds.minX + visitorWidth + gap,
          y: bounds.minY,
          width: bounds.width - visitorWidth - gap,
          height: bounds.height,
        ),
        CGRect(x: bounds.minX, y: bounds.minY, width: visitorWidth, height: bounds.height),
      )

    case .right:
      let visitorWidth = (bounds.width - gap) * fraction
      return (
        CGRect(
          x: bounds.minX,
          y: bounds.minY,
          width: bounds.width - visitorWidth - gap,
          height: bounds.height,
        ),
        CGRect(
          x: bounds.maxX - visitorWidth,
          y: bounds.minY,
          width: visitorWidth,
          height: bounds.height,
        ),
      )

    case .top:
      let visitorHeight = (bounds.height - gap) * fraction
      return (
        CGRect(
          x: bounds.minX,
          y: bounds.minY + visitorHeight + gap,
          width: bounds.width,
          height: bounds.height - visitorHeight - gap,
        ),
        CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: visitorHeight),
      )

    case .bottom:
      let visitorHeight = (bounds.height - gap) * fraction
      return (
        CGRect(
          x: bounds.minX,
          y: bounds.minY,
          width: bounds.width,
          height: bounds.height - visitorHeight - gap,
        ),
        CGRect(
          x: bounds.minX,
          y: bounds.maxY - visitorHeight,
          width: bounds.width,
          height: visitorHeight,
        ),
      )
    }
  }

  private func cycleGestureWindow(offset: Int, state: inout State) {
    let count = state.gestureDemoApps.count
    guard count > 1 else { return }
    let current = state.demoGestureWindowIndex.clamped(to: 0 ... (count - 1))
    state.demoGestureWindowIndex = (current + offset + count) % count
    state.demoActionResult = offset > 0
      ? String(localized: "Cycled to the next window")
      : String(localized: "Cycled to the previous window")
  }

  private func beginDemoBorrow(
    workspaceID: Workspace.ID,
    state: inout State,
  ) -> Bool {
    guard
      let workspace = state.activeWorkspaces.first(where: { $0.id == workspaceID }),
      workspaceID != state.demoActiveWorkspaceID
    else { return false }

    let repeatsActiveBorrow = state.demoBorrowed && state.demoBorrowWorkspaceID == workspaceID
    if !state.demoBorrowed || repeatsActiveBorrow {
      state.demoBorrowWorkspaceID = workspaceID
    }
    if
      repeatsActiveBorrow,
      state.draft.settings.switching.toggleBorrowOnRepeat
    {
      dismissDemoBorrow(state: &state)
      state.practices.insert(.borrowDismiss)
      state.demoActionResult = String(localized: "Repeated summon dismissed \(workspace.name)")
      return true
    }

    if let edge = workspace.borrowEdge ?? state.draft.settings.switching.borrowDefaultEdge {
      performDemoBorrow(workspaceID: workspaceID, edge: edge, state: &state)
    } else {
      state.demoBorrowPendingWorkspaceID = workspaceID
      state.demoActionResult = String(localized: "Choose where \(workspace.name) should dock")
    }
    return true
  }

  private func performDemoBorrow(
    workspaceID: Workspace.ID,
    edge: BorrowEdge,
    state: inout State,
  ) {
    guard let workspace = state.activeWorkspaces.first(where: { $0.id == workspaceID }) else {
      return
    }
    state.demoBorrowWorkspaceID = workspaceID
    state.demoBorrowPendingWorkspaceID = nil
    state.demoBorrowEdge = edge
    state.demoBorrowed = true
    syncDemoBorrowLayout(state: &state)
    if
      let tree = state.demoBorrowLayoutTree,
      let selected = (state.demoWindowMRU[workspaceID] ?? [])
        .first(where: { tree.windows.contains($0) }) ?? state.demoBorrowSelectedSlot
    {
      focusDemoWindow(selected, in: .borrowed, state: &state)
      followDemoFocusIfEnabled(state: &state)
      if !state.demoFocusSettings.mouseFollowsFocus {
        state.demoPointerBlock = .host
      }
    }
    state.practices.insert(.borrow)
    state.demoActionResult = String(
      localized: "Borrowed \(workspace.name) on the \(String(localized: edge.displayName))"
    )
  }

  private func dismissDemoBorrow(state: inout State) {
    state.demoBorrowed = false
    state.demoBorrowEdge = nil
    state.demoBorrowPendingWorkspaceID = nil
    state.demoFocusedBlock = .host
    if state.demoFocusSettings.mouseFollowsFocus {
      followDemoFocusIfEnabled(state: &state)
    } else if state.demoPointerBlock == .borrowed {
      state.demoPointerBlock = .host
      state.demoPointerLocation = nil
    }
  }

  private func toggleDemoFloating(state: inout State) {
    guard
      let workspaceID = state.demoActiveWorkspaceID,
      let slot = state.demoPrimarySlot,
      let app = state.demoAppBySlot[slot]
    else { return }
    let nowFloating = state.draft.toggleFloating(
      bundleId: slot.bundleId,
      name: app.name,
      in: workspaceID,
    )
    state.demoLayoutMode = nowFloating ? .floating : .tiled
    state.practices.insert(nowFloating ? .floating : .tiledHandling)
    state.demoActionResult = nowFloating
      ? String(localized: "Floating \(app.name) above the split tree")
      : String(localized: "Returned \(app.name) to the split tree")
  }

  private func assignApp(
    _ bundleID: String,
    to destination: OnboardingAppDestination,
    from source: Workspace.ID? = nil,
    state: inout State,
  ) -> Bool {
    guard let app = state.allKnownApps.first(where: { $0.bundleIdentifier == bundleID }) else {
      return false
    }
    return assignApp(app, to: destination, from: source, state: &state)
  }

  private func assignApp(
    _ app: MacApp,
    to destination: OnboardingAppDestination,
    from source: Workspace.ID? = nil,
    state: inout State,
  ) -> Bool {
    let bundleID = app.bundleIdentifier
    if case .workspace(let id) = destination {
      guard let target = state.activeProfile?.workspaces[id: id], id != source else { return false }
      if source == nil, target.apps.contains(where: { $0.bundleIdentifier == bundleID }) {
        return false
      }
    }
    let existingAssignment = source.flatMap { id in
      state.activeProfile?.workspaces[id: id]?.apps.first { $0.bundleIdentifier == bundleID }
    }
    guard source == nil || existingAssignment != nil else { return false }
    let existingShared = state.draft.sharedApps.first { $0.bundleIdentifier == bundleID }
    // The app can already be in several workspaces. An edit from a
    // particular row owns only that membership. Shared Apps are global.
    if destination == .shared {
      for index in state.draft.profiles.indices {
        for id in state.draft.profiles[index].workspaces.ids {
          state.draft.profiles[index].workspaces[id: id]?.apps.removeAll { $0.bundleIdentifier == bundleID }
        }
      }
    } else if let source {
      state.draft.mutateWorkspace(source) { $0.apps.removeAll { $0.bundleIdentifier == bundleID } }
    } else if
      destination == .unassigned && existingShared == nil,
      case .workspace(let current) = state.destination(for: bundleID)
    {
      state.draft.mutateWorkspace(current) { $0.apps.removeAll { $0.bundleIdentifier == bundleID } }
    }
    if source == nil || destination == .shared {
      state.draft.sharedApps.removeAll { $0.bundleIdentifier == bundleID }
    }
    switch destination {
    case .unassigned:
      break
    case .shared:
      state.draft.sharedApps.append(existingShared ?? SharedApp(app))
    case .workspace(let id):
      let assignment = existingAssignment ?? AppAssignment(app, autoOpen: state.isLiveSetup)
      state.draft.mutateWorkspace(id) { workspace in
        if !workspace.apps.contains(where: { $0.bundleIdentifier == bundleID }) {
          workspace.apps.append(assignment)
        }
      }
    }
    return true
  }

  private func activateDemoWorkspace(
    _ workspaceID: Workspace.ID,
    state: inout State,
  ) -> Bool {
    guard state.normalWorkspaces.contains(where: { $0.id == workspaceID }) else { return false }
    if state.demoActiveWorkspaceID != workspaceID {
      state.demoPreviousWorkspaceID = state.demoActiveWorkspaceID
    }
    state.demoActiveWorkspaceID = workspaceID
    state.demoGestureWindowIndex = 0
    state.demoActionResult = String(localized: "Activated \(state.workspaceName(workspaceID))")
    syncDemoLayout(state: &state)
    state.demoFocusedBlock = .host
    if let selected = state.demoSelectedSlot {
      focusDemoWindow(selected, in: .host, state: &state)
    }
    followDemoFocusIfEnabled(state: &state)
    return true
  }

  private func followDemoFocusIfEnabled(state: inout State) {
    let block = state.demoBorrowed ? state.demoFocusedBlock : .host
    guard
      state.step == .focusAndCycling,
      state.demoFocusSettings.mouseFollowsFocus,
      let selected = demoSelection(in: block, state: state),
      let target = demoPointerTarget(for: selected, in: block, state: state)
    else { return }
    state.demoPointerBlock = block
    state.demoPointerLocation = target
    state.practices.insert(.mouseFollowsFocus)
  }

  private func demoPointerTarget(
    for slot: SlotID,
    in block: OnboardingDemoBlock,
    state: State,
  ) -> OnboardingDemoPoint? {
    guard let tree = demoTree(for: block, state: state) else { return nil }
    let fullscreen = demoFullscreenSlots(in: block, state: state)
    if fullscreen.contains(slot) {
      return OnboardingDemoPoint(x: 0.5, y: 0.5)
    }
    if block == .host, state.demoPrimarySlot == slot {
      switch state.demoLayoutMode {
      case .floating:
        return OnboardingDemoPoint(x: 0.81, y: 0.25)
      case .unmanaged:
        return OnboardingDemoPoint(x: 0.5, y: 0.9)
      case .tiled:
        break
      }
    }

    let outerGap = CGFloat(state.draft.settings.layout.gapOuter)
    let contentBounds = Self.demoWorkArea.insetBy(dx: outerGap, dy: outerGap)
    let baseTree =
      if
        block == .host,
        let primarySlot = state.demoPrimarySlot,
        state.demoLayoutMode != .tiled
      {
        tree.removing(primarySlot)
      } else {
        tree
      }
    let layoutTree = baseTree?.removingAll(fullscreen)
    guard
      let region = layoutTree?.leafRegions(
        in: contentBounds,
        gap: CGFloat(state.draft.settings.layout.gapInner),
      )
      .first(where: { $0.leaf.topWindow == slot })
    else { return nil }
    return OnboardingDemoPoint(
      x: region.rect.midX / Self.demoWorkArea.width,
      y: region.rect.midY / Self.demoWorkArea.height,
    )
  }

  private func adjacentDemoWorkspaceID(
    offset: Int,
    state: State,
  ) -> Workspace.ID? {
    let workspaces = state.normalWorkspaces
    guard !workspaces.isEmpty else { return nil }
    let current = state.demoActiveWorkspaceID
      .flatMap { id in workspaces.firstIndex(where: { $0.id == id }) }
      ?? -1
    let runningBundleIDs = Set(state.runningApps.map(\.bundleIdentifier))
    var index = current
    for _ in 0 ..< workspaces.count {
      let proposed = index + offset
      if state.draft.settings.switching.loop {
        index = (proposed + workspaces.count) % workspaces.count
      } else {
        guard proposed >= 0, proposed < workspaces.count else { return nil }
        index = proposed
      }
      let candidate = workspaces[index]
      if state.draft.settings.switching.skipEmpty {
        let hasRunningApp = candidate.apps.contains {
          runningBundleIDs.contains($0.bundleIdentifier)
        }
        if !hasRunningApp {
          continue
        }
      }
      return candidate.id
    }
    return nil
  }

  @discardableResult
  private func switchDemoWorkspace(offset: Int, state: inout State) -> Bool {
    guard let next = adjacentDemoWorkspaceID(offset: offset, state: state) else {
      state.demoActionResult = offset > 0
        ? String(localized: "No eligible next workspace")
        : String(localized: "No eligible previous workspace")
      return false
    }
    return activateDemoWorkspace(next, state: &state)
  }

}

extension BSPDirection {
  fileprivate var displayName: LocalizedStringResource {
    switch self {
    case .west: "Left"
    case .east: "Right"
    case .north: "Up"
    case .south: "Down"
    }
  }
}

extension OnboardingStep {
  public static let setupSteps: [Self] = [.welcome, .workspaces, .switching, .finish]
  public static let optionalSteps: [Self] = [.tiling, .borrow, .floating, .focusAndCycling, .environment, .controlsAndAutomation]

  public var index: Int {
    Self.allCases.firstIndex(of: self) ?? 0
  }

  public var next: Self? {
    let route = Self.setupSteps.contains(self) ? Self.setupSteps : Self.optionalSteps
    guard let position = route.firstIndex(of: self) else { return nil }
    return route.dropFirst(position + 1).first
  }

  public var previous: Self? {
    let route = Self.setupSteps.contains(self) ? Self.setupSteps : Self.optionalSteps
    guard let position = route.firstIndex(of: self) else { return nil }
    return route.prefix(position).last
  }
}
