// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import Dependencies
import DependenciesMacros
import Foundation
import FoundationModels
import os
import TOML

// MARK: - OnboardingRecommendationAvailability

public enum OnboardingRecommendationAvailability: Equatable, Sendable {
  case available
  case unavailable(LocalizedStringResource)
}

// MARK: - OnboardingRecommendation

public struct OnboardingRecommendation: Equatable, Sendable {

  // MARK: Lifecycle

  public init(
    workspaces: [SuggestedWorkspace],
    assignments: [Assignment],
    sharedBundleIdentifiers: [String] = [],
    workspaceChains: [[String]] = [],
  ) {
    self.workspaces = workspaces
    self.assignments = assignments
    self.sharedBundleIdentifiers = sharedBundleIdentifiers
    self.workspaceChains = workspaceChains
  }

  // MARK: Public

  public struct SuggestedWorkspace: Equatable, Sendable {

    // MARK: Lifecycle

    public init(
      name: String,
      kind: WorkspaceKind,
      symbolIconName: String? = nil,
      displayName: String? = nil,
      stackGroups: [[String]] = [],
      floatingBundleIdentifiers: [String] = [],
    ) {
      self.name = name
      self.kind = kind
      self.symbolIconName = symbolIconName
      self.displayName = displayName
      self.stackGroups = stackGroups
      self.floatingBundleIdentifiers = floatingBundleIdentifiers
    }

    // MARK: Public

    public var name: String
    public var kind: WorkspaceKind
    public var symbolIconName: String?
    public var displayName: String?
    /// Groups of tiled bundle identifiers whose windows share one tile.
    /// A 1-app group stacks multiple windows of that single app in one tile;
    /// a 2+ app group stacks companion apps together.
    public var stackGroups: [[String]]
    public var floatingBundleIdentifiers: [String]

  }

  public struct Assignment: Equatable, Sendable {
    public init(bundleIdentifier: String, workspaceName: String?) {
      self.bundleIdentifier = bundleIdentifier
      self.workspaceName = workspaceName
    }

    public var bundleIdentifier: String
    public var workspaceName: String?
  }

  public var workspaces: [SuggestedWorkspace]
  public var assignments: [Assignment]
  public var sharedBundleIdentifiers: [String]
  /// Pairs/groups of normal workspace names that switch together across displays.
  public var workspaceChains: [[String]]

}

// MARK: - OnboardingRecommendationContext

public struct OnboardingRecommendationContext: Equatable, Sendable {

  // MARK: Lifecycle

  public init(
    role: String,
    recurringWork: String,
    contextStyle: OnboardingContextStyle,
    prefersScratchpads: Bool,
    displays: [OnboardingRecommendationDisplay],
    userSelectedApps: Bool = false,
    selectedDecisions: [OnboardingAppDecision] = [],
    selectedHabits: Set<OnboardingWorkflowHabit> = [],
    openWindowCountsByBundleID: [String: Int] = [:],
    openWindowsByBundleID: [String: [OnboardingOpenWindowInfo]] = [:],
  ) {
    self.role = role
    self.recurringWork = recurringWork
    self.contextStyle = contextStyle
    self.prefersScratchpads = prefersScratchpads
    self.displays = displays
    self.userSelectedApps = userSelectedApps
    self.selectedDecisions = selectedDecisions
    self.selectedHabits = selectedHabits
    self.openWindowCountsByBundleID = openWindowCountsByBundleID
    self.openWindowsByBundleID = openWindowsByBundleID
  }

  // MARK: Public

  public var role: String
  public var recurringWork: String
  public var contextStyle: OnboardingContextStyle
  public var prefersScratchpads: Bool
  public var displays: [OnboardingRecommendationDisplay]
  public var userSelectedApps: Bool
  public var selectedDecisions: [OnboardingAppDecision]
  public var selectedHabits: Set<OnboardingWorkflowHabit>
  /// Number of standard windows currently open per app bundle identifier.
  public var openWindowCountsByBundleID: [String: Int]
  /// Size and display placement of currently open windows per app bundle identifier.
  public var openWindowsByBundleID: [String: [OnboardingOpenWindowInfo]]

  public var effectiveOpenWindowCountsByBundleID: [String: Int] {
    var counts = openWindowCountsByBundleID
    for (bundleID, windows) in openWindowsByBundleID where !windows.isEmpty {
      counts[bundleID] = max(counts[bundleID] ?? 0, windows.count)
    }
    return counts
  }

}

// MARK: - OnboardingOpenWindowInfo

public struct OnboardingOpenWindowInfo: Equatable, Sendable {
  public init(
    width: Int,
    height: Int,
    displayName: String? = nil,
  ) {
    self.width = width
    self.height = height
    self.displayName = displayName
  }

  public var width: Int
  public var height: Int
  public var displayName: String?
}

// MARK: - OnboardingRecommendationDisplay

public struct OnboardingRecommendationDisplay: Equatable, Sendable {

  // MARK: Lifecycle

  public init(
    name: String,
    usableWidth: Int?,
    usableHeight: Int?,
    isPrimary: Bool,
  ) {
    self.name = name
    self.usableWidth = usableWidth
    self.usableHeight = usableHeight
    self.isPrimary = isPrimary
  }

  // MARK: Public

  public var name: String
  public var usableWidth: Int?
  public var usableHeight: Int?
  public var isPrimary: Bool

  /// Laptop or smaller external displays where 4+ simultaneous tiled windows
  /// quickly become cramped (covers 13"/14"/16" MacBook logical widths up to 1728 pt).
  public var isCompact: Bool {
    guard let usableWidth else { return false }
    return usableWidth <= 1728
  }

}

// MARK: - OnboardingAppDecisionKind

public enum OnboardingAppDecisionKind: String, CaseIterable, Codable, Hashable, Sendable {
  case stackTogether
  case stackOwnWindows
  case pairInWorkspace
  case makeScratchpad
  case makeShared
  case floatAlwaysOnTop

  // MARK: Internal

  var requiresTwoApps: Bool {
    switch self {
    case .stackTogether,
         .pairInWorkspace:
      true
    case .stackOwnWindows,
         .makeScratchpad,
         .makeShared,
         .floatAlwaysOnTop:
      false
    }
  }
}

// MARK: - OnboardingAppDecision

public struct OnboardingAppDecision: Codable, Equatable, Hashable, Identifiable, Sendable {

  // MARK: Lifecycle

  public init(kind: OnboardingAppDecisionKind, bundleIdentifiers: [String]) {
    self.kind = kind
    self.bundleIdentifiers = bundleIdentifiers
  }

  // MARK: Public

  public var kind: OnboardingAppDecisionKind
  public var bundleIdentifiers: [String]

  public var id: String {
    "\(kind.rawValue):\(bundleIdentifiers.joined(separator: "+"))"
  }

  public func promptInstruction(appNameByID: [String: String]) -> String {
    let labels = bundleIdentifiers.map { id in
      if let name = appNameByID[id] {
        return "\(name) (\(id))"
      }
      return id
    }
    switch kind {
    case .stackTogether:
      return "Stack \(labels.joined(separator: " and ")) together in one Stack Group (`stackedBundleIdentifiers`) inside the same workspace."
    case .stackOwnWindows:
      return "Create a single-app Stack Group for \(labels.first ?? "") so multiple windows of \(labels.first ?? "") share one tile instead of splitting the screen."
    case .pairInWorkspace:
      return "Keep \(labels.joined(separator: " and ")) side-by-side inside the same normal workspace."
    case .makeScratchpad:
      return "Put \(labels.first ?? "") in a single-app borrow-only scratchpad (`isScratchpad: true`)."
    case .makeShared:
      return "Put \(labels.first ?? "") in `sharedBundleIdentifiers` as a Shared App visible across every workspace."
    case .floatAlwaysOnTop:
      return "Include \(labels.first ?? "") in `floatingBundleIdentifiers` so it floats Always on Top above tiled windows."
    }
  }

}

// MARK: - OnboardingAppDecisionRequest

public struct OnboardingAppDecisionRequest: Equatable, Sendable {

  // MARK: Lifecycle

  public init(
    role: String,
    selectedActivities: [String],
    selectedHabits: [String],
    selectedHabitSet: Set<OnboardingWorkflowHabit> = [],
    apps: [MacApp],
    displays: [OnboardingRecommendationDisplay],
    existingDecisionIDs: [String] = [],
  ) {
    self.role = role
    self.selectedActivities = selectedActivities
    self.selectedHabits = selectedHabits
    self.selectedHabitSet = selectedHabitSet
    self.apps = apps
    self.displays = displays
    self.existingDecisionIDs = existingDecisionIDs
  }

  // MARK: Public

  public var role: String
  public var selectedActivities: [String]
  public var selectedHabits: [String]
  public var selectedHabitSet: Set<OnboardingWorkflowHabit>
  public var apps: [MacApp]
  public var displays: [OnboardingRecommendationDisplay]
  public var existingDecisionIDs: [String]

}

// MARK: - OnboardingLocalAIAgent

public enum OnboardingLocalAIAgent: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
  case claudeCode
  case codex
  case antigravity

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: String {
    switch self {
    case .claudeCode: "Claude Code"
    case .codex: "Codex"
    case .antigravity: "Antigravity"
    }
  }

  public var executableName: String {
    switch self {
    case .claudeCode: "claude"
    case .codex: "codex"
    case .antigravity: "agy"
    }
  }

  public var companionAppBundleIdentifier: String {
    switch self {
    case .claudeCode: "com.anthropic.claudefordesktop"
    case .codex: "com.openai.codex"
    case .antigravity: "com.google.antigravity"
    }
  }
}

// MARK: - OnboardingLocalAIAgentModelOption

public struct OnboardingLocalAIAgentModelOption: Equatable, Hashable, Identifiable, Sendable {
  public init(id: String, displayName: String) {
    self.id = id
    self.displayName = displayName
  }

  public var id: String
  public var displayName: String
}

// MARK: - OnboardingLocalAIAgentOverride

public struct OnboardingLocalAIAgentOverride: Codable, Equatable, Hashable, Sendable {
  public init(binaryPath: String? = nil, model: String? = nil, effort: String? = nil) {
    self.binaryPath = binaryPath
    self.model = model
    self.effort = effort
  }

  public var binaryPath: String?
  public var model: String?
  public var effort: String?

  public var isEmpty: Bool {
    (binaryPath?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
      && (model?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
      && (effort?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
  }
}

// MARK: - OnboardingLocalAIAgentStatus

public struct OnboardingLocalAIAgentStatus: Equatable, Hashable, Identifiable, Sendable {

  // MARK: Lifecycle

  public init(
    agent: OnboardingLocalAIAgent,
    detectedPath: String? = nil,
    customPath: String? = nil,
    executableIsValid: Bool = true,
    accountState: AccountState = .unknown,
    detectedModel: String? = nil,
    detectedEffort: String? = nil,
    availableModels: [OnboardingLocalAIAgentModelOption] = [],
  ) {
    self.agent = agent
    self.detectedPath = detectedPath
    self.customPath = customPath
    self.executableIsValid = executableIsValid
    self.accountState = accountState
    self.detectedModel = detectedModel
    self.detectedEffort = detectedEffort
    self.availableModels = availableModels
  }

  // MARK: Public

  public enum AccountState: Equatable, Hashable, Sendable {
    case signedIn(String?)
    case customProvider(String)
    case signedOut
    case unknown
  }

  public var agent: OnboardingLocalAIAgent
  public var detectedPath: String?
  public var customPath: String?
  public var executableIsValid: Bool
  public var accountState: AccountState
  public var detectedModel: String?
  public var detectedEffort: String?
  public var availableModels: [OnboardingLocalAIAgentModelOption]

  public var id: OnboardingLocalAIAgent {
    agent
  }

  public var effectivePath: String? {
    let trimmed = customPath?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let trimmed, !trimmed.isEmpty {
      return trimmed
    }
    return detectedPath
  }

  public var isAvailable: Bool {
    executableIsValid && effectivePath != nil
  }

  public var supportedEfforts: [String] {
    switch agent {
    case .claudeCode: ["low", "medium", "high", "xhigh", "max"]
    case .codex: ["low", "medium", "high", "xhigh"]
    case .antigravity: ["none", "low", "medium", "high", "xhigh", "max"]
    }
  }

}

// MARK: - OnboardingRecommendationClient

@DependencyClient
struct OnboardingRecommendationClient: Sendable {
  var availability: @Sendable () -> OnboardingRecommendationAvailability = {
    .unavailable("Apple Intelligence is unavailable right now.")
  }

  var refreshAgentSearchPaths: @Sendable () -> Void
  var detectLocalAgentStatuses: @Sendable (
    _ customPaths: [OnboardingLocalAIAgent: String]
  ) async -> [OnboardingLocalAIAgentStatus] = { _ in
    []
  }

  var inspectLocalAgent: @Sendable (OnboardingLocalAIAgentStatus) async -> OnboardingLocalAIAgentStatus = { $0 }

  var openWindowCounts: @Sendable () async -> [String: Int] = {
    [:]
  }

  var openWindows: @Sendable () async -> [String: [OnboardingOpenWindowInfo]] = {
    [:]
  }

  var chooseLocalAgentExecutable: @Sendable (
    _ agent: OnboardingLocalAIAgent,
    _ currentPath: String?,
  ) async -> String? = { _, _ in
    nil
  }

  var makeExternalPrompt: @Sendable (
    _ apps: [MacApp],
    _ context: OnboardingRecommendationContext,
  ) -> String = { _, _ in "" }

  var parseExternalResponse: @Sendable (
    _ response: String,
    _ apps: [MacApp],
  ) throws -> OnboardingRecommendation = { _, _ in
    throw OnboardingRecommendationError.invalidResponse
  }

  var recommend: @Sendable (
    _ apps: [MacApp],
    _ context: OnboardingRecommendationContext,
  ) async throws -> OnboardingRecommendation

  var recommendWithLocalAgent: @Sendable (
    _ agent: OnboardingLocalAIAgent,
    _ override: OnboardingLocalAIAgentOverride?,
    _ apps: [MacApp],
    _ context: OnboardingRecommendationContext,
  ) async throws -> OnboardingRecommendation = { _, _, _, _ in
    throw OnboardingRecommendationError.unavailable
  }

  var suggestAppDecisions: @Sendable (
    _ request: OnboardingAppDecisionRequest
  ) async throws -> [OnboardingAppDecision] = { _ in [] }
}

// MARK: DependencyKey

extension OnboardingRecommendationClient: DependencyKey {
  static let liveValue = OnboardingRecommendationClient(
    availability: {
      guard #available(macOS 26.0, *) else {
        return .unavailable("Requires macOS 26 or later.")
      }
      switch SystemLanguageModel.default.availability {
      case .available:
        return .available
      case .unavailable(.deviceNotEligible):
        return .unavailable("This Mac does not support Apple Intelligence.")
      case .unavailable(.appleIntelligenceNotEnabled):
        return .unavailable("Turn on Apple Intelligence in System Settings.")
      case .unavailable(.modelNotReady):
        return .unavailable("The on-device model is still preparing.")
      @unknown default:
        return .unavailable("Apple Intelligence is unavailable right now.")
      }
    },
    refreshAgentSearchPaths: { agentPaths.invalidate() },
    detectLocalAgentStatuses: { customPaths in
      await detectInstalledLocalAIAgentStatuses(customPaths: customPaths)
    },
    inspectLocalAgent: { status in await inspectInstalledLocalAgent(status) },
    openWindowCounts: {
      await collectOpenWindowsByBundleID().mapValues(\.count)
    },
    openWindows: {
      await collectOpenWindowsByBundleID()
    },
    chooseLocalAgentExecutable: { agent, currentPath in
      await MainActor.run {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose \(agent.displayName) Binary")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.resolvesAliases = false
        if
          let currentPath,
          !currentPath.isEmpty
        {
          panel.directoryURL = URL(fileURLWithPath: currentPath).deletingLastPathComponent()
        } else {
          panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)
        }
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return url.path
      }
    },
    makeExternalPrompt: { apps, context in
      externalRecommendationPrompt(apps: apps, context: context)
    },
    parseExternalResponse: { response, apps in
      guard let data = extractedJSONObject(from: response).data(using: .utf8) else {
        throw OnboardingRecommendationError.invalidResponse
      }
      let decoded = try JSONDecoder().decode(ExternalWorkspaceRecommendations.self, from: data)
      return try validatedRecommendation(
        decoded.workspaces.map { workspace in
          var groups = workspace.stackGroups?.map(\.bundleIdentifiers) ?? []
          if let legacyStacked = workspace.stackedBundleIdentifiers, !legacyStacked.isEmpty {
            groups.append(legacyStacked)
          }
          return ProposedWorkspace(
            name: workspace.name,
            isScratchpad: workspace.kind == .scratchpad,
            bundleIdentifiers: workspace.bundleIdentifiers,
            symbolIconName: workspace.symbolIconName,
            displayName: workspace.displayName,
            stackGroups: groups,
            floatingBundleIdentifiers: workspace.floatingBundleIdentifiers ?? [],
          )
        },
        sharedBundleIdentifiers: decoded.sharedBundleIdentifiers ?? [],
        workspaceChains: decoded.workspaceChains ?? [],
        apps: apps,
        prefersScratchpads: true,
      )
    },
    recommend: { apps, context in
      guard #available(macOS 26.0, *) else {
        throw OnboardingRecommendationError.unavailable
      }
      guard SystemLanguageModel.default.isAvailable else {
        throw OnboardingRecommendationError.unavailable
      }

      let candidateApps = filteredCandidateApps(from: apps, context: context)
      var enrichedContext = context
      if enrichedContext.openWindowsByBundleID.isEmpty {
        enrichedContext.openWindowsByBundleID = await collectOpenWindowsByBundleID()
      }
      enrichedContext.openWindowCountsByBundleID = enrichedContext.effectiveOpenWindowCountsByBundleID
      let session = LanguageModelSession(
        model: .default,
        instructions: recommendationInstructions(
          userSelectedApps: enrichedContext.userSelectedApps,
          multiDisplay: enrichedContext.displays.count > 1,
        ),
      )
      let response = try await session.respond(
        to: recommendationRequest(
          appList: recommendationAppList(
            candidateApps,
            openWindowCounts: enrichedContext.openWindowCountsByBundleID,
            openWindows: enrichedContext.openWindowsByBundleID,
          ),
          context: enrichedContext,
        ),
        generating: GeneratedWorkspaceRecommendations.self,
      )
      let validated = try validatedRecommendation(
        response.content.workspaces.map { workspace in
          let groups = workspace.stackedBundleIdentifiers.isEmpty ? [] : [workspace.stackedBundleIdentifiers]
          return ProposedWorkspace(
            name: workspace.name,
            isScratchpad: workspace.isScratchpad,
            bundleIdentifiers: workspace.bundleIdentifiers,
            symbolIconName: workspace.symbol.rawValue,
            displayName: workspace.displayName.isEmpty ? nil : workspace.displayName,
            stackGroups: groups,
            floatingBundleIdentifiers: workspace.floatingBundleIdentifiers,
          )
        },
        sharedBundleIdentifiers: response.content.sharedBundleIdentifiers,
        apps: apps,
        prefersScratchpads: enrichedContext.prefersScratchpads,
      )
      return reconcileRecommendation(validated, apps: candidateApps, context: enrichedContext)
    },
    recommendWithLocalAgent: { agent, override, apps, context in
      let candidateApps = filteredCandidateApps(from: apps, context: context)
      var enrichedContext = context
      if enrichedContext.openWindowsByBundleID.isEmpty {
        enrichedContext.openWindowsByBundleID = await collectOpenWindowsByBundleID()
      }
      enrichedContext.openWindowCountsByBundleID = enrichedContext.effectiveOpenWindowCountsByBundleID
      let prompt = externalRecommendationPrompt(apps: candidateApps, context: enrichedContext)
      let rawResponse = try await runLocalAIAgentRecommendation(
        agent: agent,
        override: override,
        prompt: prompt,
      )
      guard let data = extractedJSONObject(from: rawResponse).data(using: .utf8) else {
        throw OnboardingRecommendationError.cliInvalidResponse(agent: agent)
      }
      let decoded: ExternalWorkspaceRecommendations
      do {
        decoded = try JSONDecoder().decode(ExternalWorkspaceRecommendations.self, from: data)
      } catch {
        throw OnboardingRecommendationError.cliInvalidResponse(agent: agent)
      }
      let validated = try validatedRecommendation(
        decoded.workspaces.map { workspace in
          var groups = workspace.stackGroups?.map(\.bundleIdentifiers) ?? []
          if let legacyStacked = workspace.stackedBundleIdentifiers, !legacyStacked.isEmpty {
            groups.append(legacyStacked)
          }
          return ProposedWorkspace(
            name: workspace.name,
            isScratchpad: workspace.kind == .scratchpad,
            bundleIdentifiers: workspace.bundleIdentifiers,
            symbolIconName: workspace.symbolIconName,
            displayName: workspace.displayName,
            stackGroups: groups,
            floatingBundleIdentifiers: workspace.floatingBundleIdentifiers ?? [],
          )
        },
        sharedBundleIdentifiers: decoded.sharedBundleIdentifiers ?? [],
        workspaceChains: decoded.workspaceChains ?? [],
        apps: apps,
        prefersScratchpads: context.prefersScratchpads,
      )
      return reconcileRecommendation(validated, apps: candidateApps, context: context)
    },
    suggestAppDecisions: { request in
      guard #available(macOS 26.0, *) else {
        throw OnboardingRecommendationError.unavailable
      }
      guard SystemLanguageModel.default.isAvailable else {
        throw OnboardingRecommendationError.unavailable
      }
      let candidateApps = request.apps.filter { !ambientSystemNoiseBundleIDs.contains($0.bundleIdentifier) }
      let appsForPrompt = candidateApps.isEmpty ? request.apps : candidateApps
      guard appsForPrompt.count >= 2 else { return [] }

      let session = LanguageModelSession(
        model: .default,
        instructions: appDecisionInstructions,
      )
      let response = try await session.respond(
        to: appDecisionPrompt(request, appList: recommendationAppList(appsForPrompt)),
        generating: GeneratedAppDecisions.self,
      )
      return validatedAppDecisions(
        response.content.decisions.map {
          OnboardingAppDecision(
            kind: $0.kind.domainKind,
            bundleIdentifiers: $0.bundleIdentifiers,
          )
        },
        apps: appsForPrompt,
        excluding: Set(request.existingDecisionIDs),
        selectedHabits: request.selectedHabitSet,
      )
    },
  )

  static let testValue = OnboardingRecommendationClient(
    availability: { .unavailable("Apple Intelligence is unavailable right now.") },
    refreshAgentSearchPaths: { },
    detectLocalAgentStatuses: { _ in [] },
    inspectLocalAgent: { $0 },
    openWindowCounts: { [:] },
    openWindows: { [:] },
    chooseLocalAgentExecutable: { _, _ in nil },
    makeExternalPrompt: { _, _ in "" },
    parseExternalResponse: { _, _ in throw OnboardingRecommendationError.invalidResponse },
    recommend: { _, _ in throw OnboardingRecommendationError.unavailable },
    recommendWithLocalAgent: { _, _, _, _ in throw OnboardingRecommendationError.unavailable },
    suggestAppDecisions: { _ in [] },
  )
}

extension DependencyValues {
  var onboardingRecommendations: OnboardingRecommendationClient {
    get { self[OnboardingRecommendationClient.self] }
    set { self[OnboardingRecommendationClient.self] = newValue }
  }
}

// MARK: - Recommendation Contract

private func recommendationInstructions(
  userSelectedApps: Bool,
  multiDisplay: Bool = false,
) -> String {
  let unmanagedLine =
    if userSelectedApps {
      "- Coverage rule: The person explicitly picked every app in the list. Place EVERY listed app into an appropriate workspace, scratchpad, or Shared Apps. Never silently drop user-selected apps, and never output an empty workspace."
    } else {
      "- Unmanaged (omitted): apps left out of every workspace. Leaving ambient or single-purpose utilities unmanaged is healthy. Never output an empty workspace."
    }
  let displayLine =
    if multiDisplay {
      "- Multi-display placement (`displayName`): This Mac has multiple displays. Assign each normal workspace a connected display name (primary display for deep focus like coding/design; secondary display for communication, docs, calendar, or reference). Leave `displayName` empty on scratchpads because scratchpads borrow onto whichever display is active."
    } else {
      "- Single display: Leave `displayName` empty."
    }
  return """
    You configure Tatami, a macOS task-context manager that organizes apps into durable workspaces.

    How Tatami works (philosophy & features):
    - Tatami manages one native macOS Desktop per display (never extra Spaces). Switching workspaces instantly shows the target workspace's apps, tiles them automatically in a BSP split, and hides apps from other workspaces.
    - Normal workspace: a durable task context of 1 to 4 apps that genuinely belong on screen together, with the primary/main app listed FIRST. Any normal workspace can also be Borrowed temporarily beside another workspace.
    - Stack Groups: inside a normal workspace, stack 2+ closely related companion apps into one shared tile (switched with Option-Tab) so the primary app keeps a wide half of the screen, OR put a single multi-window app (especially an app listed with 2+ open windows, like an IDE, browser, terminal, or AI chat) in its own Stack Group (`[["bundle.id"]]`) so all of its windows share one tile instead of splitting the screen.
    - Scratchpad (`isScratchpad: true`): a borrow-only single-app side context that stays out of normal workspace cycling and slides beside the current workspace for quick checks. Create one whenever requested or ergonomically helpful for a quick-glance tool.
    - Shared Apps (`sharedBundleIdentifiers`): apps that follow you across every workspace (never hidden on switch). Keep empty unless requested.
    - Always on Top (`floatingBundleIdentifiers`): an app inside a workspace that floats above tiled windows without splitting the layout (such as quick notes). Keep empty unless requested.
    \(displayLine)
    \(unmanagedLine)

    Naming rules:
    - Keep every workspace name very short (1 to 2 words, ideally under 16 characters) for the macOS menu bar.
    - Match the language of the person's selected tags or note (concise Korean when Korean; concise English when English).
    - Never repeat a shared prefix, job title, or filler words like "Workspace", "Context", "Mode", "작업실", "중심", or "사이드".

    Placement rules:
    - Use only exact bundle identifiers supplied in the prompt, assigning each app AT MOST ONCE across all workspaces and Shared Apps. Never repeat the same bundle identifier in two workspaces.
    - Match each app strictly to its role:
      * coding-ide, terminal, ai-assistant -> coding/development workspace
      * design, document-viewer -> design/review workspace
      * team-messaging, messaging, email -> communication workspace (or a single-app scratchpad)
      * notes-docs -> writing/docs workspace
      * calendar-tasks -> planning/schedule workspace (or a single-app scratchpad)
      * web-browser -> research workspace, primary workspace companion, or Shared Apps when requested
    - Never put messaging apps into a coding workspace, and never invent a generic "Utilities" or "Finance" workspace unless requested.
    - Infer each app's likely interaction shape from its name, bundle identifier, role tag, system category, and the person's work: sustained canvas or quick glance, dense reading or compact control, foreground task or background utility.
    - Treat the connected display count and usable logical dimensions as real composition constraints.
    - Use each app's currently open window sizes and display placement (when listed) as strong evidence of how the person actually works: prefer keeping apps on the display they already occupy when sensible, treat compact/narrow windows (for example ~400–600 pt wide) as strong scratchpad or companion candidates, and give wide/full-screen windows primary room.
    - Compact-display tile budget (IMPORTANT): on any compact display (usable width <= 1728 pt or height <= 1117 pt), estimate how many tiled windows will appear on screen at the same time from each running app's open window count (`N open windows`, or 1 if not listed):
      * Each unstacked tiled app takes `max(1, N)` tiles on screen.
      * Each `stackGroups` entry (either a 1-app group `["app.a"]` or a multi-app group `["app.b", "app.c"]`) collapses ALL windows of its member apps into 1 single tile.
      * Floating apps (`floatingBundleIdentifiers`) take 0 tiles.
      * Keep total simultaneous tiled windows strictly <= 3 per workspace on compact displays (NEVER 4 or more separate tiles on one compact screen). Deliberately use `stackGroups` (1-app stack groups for multi-window apps, and/or stacking secondary/companion apps together) or move extra apps into another workspace/scratchpad so at most 3 tiles appear at once and the primary app stays comfortably wide.
    - Keep apps that need sustained width in a normal workspace instead of a scratchpad.
    - Follow every explicit MUST FOLLOW app decision requested by the person.
    - Pick an SF Symbol that clearly represents each workspace's activity.
    """
}

private func recommendationRequest(
  appList: String,
  context: OnboardingRecommendationContext,
) -> String {
  let appSelectionGuidance =
    if context.userSelectedApps {
      "IMPORTANT: Place ALL listed apps into workspaces, scratchpads, or sharedBundleIdentifiers. Do NOT drop selected apps and do NOT leave any workspace empty."
    } else {
      "Omitted apps remain unmanaged. Do not leave any workspace empty."
    }
  let appCountNote = context.userSelectedApps
    ? "Selected apps to organize (place every app once):"
    : "Apps, formatted as bundle identifier | name | optional role or system category:"
  return """
    Person's role or kind of work:
    \(context.role)

    Plain-language description of a typical week:
    \(context.recurringWork)

    Preferred context density: \(context.contextStyle.promptDescription)
    Open to one-app borrow-only scratchpads when ergonomically appropriate: \(context.prefersScratchpads ? "yes" : "no")

    Connected display environment (usable logical work area, excluding the menu bar and Dock):
    \(displayEnvironmentDescription(context.displays))

    \(appCountNote)
    \(appList)

    Propose between two and six durable workspaces appropriate to this person; at least two must be normal workspaces so switching contexts is immediately useful. Prefer at least one main workspace with two or more companion apps that work side-by-side. Use scratchpads only when allowed and genuinely useful in partial-screen space; scratchpad preference permits them but does not require one. Put exactly one bundle identifier in each scratchpad and one to four in each normal workspace. \(appSelectionGuidance)
    """
}

private let recommendedSymbolList = [
  "hammer",
  "terminal",
  "paintbrush",
  "doc.text",
  "book",
  "globe",
  "bubble.left.and.bubble.right",
  "envelope",
  "calendar",
  "checklist",
  "chart.bar",
  "play.rectangle",
  "sparkles",
  "wrench.and.screwdriver",
  "folder",
  "square.stack.3d.up",
]

private func externalRecommendationPrompt(
  apps: [MacApp],
  context: OnboardingRecommendationContext,
) -> String {
  let candidateApps = filteredCandidateApps(from: apps, context: context)
  let multiDisplay = context.displays.count > 1
  return """
      Help me configure Tatami, a macOS task-context manager.

      \(recommendationInstructions(userSelectedApps: context.userSelectedApps, multiDisplay: multiDisplay))

      \(recommendationRequest(
    appList: recommendationAppList(
    candidateApps,
    openWindowCounts: context.effectiveOpenWindowCountsByBundleID,
    openWindows: context.openWindowsByBundleID,
    ),
    context: context,
    ))

      Choose each workspace's "symbolIconName" from standard macOS SF Symbols such as:
      \(recommendedSymbolList.joined(separator: ", "))

      Return only JSON matching this shape, with no Markdown or explanation:
      {
        "workspaces": [
          {
            "name": "short 1-2 word activity name",
            "kind": "workspace or scratchpad",
            "symbolIconName": "hammer",
            "displayName": \(multiDisplay ? "\"exact connected display name or null for scratchpad\"" : "null"),
            "bundleIdentifiers": ["exact.bundle.identifier"],
            "stackGroups": [["optional.bundle.id.or.pair"]],
            "floatingBundleIdentifiers": []
          }
        ],
        "sharedBundleIdentifiers": [],
        "workspaceChains": []
      }
      Note: "stackGroups" is an array of arrays of bundle identifier strings (for example [["app.a"], ["app.b", "app.c"]]), or [] if unused. "workspaceChains" is an array of arrays of workspace names (for example [["Code", "Docs"]]), or [] if unused.
    """
}

let ambientSystemNoiseBundleIDs: Set = [
  "com.apple.systempreferences",
  "com.apple.ActivityMonitor",
  "com.apple.finder",
  "com.apple.AppStore",
  "com.apple.stocks",
  "com.apple.Console",
  "com.apple.DiskUtility",
  "com.apple.KeychainAccess",
  "com.apple.SystemProfiler",
  "com.apple.ScreenSharing",
  "com.apple.weather",
  "com.apple.calculator",
  "com.apple.clock",
  "com.apple.Home",
  "com.apple.TV",
  "com.apple.podcasts",
  "com.apple.Maps",
]

private let ambientMediaPlayerBundleIDs: Set = [
  "com.apple.Music",
  "com.spotify.client",
]

private func filteredCandidateApps(
  from apps: [MacApp],
  context: OnboardingRecommendationContext,
) -> [MacApp] {
  if context.userSelectedApps {
    return apps
  }
  let combinedContext = "\(context.role) \(context.recurringWork)".lowercased()
  let wantsMedia = combinedContext.contains("media") || combinedContext.contains("audio")
    || combinedContext.contains("video") || combinedContext.contains("미디어")
    || combinedContext.contains("음악") || combinedContext.contains("영상")
  let excluded = wantsMedia
    ? ambientSystemNoiseBundleIDs
    : ambientSystemNoiseBundleIDs.union(ambientMediaPlayerBundleIDs)
  let filtered = apps.filter { !excluded.contains($0.bundleIdentifier) }
  return filtered.count >= 2 ? filtered : apps
}

func semanticRoleHint(for app: MacApp) -> String? {
  let id = app.bundleIdentifier.lowercased()
  if [
    "com.apple.dt.xcode",
    "com.apple.iphonesimulator",
    "com.apple.dt.devices",
    "com.apple.dt.instruments",
    "com.microsoft.vscode",
    "com.todesktop.230313mzl4w4u92",
    "com.google.antigravity",
    "dev.zed.zed",
    "com.google.android.studio",
    "com.panic.nova",
    "com.sublimetext.4",
  ].contains(id) || id.hasPrefix("com.jetbrains.") {
    return "coding-ide"
  }
  if [
    "com.apple.terminal",
    "com.googlecode.iterm2",
    "com.mitchellh.ghostty",
    "dev.warp.warp-stable",
    "com.github.wez.wezterm",
    "org.alacritty",
    "net.kovidgoyal.kitty",
  ].contains(id) {
    return "terminal"
  }
  if [
    "com.openai.codex",
    "com.openai.chat",
    "com.anthropic.claudefordesktop",
  ].contains(id) || id.hasPrefix("ai.perplexity.") {
    return "ai-assistant"
  }
  if [
    "com.figma.desktop",
    "com.bohemiancoding.sketch3",
    "com.adobe.photoshop",
    "com.adobe.illustrator",
    "com.pixelmatorteam.pixelmator.x",
    "com.framer.desktop",
  ].contains(id) {
    return "design"
  }
  if [
    "com.tinyspeck.slackmacgap",
    "com.microsoft.teams2",
    "com.hnc.discord",
    "us.zoom.xos",
  ].contains(id) {
    return "team-messaging"
  }
  if [
    "com.kakao.kakaotalkmac",
    "com.apple.mobilesms",
    "ru.keepcoder.telegram",
    "net.whatsapp.whatsapp",
    "jp.naver.line.mac",
  ].contains(id) {
    return "messaging"
  }
  if [
    "com.apple.mail",
    "com.microsoft.outlook",
    "com.readdle.smartemail-mac",
    "com.superhuman.electron",
    "com.mimestream.mimestream",
  ].contains(id) {
    return "email"
  }
  if [
    "notion.id",
    "md.obsidian",
    "com.apple.notes",
    "com.apple.iwork.pages",
    "com.microsoft.word",
    "com.ulyssesapp.mac",
    "com.iawriter.mac",
    "net.shinyfrog.bear",
    "com.lukilabs.lukiapp",
  ].contains(id) {
    return "notes-docs"
  }
  if [
    "com.cron.electron",
    "com.apple.ical",
    "com.apple.reminders",
    "com.culturedcode.thingsmac",
    "com.omnigroup.omnifocus4",
    "com.flexibits.fantastical2.mac",
    "com.linear",
    "com.todoist.mac.todoist",
  ].contains(id) {
    return "calendar-tasks"
  }
  if [
    "com.apple.safari",
    "com.google.chrome",
    "company.thebrowser.browser",
    "company.thebrowser.dia",
    "org.mozilla.firefox",
    "com.brave.browser",
    "com.microsoft.edgemac",
    "com.kagi.kagimacos",
    "com.vivaldi.vivaldi",
  ].contains(id) {
    return "web-browser"
  }
  if [
    "com.apple.preview",
    "com.readdle.pdfexpert-mac",
    "com.adobe.acrobat.pro",
    "com.adobe.reader",
  ].contains(id) {
    return "document-viewer"
  }
  if [
    "com.apple.finalcut",
    "com.apple.logic10",
    "com.apple.garageband10",
    "com.blackmagic-design.davinciresolve",
    "com.obsproject.obs-studio",
  ].contains(id) {
    return "media-editing"
  }
  return nil
}

private func recommendationAppList(
  _ apps: [MacApp],
  openWindowCounts: [String: Int] = [:],
  openWindows: [String: [OnboardingOpenWindowInfo]] = [:],
) -> String {
  apps.lazy.map { app in
    var fields = [app.bundleIdentifier, app.name]
    if let role = semanticRoleHint(for: app) {
      fields.append("role: \(role)")
    } else if let category = app.applicationCategory {
      fields.append("system category: \(category)")
    }
    if let windows = openWindows[app.bundleIdentifier], !windows.isEmpty {
      let count = windows.count
      let header = count >= 2 ? "\(count) open windows (multi-window)" : "1 open window"
      let grouped = Dictionary(grouping: windows) { $0.displayName ?? "" }
      let orderedKeys = grouped.keys.sorted()
      let summaries = orderedKeys.map { displayName -> String in
        let entries = grouped[displayName] ?? []
        let shown = entries.prefix(4).map { "\($0.width)×\($0.height) pt" }
        let suffix = entries.count > 4 ? ", +\(entries.count - 4) more" : ""
        let sizeText = shown.joined(separator: ", ") + suffix
        return displayName.isEmpty ? "(\(sizeText))" : "on \(displayName) (\(sizeText))"
      }
      fields.append("\(header): \(summaries.joined(separator: "; "))")
    } else if let count = openWindowCounts[app.bundleIdentifier], count > 0 {
      if count >= 2 {
        fields.append("\(count) open windows (multi-window)")
      } else {
        fields.append("1 open window")
      }
    }
    return fields.joined(separator: " | ")
  }
  .joined(separator: "\n")
}

private func collectOpenWindowsByBundleID() async -> [String: [OnboardingOpenWindowInfo]] {
  let screenFrames: [(name: String, cgFrame: CGRect)] = await MainActor.run {
    let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
    return NSScreen.screens.map { screen in
      let frame = screen.frame
      let cgRect = CGRect(
        x: frame.minX,
        y: primaryHeight - frame.maxY,
        width: frame.width,
        height: frame.height,
      )
      return (screen.localizedName, cgRect)
    }
  }
  return await Task.detached(priority: .utility) {
    guard
      let rows = CGWindowListCopyWindowInfo(
        [.optionAll, .excludeDesktopElements],
        kCGNullWindowID,
      ) as? [[String: Any]]
    else { return [:] }
    var bundleByPID = [pid_t: String]()
    var windowsByBundle = [String: [OnboardingOpenWindowInfo]]()
    for row in rows {
      guard
        let layer = row[kCGWindowLayer as String] as? Int,
        layer == 0,
        let pid = row[kCGWindowOwnerPID as String] as? pid_t,
        let boundsDict = row[kCGWindowBounds as String] as? NSDictionary,
        let bounds = CGRect(dictionaryRepresentation: boundsDict),
        bounds.width >= 100,
        bounds.height >= 100
      else { continue }
      let bundleID: String?
      if let cached = bundleByPID[pid] {
        bundleID = cached.isEmpty ? nil : cached
      } else if let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated, let id = app.bundleIdentifier {
        bundleByPID[pid] = id
        bundleID = id
      } else {
        bundleByPID[pid] = ""
        bundleID = nil
      }
      guard let bundleID else { continue }
      let center = CGPoint(x: bounds.midX, y: bounds.midY)
      let displayName = screenFrames.first(where: { $0.cgFrame.contains(center) })?.name
        ?? screenFrames.max(by: { lhs, rhs in
          let lArea = lhs.cgFrame.intersection(bounds)
          let rArea = rhs.cgFrame.intersection(bounds)
          return (lArea.isNull ? 0 : lArea.width * lArea.height)
            < (rArea.isNull ? 0 : rArea.width * rArea.height)
        })?.name
      windowsByBundle[bundleID, default: []].append(OnboardingOpenWindowInfo(
        width: Int(bounds.width.rounded()),
        height: Int(bounds.height.rounded()),
        displayName: displayName,
      ))
    }
    return windowsByBundle
  }.value
}

private func displayEnvironmentDescription(
  _ displays: [OnboardingRecommendationDisplay]
) -> String {
  guard !displays.isEmpty else {
    return "Display geometry unavailable. Avoid making assumptions about simultaneous window space."
  }
  let countDescription = displays.count == 1 ? "1 display" : "\(displays.count) displays"
  let details = displays.lazy.map { display in
    let role = display.isPrimary ? "primary" : "secondary"
    let size =
      if let width = display.usableWidth, let height = display.usableHeight {
        if display.isCompact {
          "usable work area \(width) × \(height) points (compact display: keep <= 3 simultaneous tiled windows)"
        } else {
          "usable work area \(width) × \(height) points (large display)"
        }
      } else {
        "usable work area unavailable"
      }
    return "- \(display.name) | \(role) | \(size)"
  }
  .joined(separator: "\n")
  return "\(countDescription)\n\(details)"
}

private func extractedJSONObject(from response: String) -> String {
  guard
    let start = response.firstIndex(of: "{"),
    let end = response.lastIndex(of: "}"),
    start <= end
  else { return response }
  return String(response[start...end])
}

// MARK: - ProposedWorkspace

private struct ProposedWorkspace {
  var name: String
  var isScratchpad: Bool
  var bundleIdentifiers: [String]
  var symbolIconName: String?
  var displayName: String?
  var stackGroups = [[String]]()
  var floatingBundleIdentifiers = [String]()
}

private func validatedSymbolIconName(_ candidate: String?) -> String? {
  guard let raw = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
    return nil
  }
  guard NSImage(systemSymbolName: raw, accessibilityDescription: nil) != nil else {
    return nil
  }
  return raw
}

private func isMultiWindowCandidateRole(_ role: String?) -> Bool {
  switch role {
  case "coding-ide",
       "terminal",
       "web-browser",
       "notes-docs",
       "design":
    true
  default:
    false
  }
}

private func isHeavyCanvasRole(_ role: String?) -> Bool {
  switch role {
  case "coding-ide",
       "design",
       "media-editing":
    true
  default:
    false
  }
}

private func validatedRecommendation(
  _ proposedWorkspaces: [ProposedWorkspace],
  sharedBundleIdentifiers: [String] = [],
  workspaceChains: [[String]] = [],
  apps: [MacApp],
  prefersScratchpads: Bool,
) throws -> OnboardingRecommendation {
  guard (2...6).contains(proposedWorkspaces.count) else {
    throw OnboardingRecommendationError.invalidResponse
  }

  var seenWorkspaceNames = Set<String>()
  var normalizedWorkspaces = [(ProposedWorkspace, OnboardingRecommendation.SuggestedWorkspace)]()
  for workspace in proposedWorkspaces {
    let name = workspace.name.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedName = name.normalizedWorkspaceName
    guard
      !name.isEmpty,
      name.count <= 48,
      seenWorkspaceNames.insert(normalizedName).inserted
    else { throw OnboardingRecommendationError.invalidResponse }
    let kind: WorkspaceKind = workspace.isScratchpad && prefersScratchpads ? .scratchpad : .normal
    let cleanedDisplayName = workspace.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
    normalizedWorkspaces.append((
      workspace,
      OnboardingRecommendation.SuggestedWorkspace(
        name: name,
        kind: kind,
        symbolIconName: validatedSymbolIconName(workspace.symbolIconName),
        displayName: kind == .normal && cleanedDisplayName?.isEmpty == false ? cleanedDisplayName : nil,
      ),
    ))
  }
  guard normalizedWorkspaces.count(where: { $0.1.kind == .normal }) >= 2 else {
    throw OnboardingRecommendationError.invalidResponse
  }

  let validBundleIDs = Set(apps.map(\.bundleIdentifier))
  let eligibleBundleIDs = normalizedWorkspaces.flatMap { proposed, suggested in
    Array(proposed.bundleIdentifiers.prefix(suggested.kind == .scratchpad ? 1 : 4))
  }
  let bundleIDOccurrences = eligibleBundleIDs
    .reduce(into: [String: Int]()) { counts, bundleID in
      counts[bundleID, default: 0] += 1
    }
  var seenBundleIDs = Set<String>()
  var assignments = [OnboardingRecommendation.Assignment]()
  var suggestedWorkspaces = [OnboardingRecommendation.SuggestedWorkspace]()

  for (proposed, baseSuggested) in normalizedWorkspaces {
    let assignmentLimit = baseSuggested.kind == .scratchpad ? 1 : 4
    let assignedBundleIDs: [String] = proposed.bundleIdentifiers
      .prefix(assignmentLimit)
      .filter { bundleID in
        validBundleIDs.contains(bundleID)
          && bundleIDOccurrences[bundleID] == 1
          && seenBundleIDs.insert(bundleID).inserted
      }
    assignments.append(contentsOf: assignedBundleIDs.map {
      OnboardingRecommendation.Assignment(
        bundleIdentifier: $0,
        workspaceName: baseSuggested.name,
      )
    })

    let assignedSet = Set(assignedBundleIDs)
    var suggested = baseSuggested
    if suggested.kind == .normal {
      var seenFloating = Set<String>()
      let validFloating = proposed.floatingBundleIdentifiers.filter {
        assignedSet.contains($0) && seenFloating.insert($0).inserted
      }
      suggested.floatingBundleIdentifiers = validFloating
      let floatingSet = Set(validFloating)
      var seenStacked = Set<String>()
      var cleanedGroups = [[String]]()
      for rawGroup in proposed.stackGroups {
        let validGroup = rawGroup.filter {
          assignedSet.contains($0) && !floatingSet.contains($0) && seenStacked.insert($0).inserted
        }
        if !validGroup.isEmpty {
          cleanedGroups.append(validGroup)
        }
      }
      suggested.stackGroups = cleanedGroups
    }
    suggestedWorkspaces.append(suggested)
  }

  var seenShared = Set<String>()
  let validShared = sharedBundleIdentifiers.filter {
    validBundleIDs.contains($0) && !seenBundleIDs.contains($0) && seenShared.insert($0).inserted
  }

  let normalNameByNormalized = Dictionary(
    uniqueKeysWithValues: suggestedWorkspaces
      .filter { $0.kind == .normal }
      .map { ($0.name.normalizedWorkspaceName, $0.name) }
  )
  var cleanedChains = [[String]]()
  var seenChainKeys = Set<String>()
  for rawChain in workspaceChains {
    var seenInChain = Set<String>()
    let members = rawChain.compactMap { raw -> String? in
      let normalized = raw.normalizedWorkspaceName
      guard let canonical = normalNameByNormalized[normalized], seenInChain.insert(normalized).inserted else {
        return nil
      }
      return canonical
    }
    guard members.count >= 2 else { continue }
    let key = members.map(\.normalizedWorkspaceName).sorted().joined(separator: "|")
    if seenChainKeys.insert(key).inserted {
      cleanedChains.append(members)
    }
  }

  return OnboardingRecommendation(
    workspaces: suggestedWorkspaces,
    assignments: assignments,
    sharedBundleIdentifiers: validShared,
    workspaceChains: cleanedChains,
  )
}

/// Deterministic reconciliation pass that guarantees explicit user selections
/// (selected apps, app-specific decisions, workflow habits, single-app multi-window
/// stack groups, non-empty workspaces, and multi-display placement/chains) are never
/// silently dropped or corrupted by an on-device model.
func reconcileRecommendation(
  _ base: OnboardingRecommendation,
  apps: [MacApp],
  context: OnboardingRecommendationContext,
) -> OnboardingRecommendation {
  let appByID = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleIdentifier, $0) })
  let habits = context.selectedHabits
  var workspaces = base.workspaces
  var assignments = base.assignments
  var shared = base.sharedBundleIdentifiers
  var chains = base.workspaceChains
  var explicitlyDecidedIDs = Set<String>()

  func removeAppEverywhere(_ bundleID: String) {
    assignments.removeAll { $0.bundleIdentifier == bundleID }
    shared.removeAll { $0 == bundleID }
    for index in workspaces.indices {
      workspaces[index].floatingBundleIdentifiers.removeAll { $0 == bundleID }
      workspaces[index].stackGroups = workspaces[index].stackGroups.compactMap { group in
        let filtered = group.filter { $0 != bundleID }
        return filtered.isEmpty ? nil : filtered
      }
    }
    let assignedNames = Set(assignments.compactMap(\.workspaceName))
    workspaces.removeAll { $0.kind == .scratchpad && !assignedNames.contains($0.name) }
  }

  func uniqueWorkspaceName(_ preferred: String) -> String {
    let existing = Set(workspaces.map { $0.name.normalizedWorkspaceName })
    if !existing.contains(preferred.normalizedWorkspaceName) {
      return preferred
    }
    for suffix in 2 ... 9 {
      let candidate = "\(preferred) \(suffix)"
      if !existing.contains(candidate.normalizedWorkspaceName) {
        return candidate
      }
    }
    return preferred
  }

  func symbolForRole(_ role: String?) -> String {
    switch role {
    case "coding-ide": "hammer"
    case "terminal": "terminal"
    case "ai-assistant": "sparkles"
    case "design": "paintbrush"
    case "team-messaging",
         "messaging": "bubble.left.and.bubble.right"
    case "email": "envelope"
    case "notes-docs": "doc.text"
    case "calendar-tasks": "calendar"
    case "web-browser": "globe"
    case "document-viewer": "book"
    case "media-editing": "play.rectangle"
    default: "square.stack.3d.up"
    }
  }

  func assignToNormalWorkspace(_ bundleID: String, workspaceIndex: Int) {
    guard workspaces.indices.contains(workspaceIndex), workspaces[workspaceIndex].kind == .normal else { return }
    let targetName = workspaces[workspaceIndex].name
    removeAppEverywhere(bundleID)
    assignments.append(.init(bundleIdentifier: bundleID, workspaceName: targetName))
  }

  func ensureScratchpad(for app: MacApp) {
    let bundleID = app.bundleIdentifier
    let alreadyScratchpad = assignments.first { $0.bundleIdentifier == bundleID }
      .flatMap { assignment in workspaces.first { $0.name == assignment.workspaceName } }?
      .kind == .scratchpad
    guard !alreadyScratchpad else { return }
    removeAppEverywhere(bundleID)
    let name = uniqueWorkspaceName(app.name)
    workspaces.append(.init(
      name: name,
      kind: .scratchpad,
      symbolIconName: symbolForRole(semanticRoleHint(for: app)),
    ))
    assignments.append(.init(bundleIdentifier: bundleID, workspaceName: name))
  }

  func nonEmptyNormalWorkspaceCount(excluding bundleID: String) -> Int {
    let remainingWorkspaceNames = Set(
      assignments
        .filter { $0.bundleIdentifier != bundleID }
        .compactMap(\.workspaceName)
    )
    return workspaces.count { $0.kind == .normal && remainingWorkspaceNames.contains($0.name) }
  }

  func canMoveOutOfNormalWorkspaces(_ bundleID: String) -> Bool {
    let minimumNormal = apps.count >= 3 ? 2 : 1
    return nonEmptyNormalWorkspaceCount(excluding: bundleID) >= minimumNormal
  }

  func addStackGroup(_ groupIDs: [String], in workspaceIndex: Int) {
    guard workspaces.indices.contains(workspaceIndex), workspaces[workspaceIndex].kind == .normal else { return }
    let memberSet = Set(groupIDs)
    guard !memberSet.isEmpty else { return }
    workspaces[workspaceIndex].floatingBundleIdentifiers.removeAll { memberSet.contains($0) }
    workspaces[workspaceIndex].stackGroups = workspaces[workspaceIndex].stackGroups.compactMap { existing in
      let filtered = existing.filter { !memberSet.contains($0) }
      return filtered.isEmpty ? nil : filtered
    }
    workspaces[workspaceIndex].stackGroups.append(groupIDs)
  }

  func normalWorkspaceIndex(matching app: MacApp) -> Int? {
    guard let role = semanticRoleHint(for: app) else { return nil }
    let bestExisting = workspaces.enumerated()
      .filter { $0.element.kind == .normal }
      .max { lhs, rhs in
        let lhsApps = assignments.filter { $0.workspaceName == lhs.element.name }
          .compactMap { appByID[$0.bundleIdentifier] }
        let rhsApps = assignments.filter { $0.workspaceName == rhs.element.name }
          .compactMap { appByID[$0.bundleIdentifier] }
        let lhsScore = lhsApps.count { areRolesCompatibleForStacking(role, semanticRoleHint(for: $0)) }
        let rhsScore = rhsApps.count { areRolesCompatibleForStacking(role, semanticRoleHint(for: $0)) }
        if lhsScore != rhsScore {
          return lhsScore < rhsScore
        }
        return lhsApps.count > rhsApps.count
      }
    if let bestExisting {
      let bestApps = assignments.filter { $0.workspaceName == bestExisting.element.name }
        .compactMap { appByID[$0.bundleIdentifier] }
      let hasSemanticMatch = bestApps.contains { areRolesCompatibleForStacking(role, semanticRoleHint(for: $0)) }
      if hasSemanticMatch, bestApps.count < 4 {
        return bestExisting.offset
      }
    }
    return nil
  }

  func primaryNormalWorkspaceIndex() -> Int? {
    let codingOrDesign = workspaces.firstIndex { workspace in
      guard workspace.kind == .normal else { return false }
      let members = assignments.filter { $0.workspaceName == workspace.name }
        .compactMap { appByID[$0.bundleIdentifier] }
      return members.contains { isHeavyCanvasRole(semanticRoleHint(for: $0)) }
    }
    return codingOrDesign ?? workspaces.firstIndex { $0.kind == .normal }
  }

  func fallbackWorkspaceName(for app: MacApp) -> String {
    switch semanticRoleHint(for: app) {
    case "coding-ide",
         "terminal",
         "ai-assistant":
      String(localized: "Development")
    case "design",
         "document-viewer":
      String(localized: "Design")
    case "team-messaging",
         "messaging",
         "email":
      String(localized: "Team Chat & Mail")
    case "notes-docs":
      String(localized: "Docs & Notes")
    case "calendar-tasks":
      String(localized: "Calendar & Tasks")
    case "web-browser":
      String(localized: "Web & Research")
    case "media-editing":
      String(localized: "Audio & Video")
    default:
      app.name
    }
  }

  // 1. Apply explicit user app-specific decisions deterministically (highest priority).
  for decision in context.selectedDecisions {
    switch decision.kind {
    case .makeShared:
      if let bundleID = decision.bundleIdentifiers.first, appByID[bundleID] != nil {
        explicitlyDecidedIDs.insert(bundleID)
        removeAppEverywhere(bundleID)
        shared.append(bundleID)
      }

    case .makeScratchpad:
      if let bundleID = decision.bundleIdentifiers.first, let app = appByID[bundleID] {
        explicitlyDecidedIDs.insert(bundleID)
        ensureScratchpad(for: app)
      }

    case .floatAlwaysOnTop:
      if let bundleID = decision.bundleIdentifiers.first, let app = appByID[bundleID] {
        explicitlyDecidedIDs.insert(bundleID)
        let existingIndex = assignments.first { $0.bundleIdentifier == bundleID }
          .flatMap { assignment in workspaces.firstIndex { $0.name == assignment.workspaceName && $0.kind == .normal } }
        let targetIndex = existingIndex ?? normalWorkspaceIndex(matching: app) ?? workspaces.firstIndex { $0.kind == .normal }
        if let targetIndex {
          if existingIndex != targetIndex {
            assignToNormalWorkspace(bundleID, workspaceIndex: targetIndex)
          }
          workspaces[targetIndex].stackGroups = workspaces[targetIndex].stackGroups.compactMap { group in
            let filtered = group.filter { $0 != bundleID }
            return filtered.isEmpty ? nil : filtered
          }
          if !workspaces[targetIndex].floatingBundleIdentifiers.contains(bundleID) {
            workspaces[targetIndex].floatingBundleIdentifiers.append(bundleID)
          }
        }
      }

    case .stackOwnWindows:
      if let bundleID = decision.bundleIdentifiers.first, let app = appByID[bundleID] {
        explicitlyDecidedIDs.insert(bundleID)
        let existingIndex = assignments.first { $0.bundleIdentifier == bundleID }
          .flatMap { assignment in workspaces.firstIndex { $0.name == assignment.workspaceName && $0.kind == .normal } }
        let targetIndex = existingIndex ?? normalWorkspaceIndex(matching: app) ?? workspaces.firstIndex { $0.kind == .normal }
        if let targetIndex {
          if existingIndex != targetIndex {
            assignToNormalWorkspace(bundleID, workspaceIndex: targetIndex)
          }
          addStackGroup([bundleID], in: targetIndex)
        }
      }

    case .pairInWorkspace,
         .stackTogether:
      guard
        decision.bundleIdentifiers.count >= 2,
        let first = appByID[decision.bundleIdentifiers[0]],
        let second = appByID[decision.bundleIdentifiers[1]]
      else { continue }
      let firstID = first.bundleIdentifier
      let secondID = second.bundleIdentifier
      explicitlyDecidedIDs.formUnion([firstID, secondID])
      let targetIndex: Int? =
        assignments.first { $0.bundleIdentifier == firstID }
          .flatMap { a in workspaces.firstIndex { $0.name == a.workspaceName && $0.kind == .normal } }
          ?? assignments.first { $0.bundleIdentifier == secondID }
          .flatMap { a in workspaces.firstIndex { $0.name == a.workspaceName && $0.kind == .normal } }
          ?? normalWorkspaceIndex(matching: first)
          ?? workspaces.firstIndex { $0.kind == .normal }
      if let targetIndex {
        let targetName = workspaces[targetIndex].name
        if assignments.first(where: { $0.bundleIdentifier == firstID })?.workspaceName != targetName {
          assignToNormalWorkspace(firstID, workspaceIndex: targetIndex)
        }
        if assignments.first(where: { $0.bundleIdentifier == secondID })?.workspaceName != targetName {
          assignToNormalWorkspace(secondID, workspaceIndex: targetIndex)
        }
        if decision.kind == .stackTogether {
          addStackGroup([firstID, secondID], in: targetIndex)
        }
      }
    }
  }

  // 2. Ensure every explicitly selected app is placed before applying habit transforms
  //    so remaining-workspace counts and role matching have the complete app set.
  if context.userSelectedApps {
    for app in apps {
      let id = app.bundleIdentifier
      let alreadyPlaced = shared.contains(id) || assignments.contains { $0.bundleIdentifier == id }
      guard !alreadyPlaced else { continue }
      if let matchIndex = normalWorkspaceIndex(matching: app) {
        assignToNormalWorkspace(id, workspaceIndex: matchIndex)
      } else if workspaces.count < 6 {
        let name = uniqueWorkspaceName(fallbackWorkspaceName(for: app))
        workspaces.append(.init(
          name: name,
          kind: .normal,
          symbolIconName: symbolForRole(semanticRoleHint(for: app)),
        ))
        assignments.append(.init(bundleIdentifier: id, workspaceName: name))
      } else if
        let leastFullIndex = workspaces.enumerated()
          .filter({ $0.element.kind == .normal })
          .min(by: { lhs, rhs in
            let lhsCount = assignments.count { $0.workspaceName == lhs.element.name }
            let rhsCount = assignments.count { $0.workspaceName == rhs.element.name }
            return lhsCount < rhsCount
          })?.offset
      {
        assignToNormalWorkspace(id, workspaceIndex: leastFullIndex)
      }
    }
  }

  // 3. Enforce checked workflow habits deterministically for apps without explicit overrides.
  if habits.contains(.browserAsSharedApp) {
    for app in apps where semanticRoleHint(for: app) == "web-browser" && !explicitlyDecidedIDs.contains(app.bundleIdentifier) {
      if canMoveOutOfNormalWorkspaces(app.bundleIdentifier) {
        removeAppEverywhere(app.bundleIdentifier)
        shared.append(app.bundleIdentifier)
      }
    }
  } else if habits.contains(.browserWithMain), let primaryIndex = primaryNormalWorkspaceIndex() {
    let primaryName = workspaces[primaryIndex].name
    for app in apps where semanticRoleHint(for: app) == "web-browser" && !explicitlyDecidedIDs.contains(app.bundleIdentifier) {
      let currentCount = assignments.count { $0.workspaceName == primaryName }
      let alreadyInPrimary = assignments
        .contains { $0.bundleIdentifier == app.bundleIdentifier && $0.workspaceName == primaryName }
      if !alreadyInPrimary, currentCount < 4 {
        assignToNormalWorkspace(app.bundleIdentifier, workspaceIndex: primaryIndex)
      }
    }
  }

  if habits.contains(.chatAsScratchpad) {
    let keepTeamSeparate = habits.contains(.separateTeamAndPersonalChat)
    let chatApps = apps.filter { app in
      guard !explicitlyDecidedIDs.contains(app.bundleIdentifier) else { return false }
      let role = semanticRoleHint(for: app)
      return keepTeamSeparate ? role == "messaging" : (role == "messaging" || role == "team-messaging")
    }
    for app in chatApps where canMoveOutOfNormalWorkspaces(app.bundleIdentifier) {
      ensureScratchpad(for: app)
    }
  } else if habits.contains(.separateTeamAndPersonalChat) {
    let personalApps = apps.filter {
      semanticRoleHint(for: $0) == "messaging" && !explicitlyDecidedIDs.contains($0.bundleIdentifier)
    }
    let teamWorkspaceNames = Set(
      apps
        .filter { semanticRoleHint(for: $0) == "team-messaging" }
        .compactMap { app in assignments.first { $0.bundleIdentifier == app.bundleIdentifier }?.workspaceName }
    )
    for app in personalApps {
      if
        let assigned = assignments.first(where: { $0.bundleIdentifier == app.bundleIdentifier })?.workspaceName,
        teamWorkspaceNames.contains(assigned)
      {
        if context.prefersScratchpads {
          ensureScratchpad(for: app)
        } else {
          removeAppEverywhere(app.bundleIdentifier)
          let name = uniqueWorkspaceName(app.name)
          workspaces.append(.init(name: name, kind: .normal, symbolIconName: symbolForRole("messaging")))
          assignments.append(.init(bundleIdentifier: app.bundleIdentifier, workspaceName: name))
        }
      }
    }
  }

  if habits.contains(.notesAsScratchpad) {
    let quickCalendarApps = apps.filter {
      semanticRoleHint(for: $0) == "calendar-tasks" && !explicitlyDecidedIDs.contains($0.bundleIdentifier)
    }
    for app in quickCalendarApps where canMoveOutOfNormalWorkspaces(app.bundleIdentifier) {
      ensureScratchpad(for: app)
    }
    // Lightweight quick-note apps (Apple Notes, Bear, Craft) also fit a scratchpad;
    // keep heavy knowledge bases (Notion, Obsidian) in normal workspaces unless no calendar exists.
    let quickNoteIDs: Set = ["com.apple.notes", "net.shinyfrog.bear", "com.lukilabs.lukiapp"]
    let quickNoteApps = apps.filter { app in
      guard !explicitlyDecidedIDs.contains(app.bundleIdentifier) else { return false }
      if quickCalendarApps.isEmpty {
        return semanticRoleHint(for: app) == "notes-docs"
      }
      return quickNoteIDs.contains(app.bundleIdentifier.lowercased())
    }
    for app in quickNoteApps where canMoveOutOfNormalWorkspaces(app.bundleIdentifier) {
      ensureScratchpad(for: app)
    }
  } else if habits.contains(.notesAlwaysOnTop) {
    for app in apps where semanticRoleHint(for: app) == "notes-docs" && !explicitlyDecidedIDs.contains(app.bundleIdentifier) {
      if
        let assignment = assignments.first(where: { $0.bundleIdentifier == app.bundleIdentifier }),
        let index = workspaces.firstIndex(where: { $0.name == assignment.workspaceName && $0.kind == .normal })
      {
        workspaces[index].stackGroups = workspaces[index].stackGroups.compactMap { group in
          let filtered = group.filter { $0 != app.bundleIdentifier }
          return filtered.isEmpty ? nil : filtered
        }
        if !workspaces[index].floatingBundleIdentifiers.contains(app.bundleIdentifier) {
          workspaces[index].floatingBundleIdentifiers.append(app.bundleIdentifier)
        }
      }
    }
  }

  if habits.contains(.aiAsScratchpad), !habits.contains(.aiBesideMain) {
    for app in apps where semanticRoleHint(for: app) == "ai-assistant" && !explicitlyDecidedIDs.contains(app.bundleIdentifier) {
      if canMoveOutOfNormalWorkspaces(app.bundleIdentifier) {
        ensureScratchpad(for: app)
      }
    }
  } else if habits.contains(.aiBesideMain), let primaryIndex = primaryNormalWorkspaceIndex() {
    let primaryName = workspaces[primaryIndex].name
    for app in apps where semanticRoleHint(for: app) == "ai-assistant" && !explicitlyDecidedIDs.contains(app.bundleIdentifier) {
      let currentCount = assignments.count { $0.workspaceName == primaryName }
      let alreadyInPrimary = assignments
        .contains { $0.bundleIdentifier == app.bundleIdentifier && $0.workspaceName == primaryName }
      if !alreadyInPrimary, currentCount < 4 {
        assignToNormalWorkspace(app.bundleIdentifier, workspaceIndex: primaryIndex)
      }
    }
  }

  // 4. Prune any empty workspaces (normal OR scratchpad) so the user never sees
  //    a stray workspace with "No apps assigned yet".
  let nonEmptyWorkspaceNames = Set(assignments.compactMap(\.workspaceName))
  workspaces.removeAll { !nonEmptyWorkspaceNames.contains($0.name) }

  // 5. Clean existing stack groups and apply multi-window + compatible companion stacking.
  for index in workspaces.indices where workspaces[index].kind == .normal {
    let workspaceName = workspaces[index].name
    let floating = Set(workspaces[index].floatingBundleIdentifiers)
    let tiledIDs = assignments
      .filter { $0.workspaceName == workspaceName && !floating.contains($0.bundleIdentifier) }
      .map(\.bundleIdentifier)
    let tiledSet = Set(tiledIDs)

    // Keep valid existing stack groups (1-app groups for multi-window apps or explicit decisions,
    // 2+ app groups only when members are actually semantically compatible or explicitly stacked).
    var seenInGroups = Set<String>()
    var cleanedGroups = [[String]]()
    for group in workspaces[index].stackGroups {
      let valid = group.filter { tiledSet.contains($0) && seenInGroups.insert($0).inserted }
      if valid.count == 1 {
        let id = valid[0]
        let role = appByID[id].flatMap { semanticRoleHint(for: $0) }
        let hasMultipleOpenWindows = (context.effectiveOpenWindowCountsByBundleID[id] ?? 0) >= 2
        if explicitlyDecidedIDs.contains(id) || isMultiWindowCandidateRole(role) || hasMultipleOpenWindows {
          cleanedGroups.append(valid)
        }
      } else if valid.count >= 2 {
        let hasExplicit = valid.allSatisfy { explicitlyDecidedIDs.contains($0) }
        if hasExplicit {
          cleanedGroups.append(valid)
        } else {
          // Keep AI-grouped companion apps unless two members have known conflicting roles.
          let firstRole = valid.lazy.compactMap { appByID[$0].flatMap { semanticRoleHint(for: $0) } }.first
          let compatible = valid.filter { id in
            guard let firstRole, let role = appByID[id].flatMap({ semanticRoleHint(for: $0) }) else {
              return true
            }
            return areRolesCompatibleForStacking(firstRole, role)
          }
          if compatible.count >= 2 {
            cleanedGroups.append(compatible)
          }
        }
      }
    }
    workspaces[index].stackGroups = cleanedGroups

    // Honor "Stack multiple windows of an app in one spot": give multi-window apps
    // not already in a stack group their own 1-app Stack Group.
    if habits.contains(.stackAppWindows) {
      let alreadyStacked = Set(workspaces[index].stackGroups.flatMap(\.self))
      for id in tiledIDs where !alreadyStacked.contains(id) {
        let role = appByID[id].flatMap { semanticRoleHint(for: $0) }
        if isMultiWindowCandidateRole(role) {
          workspaces[index].stackGroups.append([id])
        }
      }
    }

    // Honor "Give my main app most of the screen" / "Flip between helper apps in one spot":
    // for 3+ tiled apps without a multi-app stack yet, stack only semantically compatible
    // secondary companions so the main app keeps the wide half of the screen.
    if habits.contains(.keepMainAppLarge) || habits.contains(.stackSimilarCompanions) {
      let hasMultiAppStack = workspaces[index].stackGroups.contains { $0.count >= 2 }
      if !hasMultiAppStack, tiledIDs.count >= 3 {
        let alreadyStacked = Set(workspaces[index].stackGroups.flatMap(\.self))
        let secondaryIDs = tiledIDs.dropFirst().filter { !alreadyStacked.contains($0) }
        if secondaryIDs.count >= 2 {
          // Find the largest semantically compatible cluster among secondary apps.
          var bestCluster = [String]()
          for seed in secondaryIDs {
            let seedRole = appByID[seed].flatMap { semanticRoleHint(for: $0) }
            let cluster = secondaryIDs.filter { candidate in
              candidate == seed || areRolesCompatibleForStacking(
                seedRole,
                appByID[candidate].flatMap { semanticRoleHint(for: $0) },
              )
            }
            if cluster.count > bestCluster.count {
              bestCluster = cluster
            }
          }
          if bestCluster.count >= 2 {
            workspaces[index].stackGroups.append(bestCluster)
          }
        }
      }
    }
  }

  // 6. Multi-display placement & Workspace Chains when 2+ displays are connected.
  if context.displays.count > 1 {
    let primaryDisplay = context.displays.first(where: \.isPrimary) ?? context.displays[0]
    let secondaryDisplay = context.displays.first(where: { $0.name != primaryDisplay.name }) ?? context.displays[1]
    let displayByNormalizedName = Dictionary(
      uniqueKeysWithValues: context.displays.map { ($0.name.normalizedWorkspaceName, $0.name) }
    )

    // Normalize AI-provided display names.
    for index in workspaces.indices {
      if workspaces[index].kind == .scratchpad {
        workspaces[index].displayName = nil
      } else if let raw = workspaces[index].displayName?.normalizedWorkspaceName {
        workspaces[index].displayName = displayByNormalizedName[raw]
      }
    }

    let wantsMultiDisplaySplit = habits.contains(.splitAcrossDisplays)
      || habits.contains(.pinReferenceOnSecondaryDisplay)
      || habits.contains(.linkDisplaysTogether)

    let normalIndices = workspaces.indices.filter { workspaces[$0].kind == .normal }
    let distinctAssignedDisplays = Set(normalIndices.compactMap { workspaces[$0].displayName })

    if wantsMultiDisplaySplit || distinctAssignedDisplays.count < 2 {
      func isSecondaryCandidate(_ workspace: OnboardingRecommendation.SuggestedWorkspace) -> Bool {
        let roles = assignments
          .filter { $0.workspaceName == workspace.name }
          .compactMap { appByID[$0.bundleIdentifier] }
          .compactMap { semanticRoleHint(for: $0) }
        guard !roles.isEmpty else { return false }
        let secondaryRoles: Set = [
          "team-messaging",
          "messaging",
          "email",
          "notes-docs",
          "calendar-tasks",
          "web-browser",
        ]
        return !roles.contains(where: isHeavyCanvasRole) && roles.contains(where: secondaryRoles.contains)
      }

      for index in normalIndices {
        if wantsMultiDisplaySplit || workspaces[index].displayName == nil {
          if isSecondaryCandidate(workspaces[index]) {
            workspaces[index].displayName = secondaryDisplay.name
          } else {
            workspaces[index].displayName = primaryDisplay.name
          }
        }
      }

      // If all normal workspaces still landed on one display and user has 2+ normal workspaces,
      // place the last normal workspace on the secondary display when multi-display split is desired.
      let afterDisplays = Set(normalIndices.compactMap { workspaces[$0].displayName })
      if wantsMultiDisplaySplit, afterDisplays.count < 2, normalIndices.count >= 2 {
        workspaces[normalIndices[0]].displayName = primaryDisplay.name
        workspaces[normalIndices[normalIndices.count - 1]].displayName = secondaryDisplay.name
      }
    }

    // Validate chains so every chain links 2+ existing normal workspaces on distinct displays.
    let displayByWorkspaceName = Dictionary(
      uniqueKeysWithValues: workspaces
        .filter { $0.kind == .normal }
        .compactMap { workspace in workspace.displayName.map { (workspace.name.normalizedWorkspaceName, ($0, workspace.name)) } }
    )
    chains = chains.compactMap { chain in
      var usedDisplays = Set<String>()
      var validMembers = [String]()
      for member in chain {
        guard let (display, canonicalName) = displayByWorkspaceName[member.normalizedWorkspaceName] else { continue }
        if usedDisplays.insert(display).inserted {
          validMembers.append(canonicalName)
        }
      }
      return validMembers.count >= 2 ? validMembers : nil
    }

    if habits.contains(.linkDisplaysTogether), chains.isEmpty {
      if
        let primaryWorkspace = workspaces.first(where: { $0.kind == .normal && $0.displayName == primaryDisplay.name }),
        let secondaryWorkspace = workspaces.first(where: { $0.kind == .normal && $0.displayName == secondaryDisplay.name })
      {
        chains.append([primaryWorkspace.name, secondaryWorkspace.name])
      }
    }
  } else {
    for index in workspaces.indices {
      workspaces[index].displayName = nil
    }
    chains = []
  }

  // 7. Compact-display tile budget: keep simultaneous visible tiled windows <= 3
  // based on each running app's currently open window count and Stack Groups.
  let primaryDisplay = context.displays.first(where: \.isPrimary) ?? context.displays.first
  let displayByName = Dictionary(
    uniqueKeysWithValues: context.displays.map { ($0.name.normalizedWorkspaceName, $0) }
  )
  for index in workspaces.indices where workspaces[index].kind == .normal {
    let targetDisplay = workspaces[index].displayName.flatMap {
      displayByName[$0.normalizedWorkspaceName]
    } ?? primaryDisplay
    guard targetDisplay?.isCompact == true else { continue }

    let wsName = workspaces[index].name
    let floatingSet = Set(workspaces[index].floatingBundleIdentifiers)
    let tiledIDs = assignments
      .filter { $0.workspaceName == wsName && !floatingSet.contains($0.bundleIdentifier) }
      .map(\.bundleIdentifier)
    guard !tiledIDs.isEmpty else { continue }

    let effectiveCounts = context.effectiveOpenWindowCountsByBundleID
    func estimatedSimultaneousTiles(groups: [[String]]) -> Int {
      let stacked = Set(groups.flatMap(\.self))
      let unstackedCount = tiledIDs.reduce(into: 0) { total, id in
        guard !stacked.contains(id) else { return }
        total += max(1, effectiveCounts[id] ?? 1)
      }
      return groups.count + unstackedCount
    }

    var groups = workspaces[index].stackGroups
    if estimatedSimultaneousTiles(groups: groups) >= 4 {
      // First collapse any unstacked multi-window app into its own 1-app stack tile.
      for id in tiledIDs {
        guard estimatedSimultaneousTiles(groups: groups) >= 4 else { break }
        let stacked = Set(groups.flatMap(\.self))
        guard !stacked.contains(id), (effectiveCounts[id] ?? 0) >= 2 else { continue }
        groups.append([id])
      }
    }

    if estimatedSimultaneousTiles(groups: groups) >= 4 {
      // Next stack unstacked secondary apps together while keeping the primary app wide.
      let primaryID = tiledIDs.first
      let stacked = Set(groups.flatMap(\.self))
      let unstackedSecondary = tiledIDs.dropFirst().filter { !stacked.contains($0) }
      if !unstackedSecondary.isEmpty {
        if let existingSecondaryGroupIndex = groups.firstIndex(where: { group in
          primaryID.map { !group.contains($0) } ?? true
        }) {
          for id in unstackedSecondary {
            guard estimatedSimultaneousTiles(groups: groups) >= 4 else { break }
            groups[existingSecondaryGroupIndex].append(id)
          }
        } else if unstackedSecondary.count >= 2 {
          var companionGroup = [String]()
          for id in unstackedSecondary {
            companionGroup.append(id)
            if estimatedSimultaneousTiles(groups: groups + [companionGroup]) <= 3, companionGroup.count >= 2 {
              break
            }
          }
          if companionGroup.count >= 2 {
            groups.append(companionGroup)
          }
        }
      }
    }

    if estimatedSimultaneousTiles(groups: groups) >= 4 {
      // Finally, if 4+ separate stack groups remain, fold trailing secondary groups together.
      let primaryID = tiledIDs.first
      while estimatedSimultaneousTiles(groups: groups) >= 4, groups.count >= 2 {
        let secondaryIndices = groups.indices.filter { idx in
          primaryID.map { !groups[idx].contains($0) } ?? true
        }
        guard secondaryIndices.count >= 2 else { break }
        let last = secondaryIndices[secondaryIndices.count - 1]
        let prev = secondaryIndices[secondaryIndices.count - 2]
        groups[prev].append(contentsOf: groups[last])
        groups.remove(at: last)
      }
    }

    workspaces[index].stackGroups = groups
  }

  return OnboardingRecommendation(
    workspaces: workspaces,
    assignments: assignments,
    sharedBundleIdentifiers: shared,
    workspaceChains: chains,
  )
}

// MARK: - ExternalWorkspaceRecommendations

private struct ExternalWorkspaceRecommendations: Decodable {
  var workspaces: [ExternalWorkspace]
  var sharedBundleIdentifiers: [String]?
  var workspaceChains: [[String]]?
}

// MARK: - ExternalStackGroup

private struct ExternalStackGroup: Decodable {

  // MARK: Lifecycle

  init(from decoder: Decoder) throws {
    if let array = try? decoder.singleValueContainer().decode([String].self) {
      bundleIdentifiers = array
      return
    }
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let ids = try container.decodeIfPresent([String].self, forKey: .bundleIdentifiers) {
      bundleIdentifiers = ids
    } else if let ids = try container.decodeIfPresent([String].self, forKey: .stackedBundleIdentifiers) {
      bundleIdentifiers = ids
    } else {
      bundleIdentifiers = []
    }
  }

  // MARK: Internal

  let bundleIdentifiers: [String]

  // MARK: Private

  private enum CodingKeys: String, CodingKey {
    case bundleIdentifiers
    case stackedBundleIdentifiers
  }

}

// MARK: - ExternalWorkspace

private struct ExternalWorkspace: Decodable {
  enum Kind: String, Decodable {
    case workspace
    case scratchpad
  }

  var name: String
  var kind: Kind
  var symbolIconName: String?
  var displayName: String?
  var bundleIdentifiers: [String]
  var stackGroups: [ExternalStackGroup]?
  var stackedBundleIdentifiers: [String]?
  var floatingBundleIdentifiers: [String]?
}

// MARK: - GeneratedWorkspaceRecommendations

@available(macOS 26.0, *)
@Generable
private struct GeneratedWorkspaceRecommendations {
  @Guide(description: "Two to six role-appropriate non-empty workspaces")
  var workspaces: [GeneratedWorkspace]

  @Guide(
    description:
    "Optional bundle identifiers for Shared Apps visible across every workspace; leave empty unless requested"
  )
  var sharedBundleIdentifiers: [String]
}

// MARK: - GeneratedWorkspace

@available(macOS 26.0, *)
@Generable
private struct GeneratedWorkspace {
  @Guide(
    description:
    "Very short 1-2 word menu-bar name matching the user's language (no role prefix or 'Workspace' suffix)"
  )
  var name: String

  @Guide(description: "True only for a single-app borrow-only side context when scratchpads are allowed")
  var isScratchpad: Bool

  @Guide(description: "SF Symbol that best fits this workspace's activity")
  var symbol: GeneratedWorkspaceSymbol

  @Guide(
    description:
    "Exact connected display name for multi-display setups, or empty string for single-display setups and scratchpads"
  )
  var displayName: String

  @Guide(
    description:
    "Exactly one bundle identifier for a scratchpad; one to four for a normal workspace (primary app first). Never repeat a bundle identifier across workspaces."
  )
  var bundleIdentifiers: [String]

  @Guide(
    description:
    "Optional bundle identifiers from bundleIdentifiers to stack in one shared tile (either 1 multi-window app or 2+ closely related companion apps); empty if not needed"
  )
  var stackedBundleIdentifiers: [String]

  @Guide(
    description:
    "Optional bundle identifiers from bundleIdentifiers to float Always on Top instead of tiling; usually empty"
  )
  var floatingBundleIdentifiers: [String]
}

// MARK: - Structured AI App Decision Contract

private let appDecisionInstructions = """
  You assist with configuring Tatami, a macOS workspace manager, by proposing 0 to 3 optional clarifying decisions about specific apps on this Mac.
  Only suggest a decision when knowing the person's preference would genuinely improve how Tatami arranges their apps. Do NOT pad or force suggestions when the apps are already unambiguous.

  Available decision kinds:
  - stackTogether (exactly 2 bundleIdentifiers): stack 2 closely related peer apps from the SAME activity in one shared tile (for example, two coding/AI tools like an editor + AI coding app, or simulator + terminal, or two messaging apps, or two doc/note apps). NEVER stack unrelated apps from different domains.
  - stackOwnWindows (exactly 1 bundleIdentifier): stack multiple windows of a single multi-window app (like an IDE, browser, terminal, or notes app) in one shared tile instead of splitting the screen into many tiles.
  - pairInWorkspace (exactly 2 bundleIdentifiers): keep 2 complementary apps side-by-side in the same workspace when they might otherwise be split (for example, editor + browser, or design tool + browser, or coding app + AI assistant).
  - makeScratchpad (exactly 1 bundleIdentifier): borrow a single quick-check app temporarily beside any workspace (for example, personal messenger, calendar, or AI chat). NEVER suggest this for a primary IDE, design canvas, or media editor.
  - makeShared (exactly 1 bundleIdentifier): make an app a Shared App visible across every workspace (for example, a general web browser or notes app).
  - floatAlwaysOnTop (exactly 1 bundleIdentifier): float a quick-reference app Always on Top above tiled windows (for example, notes or compact reference). NEVER suggest this for a primary IDE or design canvas.

  Rules:
  - Use ONLY exact bundle identifiers supplied in the prompt. Never invent bundle identifiers.
  - Return 0 to 3 diverse, high-signal decisions across DIFFERENT apps. Do not repeat the same app or app pair across multiple decisions.
  - Do NOT repeat a choice that is already answered in "Already selected layout habits".
  """

private func appDecisionPrompt(
  _ request: OnboardingAppDecisionRequest,
  appList: String,
) -> String {
  let activities = request.selectedActivities.isEmpty
    ? "none selected yet"
    : request.selectedActivities.joined(separator: ", ")
  let habits = request.selectedHabits.isEmpty
    ? "none selected yet"
    : request.selectedHabits.joined(separator: ", ")
  return """
    Person's role: \(request.role.isEmpty ? "not specified" : request.role)
    Selected activities: \(activities)
    Already selected layout habits: \(habits)

    Connected displays:
    \(displayEnvironmentDescription(request.displays))

    Apps on this Mac:
    \(appList)

    Propose 0 to 3 clarifying Tatami app decisions that would genuinely help tailor the workspace plan.
    """
}

private func areRolesCompatibleForStacking(_ first: String?, _ second: String?) -> Bool {
  guard let first, let second else { return false }
  if first == second {
    return true
  }
  let compatibleGroups: [Set<String>] = [
    ["coding-ide", "terminal", "ai-assistant"],
    ["team-messaging", "messaging", "email"],
    ["design", "document-viewer"],
    ["notes-docs", "calendar-tasks", "document-viewer"],
  ]
  return compatibleGroups.contains { $0.contains(first) && $0.contains(second) }
}

private func areRolesCompatibleForPairing(_ first: String?, _ second: String?) -> Bool {
  guard let first, let second else { return false }
  if areRolesCompatibleForStacking(first, second) {
    return true
  }
  let pairingGroups: [Set<String>] = [
    ["coding-ide", "terminal", "ai-assistant", "web-browser", "design"],
    ["design", "web-browser", "notes-docs", "document-viewer"],
    ["notes-docs", "web-browser", "ai-assistant", "document-viewer"],
  ]
  return pairingGroups.contains { $0.contains(first) && $0.contains(second) }
}

func validatedAppDecisions(
  _ proposed: [OnboardingAppDecision],
  apps: [MacApp],
  excluding existingIDs: Set<String> = [],
  selectedHabits: Set<OnboardingWorkflowHabit> = [],
) -> [OnboardingAppDecision] {
  let appByID = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleIdentifier, $0) })
  var seenIDs = existingIDs
  var seenPairKeys = Set<String>()
  var usedSingleApps = Set<String>()
  for id in existingIDs {
    let parts = id.split(separator: ":", maxSplits: 1)
    guard parts.count == 2 else { continue }
    let bundles = parts[1].split(separator: "+").map(String.init)
    if bundles.count == 2 {
      seenPairKeys.insert(bundles.sorted().joined(separator: "+"))
    } else if let single = bundles.first {
      usedSingleApps.insert(single)
    }
  }
  var usedAppsInBatch = Set<String>()
  var result = [OnboardingAppDecision]()

  for decision in proposed {
    var uniqueIDs = [String]()
    for id in decision.bundleIdentifiers where appByID[id] != nil && !uniqueIDs.contains(id) {
      uniqueIDs.append(id)
    }
    let normalizedIDs: [String]
    if decision.kind.requiresTwoApps {
      guard uniqueIDs.count >= 2 else { continue }
      normalizedIDs = Array(uniqueIDs.prefix(2))
      let firstRole = appByID[normalizedIDs[0]].flatMap { semanticRoleHint(for: $0) }
      let secondRole = appByID[normalizedIDs[1]].flatMap { semanticRoleHint(for: $0) }
      switch decision.kind {
      case .stackTogether:
        guard areRolesCompatibleForStacking(firstRole, secondRole) else { continue }
      case .pairInWorkspace:
        guard areRolesCompatibleForPairing(firstRole, secondRole) else { continue }
      default:
        break
      }
      let pairKey = normalizedIDs.sorted().joined(separator: "+")
      guard !seenPairKeys.contains(pairKey) else { continue }
      guard !normalizedIDs.contains(where: usedAppsInBatch.contains) else { continue }
      let clean = OnboardingAppDecision(kind: decision.kind, bundleIdentifiers: normalizedIDs)
      let canonicalKey = "\(decision.kind.rawValue):\(pairKey)"
      guard seenIDs.insert(canonicalKey).inserted, seenIDs.insert(clean.id).inserted else { continue }
      seenPairKeys.insert(pairKey)
      usedAppsInBatch.formUnion(normalizedIDs)
      result.append(clean)
    } else {
      guard let first = uniqueIDs.first else { continue }
      guard !usedAppsInBatch.contains(first), !usedSingleApps.contains(first) else { continue }
      let role = appByID[first].flatMap { semanticRoleHint(for: $0) }
      switch decision.kind {
      case .makeScratchpad:
        // Never suggest putting a primary IDE, design tool, or media editor in a scratchpad.
        guard !isHeavyCanvasRole(role), role != "web-browser" else { continue }
        if role == "messaging" || role == "team-messaging", selectedHabits.contains(.chatAsScratchpad) {
          continue
        }
        if role == "ai-assistant", selectedHabits.contains(.aiAsScratchpad) {
          continue
        }
        if role == "calendar-tasks" || role == "notes-docs", selectedHabits.contains(.notesAsScratchpad) {
          continue
        }

      case .floatAlwaysOnTop:
        guard !isHeavyCanvasRole(role), role != "web-browser" else { continue }
        if role == "notes-docs", selectedHabits.contains(.notesAlwaysOnTop) {
          continue
        }

      case .stackOwnWindows:
        guard isMultiWindowCandidateRole(role), !selectedHabits.contains(.stackAppWindows) else { continue }

      case .makeShared:
        guard !isHeavyCanvasRole(role) else { continue }
        if role == "web-browser", selectedHabits.contains(.browserAsSharedApp) {
          continue
        }

      case .stackTogether,
           .pairInWorkspace:
        continue
      }
      normalizedIDs = [first]
      let clean = OnboardingAppDecision(kind: decision.kind, bundleIdentifiers: normalizedIDs)
      guard seenIDs.insert(clean.id).inserted else { continue }
      usedAppsInBatch.insert(first)
      usedSingleApps.insert(first)
      result.append(clean)
    }
    if result.count == 3 {
      break
    }
  }
  return result
}

// MARK: - GeneratedAppDecisionKind

@available(macOS 26.0, *)
@Generable
private enum GeneratedAppDecisionKind: String, CaseIterable {
  case stackTogether
  case stackOwnWindows
  case pairInWorkspace
  case makeScratchpad
  case makeShared
  case floatAlwaysOnTop

  var domainKind: OnboardingAppDecisionKind {
    switch self {
    case .stackTogether: .stackTogether
    case .stackOwnWindows: .stackOwnWindows
    case .pairInWorkspace: .pairInWorkspace
    case .makeScratchpad: .makeScratchpad
    case .makeShared: .makeShared
    case .floatAlwaysOnTop: .floatAlwaysOnTop
    }
  }
}

// MARK: - GeneratedAppDecisions

@available(macOS 26.0, *)
@Generable
private struct GeneratedAppDecisions {
  @Guide(description: "Zero to three high-signal clarifying app layout decisions; empty if no extra input is needed")
  var decisions: [GeneratedAppDecision]
}

// MARK: - GeneratedAppDecision

@available(macOS 26.0, *)
@Generable
private struct GeneratedAppDecision {
  @Guide(description: "The Tatami layout decision kind")
  var kind: GeneratedAppDecisionKind

  @Guide(
    description:
    "Exactly two exact bundle identifiers for stackTogether or pairInWorkspace; exactly one for stackOwnWindows, makeScratchpad, makeShared, or floatAlwaysOnTop"
  )
  var bundleIdentifiers: [String]
}

extension String {
  fileprivate var normalizedWorkspaceName: String {
    trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }
}

// MARK: - AgentSearchPaths

struct AgentSearchPaths: Sendable {

  // MARK: Internal

  func invalidate() {
    cache.withLock {
      $0.generation &+= 1
      $0.paths = nil
    }
  }

  func resolve(_ discover: () -> [String]) -> [String] {
    let snapshot = cache.withLock { $0 }
    if let paths = snapshot.paths {
      return paths
    }
    // The login shell can block. A previous discovery must not repopulate
    // the cache after the user installs a CLI and requests a fresh lookup.
    let paths = discover()
    cache.withLock {
      if $0.generation == snapshot.generation {
        $0.paths = paths
      }
    }
    return paths
  }

  // MARK: Private

  private let cache = OSAllocatedUnfairLock(initialState: (generation: UInt(0), paths: [String]?.none))

}

private let agentPaths = AgentSearchPaths()

private func resolveUserSearchPaths() -> [String] {
  agentPaths.resolve(discoverUserSearchPaths)
}

private func discoverUserSearchPaths() -> [String] {
  let home = FileManager.default.homeDirectoryForCurrentUser.path
  var paths = [String]()
  var seen = Set<String>()

  func add(_ candidate: String) {
    let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
    paths.append(trimmed)
  }

  // Probe the user's login shell PATH once (with a short 2s guard) so version managers
  // like mise, nvm, fnm, volta, and Homebrew are found even when Tatami is launched from Finder.
  if let shellPath = probeLoginShellPATH() {
    for component in shellPath.split(separator: ":") {
      add(String(component))
    }
  }

  let standardUserPaths = [
    "\(home)/.local/share/mise/shims",
    "\(home)/.local/bin",
    "/opt/homebrew/bin",
    "/opt/homebrew/sbin",
    "/usr/local/bin",
    "\(home)/.npm-global/bin",
    "\(home)/.volta/bin",
    "\(home)/.bun/bin",
    "\(home)/.cargo/bin",
    "\(home)/.asdf/shims",
    "/usr/bin",
    "/bin",
    "/usr/sbin",
    "/sbin",
  ]
  for dir in standardUserPaths {
    add(dir)
  }
  if let currentPath = ProcessInfo.processInfo.environment["PATH"] {
    for component in currentPath.split(separator: ":") {
      add(String(component))
    }
  }

  return paths
}

private func probeLoginShellPATH() -> String? {
  let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
  guard FileManager.default.isExecutableFile(atPath: shell) else { return nil }
  let process = Process()
  process.executableURL = URL(fileURLWithPath: shell)
  process.arguments = ["-lc", "printf %s \"$PATH\""]
  let stdout = Pipe()
  process.standardOutput = stdout
  process.standardError = FileHandle.nullDevice
  process.standardInput = FileHandle.nullDevice

  let done = DispatchSemaphore(value: 0)
  process.terminationHandler = { _ in done.signal() }
  do {
    try process.run()
  } catch {
    return nil
  }
  if done.wait(timeout: .now() + .seconds(2)) == .timedOut {
    process.terminate()
    return nil
  }
  let data = stdout.fileHandleForReading.readDataToEndOfFile()
  guard process.terminationStatus == 0 else { return nil }
  let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
  return output?.isEmpty == false ? output : nil
}

func isLocalAgentExecutable(_ path: String) -> Bool {
  let manager = FileManager.default
  var isDirectory: ObjCBool = false
  return manager.fileExists(atPath: path, isDirectory: &isDirectory)
    && !isDirectory.boolValue && manager.isExecutableFile(atPath: path)
}

private func findExecutable(named name: String, in searchPaths: [String]) -> String? {
  for dir in searchPaths {
    let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name).path
    if isLocalAgentExecutable(candidate) {
      return candidate
    }
  }
  return nil
}

/// Resolve executable paths first. A slow account or model probe should never
/// delay the controls for a different tool or make web chat flash into view.
private func detectInstalledLocalAIAgentStatuses(
  customPaths: [OnboardingLocalAIAgent: String]
) async -> [OnboardingLocalAIAgentStatus] {
  await Task.detached(priority: .utility) {
    let paths = resolveUserSearchPaths()
    return OnboardingLocalAIAgent.allCases.map { agent in
      let detected = findExecutable(named: agent.executableName, in: paths)
      let trimmed = customPaths[agent]?.trimmingCharacters(in: .whitespacesAndNewlines)
      let custom = trimmed?.isEmpty == false ? trimmed : nil
      let executable = custom ?? detected
      return OnboardingLocalAIAgentStatus(
        agent: agent,
        detectedPath: detected,
        customPath: custom,
        executableIsValid: executable.map(isLocalAgentExecutable) ?? false,
        availableModels: defaultModelOptions(for: agent, detectedModel: nil),
      )
    }
  }.value
}

private func inspectInstalledLocalAgent(_ status: OnboardingLocalAIAgentStatus) async -> OnboardingLocalAIAgentStatus {
  guard status.isAvailable, let path = status.effectivePath else { return status }
  let agent = status.agent
  let (paths, defaults) = await Task.detached(priority: .utility) {
    (resolveUserSearchPaths(), readLocalAgentConfigDefaults(for: agent))
  }.value
  var result = status
  result.detectedModel = defaults.model
  result.detectedEffort = defaults.effort
  result.availableModels = defaultModelOptions(for: agent, detectedModel: defaults.model)
  guard !Task.isCancelled else { return result }
  // A custom Codex provider can work without a ChatGPT sign-in. The
  // provider's own authentication status is not reported by login status.
  if let provider = defaults.customProvider {
    result.accountState = .customProvider(provider)
  } else {
    result.accountState = await probeLocalAgentAccountState(agent: agent, executablePath: path, searchPaths: paths)
  }
  if agent == .antigravity, !Task.isCancelled {
    let discovered = await probeAgyAvailableModels(executablePath: path, searchPaths: paths)
    if !discovered.isEmpty {
      result.availableModels = discovered
    }
  }
  return result
}

// MARK: - ClaudeAuthStatusPayload

private struct ClaudeAuthStatusPayload: Decodable {
  var loggedIn: Bool?
  var email: String?
  var orgName: String?
  var authMethod: String?
}

// MARK: - AgyUsagePayload

private struct AgyUsagePayload: Decodable {
  var status: String?
}

private func runQuickStatusProbe(
  executablePath: String,
  arguments: [String],
  searchPaths: [String],
  timeoutSeconds: Int = 6,
) async -> (exitCode: Int32, stdout: String, stderr: String)? {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: executablePath)
  process.arguments = arguments
  var environment = ProcessInfo.processInfo.environment
  environment["PATH"] = searchPaths.joined(separator: ":")
  environment["NO_COLOR"] = "1"
  process.environment = environment
  process.standardInput = FileHandle.nullDevice
  let stdoutPipe = Pipe()
  let stderrPipe = Pipe()
  process.standardOutput = stdoutPipe
  process.standardError = stderrPipe

  let stdoutBuffer = OSAllocatedUnfairLock(initialState: Data())
  let stderrBuffer = OSAllocatedUnfairLock(initialState: Data())
  stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
    let chunk = handle.availableData
    guard !chunk.isEmpty else {
      handle.readabilityHandler = nil
      return
    }
    stdoutBuffer.withLock { $0.append(chunk) }
  }
  stderrPipe.fileHandleForReading.readabilityHandler = { handle in
    let chunk = handle.availableData
    guard !chunk.isEmpty else {
      handle.readabilityHandler = nil
      return
    }
    stderrBuffer.withLock { $0.append(chunk) }
  }

  return await withTaskCancellationHandler {
    defer {
      stdoutPipe.fileHandleForReading.readabilityHandler = nil
      stderrPipe.fileHandleForReading.readabilityHandler = nil
    }
    let timedOut = OSAllocatedUnfairLock(initialState: false)
    let timeoutTask = Task {
      try? await Task.sleep(for: .seconds(timeoutSeconds))
      guard !Task.isCancelled else { return }
      if process.isRunning {
        timedOut.withLock { $0 = true }
        process.terminate()
      }
    }
    defer { timeoutTask.cancel() }

    let exitCode: Int32? = await withCheckedContinuation { continuation in
      let resumed = OSAllocatedUnfairLock(initialState: false)
      process.terminationHandler = { finished in
        timeoutTask.cancel()
        let tailOut = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        if !tailOut.isEmpty {
          stdoutBuffer.withLock { $0.append(tailOut) }
        }
        let tailErr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        if !tailErr.isEmpty {
          stderrBuffer.withLock { $0.append(tailErr) }
        }
        let shouldResume = resumed.withLock { already -> Bool in
          if already {
            return false
          }
          already = true
          return true
        }
        if shouldResume {
          continuation.resume(returning: finished.terminationStatus)
        }
      }
      do {
        try process.run()
      } catch {
        timeoutTask.cancel()
        let shouldResume = resumed.withLock { already -> Bool in
          if already {
            return false
          }
          already = true
          return true
        }
        if shouldResume {
          continuation.resume(returning: nil)
        }
      }
    }

    guard let exitCode, !timedOut.withLock({ $0 }) else { return nil }
    let out = String(data: stdoutBuffer.withLock { $0 }, encoding: .utf8) ?? ""
    let err = String(data: stderrBuffer.withLock { $0 }, encoding: .utf8) ?? ""
    return (exitCode, out, err)
  } onCancel: {
    if process.isRunning {
      process.terminate()
    }
  }
}

private func probeLocalAgentAccountState(
  agent: OnboardingLocalAIAgent,
  executablePath: String,
  searchPaths: [String],
) async -> OnboardingLocalAIAgentStatus.AccountState {
  switch agent {
  case .claudeCode:
    guard
      let result = await runQuickStatusProbe(
        executablePath: executablePath,
        arguments: ["auth", "status"],
        searchPaths: searchPaths,
      )
    else { return .unknown }
    if
      let data = extractedJSONObject(from: result.stdout).data(using: .utf8),
      let payload = try? JSONDecoder().decode(ClaudeAuthStatusPayload.self, from: data)
    {
      if payload.loggedIn == true {
        let label = payload.email ?? payload.orgName ?? payload.authMethod
        return .signedIn(label)
      }
      if payload.loggedIn == false {
        return .signedOut
      }
    }
    return result.exitCode == 0 ? .signedIn(nil) : .signedOut

  case .codex:
    guard
      let result = await runQuickStatusProbe(
        executablePath: executablePath,
        arguments: ["login", "status"],
        searchPaths: searchPaths,
      )
    else { return .unknown }
    let combined = "\(result.stdout)\n\(result.stderr)"
    if
      let line = combined
        .components(separatedBy: .newlines)
        .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        .first(where: { $0.localizedCaseInsensitiveContains("logged in") })
    {
      if line.localizedCaseInsensitiveContains("not logged in") {
        return .signedOut
      }
      if let range = line.range(of: "using ", options: .caseInsensitive) {
        let method = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return .signedIn(method.isEmpty ? nil : method)
      }
      return .signedIn(nil)
    }
    return result.exitCode == 0 ? .signedIn(nil) : .signedOut

  case .antigravity:
    guard
      let result = await runQuickStatusProbe(
        executablePath: executablePath,
        arguments: ["usage", "--json"],
        searchPaths: searchPaths,
        timeoutSeconds: 8,
      )
    else { return .unknown }
    if
      let data = extractedJSONObject(from: result.stdout).data(using: .utf8),
      let payload = try? JSONDecoder().decode(AgyUsagePayload.self, from: data),
      payload.status?.uppercased() == "SUCCESS"
    {
      return .signedIn(nil)
    }
    if result.exitCode == 0, !result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return .signedIn(nil)
    }
    return .signedOut
  }
}

private func extractConciseCLIError(from text: String) -> String? {
  let lines = text
    .components(separatedBy: .newlines)
    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    .filter { !$0.isEmpty }
  if
    let errorLine = lines.last(where: {
      $0.localizedCaseInsensitiveContains("ERROR:")
        || $0.localizedCaseInsensitiveContains("usage limit")
        || $0.localizedCaseInsensitiveContains("not logged in")
        || $0.localizedCaseInsensitiveContains("authenticate")
        || $0.localizedCaseInsensitiveContains("sign in")
    })
  {
    let cleaned = errorLine.replacing("ERROR:", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return cleaned.count > 180 ? String(cleaned.prefix(180)) + "…" : cleaned
  }
  guard let last = lines.last else { return nil }
  return last.count > 180 ? String(last.prefix(180)) + "…" : last
}

// MARK: - LocalAgentConfigDefaults

struct LocalAgentConfigDefaults: Equatable, Sendable {
  var model: String?
  var effort: String?
  var customProvider: String?

  static func codex(home: URL, environment: [String: String]) -> Self {
    struct Config: Decodable {
      let model: String?
      let provider: String?
      let effort: String?

      enum CodingKeys: String, CodingKey {
        case model
        case provider = "model_provider"
        case effort = "model_reasoning_effort"
      }
    }

    let locations: [URL] =
      if let root = environment["CODEX_HOME"], !root.isEmpty {
        [URL(fileURLWithPath: root, isDirectory: true)]
      } else {
        [home.appendingPathComponent(".codex"), home.appendingPathComponent(".config/codex")]
      }
    for location in locations {
      let file = location.appendingPathComponent("config.toml")
      guard let toml = try? String(contentsOf: file, encoding: .utf8) else { continue }
      guard let parsed = try? TOMLDecoder().decode(Config.self, from: toml) else { return Self() }
      return Self(
        model: parsed.model,
        effort: parsed.effort,
        customProvider: parsed.provider.flatMap { $0 == "openai" || $0.isEmpty ? nil : $0 },
      )
    }
    return Self()
  }
}

private func readLocalAgentConfigDefaults(for agent: OnboardingLocalAIAgent) -> LocalAgentConfigDefaults {
  let home = FileManager.default.homeDirectoryForCurrentUser.path
  switch agent {
  case .claudeCode:
    for path in ["\(home)/.config/claude-code/settings.json", "\(home)/.claude/settings.json"] {
      guard
        let data = FileManager.default.contents(atPath: path),
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      else { continue }
      let model = (object["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      let effort = ((object["effortLevel"] as? String) ?? (object["effort"] as? String))?
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if model?.isEmpty == false || effort?.isEmpty == false {
        return LocalAgentConfigDefaults(
          model: model?.isEmpty == false ? model : nil,
          effort: effort?.isEmpty == false ? effort : nil,
        )
      }
    }
    return LocalAgentConfigDefaults()

  case .codex:
    return .codex(home: FileManager.default.homeDirectoryForCurrentUser, environment: ProcessInfo.processInfo.environment)

  case .antigravity:
    let path = "\(home)/.gemini/antigravity-cli/settings.json"
    guard
      let data = FileManager.default.contents(atPath: path),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return LocalAgentConfigDefaults() }
    let model = (object["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let effort = (object["effort"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    return LocalAgentConfigDefaults(
      model: model?.isEmpty == false ? model : nil,
      effort: effort?.isEmpty == false ? effort : nil,
    )
  }
}

private func defaultModelOptions(
  for agent: OnboardingLocalAIAgent,
  detectedModel: String?,
) -> [OnboardingLocalAIAgentModelOption] {
  var options: [OnboardingLocalAIAgentModelOption] =
    switch agent {
    case .claudeCode:
      [
        .init(id: "opus", displayName: "Claude Opus"),
        .init(id: "sonnet", displayName: "Claude Sonnet"),
        .init(id: "haiku", displayName: "Claude Haiku"),
      ]

    case .codex:
      [
        .init(id: "gpt-5.4", displayName: "gpt-5.4"),
        .init(id: "gpt-5.3-codex", displayName: "gpt-5.3-codex"),
        .init(id: "o3", displayName: "o3"),
        .init(id: "o4-mini", displayName: "o4-mini"),
      ]

    case .antigravity:
      []
    }
  if let detectedModel, !detectedModel.isEmpty, !options.contains(where: { $0.id == detectedModel }) {
    options.insert(.init(id: detectedModel, displayName: detectedModel), at: 0)
  }
  return options
}

private let cachedAgyModels = OSAllocatedUnfairLock<[OnboardingLocalAIAgentModelOption]?>(initialState: nil)

private func probeAgyAvailableModels(
  executablePath: String,
  searchPaths: [String],
) async -> [OnboardingLocalAIAgentModelOption] {
  if let cached = cachedAgyModels.withLock({ $0 }) {
    return cached
  }
  guard
    let result = await runQuickStatusProbe(
      executablePath: executablePath,
      arguments: ["models"],
      searchPaths: searchPaths,
      timeoutSeconds: 8,
    ),
    result.exitCode == 0
  else { return [] }
  var options = [OnboardingLocalAIAgentModelOption]()
  var seen = Set<String>()
  for rawLine in result.stdout.components(separatedBy: .newlines) {
    let parts = rawLine.split(separator: "\t", maxSplits: 1)
    guard parts.count == 2 else { continue }
    let id = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
    let name = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !id.isEmpty, !name.isEmpty, seen.insert(id).inserted else { continue }
    options.append(.init(id: id, displayName: name))
  }
  if !options.isEmpty {
    let resolved = options
    cachedAgyModels.withLock { $0 = resolved }
  }
  return options
}

private func runLocalAIAgentRecommendation(
  agent: OnboardingLocalAIAgent,
  override: OnboardingLocalAIAgentOverride?,
  prompt: String,
) async throws -> String {
  let searchPaths = await Task.detached(priority: .userInitiated) {
    resolveUserSearchPaths()
  }.value
  let trimmedCustom = override?.binaryPath?.trimmingCharacters(in: .whitespacesAndNewlines)
  let executablePath: String? =
    if let trimmedCustom, !trimmedCustom.isEmpty {
      isLocalAgentExecutable(trimmedCustom) ? trimmedCustom : nil
    } else {
      findExecutable(named: agent.executableName, in: searchPaths)
    }
  guard let executablePath else {
    throw OnboardingRecommendationError.cliNotInstalled(agent: agent)
  }

  let customModel = override?.model?.trimmingCharacters(in: .whitespacesAndNewlines)
  let customEffort = override?.effort?.trimmingCharacters(in: .whitespacesAndNewlines)

  let tempDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("tatami-ai-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
  let codexOutputURL = tempDir.appendingPathComponent("codex-output.txt")

  let process = Process()
  process.executableURL = URL(fileURLWithPath: executablePath)
  process.currentDirectoryURL = tempDir
  var environment = ProcessInfo.processInfo.environment
  environment["PATH"] = searchPaths.joined(separator: ":")
  environment["NO_COLOR"] = "1"
  process.environment = environment

  let stdinPipe: Pipe?
  switch agent {
  case .claudeCode:
    var args = [
      "-p",
      "--output-format",
      "text",
      "--no-session-persistence",
      "--tools",
      "",
      "--disable-slash-commands",
      "--strict-mcp-config",
      "--mcp-config",
      "{\"mcpServers\":{}}",
    ]
    if let customModel, !customModel.isEmpty {
      args.append(contentsOf: ["--model", customModel])
    }
    if let customEffort, !customEffort.isEmpty {
      args.append(contentsOf: ["--effort", customEffort])
    }
    process.arguments = args
    let pipe = Pipe()
    process.standardInput = pipe
    stdinPipe = pipe

  case .codex:
    var args = [
      "exec",
      "--skip-git-repo-check",
      "--ephemeral",
      "--sandbox",
      "read-only",
      "--color",
      "never",
    ]
    if let customModel, !customModel.isEmpty {
      args.append(contentsOf: ["--model", customModel])
    }
    if let customEffort, !customEffort.isEmpty {
      args.append(contentsOf: ["-c", "model_reasoning_effort=\"\(customEffort)\""])
    }
    args.append(contentsOf: ["-o", codexOutputURL.path, "-"])
    process.arguments = args
    let pipe = Pipe()
    process.standardInput = pipe
    stdinPipe = pipe

  case .antigravity:
    var args = [
      "--output-format",
      "text",
      "--disable-slash-commands",
      "--print-timeout",
      "120s",
    ]
    if let customModel, !customModel.isEmpty {
      args.append(contentsOf: ["--model", customModel])
    }
    if let customEffort, !customEffort.isEmpty {
      args.append(contentsOf: ["--effort", customEffort])
    }
    args.append(contentsOf: ["--print", prompt])
    process.arguments = args
    process.standardInput = FileHandle.nullDevice
    stdinPipe = nil
  }

  let stdoutPipe = Pipe()
  let stderrPipe = Pipe()
  process.standardOutput = stdoutPipe
  process.standardError = stderrPipe

  let stdoutBuffer = OSAllocatedUnfairLock(initialState: Data())
  let stderrBuffer = OSAllocatedUnfairLock(initialState: Data())
  stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
    let chunk = handle.availableData
    guard !chunk.isEmpty else {
      handle.readabilityHandler = nil
      return
    }
    stdoutBuffer.withLock { $0.append(chunk) }
  }
  stderrPipe.fileHandleForReading.readabilityHandler = { handle in
    let chunk = handle.availableData
    guard !chunk.isEmpty else {
      handle.readabilityHandler = nil
      return
    }
    stderrBuffer.withLock { $0.append(chunk) }
  }

  let didTimeout = OSAllocatedUnfairLock(initialState: false)

  return try await withTaskCancellationHandler {
    defer {
      stdoutPipe.fileHandleForReading.readabilityHandler = nil
      stderrPipe.fileHandleForReading.readabilityHandler = nil
      try? FileManager.default.removeItem(at: tempDir)
    }

    let timeoutTask = Task {
      try? await Task.sleep(for: .seconds(120))
      guard !Task.isCancelled else { return }
      if process.isRunning {
        didTimeout.withLock { $0 = true }
        process.terminate()
      }
    }
    defer { timeoutTask.cancel() }

    let exitCode: Int32 = try await withCheckedThrowingContinuation { continuation in
      let resumed = OSAllocatedUnfairLock(initialState: false)

      process.terminationHandler = { finished in
        timeoutTask.cancel()
        // Drain any remaining bytes from both pipes after process exit.
        let tailOut = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        if !tailOut.isEmpty {
          stdoutBuffer.withLock { $0.append(tailOut) }
        }
        let tailErr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        if !tailErr.isEmpty {
          stderrBuffer.withLock { $0.append(tailErr) }
        }
        let shouldResume = resumed.withLock { already -> Bool in
          if already {
            return false
          }
          already = true
          return true
        }
        if shouldResume {
          continuation.resume(returning: finished.terminationStatus)
        }
      }

      do {
        try process.run()
        if let stdinPipe, let promptData = prompt.data(using: .utf8) {
          DispatchQueue.global(qos: .userInitiated).async {
            try? stdinPipe.fileHandleForWriting.write(contentsOf: promptData)
            try? stdinPipe.fileHandleForWriting.close()
          }
        }
      } catch {
        timeoutTask.cancel()
        let shouldResume = resumed.withLock { already -> Bool in
          if already {
            return false
          }
          already = true
          return true
        }
        if shouldResume {
          continuation.resume(throwing: error)
        }
      }
    }

    try Task.checkCancellation()

    if didTimeout.withLock({ $0 }) {
      throw OnboardingRecommendationError.cliTimedOut(agent: agent)
    }

    let stdoutText = String(data: stdoutBuffer.withLock { $0 }, encoding: .utf8) ?? ""
    let stderrText = String(data: stderrBuffer.withLock { $0 }, encoding: .utf8) ?? ""
    let codexFileText = (try? String(contentsOf: codexOutputURL, encoding: .utf8)) ?? ""
    let primaryOutput = agent == .codex && !codexFileText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? codexFileText
      : stdoutText

    guard exitCode == 0 else {
      let detail = extractConciseCLIError(from: stderrText) ?? extractConciseCLIError(from: stdoutText)
      throw OnboardingRecommendationError.cliFailed(agent: agent, detail: detail)
    }
    guard !primaryOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      let detail = extractConciseCLIError(from: stderrText)
      throw OnboardingRecommendationError.cliFailed(agent: agent, detail: detail)
    }
    return primaryOutput
  } onCancel: {
    if process.isRunning {
      process.terminate()
    }
  }
}

// MARK: - OnboardingRecommendationError

enum OnboardingRecommendationError: Error, LocalizedError {
  case invalidResponse
  case unavailable
  case cliNotInstalled(agent: OnboardingLocalAIAgent)
  case cliTimedOut(agent: OnboardingLocalAIAgent)
  case cliFailed(agent: OnboardingLocalAIAgent, detail: String?)
  case cliInvalidResponse(agent: OnboardingLocalAIAgent)

  // MARK: Internal

  var errorDescription: String? {
    switch self {
    case .invalidResponse:
      String(localized: "That result did not match Tatami's workspace format.")

    case .unavailable:
      String(localized: "Apple Intelligence is unavailable right now.")

    case .cliNotInstalled(let agent):
      String(localized: "\(agent.displayName) CLI was not found on this Mac.")

    case .cliTimedOut(let agent):
      String(localized: "\(agent.displayName) took too long to respond. Try again or pick another AI.")

    case .cliFailed(let agent, let detail):
      if let detail, !detail.isEmpty {
        "\(agent.displayName): \(detail)"
      } else {
        String(
          localized: "\(agent.displayName) could not finish this recommendation. Make sure you're signed in, or try another AI."
        )
      }

    case .cliInvalidResponse(let agent):
      String(
        localized: "\(agent.displayName) returned a response that did not match Tatami's JSON format. Try again or pick another AI."
      )
    }
  }
}
