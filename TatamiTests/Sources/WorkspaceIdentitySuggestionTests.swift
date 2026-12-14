// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Dependencies
import Foundation
import IdentifiedCollections
import Testing

@testable import TatamiKit

// MARK: - WorkspaceIdentitySuggestionTests

struct WorkspaceIdentitySuggestionTests {
  @Test
  func `curated symbol catalog contains only valid system symbols and stays synced`() {
    #expect(!WorkspaceIdentitySuggestion.curatedSymbolNames.isEmpty)
    #expect(
      Set(WorkspaceIdentitySuggestion.curatedSymbolNames).count
        == WorkspaceIdentitySuggestion.curatedSymbolNames.count
    )
    for symbol in WorkspaceIdentitySuggestion.curatedSymbolNames {
      #expect(WorkspaceIdentitySuggestion.isValidSystemSymbol(symbol), "Invalid SF Symbol: \(symbol)")
    }
    if #available(macOS 26.0, *) {
      #expect(
        GeneratedWorkspaceSymbol.allCases.map(\.rawValue)
          == WorkspaceIdentitySuggestion.curatedSymbolNames
      )
    }
  }

  @Test
  func `validation trims values and enforces length, single-line, and symbol checks`() throws {
    let safari = MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
    let preview = MacApp(bundleIdentifier: "com.apple.Preview", name: "Preview")
    let request = WorkspaceIdentitySuggestion.Request(
      apps: [safari, preview],
      locale: Locale(identifier: "en"),
    )

    let valid = try #require(WorkspaceIdentitySuggestion(
      request: request,
      name: "  Research  ",
      symbolIconName: "  book  ",
    ))
    #expect(valid.name == "Research")
    #expect(valid.symbolIconName == "book")
    #expect(valid.result == .init(name: "Research", symbolIconName: "book"))

    let maxLengthName = String(repeating: "a", count: WorkspaceIdentitySuggestion.maxNameLength)
    #expect(WorkspaceIdentitySuggestion(request: request, name: maxLengthName, symbolIconName: "book") != nil)

    let tooLongName = String(repeating: "a", count: WorkspaceIdentitySuggestion.maxNameLength + 1)
    #expect(WorkspaceIdentitySuggestion(request: request, name: tooLongName, symbolIconName: "book") == nil)

    #expect(WorkspaceIdentitySuggestion(request: request, name: "   ", symbolIconName: "book") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "Research\nNotes", symbolIconName: "book") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "---", symbolIconName: "book") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "Research", symbolIconName: "") == nil)
    #expect(
      WorkspaceIdentitySuggestion(
        request: request,
        name: "Research",
        symbolIconName: "not.a.real.tatami.symbol",
      ) == nil
    )
  }

  @Test
  func `validation rejects duplicates of existing workspace names and excluded suggestions`() {
    let apps = [
      MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode"),
      MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal"),
    ]
    let request = WorkspaceIdentitySuggestion.Request(
      apps: apps,
      existingWorkspaceNames: ["Coding", "Café", "자료 읽기"],
      excludedSuggestions: ["Development", "Build Tools"],
      locale: Locale(identifier: "en_US"),
    )

    #expect(WorkspaceIdentitySuggestion(request: request, name: "coding", symbolIconName: "hammer") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "  CODING ", symbolIconName: "hammer") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "Cafe", symbolIconName: "hammer") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "자료   읽기", symbolIconName: "book") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "development", symbolIconName: "hammer") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "Build  Tools", symbolIconName: "hammer") == nil)

    let fresh = WorkspaceIdentitySuggestion(
      request: request,
      name: "Engineering",
      symbolIconName: "chevron.left.forwardslash.chevron.right",
    )
    #expect(fresh?.name == "Engineering")
    #expect(fresh?.symbolIconName == "chevron.left.forwardslash.chevron.right")
  }

  @Test(arguments: [
    "Xcode",
    "Simulator",
    "XcodeSimulator",
    "Xcode and Simulator",
    "Xcode · Simulator",
    "Xcode Simulator Tools",
  ])
  func `multi-app workspaces reject raw app names and concatenations`(_ reusedName: String) {
    let apps = [
      MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode"),
      MacApp(bundleIdentifier: "com.apple.iphonesimulator", name: "Simulator"),
    ]
    let request = WorkspaceIdentitySuggestion.Request(
      apps: apps,
      locale: Locale(identifier: "en"),
    )
    #expect(WorkspaceIdentitySuggestion(request: request, name: reusedName, symbolIconName: "hammer") == nil)
    #expect(WorkspaceIdentitySuggestion(request: request, name: "App Dev", symbolIconName: "hammer")?.name == "App Dev")
  }

  @Test
  func `multi-app localized workspaces reject Korean and Japanese app lists`() {
    let apps = [
      MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari"),
      MacApp(bundleIdentifier: "com.apple.Preview", name: "Preview"),
    ]
    let koreanRequest = WorkspaceIdentitySuggestion.Request(
      apps: apps,
      locale: Locale(identifier: "ko_KR"),
    )
    #expect(WorkspaceIdentitySuggestion(request: koreanRequest, name: "Safari와 Preview", symbolIconName: "book") == nil)
    #expect(WorkspaceIdentitySuggestion(request: koreanRequest, name: "자료 읽기", symbolIconName: "book")?.name == "자료 읽기")

    let japaneseRequest = WorkspaceIdentitySuggestion.Request(
      apps: apps,
      locale: Locale(identifier: "ja_JP"),
    )
    #expect(WorkspaceIdentitySuggestion(request: japaneseRequest, name: "SafariとPreview", symbolIconName: "book") == nil)
    #expect(WorkspaceIdentitySuggestion(request: japaneseRequest, name: "資料閲覧", symbolIconName: "book")?.name == "資料閲覧")
  }

  @Test
  func `single-app workspaces prefer activity names on first pass but allow clean fallback`() {
    let slack = MacApp(bundleIdentifier: "com.tinyspeck.slackmacgap", name: "Slack")
    let request = WorkspaceIdentitySuggestion.Request(
      apps: [slack],
      kind: .scratchpad,
      existingWorkspaceNames: ["Mail"],
      excludedSuggestions: ["Messaging"],
      locale: Locale(identifier: "en"),
    )

    // First-pass check prefers an activity name over the single app's name.
    #expect(
      WorkspaceIdentitySuggestion(
        request: request,
        name: "Slack",
        symbolIconName: "bubble.left.and.bubble.right",
        allowsSingleAppName: false,
      ) == nil
    )

    // Clean fallback accepts the single app name when it doesn't collide.
    let fallback = WorkspaceIdentitySuggestion(
      request: request,
      name: "Slack",
      symbolIconName: "bubble.left.and.bubble.right",
      allowsSingleAppName: true,
    )
    #expect(fallback?.name == "Slack")

    // Excluded or duplicate names are still rejected even with fallback enabled.
    let duplicateRequest = WorkspaceIdentitySuggestion.Request(
      apps: [slack],
      existingWorkspaceNames: ["Slack"],
      locale: Locale(identifier: "en"),
    )
    #expect(
      WorkspaceIdentitySuggestion(
        request: duplicateRequest,
        name: "Slack",
        symbolIconName: "bubble.left.and.bubble.right",
        allowsSingleAppName: true,
      ) == nil
    )

    // Activity names pass both passes.
    let activity = WorkspaceIdentitySuggestion(
      request: request,
      name: "Team Chat",
      symbolIconName: "bubble.left.and.bubble.right",
      allowsSingleAppName: false,
    )
    #expect(activity?.name == "Team Chat")
  }

  @Test
  func `generate throws noApps when request has no assigned apps`() async {
    let request = WorkspaceIdentitySuggestion.Request(
      apps: [],
      locale: Locale(identifier: "en"),
    )
    await #expect(throws: WorkspaceIdentitySuggestionError.noApps) {
      try await WorkspaceIdentitySuggestion.generate(for: request)
    }
  }

  @Test
  func `dependency defaults to unavailable`() async {
    let client = WorkspaceSuggestionClient.testValue
    #expect(!client.isAvailable(Locale(identifier: "en")))

    let request = WorkspaceIdentitySuggestion.Request(
      apps: [MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari")],
      locale: Locale(identifier: "en"),
    )
    await #expect(throws: WorkspaceIdentitySuggestionError.unavailable) {
      try await client.suggest(request)
    }
  }

  @Test
  func `request tracks excluded suggestions and context for retry differentiation`() {
    let apps = [MacApp(bundleIdentifier: "com.apple.Notes", name: "Notes")]
    let first = WorkspaceIdentitySuggestion.Request(
      apps: apps,
      kind: .normal,
      stackGroupNames: ["Drafts"],
      existingWorkspaceNames: ["Coding"],
      currentName: "Workspace 1",
      currentSymbolIconName: nil,
      excludedSuggestions: [],
      locale: Locale(identifier: "en"),
    )
    let retry = WorkspaceIdentitySuggestion.Request(
      apps: apps,
      kind: .normal,
      stackGroupNames: ["Drafts"],
      existingWorkspaceNames: ["Coding"],
      currentName: "Workspace 1",
      currentSymbolIconName: nil,
      excludedSuggestions: ["Writing"],
      locale: Locale(identifier: "en"),
    )
    #expect(first != retry)
    #expect(
      WorkspaceIdentitySuggestion(
        request: retry,
        name: "Writing",
        symbolIconName: "doc.text",
      ) == nil
    )
    #expect(
      WorkspaceIdentitySuggestion(
        request: retry,
        name: "Notes",
        symbolIconName: "note.text",
      )?.symbolIconName == "note.text"
    )
  }

  @Test
  @MainActor
  func `detail reducer checks suggestion availability per locale`() async {
    let workspace = Workspace(name: "Work")
    let state = WorkspaceDetailFeature.State(workspaceId: workspace.id)
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [workspace])]
    }

    let store = TestStore(initialState: state) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.isAvailable = { locale in
        locale.identifier == "en_US"
      }
    }

    await store.send(.refreshSuggestionAvailability(Locale(identifier: "en_US"))) {
      $0.isIdentitySuggestionAvailable = true
    }
    await store.send(.refreshSuggestionAvailability(Locale(identifier: "xx_XX"))) {
      $0.isIdentitySuggestionAvailable = false
    }
  }

  @Test
  @MainActor
  func `detail reducer suggests identity with sibling names and applies both, name only, or icon only`() async throws {
    let target = Workspace(
      name: "Workspace 1",
      symbolIconName: "folder",
      apps: [
        AppAssignment(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode"),
        AppAssignment(bundleIdentifier: "com.apple.Terminal", name: "Terminal"),
      ],
      stackGroups: [StackGroup(name: "Build", bundleIdentifiers: ["com.apple.dt.Xcode"])],
    )
    let sibling = Workspace(name: "Communication")
    let state = WorkspaceDetailFeature.State(workspaceId: target.id)
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [target, sibling])]
    }

    let capturedRequests = LockIsolated<[WorkspaceIdentitySuggestion.Request]>([])
    let expected = WorkspaceIdentitySuggestion.Result(name: "Coding", symbolIconName: "hammer")

    let store = TestStore(initialState: state) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.suggest = { request in
        capturedRequests.withValue { $0.append(request) }
        guard let suggestion = WorkspaceIdentitySuggestion(
          request: request,
          name: expected.name,
          symbolIconName: expected.symbolIconName,
        ) else {
          throw WorkspaceIdentitySuggestionError.generationFailed
        }
        return suggestion
      }
    }

    let locale = Locale(identifier: "en_US")
    await store.send(.suggestIdentityTapped(locale)) {
      $0.suggestionGeneration = 1
      $0.suggestionRequestID = 1
      $0.suggestionAppSignature = ["com.apple.dt.Xcode", "com.apple.Terminal"]
      $0.isSuggestingIdentity = true
    }

    await store.receive {
      if case .suggestIdentityResponse(requestID: 1, .success(expected)) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.pendingSuggestion = .init(name: expected.name, symbolIconName: expected.symbolIconName)
      $0.lastSuggestedName = expected.name
    }

    let firstRequest = try #require(capturedRequests.value.first)
    #expect(firstRequest.existingWorkspaceNames == ["Communication"])
    #expect(firstRequest.stackGroupNames == ["Build"])
    #expect(firstRequest.currentName == "Workspace 1")
    #expect(firstRequest.currentSymbolIconName == "folder")
    #expect(firstRequest.excludedSuggestions.isEmpty)

    // Apply Name Only keeps original icon AND leaves the icon suggestion pending.
    await store.send(.applySuggestedName) {
      $0.$config.withLock { $0.mutateWorkspace(target.id) { $0.name = "Coding" } }
      $0.pendingSuggestion = .init(name: nil, symbolIconName: "hammer")
    }
    #expect(store.state.workspace?.name == "Coding")
    #expect(store.state.workspace?.symbolIconName == "folder")

    // Apply the remaining pending icon clears the suggestion state completely.
    await store.send(.applySuggestedIcon) {
      $0.$config.withLock { $0.mutateWorkspace(target.id) { $0.symbolIconName = "hammer" } }
      $0.pendingSuggestion = nil
      $0.suggestionAppSignature = nil
      $0.lastSuggestedName = nil
    }
    #expect(store.state.workspace?.name == "Coding")
    #expect(store.state.workspace?.symbolIconName == "hammer")

    // Suggest again, dismiss icon independently, then apply remaining name via Apply All.
    await store.send(.suggestIdentityTapped(locale)) {
      $0.suggestionGeneration = 2
      $0.suggestionRequestID = 2
      $0.suggestionAppSignature = ["com.apple.dt.Xcode", "com.apple.Terminal"]
      $0.isSuggestingIdentity = true
    }
    await store.receive {
      if case .suggestIdentityResponse(requestID: 2, .success(expected)) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.pendingSuggestion = .init(name: expected.name, symbolIconName: expected.symbolIconName)
      $0.lastSuggestedName = expected.name
    }
    await store.send(.dismissSuggestedIcon) {
      $0.pendingSuggestion = .init(name: expected.name, symbolIconName: nil)
    }
    await store.send(.dismissSuggestedName) {
      $0.pendingSuggestion = nil
      $0.suggestionAppSignature = nil
      $0.lastSuggestedName = nil
    }

    // Reset and Apply Both together.
    let bothExpected = WorkspaceIdentitySuggestion.Result(name: "Engineering", symbolIconName: "terminal")
    let bothState = WorkspaceDetailFeature.State(workspaceId: target.id)
    bothState.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [target, sibling])]
    }
    let bothStore = TestStore(initialState: bothState) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.suggest = { request in
        guard let suggestion = WorkspaceIdentitySuggestion(
          request: request,
          name: bothExpected.name,
          symbolIconName: bothExpected.symbolIconName,
        ) else {
          throw WorkspaceIdentitySuggestionError.generationFailed
        }
        return suggestion
      }
    }
    await bothStore.send(.suggestIdentityTapped(locale)) {
      $0.suggestionGeneration = 1
      $0.suggestionRequestID = 1
      $0.suggestionAppSignature = ["com.apple.dt.Xcode", "com.apple.Terminal"]
      $0.isSuggestingIdentity = true
    }
    await bothStore.receive {
      if case .suggestIdentityResponse(requestID: 1, .success(bothExpected)) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.pendingSuggestion = .init(name: bothExpected.name, symbolIconName: bothExpected.symbolIconName)
      $0.lastSuggestedName = bothExpected.name
    }
    await bothStore.send(.applySuggestedIdentity) {
      $0.$config.withLock {
        $0.mutateWorkspace(target.id) {
          $0.name = "Engineering"
          $0.symbolIconName = "terminal"
        }
      }
      $0.pendingSuggestion = nil
      $0.suggestionAppSignature = nil
      $0.lastSuggestedName = nil
    }
    #expect(bothStore.state.workspace?.name == "Engineering")
    #expect(bothStore.state.workspace?.symbolIconName == "terminal")
  }

  @Test
  @MainActor
  func `manual edits clear matching pending suggestion fields`() async {
    let target = Workspace(
      name: "Workspace 1",
      symbolIconName: "folder",
      apps: [AppAssignment(bundleIdentifier: "com.apple.Safari", name: "Safari")],
    )
    let state = WorkspaceDetailFeature.State(workspaceId: target.id)
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [target])]
    }
    let expected = WorkspaceIdentitySuggestion.Result(name: "Research", symbolIconName: "book")
    let store = TestStore(initialState: state) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.suggest = { request in
        guard let suggestion = WorkspaceIdentitySuggestion(
          request: request,
          name: expected.name,
          symbolIconName: expected.symbolIconName,
        ) else {
          throw WorkspaceIdentitySuggestionError.generationFailed
        }
        return suggestion
      }
    }

    await store.send(.suggestIdentityTapped(Locale(identifier: "en_US"))) {
      $0.suggestionGeneration = 1
      $0.suggestionRequestID = 1
      $0.suggestionAppSignature = ["com.apple.Safari"]
      $0.isSuggestingIdentity = true
    }
    await store.receive {
      if case .suggestIdentityResponse(requestID: 1, .success(expected)) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.pendingSuggestion = .init(name: "Research", symbolIconName: "book")
      $0.lastSuggestedName = "Research"
    }

    // Manually choosing an icon clears only the pending icon suggestion.
    await store.send(.symbolIconChanged("globe")) {
      $0.$config.withLock { $0.mutateWorkspace(target.id) { $0.symbolIconName = "globe" } }
      $0.pendingSuggestion = .init(name: "Research", symbolIconName: nil)
    }

    // Manually submitting a name clears the remaining pending name suggestion.
    await store.send(.nameDraftChanged(target.id, "Web")) { $0.nameDraft = "Web" }
    await store.send(.nameEditingEnded(target.id)) {
      $0.nameDraft = nil
      $0.$config.withLock { $0.mutateWorkspace(target.id) { $0.name = "Web" } }
      $0.pendingSuggestion = nil
      $0.suggestionAppSignature = nil
      $0.lastSuggestedName = nil
    }
  }

  @Test
  @MainActor
  func `detail reducer retry passes previously suggested names in excludedSuggestions`() async {
    let target = Workspace(
      name: "Workspace 1",
      apps: [AppAssignment(bundleIdentifier: "com.apple.Safari", name: "Safari")],
    )
    let state = WorkspaceDetailFeature.State(workspaceId: target.id)
    state.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [target])]
    }

    let capturedExclusions = LockIsolated<[[String]]>([])
    let results = LockIsolated([
      WorkspaceIdentitySuggestion.Result(name: "Browsing", symbolIconName: "globe"),
      WorkspaceIdentitySuggestion.Result(name: "Research", symbolIconName: "magnifyingglass"),
    ])

    let store = TestStore(initialState: state) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.suggest = { request in
        capturedExclusions.withValue { $0.append(request.excludedSuggestions) }
        let next = results.withValue { $0.removeFirst() }
        guard let suggestion = WorkspaceIdentitySuggestion(
          request: request,
          name: next.name,
          symbolIconName: next.symbolIconName,
        ) else {
          throw WorkspaceIdentitySuggestionError.generationFailed
        }
        return suggestion
      }
    }

    let locale = Locale(identifier: "en_US")
    await store.send(.suggestIdentityTapped(locale)) {
      $0.suggestionGeneration = 1
      $0.suggestionRequestID = 1
      $0.suggestionAppSignature = ["com.apple.Safari"]
      $0.isSuggestingIdentity = true
    }
    await store.receive {
      if case .suggestIdentityResponse(requestID: 1, .success(.init(name: "Browsing", symbolIconName: "globe"))) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.pendingSuggestion = .init(name: "Browsing", symbolIconName: "globe")
      $0.lastSuggestedName = "Browsing"
    }

    await store.send(.retrySuggestedIdentity(locale)) {
      $0.previousSuggestedNames = ["Browsing"]
      $0.suggestionGeneration = 2
      $0.suggestionRequestID = 2
      $0.isSuggestingIdentity = true
    }
    await store.receive {
      if case .suggestIdentityResponse(requestID: 2, .success(.init(name: "Research", symbolIconName: "magnifyingglass"))) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.pendingSuggestion = .init(name: "Research", symbolIconName: "magnifyingglass")
      $0.lastSuggestedName = "Research"
    }

    #expect(capturedExclusions.value == [[], ["Browsing"]])
  }

  @Test
  @MainActor
  func `detail reducer handles errors, app-change cancellation, and stale responses`() async {
    let emptyWorkspace = Workspace(name: "Empty")
    let emptyState = WorkspaceDetailFeature.State(workspaceId: emptyWorkspace.id)
    emptyState.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [emptyWorkspace])]
    }
    let emptyStore = TestStore(initialState: emptyState) { WorkspaceDetailFeature() }
    await emptyStore.send(.suggestIdentityTapped(Locale(identifier: "en_US"))) {
      $0.suggestionError = WorkspaceIdentitySuggestionError.noApps.errorMessage
    }

    // Generation failure sets suggestionError cleanly.
    let target = Workspace(
      name: "Work",
      apps: [AppAssignment(bundleIdentifier: "com.apple.Safari", name: "Safari")],
    )
    let failState = WorkspaceDetailFeature.State(workspaceId: target.id)
    failState.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [target])]
    }
    let failStore = TestStore(initialState: failState) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.suggest = { _ in
        throw WorkspaceIdentitySuggestionError.generationFailed
      }
    }
    await failStore.send(.suggestIdentityTapped(Locale(identifier: "en_US"))) {
      $0.suggestionGeneration = 1
      $0.suggestionRequestID = 1
      $0.suggestionAppSignature = ["com.apple.Safari"]
      $0.isSuggestingIdentity = true
    }
    await failStore.receive {
      if case .suggestIdentityResponse(requestID: 1, .failure(.generationFailed)) = $0 {
        true
      } else {
        false
      }
    } assert: {
      $0.suggestionRequestID = nil
      $0.isSuggestingIdentity = false
      $0.suggestionError = WorkspaceIdentitySuggestionError.generationFailed.errorMessage
    }

    // Adding an app cancels in-flight suggestion and ignores stale responses.
    let addedApp = MacApp(bundleIdentifier: "com.apple.Preview", name: "Preview")
    let cancelState = WorkspaceDetailFeature.State(workspaceId: target.id)
    cancelState.$config.withLock {
      $0.profiles = [Profile(name: "Default", workspaces: [target])]
    }
    let cancelStore = TestStore(initialState: cancelState) {
      WorkspaceDetailFeature()
    } withDependencies: {
      $0.workspaceSuggestion.suggest = { _ in
        try await Task.never()
      }
    }
    await cancelStore.send(.suggestIdentityTapped(Locale(identifier: "en_US"))) {
      $0.suggestionGeneration = 1
      $0.suggestionRequestID = 1
      $0.suggestionAppSignature = ["com.apple.Safari"]
      $0.isSuggestingIdentity = true
    }
    await cancelStore.send(.appPickerAppSelected(addedApp)) {
      $0.$config.withLock {
        $0.mutateWorkspace(target.id) { $0.apps.append(AppAssignment(addedApp)) }
      }
      $0.isSuggestingIdentity = false
      $0.suggestionRequestID = nil
      $0.suggestionAppSignature = nil
    }
    // A late stale response for requestID 1 is ignored without mutating state.
    await cancelStore.send(
      .suggestIdentityResponse(
        requestID: 1,
        .success(.init(name: "Stale", symbolIconName: "globe")),
      )
    )
  }
}
