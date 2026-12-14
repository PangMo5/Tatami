// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Dependencies
import DependenciesMacros
import Foundation

// MARK: - WorkspaceSuggestionClient

/// Suggests a workspace name and SF Symbol from its assigned apps using
/// Apple Intelligence. Wrapped in a dependency so reducers stay testable.
@DependencyClient
struct WorkspaceSuggestionClient: Sendable {
  var isAvailable: @Sendable (_ locale: Locale) -> Bool = { _ in false }
  var suggest: @Sendable (
    _ request: WorkspaceIdentitySuggestion.Request
  ) async throws -> WorkspaceIdentitySuggestion
  var suggestStackName: @Sendable (StackGroupNameSuggestion.Request) async -> StackGroupNameSuggestion? = { _ in nil }
}

// MARK: DependencyKey

extension WorkspaceSuggestionClient: DependencyKey {
  static let liveValue = WorkspaceSuggestionClient(
    isAvailable: { locale in
      WorkspaceIdentitySuggestion.isAvailable(for: locale)
    },
    suggest: { request in
      try await WorkspaceIdentitySuggestion.generate(for: request)
    },
    suggestStackName: { await StackGroupNameSuggestion.generate(for: $0) },
  )

  static let testValue = WorkspaceSuggestionClient(
    isAvailable: { _ in false },
    suggest: { _ in throw WorkspaceIdentitySuggestionError.unavailable },
    suggestStackName: { _ in nil },
  )

  static let previewValue = WorkspaceSuggestionClient(
    isAvailable: { _ in true },
    suggest: { request in
      guard let suggestion = WorkspaceIdentitySuggestion(
        request: request,
        name: "Coding",
        symbolIconName: "hammer",
      ) else {
        throw WorkspaceIdentitySuggestionError.generationFailed
      }
      return suggestion
    },
    suggestStackName: { _ in nil },
  )
}

extension DependencyValues {
  var workspaceSuggestion: WorkspaceSuggestionClient {
    get { self[WorkspaceSuggestionClient.self] }
    set { self[WorkspaceSuggestionClient.self] = newValue }
  }
}
