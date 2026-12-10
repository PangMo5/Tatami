// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import TatamiKit

// MARK: - WorkspaceIdentitySuggestionHeaderControl

/// Trailing header control for `Section("Workspace")`.
///
/// Shows the Apple Intelligence trigger when idle (hidden when unavailable), a
/// compact progress label while loading, and inline Try Again / Dismiss / Apply
/// controls once a suggestion is overlaid on the Icon and Name rows.
struct WorkspaceIdentitySuggestionHeaderControl: View {
  let isAvailable: Bool
  let hasApps: Bool
  let hasPendingSuggestion: Bool
  let isLoading: Bool
  let onSuggest: () -> Void
  let onRetry: () -> Void
  let onApplyAll: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    if hasPendingSuggestion {
      HStack(spacing: 8) {
        Button(action: onRetry) {
          if isLoading {
            ProgressView()
              .controlSize(.mini)
          } else {
            Image(systemName: "arrow.clockwise")
              .font(.caption)
          }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .disabled(isLoading)
        .help("Try Again")
        .accessibilityLabel("Try Again")
        .accessibilityIdentifier("retry-suggested-identity")

        Button("Dismiss", action: onDismiss)
          .buttonStyle(.borderless)
          .font(.caption)
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("dismiss-suggested-identity")

        Button("Apply", action: onApplyAll)
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
          .disabled(isLoading)
          .accessibilityIdentifier("apply-suggested-identity")
      }
      .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
    } else if isAvailable {
      Button(action: onSuggest) {
        HStack(spacing: 4) {
          if isLoading {
            ProgressView()
              .controlSize(.mini)
            Text("Suggesting…")
          } else {
            Image(systemName: "sparkles")
            Text("Suggest Name & Icon")
          }
        }
        .font(.caption)
      }
      .buttonStyle(.borderless)
      .disabled(!hasApps || isLoading)
      .help(
        hasApps
          ? "Suggest a name and icon from this workspace's apps using Apple Intelligence."
          : "Add apps to this workspace first to suggest a name and icon."
      )
      .accessibilityIdentifier("suggest-workspace-identity")
      .transition(.opacity)
    }
  }
}

// MARK: - WorkspaceSuggestedIconOverlay

/// In-place trailing suggestion control for the Icon row. Keeps the row height
/// identical to the standard 28pt icon button while letting the user accept or
/// dismiss the suggested SF Symbol right where the icon lives.
struct WorkspaceSuggestedIconOverlay: View {
  let suggestedSymbolName: String
  let isLoading: Bool
  let onApply: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "arrow.right")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)

      Button(action: onApply) {
        HStack(spacing: 4) {
          Image(systemName: "sparkles")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.tint.opacity(0.85))
          Image(systemName: suggestedSymbolName)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.tint)
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.accentColor.opacity(0.14))
        )
        .overlay {
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
        }
      }
      .buttonStyle(.plain)
      .disabled(isLoading)
      .help("Suggested by Apple Intelligence")
      .accessibilityLabel("Apply Icon")
      .accessibilityIdentifier("suggested-workspace-icon-preview")

      Button(action: onApply) {
        Image(systemName: "checkmark.circle.fill")
          .font(.system(size: 15))
          .foregroundStyle(.tint)
      }
      .buttonStyle(.plain)
      .disabled(isLoading)
      .help("Apply Icon")
      .accessibilityLabel("Apply Icon")
      .accessibilityIdentifier("apply-suggested-icon")

      Button(action: onDismiss) {
        Image(systemName: "xmark.circle.fill")
          .font(.system(size: 15))
          .foregroundStyle(.secondary.opacity(0.75))
      }
      .buttonStyle(.plain)
      .help("Dismiss suggestion")
      .accessibilityLabel("Dismiss suggestion")
      .accessibilityIdentifier("dismiss-suggested-icon")
    }
    .transition(.opacity.combined(with: .move(edge: .trailing)))
  }
}

// MARK: - WorkspaceSuggestedNameOverlay

/// In-place overlay rendered directly on top of the Name `TextField` slot so
/// accepting or dismissing the suggested name causes zero vertical layout jump.
struct WorkspaceSuggestedNameOverlay: View {
  let suggestedName: String
  let isLoading: Bool
  let onApply: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 6) {
      Button(action: onApply) {
        HStack(spacing: 5) {
          Image(systemName: "sparkles")
            .font(.caption)
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
          Text(verbatim: suggestedName)
            .font(.body)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .truncationMode(.tail)
          Spacer(minLength: 4)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(isLoading)
      .help("Suggested by Apple Intelligence")
      .accessibilityLabel("Apply Name")
      .accessibilityIdentifier("suggested-workspace-name-preview")

      Button(action: onApply) {
        Image(systemName: "checkmark.circle.fill")
          .font(.system(size: 15))
          .foregroundStyle(.tint)
      }
      .buttonStyle(.plain)
      .disabled(isLoading)
      .help("Apply Name")
      .accessibilityLabel("Apply Name")
      .accessibilityIdentifier("apply-suggested-name")

      Button(action: onDismiss) {
        Image(systemName: "xmark.circle.fill")
          .font(.system(size: 15))
          .foregroundStyle(.secondary.opacity(0.75))
      }
      .buttonStyle(.plain)
      .help("Dismiss suggestion")
      .accessibilityLabel("Dismiss suggestion")
      .accessibilityIdentifier("dismiss-suggested-name")
    }
    .padding(.horizontal, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 6, style: .continuous)
        .fill(Color.accentColor.opacity(0.12))
    )
    .overlay {
      RoundedRectangle(cornerRadius: 6, style: .continuous)
        .strokeBorder(Color.accentColor.opacity(0.38), lineWidth: 1)
    }
    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .trailing)))
  }
}

// MARK: - WorkspaceIdentitySuggestionErrorRow

/// Slim inline error strip shown only when a suggestion request fails.
struct WorkspaceIdentitySuggestionErrorRow: View {
  let errorMessage: LocalizedStringResource
  let isLoading: Bool
  let onRetry: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle")
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)

      Text(errorMessage)
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)

      Button("Try Again", action: onRetry)
        .buttonStyle(.borderless)
        .font(.caption)
        .disabled(isLoading)
        .accessibilityIdentifier("retry-suggested-identity")

      Button(action: onDismiss) {
        Image(systemName: "xmark.circle.fill")
          .font(.system(size: 14))
          .foregroundStyle(.secondary.opacity(0.75))
      }
      .buttonStyle(.plain)
      .help("Dismiss")
      .accessibilityLabel("Dismiss")
      .accessibilityIdentifier("dismiss-suggested-identity")
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("workspace-identity-suggestion-error")
    .transition(.opacity)
  }
}
