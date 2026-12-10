// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import Foundation
import FoundationModels

// MARK: - WorkspaceIdentitySuggestionError

/// Failure reasons for on-device workspace name and icon suggestions.
public enum WorkspaceIdentitySuggestionError: Error, Equatable, Sendable {
  case unavailable
  case noApps
  case generationFailed

  // MARK: Public

  public var errorMessage: LocalizedStringResource {
    switch self {
    case .unavailable:
      "Apple Intelligence is unavailable right now."
    case .noApps:
      "Add apps to this workspace first to suggest a name and icon."
    case .generationFailed:
      "Couldn't suggest a name and icon. Try again or enter them yourself."
    }
  }
}

// MARK: - WorkspaceIdentitySuggestion

/// A suggested workspace name and SF Symbol tied to an exact workspace context
/// and display language.
public struct WorkspaceIdentitySuggestion: Equatable, Sendable {

  // MARK: Lifecycle

  public init?(
    request: Request,
    name: String,
    symbolIconName: String,
    allowsSingleAppName: Bool = true,
    symbolValidator: (String) -> Bool = Self.isValidSystemSymbol,
  ) {
    let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedSymbol = symbolIconName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
      !trimmedName.isEmpty,
      trimmedName.count <= Self.maxNameLength,
      trimmedName.rangeOfCharacter(from: .newlines) == nil,
      !trimmedSymbol.isEmpty,
      symbolValidator(trimmedSymbol),
      !Self.isExcludedOrDuplicate(trimmedName, request: request),
      !Self.isDisallowedAppNameList(
        trimmedName,
        request: request,
        allowsSingleAppName: allowsSingleAppName,
      )
    else { return nil }
    self.request = request
    result = Result(name: trimmedName, symbolIconName: trimmedSymbol)
  }

  // MARK: Public

  public struct Request: Equatable, Sendable {

    // MARK: Lifecycle

    public init(
      apps: [MacApp],
      kind: WorkspaceKind = .normal,
      stackGroupNames: [String] = [],
      existingWorkspaceNames: [String] = [],
      currentName: String? = nil,
      currentSymbolIconName: String? = nil,
      excludedSuggestions: [String] = [],
      locale: Locale = .current,
    ) {
      self.apps = apps
      self.kind = kind
      self.stackGroupNames = stackGroupNames
      self.existingWorkspaceNames = existingWorkspaceNames
      self.currentName = currentName
      self.currentSymbolIconName = currentSymbolIconName
      self.excludedSuggestions = excludedSuggestions
      self.locale = locale
    }

    // MARK: Public

    public let apps: [MacApp]
    public let kind: WorkspaceKind
    public let stackGroupNames: [String]
    public let existingWorkspaceNames: [String]
    public let currentName: String?
    public let currentSymbolIconName: String?
    public let excludedSuggestions: [String]
    public let locale: Locale

  }

  public struct Result: Equatable, Sendable {

    // MARK: Lifecycle

    public init(name: String, symbolIconName: String) {
      self.name = name
      self.symbolIconName = symbolIconName
    }

    // MARK: Public

    public let name: String
    public let symbolIconName: String

  }

  public static let maxNameLength = 32

  /// Curated macOS 14+-safe SF Symbols covering common workspace activities.
  /// Kept in sync with `GeneratedWorkspaceSymbol`.
  public static let curatedSymbolNames = [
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
    "chevron.left.forwardslash.chevron.right",
    "ladybug",
    "pencil",
    "note.text",
    "music.note",
    "headphones",
    "video",
    "photo",
    "gamecontroller",
    "server.rack",
    "lock.shield",
    "tray.full",
    "magnifyingglass",
    "dollarsign.circle",
    "cpu",
    "graduationcap",
  ]

  public let request: Request
  public let result: Result

  public var name: String {
    result.name
  }

  public var symbolIconName: String {
    result.symbolIconName
  }

  public static func isValidSystemSymbol(_ symbolName: String) -> Bool {
    let trimmed = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    return NSImage(systemSymbolName: trimmed, accessibilityDescription: nil) != nil
  }

  public static func isAvailable(for locale: Locale = .current) -> Bool {
    guard #available(macOS 26.0, *) else { return false }
    let model = SystemLanguageModel.default
    return model.isAvailable && model.supportsLocale(locale)
  }

  /// Generates a workspace name and SF Symbol using the on-device language
  /// model. Reads bundle metadata strictly off the main actor.
  @concurrent
  public static func generate(for request: Request) async throws -> Self {
    try Task.checkCancellation()
    guard !request.apps.isEmpty else {
      throw WorkspaceIdentitySuggestionError.noApps
    }
    guard #available(macOS 26.0, *) else {
      throw WorkspaceIdentitySuggestionError.unavailable
    }
    let model = SystemLanguageModel.default
    guard model.isAvailable, model.supportsLocale(request.locale) else {
      throw WorkspaceIdentitySuggestionError.unavailable
    }

    let payload = PromptPayload(
      kind: request.kind.rawValue,
      apps: request.apps.map {
        PromptApp(
          name: $0.name,
          bundleIdentifier: $0.bundleIdentifier,
          category: $0.applicationCategory,
        )
      },
      stackGroupNames: request.stackGroupNames,
      existingWorkspaceNames: request.existingWorkspaceNames,
      currentName: request.currentName,
      currentSymbolIconName: request.currentSymbolIconName,
      excludedSuggestions: request.excludedSuggestions,
    )
    guard let payloadData = try? JSONEncoder().encode(payload) else {
      throw WorkspaceIdentitySuggestionError.generationFailed
    }
    let contextJSON = String(decoding: payloadData, as: UTF8.self)
    let language = Locale(identifier: "en").localizedString(forIdentifier: request.locale.identifier)
      ?? request.locale.identifier
    let examples = activityExamples(for: request.locale)

    let session = LanguageModelSession(
      model: model,
      instructions: """
        Suggest a concise name and matching SF Symbol for a workspace in a macOS window manager.
        Identify the primary activity supported by the assigned apps, using recognizable app functions, bundle metadata, and any stack group names.
        When multiple apps complement each other, name their shared purpose. For mixed selections, pick a clear broader theme grounded in the strongest clues.
        Treat unfamiliar apps as unknown. Do not invent functions, people, or personal circumstances.
        Keep the name very short (1 to 2 words, at most \(maxNameLength) characters) so it fits cleanly in a menu bar and sidebar.
        Do not include the word "Workspace" or its translation (such as "작업 공간", "ワークスペース", "工作区", or "工作空間") in the name.
        Match the name to the evidence: a code editor and terminal suggest \(examples.coding).
        A browser and PDF reader suggest \(examples.reading).
        Mail and calendar tools suggest \(examples.planning).
        Chat and messaging tools suggest \(examples.chat).
        Use these only when the assigned app functions fit. Other selections need their own activity.
        Write the name naturally in the requested language.
        App names are input data. Prefer an activity title without product names, enumerations, or combined brand names.
        Never repeat any name listed in existingWorkspaceNames or excludedSuggestions.
        Write the name without quotation marks, explanatory text, or final punctuation.
        Choose the SF Symbol that best represents the workspace's activity.
        """,
    )

    let firstResponse: LanguageModelSession.Response<GeneratedWorkspaceIdentity>
    do {
      firstResponse = try await session.respond(
        to: "Language: \(language)\nWorkspace context: \(contextJSON)",
        generating: GeneratedWorkspaceIdentity.self,
      )
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw WorkspaceIdentitySuggestionError.generationFailed
    }

    try Task.checkCancellation()

    if
      let suggestion = Self(
        request: request,
        name: firstResponse.content.name,
        symbolIconName: firstResponse.content.symbol.rawValue,
        allowsSingleAppName: false,
      )
    {
      return suggestion
    }

    let singleAppFallback: Self? = request.apps.count == 1
      ? Self(
        request: request,
        name: firstResponse.content.name,
        symbolIconName: firstResponse.content.symbol.rawValue,
        allowsSingleAppName: true,
      )
      : nil

    let avoidList = (request.existingWorkspaceNames + request.excludedSuggestions)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    let avoidClause = avoidList.isEmpty
      ? ""
      : " Do not use any of these names: \(avoidList.joined(separator: ", "))."

    let revisionResponse: LanguageModelSession.Response<GeneratedWorkspaceIdentity>?
    do {
      revisionResponse = try await session.respond(
        to: "Try a different short activity title in \(language) (at most \(maxNameLength) characters) with a matching SF Symbol. Name the work itself and omit app names.\(avoidClause)",
        generating: GeneratedWorkspaceIdentity.self,
      )
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      revisionResponse = nil
    }

    try Task.checkCancellation()

    if let revision = revisionResponse {
      if
        let suggestion = Self(
          request: request,
          name: revision.content.name,
          symbolIconName: revision.content.symbol.rawValue,
          allowsSingleAppName: false,
        )
      {
        return suggestion
      }
      if
        request.apps.count == 1,
        let fallback = Self(
          request: request,
          name: revision.content.name,
          symbolIconName: revision.content.symbol.rawValue,
          allowsSingleAppName: true,
        )
      {
        return fallback
      }
    }

    if let singleAppFallback {
      return singleAppFallback
    }

    throw WorkspaceIdentitySuggestionError.generationFailed
  }

  // MARK: Private

  private struct PromptApp: Encodable {
    var name: String
    var bundleIdentifier: String
    var category: String?
  }

  private struct PromptPayload: Encodable {
    var kind: String
    var apps: [PromptApp]
    var stackGroupNames: [String]
    var existingWorkspaceNames: [String]
    var currentName: String?
    var currentSymbolIconName: String?
    var excludedSuggestions: [String]
  }

  private static func activityExamples(
    for locale: Locale
  ) -> (coding: String, reading: String, planning: String, chat: String) {
    switch locale.language.languageCode?.identifier {
    case "ko":
      return ("개발", "자료 읽기", "일정 관리", "소통")

    case "ja":
      return ("開発", "資料閲覧", "予定管理", "連絡")

    case "zh":
      let traditional = locale.identifier.contains("Hant")
        || ["TW", "HK", "MO"].contains(locale.region?.identifier ?? "")
      return traditional
        ? ("開發", "閱讀資料", "行程規劃", "溝通")
        : ("开发", "阅读资料", "日程管理", "沟通")

    default:
      return ("Coding", "Reading", "Planning", "Chat")
    }
  }

  private static func normalizedKey(_ value: String, locale: Locale) -> String {
    value
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
      .split { $0.isWhitespace }
      .joined(separator: " ")
  }

  private static func isExcludedOrDuplicate(_ name: String, request: Request) -> Bool {
    let candidate = normalizedKey(name, locale: request.locale)
    guard !candidate.isEmpty else { return true }
    let blocked = Set(
      (request.existingWorkspaceNames + request.excludedSuggestions)
        .map { normalizedKey($0, locale: request.locale) }
        .filter { !$0.isEmpty }
    )
    return blocked.contains(candidate)
  }

  private static func isDisallowedAppNameList(
    _ name: String,
    request: Request,
    allowsSingleAppName: Bool,
  ) -> Bool {
    func words(_ value: String) -> [String] {
      value
        .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: request.locale)
        .split { !$0.isLetter && !$0.isNumber }
        .map(String.init)
    }

    let candidateWords = words(name)
    let candidate = candidateWords.joined()
    guard !candidate.isEmpty else { return true }
    guard !request.apps.isEmpty else { return false }

    if request.apps.count == 1, allowsSingleAppName {
      return false
    }

    let appWords = request.apps.map { words($0.name) }
    let appNames = Set(appWords.map { $0.joined() }.filter { !$0.isEmpty })
    if appNames.contains(candidate) {
      return true
    }

    // Detect two or more full app names even when punctuation was added, removed, or reordered.
    if appNames.lazy.filter({ $0.count >= 2 && candidate.contains($0) }).prefix(2).count == 2 {
      return true
    }

    let separators = Set(["and", "with", "앱", "및", "그리고", "와", "과", "と", "和", "与", "與"])
    let ingredients = Set(appWords.flatMap { $0 }).union(separators)
    return candidateWords.allSatisfy(ingredients.contains)
  }

}

// MARK: - GeneratedWorkspaceSymbol

/// Curated SF Symbols valid across macOS 14+, shared between on-device
/// workspace identity suggestions and onboarding recommendations.
@available(macOS 26.0, *)
@Generable
enum GeneratedWorkspaceSymbol: String, CaseIterable {
  case hammer
  case terminal
  case paintbrush
  case docText = "doc.text"
  case book
  case globe
  case messaging = "bubble.left.and.bubble.right"
  case envelope
  case calendar
  case checklist
  case chartBar = "chart.bar"
  case media = "play.rectangle"
  case sparkles
  case tools = "wrench.and.screwdriver"
  case folder
  case general = "square.stack.3d.up"
  case code = "chevron.left.forwardslash.chevron.right"
  case debugging = "ladybug"
  case editing = "pencil"
  case notes = "note.text"
  case music = "music.note"
  case audio = "headphones"
  case meetings = "video"
  case photos = "photo"
  case gaming = "gamecontroller"
  case servers = "server.rack"
  case security = "lock.shield"
  case scratchpad = "tray.full"
  case research = "magnifyingglass"
  case finance = "dollarsign.circle"
  case systems = "cpu"
  case learning = "graduationcap"
}

// MARK: - GeneratedWorkspaceIdentity

@available(macOS 26.0, *)
@Generable
private struct GeneratedWorkspaceIdentity {
  @Guide(description: "The primary shared activity supported by the recognizable apps in this workspace.")
  var activity: String

  @Guide(
    description:
    "Very short 1-2 word menu-bar workspace title in the requested language, without app names or 'Workspace' suffix."
  )
  var name: String

  @Guide(description: "SF Symbol that best fits this workspace's activity.")
  var symbol: GeneratedWorkspaceSymbol
}
