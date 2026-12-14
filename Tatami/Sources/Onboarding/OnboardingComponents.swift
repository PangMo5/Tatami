// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import SwiftUI
import TatamiKit

// MARK: - OnboardingSection

struct OnboardingSection<Content: View>: View {

  // MARK: Lifecycle

  init(
    title: LocalizedStringResource,
    subtitle: LocalizedStringResource? = nil,
    @ContentBuilder content: () -> Content,
  ) {
    self.title = title
    self.subtitle = subtitle
    self.content = content()
  }

  // MARK: Internal

  let title: LocalizedStringResource
  let subtitle: LocalizedStringResource?
  @ContentBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.headline)
        if let subtitle {
          Text(subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      content
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 16))
    .overlay {
      RoundedRectangle(cornerRadius: 16)
        .strokeBorder(Color.primary.opacity(0.075))
    }
  }

}

// MARK: - OnboardingRecommendationCallout

struct OnboardingRecommendationCallout: View {

  // MARK: Lifecycle

  init(_ text: LocalizedStringResource) {
    self.text = text
  }

  // MARK: Internal

  let text: LocalizedStringResource

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      RoundedRectangle(cornerRadius: 2)
        .fill(Color.accentColor)
        .frame(width: 3)
      Image(systemName: "lightbulb.max.fill")
        .foregroundStyle(.yellow)
      VStack(alignment: .leading, spacing: 4) {
        Text("Why Tatami recommends this")
          .font(.callout.weight(.semibold))
        Text(text)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.vertical, 13)
    .padding(.horizontal, 15)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.accentColor.opacity(0.055), in: .rect(cornerRadius: 13))
  }

}

// MARK: - OnboardingInlineNotice

struct OnboardingInlineNotice: View {
  let icon: String
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let tint: Color
  let buttonTitle: LocalizedStringResource?
  let action: () -> Void

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      Image(systemName: icon)
        .font(.title3)
        .foregroundStyle(tint)
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.callout.weight(.semibold))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if let buttonTitle {
        Button(buttonTitle, action: action)
      }
    }
    .padding(15)
    .background(tint.opacity(0.075), in: .rect(cornerRadius: 13))
    .overlay {
      RoundedRectangle(cornerRadius: 13)
        .strokeBorder(tint.opacity(0.18))
    }
  }
}

// MARK: - OnboardingPermissionRow

struct OnboardingPermissionRow: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let granted: Bool
  let buttonTitle: LocalizedStringResource?
  let action: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
        .font(.title3)
        .foregroundStyle(granted ? .green : .orange)
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.callout.weight(.medium))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if let buttonTitle {
        Button(buttonTitle, action: action)
      }
    }
  }
}

// MARK: - OnboardingWorkspaceEditorRow

struct OnboardingWorkspaceEditorRow: View {

  // MARK: Internal

  let workspace: Workspace
  let displays: [DisplayName]
  let canDelete: Bool
  let onNameChanged: (String) -> Void
  let onKeyChanged: (String) -> Void
  let onDisplayChanged: (DisplayName?) -> Void
  let onDelete: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Image(systemName: workspace.symbolIconName ?? "square.stack.3d.up")
          .foregroundStyle(.tint)
          .frame(width: 30, height: 30)
          .background(Color.accentColor.opacity(0.10), in: .rect(cornerRadius: 7))
          .accessibilityHidden(true)
        TextField(
          "Workspace name",
          text: Binding(get: { workspace.name }, set: { onNameChanged($0) }),
        )
        .font(.headline)
        .textFieldStyle(.roundedBorder)
        if workspace.kind == .scratchpad {
          Text("Scratchpad")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Button {
          showsOptions.toggle()
        } label: {
          Label("Workspace Options", systemImage: "slider.horizontal.3")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .help("Workspace Options")
        .accessibilityValue(showsOptions ? "Expanded" : "Collapsed")
        if canDelete {
          Button(role: .destructive, action: onDelete) {
            Label("Delete Workspace", systemImage: "trash")
              .labelStyle(.iconOnly)
          }
          .buttonStyle(.borderless)
          .help("Delete Workspace")
        }
      }

      if showsOptions || displays.count > 1 {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 16) { workspaceOptions }
          VStack(alignment: .leading, spacing: 8) { workspaceOptions }
        }
        .font(.callout)
        .padding(.leading, 40)
      }
    }
  }

  // MARK: Private

  @State private var showsOptions = false

  @ContentBuilder
  private var workspaceOptions: some View {
    if showsOptions {
      HStack(spacing: 6) {
        Text("Workspace shortcut")
        TextField(
          "Workspace shortcut",
          text: Binding(get: { workspace.keyEquivalent ?? "" }, set: { onKeyChanged($0) }),
        )
        .multilineTextAlignment(.center)
        .frame(width: 44)
      }
    }
    Picker(
      "Preferred display",
      selection: Binding(get: { displaySelection }, set: { onDisplayChanged($0) }),
    ) {
      Text("Dynamic").tag(DisplayName?.none)
      if let selection = displaySelection, !displays.contains(selection) {
        Text("\(selection.name) · Disconnected").tag(DisplayName?.some(selection))
      }
      ForEach(displays, id: \.self) { display in
        Text(display.name).tag(DisplayName?.some(display))
      }
    }
    .fixedSize()
  }

  private var displaySelection: DisplayName? {
    guard let preferred = workspace.displayHint else { return nil }
    let matches = displays.filter { $0.matches(preferred) }
    return matches.count == 1 ? matches.first : preferred
  }

}

// MARK: - OnboardingAppGroup

struct OnboardingAppGroup: View {

  let title: String
  let icon: String
  let tint: Color
  let apps: [MacApp]
  let emptyMessage: LocalizedStringResource
  let workspaces: [Workspace]
  let destination: (MacApp) -> OnboardingAppDestination
  let onDestinationChanged: (MacApp, OnboardingAppDestination) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Image(systemName: icon)
          .foregroundStyle(tint)
        Text(title)
          .font(.callout.weight(.semibold))
        Text("\(apps.count)")
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
        Spacer()
      }
      if apps.isEmpty {
        Text(emptyMessage)
          .font(.caption)
          .foregroundStyle(.tertiary)
          .padding(.vertical, 4)
      } else {
        OnboardingAppGrid(
          apps: apps,
          workspaces: workspaces,
          destination: destination,
          onDestinationChanged: onDestinationChanged,
        )
      }
    }
    .padding(15)
    .background(tint.opacity(0.045), in: .rect(cornerRadius: 14))
    .overlay {
      RoundedRectangle(cornerRadius: 14)
        .strokeBorder(tint.opacity(0.14))
    }
  }

}

// MARK: - OnboardingAppGrid

struct OnboardingAppGrid: View {
  let apps: [MacApp]
  let workspaces: [Workspace]
  let destination: (MacApp) -> OnboardingAppDestination
  let onDestinationChanged: (MacApp, OnboardingAppDestination) -> Void

  var body: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 152), spacing: 8)], alignment: .leading, spacing: 8) {
      ForEach(apps, id: \.bundleIdentifier) { app in
        OnboardingAppDestinationMenu(
          app: app,
          destination: destination(app),
          workspaces: workspaces,
          onDestinationChanged: { onDestinationChanged(app, $0) },
        )
      }
    }
  }
}

// MARK: - OnboardingAppDestinationMenu

private struct OnboardingAppDestinationMenu: View {

  // MARK: Internal

  let app: MacApp
  let destination: OnboardingAppDestination
  let workspaces: [Workspace]
  let onDestinationChanged: (OnboardingAppDestination) -> Void

  var body: some View {
    Menu {
      Button {
        onDestinationChanged(.unassigned)
      } label: {
        destinationLabel(
          String(localized: "Not managed"),
          selected: destination == .unassigned,
        )
      }
      Button {
        onDestinationChanged(.shared)
      } label: {
        destinationLabel(
          String(localized: "Shared Apps"),
          selected: destination == .shared,
        )
      }
      Divider()
      ForEach(workspaces) { workspace in
        Button {
          onDestinationChanged(.workspace(workspace.id))
        } label: {
          destinationLabel(workspace.name, selected: destination == .workspace(workspace.id))
        }
      }
    } label: {
      HStack(spacing: 9) {
        AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
          .frame(width: 27, height: 27)
        Text(app.name)
          .lineLimit(1)
          .truncationMode(.middle)
        Spacer(minLength: 4)
        Image(systemName: "chevron.up.chevron.down")
          .font(.caption2)
          .foregroundStyle(.tertiary)
      }
      .font(.callout)
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 10))
      .overlay {
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(Color.primary.opacity(0.07))
      }
    }
    .menuStyle(.borderlessButton)
    .help(app.bundleIdentifier)
  }

  // MARK: Private

  private func destinationLabel(
    _ title: String,
    selected: Bool,
  ) -> some View {
    Label(title, systemImage: selected ? "checkmark" : "circle")
  }

}

// MARK: - OnboardingShortcutPracticeRow

struct OnboardingShortcutPracticeRow: View {

  // MARK: Internal

  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let action: HotKeyAction
  let hotKey: HotKey?
  let config: AppConfig
  let lastShortcut: HotKeyAction?
  let onRecordingChanged: (Bool) -> Void
  let onChange: (HotKey?) -> Void

  var body: some View {
    HStack(spacing: 14) {
      Image(systemName: lastShortcut == action ? "checkmark.circle.fill" : "command")
        .font(.title3)
        .foregroundStyle(lastShortcut == action ? Color.green : Color.accentColor)
        .frame(width: 26)
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.callout.weight(.semibold))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 12)
      ShortcutRecorder(
        hotKey: hotKey,
        accessibilityLabel: title,
        conflict: { config.shortcutConflict(for: $0, excluding: action) },
        onRecordingChanged: onRecordingChanged,
        onChange: onChange,
      )
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .background(Color.primary.opacity(0.035), in: .rect(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(
          lastShortcut == action ? Color.green.opacity(0.5) : Color.primary.opacity(0.06)
        )
    }
    .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: lastShortcut)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - OnboardingWorkspaceContextPicker

struct OnboardingWorkspaceContextPicker: View {
  var label: LocalizedStringResource = "Workspace"
  let workspaces: [OnboardingWorkspaceAppGroup]
  let selectedID: Workspace.ID?
  let onSelect: (Workspace.ID) -> Void

  var body: some View {
    HStack(spacing: 14) {
      Picker(
        label,
        selection: Binding(
          get: { selectedID },
          set: {
            if let id = $0 {
              onSelect(id)
            }
          },
        ),
      ) {
        ForEach(workspaces) { group in
          Text(group.workspace.name)
            .tag(Workspace.ID?.some(group.id))
        }
      }
      .frame(maxWidth: 280)

      if let group = workspaces.first(where: { $0.id == selectedID }) {
        if group.workspace.kind == .scratchpad {
          Label("One-app quick access", systemImage: "tray.full")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.purple)
        }
        HStack(spacing: -5) {
          ForEach(group.apps.prefix(5), id: \.bundleIdentifier) { app in
            AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
              .frame(width: 28, height: 28)
              .background(.background, in: .circle)
              .overlay(Circle().strokeBorder(Color.primary.opacity(0.1)))
          }
        }
        Text(group.apps.isEmpty ? "No assigned apps" : "\(group.apps.count) assigned")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
    }
    .padding(14)
    .background(Color.accentColor.opacity(0.055), in: .rect(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(Color.accentColor.opacity(0.16))
    }
  }
}

// MARK: - OnboardingRoleBlueprintGallery

/// Shows activity-shaped examples before a fresh draft has enough meaning to
/// preview. These are teaching blueprints only; they never mutate the draft.
struct OnboardingRoleBlueprintGallery: View {

  // MARK: Internal

  var body: some View {
    VStack(spacing: 12) {
      OnboardingDemoControlPanel(
        title: "Explore a role-shaped starting point",
        detail: "Pick the closest example. Notice that contexts follow recurring activities—not broad app categories. Nothing here is applied to your draft.",
      ) {
        VStack(alignment: .leading, spacing: 9) {
          Picker("Example role", selection: $selectedRole) {
            ForEach(OnboardingRoleBlueprint.allCases) { role in
              Text(role.title).tag(role)
            }
          }
          .pickerStyle(.segmented)
          Text(selectedRole.summary)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }

      OnboardingDemoMonitor(
        title: selectedRole.exampleTitle,
        status: String(localized: "Blueprint · not applied"),
      ) {
        ZStack { OnboardingRoleBlueprintMap(role: selectedRole) }
          .animation(reduceMotion ? nil : OnboardingMotion.transition, value: selectedRole)
      }
    }
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var selectedRole = OnboardingRoleBlueprint.software

}

// MARK: - OnboardingRoleBlueprint

private enum OnboardingRoleBlueprint: String, CaseIterable, Identifiable {
  case software
  case design
  case product
  case research

  // MARK: Internal

  var id: String {
    rawValue
  }

  var title: LocalizedStringResource {
    switch self {
    case .software: "Software"
    case .design: "Design"
    case .product: "Product"
    case .research: "Research"
    }
  }

  var summary: LocalizedStringResource {
    switch self {
    case .software:
      "Separate making a change from reviewing one. Keep a one-app terminal check temporary."
    case .design:
      "Separate focused creation from collaborative critique. Keep quick capture lightweight."
    case .product:
      "Separate planning from discovery so meetings and evidence do not become one giant context."
    case .research:
      "Separate collecting sources from writing conclusions. Keep lookup tools temporary."
    }
  }

  var exampleTitle: String {
    switch self {
    case .software: String(localized: "Software example")
    case .design: String(localized: "Design example")
    case .product: String(localized: "Product example")
    case .research: String(localized: "Research example")
    }
  }

  var contexts: [OnboardingRoleContext] {
    switch self {
    case .software:
      [
        .init(
          id: "software-build",
          title: "Build",
          detail: "Implement and run one change",
          icon: "hammer.fill",
          apps: [
            .init(id: "ide", name: "IDE", icon: "chevron.left.forwardslash.chevron.right"),
            .init(id: "simulator", name: "Simulator", icon: "iphone"),
            .init(id: "terminal", name: "Terminal", icon: "terminal"),
          ],
        ),
        .init(
          id: "software-review",
          title: "Review",
          detail: "Inspect code and coordinate feedback",
          icon: "checkmark.bubble.fill",
          apps: [
            .init(id: "browser", name: "Browser", icon: "safari"),
            .init(id: "git", name: "Git client", icon: "point.3.connected.trianglepath.dotted"),
            .init(id: "team", name: "Team chat", icon: "bubble.left.and.bubble.right"),
          ],
        ),
        .init(
          id: "software-quick",
          title: "Quick terminal",
          detail: "One app · borrow only",
          icon: "tray.full.fill",
          apps: [.init(id: "quick-terminal", name: "Terminal", icon: "terminal")],
          isQuickAccess: true,
        ),
      ]

    case .design:
      [
        .init(
          id: "design-create",
          title: "Create",
          detail: "Shape one interface or visual",
          icon: "paintpalette.fill",
          apps: [
            .init(id: "canvas", name: "Design canvas", icon: "scribble.variable"),
            .init(id: "assets", name: "Assets", icon: "photo.stack"),
            .init(id: "reference", name: "Browser", icon: "safari"),
          ],
        ),
        .init(
          id: "design-critique",
          title: "Critique",
          detail: "Present, discuss, and capture decisions",
          icon: "person.2.wave.2.fill",
          apps: [
            .init(id: "prototype", name: "Prototype", icon: "play.rectangle"),
            .init(id: "call", name: "Video call", icon: "video"),
            .init(id: "critique-notes", name: "Notes", icon: "note.text"),
          ],
        ),
        .init(
          id: "design-capture",
          title: "Quick capture",
          detail: "One app · borrow only",
          icon: "tray.full.fill",
          apps: [.init(id: "capture-notes", name: "Notes", icon: "note.text")],
          isQuickAccess: true,
        ),
      ]

    case .product:
      [
        .init(
          id: "product-plan",
          title: "Plan",
          detail: "Turn decisions into scheduled work",
          icon: "checklist",
          apps: [
            .init(id: "tracker", name: "Tracker", icon: "checklist.checked"),
            .init(id: "docs", name: "Docs", icon: "doc.text"),
            .init(id: "calendar", name: "Calendar", icon: "calendar"),
          ],
        ),
        .init(
          id: "product-discover",
          title: "Discovery",
          detail: "Collect evidence before deciding",
          icon: "scope",
          apps: [
            .init(id: "discovery-browser", name: "Browser", icon: "safari"),
            .init(id: "analytics", name: "Analytics", icon: "chart.xyaxis.line"),
            .init(id: "discovery-notes", name: "Notes", icon: "note.text"),
          ],
        ),
        .init(
          id: "product-message",
          title: "Quick message",
          detail: "One app · borrow only",
          icon: "tray.full.fill",
          apps: [.init(id: "message", name: "Team chat", icon: "bubble.left.and.text.bubble.right")],
          isQuickAccess: true,
        ),
      ]

    case .research:
      [
        .init(
          id: "research-collect",
          title: "Research",
          detail: "Collect and compare source material",
          icon: "binoculars.fill",
          apps: [
            .init(id: "papers", name: "Papers", icon: "doc.richtext"),
            .init(id: "research-browser", name: "Browser", icon: "safari"),
            .init(id: "research-notes", name: "Notes", icon: "note.text"),
          ],
        ),
        .init(
          id: "research-write",
          title: "Write",
          detail: "Synthesize evidence into one argument",
          icon: "pencil.and.outline",
          apps: [
            .init(id: "editor", name: "Editor", icon: "text.document"),
            .init(id: "references", name: "References", icon: "books.vertical"),
            .init(id: "writing-browser", name: "Browser", icon: "safari"),
          ],
        ),
        .init(
          id: "research-lookup",
          title: "Quick lookup",
          detail: "One app · borrow only",
          icon: "tray.full.fill",
          apps: [.init(id: "dictionary", name: "Dictionary", icon: "character.book.closed")],
          isQuickAccess: true,
        ),
      ]
    }
  }
}

// MARK: - OnboardingRoleContext

private struct OnboardingRoleContext: Identifiable {
  let id: String
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let icon: String
  let apps: [OnboardingRoleApp]
  var isQuickAccess = false
}

// MARK: - OnboardingRoleApp

private struct OnboardingRoleApp: Identifiable {
  let id: String
  let name: LocalizedStringResource
  let icon: String
}

// MARK: - OnboardingRoleBlueprintMap

private struct OnboardingRoleBlueprintMap: View {

  // MARK: Internal

  let role: OnboardingRoleBlueprint

  var body: some View {
    VStack(spacing: 10) {
      HStack(alignment: .top, spacing: 10) {
        ForEach(role.contexts) { context in
          VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
              Image(systemName: context.icon)
                .foregroundStyle(context.isQuickAccess ? Color.purple : Color.accentColor)
              Text(context.title)
                .font(.caption.weight(.semibold))
              Spacer(minLength: 4)
              Text(context.isQuickAccess ? "Quick access" : "Workspace")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            }
            Text(context.detail)
              .font(.caption2)
              .foregroundStyle(.secondary)
            FlowLayout(spacing: 6) {
              ForEach(context.apps) { app in
                Label(app.name, systemImage: app.icon)
                  .font(.caption2.weight(.medium))
                  .padding(.horizontal, 7)
                  .padding(.vertical, 5)
                  .background(Color.primary.opacity(0.055), in: .capsule)
              }
            }
          }
          .padding(12)
          .frame(maxWidth: .infinity, minHeight: 122, alignment: .topLeading)
          .background(
            (context.isQuickAccess ? Color.purple : Color.accentColor).opacity(0.055),
            in: .rect(cornerRadius: 12),
          )
          .overlay {
            RoundedRectangle(cornerRadius: 12)
              .strokeBorder(
                (context.isQuickAccess ? Color.purple : Color.accentColor).opacity(0.16)
              )
          }
        }
      }

      HStack(spacing: 10) {
        blueprintStrip(
          title: "Shared across contexts",
          detail: "Nothing by default",
          icon: "square.on.square",
          tint: .purple,
        )
        blueprintStrip(
          title: "Not managed",
          detail: "Utilities keep their own geometry",
          icon: "minus.circle",
          tint: .secondary,
        )
      }
    }
    .id(role.id)
    .transition(.opacity.combined(with: .scale(scale: 0.985)))
  }

  // MARK: Private

  private func blueprintStrip(
    title: LocalizedStringResource,
    detail: LocalizedStringResource,
    icon: String,
    tint: Color,
  ) -> some View {
    HStack(spacing: 9) {
      Image(systemName: icon)
        .foregroundStyle(tint)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.caption.weight(.semibold))
        Text(detail).font(.caption2).foregroundStyle(.secondary)
      }
      Spacer()
    }
    .padding(10)
    .frame(maxWidth: .infinity)
    .background(tint.opacity(0.055), in: .rect(cornerRadius: 10))
  }

}

// MARK: - OnboardingDemoMonitor

/// A shared visual language for every safe onboarding exercise. Content lives
/// inside a recognisable display rather than looking like a disconnected form.
struct OnboardingDemoMonitor<Content: View>: View {

  // MARK: Lifecycle

  init(
    title: String,
    status: String,
    hud: String? = nil,
    @ContentBuilder content: () -> Content,
  ) {
    self.title = title
    self.status = status
    self.hud = hud
    self.content = content()
  }

  // MARK: Internal

  let title: String
  let status: String
  let hud: String?
  @ContentBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) {
      ZStack(alignment: .top) {
        RoundedRectangle(cornerRadius: 21)
          .fill(
            LinearGradient(
              colors: [Color.black.opacity(0.92), Color.black.opacity(0.72)],
              startPoint: .top,
              endPoint: .bottom,
            )
          )

        VStack(spacing: 0) {
          HStack(spacing: 8) {
            Image(systemName: "apple.logo")
              .font(.system(size: 10, weight: .semibold))
            Text(title)
              .font(.caption2.weight(.semibold))
            Spacer()
            Text(status)
              .font(.system(size: 9, weight: .semibold))
              .foregroundStyle(.secondary)
            Image(systemName: "wifi")
              .font(.system(size: 9, weight: .medium))
            Image(systemName: "battery.75percent")
              .font(.system(size: 10, weight: .medium))
          }
          .foregroundStyle(.white.opacity(0.9))
          .padding(.horizontal, 12)
          .frame(height: 28)
          .background(.ultraThinMaterial)

          content
            .padding(11)
            .frame(maxWidth: .infinity)
            .background {
              ZStack {
                Color(nsColor: .windowBackgroundColor)
                LinearGradient(
                  colors: [
                    Color.accentColor.opacity(0.10),
                    Color.purple.opacity(0.055),
                    .clear,
                  ],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing,
                )
              }
            }
        }
        .compositingGroup()
        .clipShape(.rect(cornerRadius: 13))
        .padding(9)
        .overlay(alignment: .top) {
          Capsule()
            .fill(Color.black.opacity(0.88))
            .frame(width: 38, height: 5)
            .padding(.top, 3)
        }
        .overlay(alignment: .top) {
          if let hud {
            Label(hud, systemImage: "sparkles")
              .font(.caption2.weight(.semibold))
              .lineLimit(1)
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background(.thickMaterial, in: .capsule)
              .overlay(Capsule().strokeBorder(Color.white.opacity(0.12)))
              .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
              .padding(.top, 36)
              .transition(.move(edge: .top).combined(with: .opacity))
          }
        }
      }
      .overlay {
        RoundedRectangle(cornerRadius: 21)
          .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
      }
      .shadow(color: .black.opacity(0.28), radius: 18, y: 9)

      VStack(spacing: 0) {
        LinearGradient(
          colors: [Color.black.opacity(0.68), Color.black.opacity(0.34)],
          startPoint: .leading,
          endPoint: .trailing,
        )
        .frame(width: 54, height: 17)
        Capsule()
          .fill(Color.black.opacity(0.62))
          .frame(width: 128, height: 6)
      }
    }
    .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: hud)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - OnboardingDemoControlPanel

/// Controls that drive a virtual display belong beside the monitor, not inside
/// its screen. Keeping this shell separate makes the screen read as the actual
/// macOS result while still connecting the controls to that result.
struct OnboardingDemoControlPanel<Content: View>: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  @ContentBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.callout.weight(.semibold))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      content
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.primary.opacity(0.035), in: .rect(cornerRadius: 13))
    .overlay {
      RoundedRectangle(cornerRadius: 13)
        .strokeBorder(Color.primary.opacity(0.08))
    }
  }
}

// MARK: - OnboardingLessonPrompt

struct OnboardingLessonPrompt: View {
  let step: LocalizedStringResource
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  var completed = false

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: completed ? "checkmark.circle.fill" : "hand.point.up.left.fill")
        .font(.title3)
        .foregroundStyle(completed ? Color.green : Color.accentColor)
        .frame(width: 30, height: 30)
        .background(
          (completed ? Color.green : Color.accentColor).opacity(0.11),
          in: .circle,
        )
      VStack(alignment: .leading, spacing: 4) {
        Text(step)
          .font(.caption2.weight(.bold))
          .foregroundStyle(completed ? Color.green : Color.accentColor)
        Text(title)
          .font(.callout.weight(.semibold))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer()
    }
    .padding(14)
    .background(
      (completed ? Color.green : Color.accentColor).opacity(0.055),
      in: .rect(cornerRadius: 13),
    )
    .overlay {
      RoundedRectangle(cornerRadius: 13)
        .strokeBorder((completed ? Color.green : Color.accentColor).opacity(0.18))
    }
  }
}

// MARK: - OnboardingSettingToggle

struct OnboardingSettingToggle: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource

  @Binding var isOn: Bool

  var body: some View {
    Toggle(isOn: $isOn) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.callout.weight(.medium))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .toggleStyle(.checkbox)
    .padding(.vertical, 3)
  }
}

// MARK: - OnboardingCommandReference

struct OnboardingCommandReference: View {

  // MARK: Internal

  let config: AppConfig
  let shortcut: (HotKeyAction) -> HotKey?

  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      ForEach(commandGroups) { group in
        VStack(alignment: .leading, spacing: 9) {
          Label(group.title, systemImage: group.icon)
            .font(.callout.weight(.semibold))
            .foregroundStyle(group.tint)
          ForEach(group.items) { item in
            commandRow(item, tint: group.tint)
          }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 12))
      }
    }
  }

  // MARK: Private

  private struct CommandGroup: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let icon: String
    let tint: Color
    let items: [CommandItem]
  }

  private struct CommandItem: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let practice: LocalizedStringResource
    let actions: [HotKeyAction]
  }

  private var commandGroups: [CommandGroup] {
    let workspace = config.activeProfile?.workspaces.first
    let alternateWorkspace = config.activeProfile?.workspaces.dropFirst().first ?? workspace
    let profile = config.profiles.first
    var contextItems = [
      CommandItem(
        id: "activate-workspace",
        title: "Activate a workspace",
        detail: "Replace the visible task context with one named workspace.",
        practice: "Switching Lab",
        actions: workspace.map { [.activateWorkspace($0.id)] } ?? [],
      ),
      CommandItem(
        id: "cycle-workspace",
        title: "Next / Previous / Recent workspace",
        detail: "Walk the configured order or return to the most recently used context.",
        practice: "Switching Lab",
        actions: [.switchToNextWorkspace, .switchToPreviousWorkspace, .switchToRecentWorkspace],
      ),
      CommandItem(
        id: "assign-direct",
        title: "Assign app to a workspace",
        detail: "Add the focused app to a named context and follow it there.",
        practice: "Workspaces",
        actions: alternateWorkspace.map { [.assignFocusedAppToWorkspace($0.id)] } ?? [],
      ),
      CommandItem(
        id: "assign-navigation",
        title: "Assign app to Next / Previous / Recent",
        detail: "Use workspace navigation targets without remembering a numbered key.",
        practice: "Workspaces",
        actions: [
          .assignFocusedAppToNextWorkspace,
          .assignFocusedAppToPreviousWorkspace,
          .assignFocusedAppToRecentWorkspace,
        ],
      ),
      CommandItem(
        id: "move-app",
        title: "Move app Next / Previous",
        detail: "Relocate the focused app to an adjacent context and switch with it.",
        practice: "Workspaces",
        actions: [.moveFocusedAppToNextWorkspace, .moveFocusedAppToPreviousWorkspace],
      ),
      CommandItem(
        id: "focus-display",
        title: "Focus Next / Previous display",
        detail: "Move keyboard focus to the workspace active on another monitor.",
        practice: "Switching",
        actions: [.focusNextDisplay, .focusPreviousDisplay],
      ),
      CommandItem(
        id: "membership",
        title: "Toggle app membership",
        detail: "Add/remove the focused app in this workspace or in Shared Apps.",
        practice: "Workspaces",
        actions: [.toggleFocusedAppInActiveWorkspace, .toggleAppInSharedApps],
      ),
      CommandItem(
        id: "pause",
        title: "Pause / resume this macOS Space",
        detail: "Temporarily stop Tatami activation on the current Space without changing config.",
        practice: "Settings",
        actions: [.toggleSpaceActivated],
      ),
    ]
    if let profile {
      contextItems.insert(CommandItem(
        id: "activate-profile",
        title: "Activate a profile",
        detail: "Swap the complete workspace/display setup, for example Laptop ↔ Desk.",
        practice: "Finish",
        actions: [.activateProfile(profile.id)],
      ), at: 6)
    }

    return [
      CommandGroup(
        id: "contexts",
        title: "Contexts & membership",
        icon: "square.stack.3d.up",
        tint: .accentColor,
        items: contextItems,
      ),
      CommandGroup(
        id: "windows",
        title: "Windows & split tree",
        icon: "rectangle.split.2x2",
        tint: .orange,
        items: [
          CommandItem(
            id: "focus-direction",
            title: "Focus Left / Right / Up / Down",
            detail: "Change the target tile without changing the tree.",
            practice: "Tiling Lab",
            actions: [.focusLeft, .focusRight, .focusUp, .focusDown],
          ),
          CommandItem(
            id: "cycle-window",
            title: "Cycle Next / Previous window",
            detail: "Step through the visible Tatami context—not the global ⌘Tab list or one app's ⌘` list.",
            practice: "Gesture + Tiling",
            actions: [.cycleNextWindow, .cyclePreviousWindow],
          ),
          CommandItem(
            id: "swap-direction",
            title: "Swap Left / Right / Up / Down",
            detail: "Exchange with a directional neighbor; at an outer edge, turn the parent split toward that direction.",
            practice: "Tiling Lab",
            actions: [.swapLeft, .swapRight, .swapUp, .swapDown],
          ),
          CommandItem(
            id: "resize",
            title: "Grow / Shrink",
            detail: "Adjust the split ratio that owns the focused tile.",
            practice: "Tiling Lab",
            actions: [.resizeGrow, .resizeShrink],
          ),
          CommandItem(
            id: "orientation",
            title: "Toggle orientation",
            detail: "Flip the selected branch between side-by-side and stacked.",
            practice: "Tiling Lab",
            actions: [.toggleOrientation],
          ),
          CommandItem(
            id: "fullscreen",
            title: "Toggle fullscreen",
            detail: "Zoom the focused tile inside its workspace, then restore the tree.",
            practice: "Tiling Lab",
            actions: [.toggleFullscreen],
          ),
          CommandItem(
            id: "balance",
            title: "Balance layout",
            detail: "Even out rows and columns while keeping the current arrangement.",
            practice: "Tiling Lab",
            actions: [.balance],
          ),
          CommandItem(
            id: "resetLayout",
            title: "Reset layout",
            detail: "Rebuild the layout from the current tile order and keep stacks together.",
            practice: "Tiling Lab",
            actions: [.resetLayout],
          ),
        ],
      ),
      CommandGroup(
        id: "composition",
        title: "Borrow & floating",
        icon: "rectangle.righthalf.inset.filled",
        tint: .purple,
        items: [
          CommandItem(
            id: "borrow-direct",
            title: "Borrow a workspace",
            detail: "Dock a named context beside the host without merging either layout.",
            practice: "Borrow Lab",
            actions: alternateWorkspace.map { [.borrowWorkspace($0.id)] } ?? [],
          ),
          CommandItem(
            id: "borrow-navigation",
            title: "Borrow Next / Previous / Recent",
            detail: "Choose the visiting context through navigation targets.",
            practice: "Borrow Lab",
            actions: [.borrowNextWorkspace, .borrowPreviousWorkspace, .borrowRecentWorkspace],
          ),
          CommandItem(
            id: "dismiss-borrow",
            title: "Dismiss Borrow",
            detail: "Return the visitor and expand the untouched host layout.",
            practice: "Borrow Lab",
            actions: [.dismissBorrow],
          ),
          CommandItem(
            id: "floating",
            title: "Toggle floating",
            detail: "Move the focused workspace app between the BSP tree and its topmost mirror.",
            practice: "Float Lab",
            actions: [.toggleFloating],
          ),
          CommandItem(
            id: "shared-floating",
            title: "Toggle Shared floating",
            detail: "Add the focused app to Shared Apps as floating, or flip an existing shared assignment.",
            practice: "Float + Workspaces",
            actions: [.toggleSharedFloating],
          ),
        ],
      ),
    ]
  }

  private func commandRow(_ item: CommandItem, tint: Color) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(item.title)
        .font(.caption.weight(.semibold))
      Text(shortcutSummary(for: item.actions))
        .font(.caption2.monospaced().weight(.medium))
        .foregroundStyle(tint)
        .lineLimit(2)
        .minimumScaleFactor(0.72)
      Text(item.detail)
        .font(.caption2)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      Text(item.practice)
        .font(.caption2.weight(.medium))
        .foregroundStyle(.tertiary)
    }
    .padding(9)
    .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 9))
  }

  private func shortcutSummary(for actions: [HotKeyAction]) -> String {
    let symbols = actions.compactMap { shortcut($0)?.symbols }
    return symbols.isEmpty
      ? String(localized: "Set in Settings")
      : symbols.joined(separator: " · ")
  }

}

// MARK: - OnboardingWindowCyclingComparison

struct OnboardingWindowCyclingComparison: View {

  // MARK: Internal

  let tatamiShortcut: String

  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      comparisonCard(
        shortcut: tatamiShortcut,
        title: "Tatami cycling",
        detail: "Searches the active Tatami context instead of every running app. Its Floating and Ignore-mode members participate, and a borrowed tiled block joins the host until dismissed.",
        tint: .accentColor,
      )
      comparisonCard(
        shortcut: "⌘Tab",
        title: "macOS app switcher",
        detail: "Searches running apps across the whole login session. It chooses an app, not a Tatami workspace.",
        tint: .blue,
      )
      comparisonCard(
        shortcut: "⌘`",
        title: "macOS window cycle",
        detail: "Searches windows belonging to the current app only. It cannot move from one workspace app to another.",
        tint: .purple,
      )
    }
  }

  // MARK: Private

  private func comparisonCard(
    shortcut: String,
    title: LocalizedStringResource,
    detail: LocalizedStringResource,
    tint: Color,
  ) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(shortcut)
        .font(.system(.callout, design: .rounded, weight: .bold))
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.1), in: .capsule)
      Text(title)
        .font(.callout.weight(.semibold))
      Text(detail)
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(13)
    .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
    .background(tint.opacity(0.045), in: .rect(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(tint.opacity(0.14))
    }
  }

}

// MARK: - OnboardingGesturePractice

struct OnboardingGesturePractice: View {

  // MARK: Internal

  let enabled: Bool
  let workspaces: [Workspace]
  let activeWorkspace: Workspace?
  let apps: [MacApp]
  let switchModifiers: String
  let selectedWindowIndex: Int
  let actionResult: String?
  let onWorkspaceTapped: (Workspace.ID) -> Void
  let onSimulate: (TrackpadGesture) -> Void
  let onGesturesEnabled: (Bool) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      FlowLayout(spacing: 8) {
        ForEach(workspaces) { workspace in
          OnboardingWorkspaceTab(
            title: workspace.name,
            icon: workspace.symbolIconName ?? "square.stack.3d.up",
            shortcut: workspace.keyEquivalent.map { switchModifiers + $0.uppercased() },
            isSelected: workspace.id == activeWorkspace?.id,
            action: { onWorkspaceTapped(workspace.id) },
          )
        }
      }

      OnboardingPreviewSurface(
        title: activeWorkspace?.name ?? String(localized: "Workspace"),
        status: "Practice Display",
      ) {
        OnboardingGestureWindowStage(apps: apps, selectedWindowIndex: selectedWindowIndex)
          .frame(height: 198)
      }

      if let actionResult {
        Text(actionResult)
          .font(.callout)
          .foregroundStyle(.secondary)
      }

      DisclosureGroup("Trackpad Gestures") {
        VStack(alignment: .leading, spacing: 10) {
          Toggle("Enable trackpad gestures", isOn: Binding(get: { enabled }, set: { onGesturesEnabled($0) }))
          HStack(spacing: 8) {
            Group {
              Button("3F ←") { simulate(fingers: 3, direction: .left) }
              Button("3F →") { simulate(fingers: 3, direction: .right) }
            }
            .disabled(apps.count < 2)
            Divider().frame(height: 16)
            Group {
              Button("4F ←") { simulate(fingers: 4, direction: .left) }
              Button("4F →") { simulate(fingers: 4, direction: .right) }
            }
            .disabled(workspaces.count < 2)
          }
          .disabled(!enabled)
          Text("These buttons send the same gesture actions to the virtual display above.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
      }
    }
  }

  // MARK: Private

  private func simulate(fingers: Int, direction: GestureDirection) {
    onSimulate(TrackpadGesture(fingerCount: fingers, direction: direction))
  }

}

// MARK: - OnboardingGestureWindowStage

private struct OnboardingGestureWindowStage: View {

  // MARK: Internal

  let apps: [MacApp]
  let selectedWindowIndex: Int

  var body: some View {
    if let first = apps.first {
      HStack(spacing: 8) {
        window(for: first)
        if apps.count > 1 {
          VStack(spacing: 8) {
            ForEach(apps.dropFirst(), id: \.bundleIdentifier) { app in
              window(for: app)
            }
          }
          .frame(maxWidth: .infinity)
        }
      }
    } else {
      Label("No apps assigned yet", systemImage: "macwindow")
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: Private

  private func window(for app: MacApp) -> some View {
    let selected = apps.indices.contains(selectedWindowIndex) && apps[selectedWindowIndex] == app
    return OnboardingPreviewWindow(title: app.name, tint: .accentColor, isFocused: selected) {
      AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }
  }

}

// MARK: - OnboardingLayoutToolbar

struct OnboardingLayoutToolbar: View {

  // MARK: Internal

  let onCommand: (OnboardingDemoCommand) -> Void

  var body: some View {
    HStack(spacing: 10) {
      commandGroup("Focus") {
        iconButton("Focus left", symbol: "arrow.left", command: .focus(.west))
        iconButton("Focus down", symbol: "arrow.down", command: .focus(.south))
        iconButton("Focus up", symbol: "arrow.up", command: .focus(.north))
        iconButton("Focus right", symbol: "arrow.right", command: .focus(.east))
      }
      commandDivider
      commandGroup("Swap / warp") {
        iconButton("Swap left", symbol: "arrow.left", command: .swap(.west))
        iconButton("Swap down", symbol: "arrow.down", command: .swap(.south))
        iconButton("Swap up", symbol: "arrow.up", command: .swap(.north))
        iconButton("Swap right", symbol: "arrow.right", command: .swap(.east))
      }
      commandDivider
      commandGroup("Cycle") {
        iconButton("Previous window", symbol: "chevron.backward", command: .cycle(.previous))
        iconButton("Next window", symbol: "chevron.forward", command: .cycle(.next))
      }
      commandDivider
      commandGroup("Size") {
        iconButton("Shrink window", symbol: "minus", command: .resize(delta: -0.05))
        iconButton("Grow window", symbol: "plus", command: .resize(delta: 0.05))
      }
      commandDivider
      commandGroup("Layout") {
        iconButton("Flip split", symbol: "rectangle.split.2x1", command: .orientation)
        iconButton("Zoom window", symbol: "arrow.up.left.and.arrow.down.right", command: .fullscreen)
        iconButton("Balance layout", symbol: "equal.circle", command: .balance)
        iconButton("Reset layout", symbol: "arrow.counterclockwise", command: .resetLayout)
      }
    }
    .frame(maxWidth: .infinity, alignment: .center)
  }

  // MARK: Private

  private var commandDivider: some View {
    Divider().frame(height: 34)
  }

  private func commandGroup(
    _ title: LocalizedStringResource,
    @ContentBuilder content: () -> some View,
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(.secondary)
      HStack(spacing: 4) { content() }
    }
  }

  private func iconButton(
    _ title: LocalizedStringResource,
    symbol: String,
    command: OnboardingDemoCommand,
  ) -> some View {
    Button {
      onCommand(command)
    } label: {
      Image(systemName: symbol)
        .frame(width: 16, height: 16)
    }
    .buttonStyle(.bordered)
    .controlSize(.small)
    .help(Text(title))
    .accessibilityLabel(Text(title))
  }

}

// MARK: - OnboardingBorrowDemo

struct OnboardingBorrowDemo: View {

  // MARK: Internal

  let hostName: String
  let hostApps: [MacApp]
  let borrowedName: String
  let borrowedApps: [MacApp]
  let borrowed: Bool
  let edge: BorrowEdge
  let fraction: Double

  var body: some View {
    GeometryReader { geometry in
      let frames = regions(in: CGRect(origin: .zero, size: geometry.size))
      ZStack {
        RoundedRectangle(cornerRadius: 13)
          .fill(Color(nsColor: .windowBackgroundColor))
        region(
          title: hostName,
          apps: hostApps,
          color: .accentColor,
          frame: frames.host,
        )
        if borrowed {
          region(
            title: borrowedName,
            apps: borrowedApps,
            color: .purple,
            frame: frames.borrowed,
          )
        }
      }
      .compositingGroup()
      .clipShape(.rect(cornerRadius: 13))
    }
    .frame(height: 260)
    .animation(reduceMotion ? nil : OnboardingMotion.transition, value: borrowed)
    .animation(reduceMotion ? nil : OnboardingMotion.transition, value: edge)
    .animation(reduceMotion ? nil : OnboardingMotion.transition, value: fraction)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private func region(
    title: String,
    apps: [MacApp],
    color: Color,
    frame: CGRect,
  ) -> some View {
    VStack(spacing: 9) {
      HStack(spacing: -5) {
        ForEach(apps.prefix(3), id: \.bundleIdentifier) { app in
          AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
            .frame(width: 34, height: 34)
            .background(.background, in: .circle)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.1)))
        }
      }
      Text(title)
        .font(.callout.weight(.semibold))
        .lineLimit(1)
    }
    .frame(width: max(frame.width, 1), height: max(frame.height, 1))
    .background(color.opacity(0.08), in: .rect(cornerRadius: 11))
    .overlay {
      RoundedRectangle(cornerRadius: 11)
        .strokeBorder(color.opacity(0.38))
    }
    .position(x: frame.midX, y: frame.midY)
  }

  private func regions(in bounds: CGRect) -> (host: CGRect, borrowed: CGRect) {
    let inset = bounds.insetBy(dx: 10, dy: 10)
    guard borrowed else { return (inset, .zero) }
    let gap = 10.0
    let value = CGFloat(min(max(fraction, 0.3), 0.7))
    switch edge {
    case .left:
      let width = (inset.width - gap) * value
      return (
        CGRect(x: inset.minX + width + gap, y: inset.minY, width: inset.width - width - gap, height: inset.height),
        CGRect(x: inset.minX, y: inset.minY, width: width, height: inset.height),
      )

    case .right:
      let width = (inset.width - gap) * value
      return (
        CGRect(x: inset.minX, y: inset.minY, width: inset.width - width - gap, height: inset.height),
        CGRect(x: inset.maxX - width, y: inset.minY, width: width, height: inset.height),
      )

    case .top:
      let height = (inset.height - gap) * value
      return (
        CGRect(x: inset.minX, y: inset.minY + height + gap, width: inset.width, height: inset.height - height - gap),
        CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: height),
      )

    case .bottom:
      let height = (inset.height - gap) * value
      return (
        CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: inset.height - height - gap),
        CGRect(x: inset.minX, y: inset.maxY - height, width: inset.width, height: height),
      )
    }
  }

}

// MARK: - OnboardingModeCard

struct OnboardingModeCard: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let selected: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(title)
          .font(.callout.weight(.semibold))
        Spacer()
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.55))
      }
      Text(detail)
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .background(
      selected ? Color.accentColor.opacity(0.075) : Color.primary.opacity(0.035),
      in: .rect(cornerRadius: 12),
    )
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(selected ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06))
    }
  }
}

// MARK: - FlowLayout

struct FlowLayout: Layout {

  // MARK: Internal

  let spacing: CGFloat

  func sizeThatFits(
    proposal: ProposedViewSize,
    subviews: Subviews,
    cache _: inout (),
  ) -> CGSize {
    layout(proposal: proposal, subviews: subviews).size
  }

  func placeSubviews(
    in bounds: CGRect,
    proposal: ProposedViewSize,
    subviews: Subviews,
    cache _: inout (),
  ) {
    let result = layout(
      proposal: ProposedViewSize(width: bounds.width, height: proposal.height),
      subviews: subviews,
    )
    for (index, point) in result.points.enumerated() {
      subviews[index].place(
        at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
        anchor: .topLeading,
        proposal: .unspecified,
      )
    }
  }

  // MARK: Private

  private func layout(
    proposal: ProposedViewSize,
    subviews: Subviews,
  ) -> (size: CGSize, points: [CGPoint]) {
    let maxWidth = proposal.width ?? .greatestFiniteMagnitude
    var points = [CGPoint]()
    var cursor = CGPoint.zero
    var rowHeight = 0.0
    var usedWidth = 0.0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if cursor.x > 0, cursor.x + size.width > maxWidth {
        cursor.x = 0
        cursor.y += rowHeight + spacing
        rowHeight = 0
      }
      points.append(cursor)
      cursor.x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
      usedWidth = max(usedWidth, cursor.x - spacing)
    }
    return (CGSize(width: usedWidth, height: cursor.y + rowHeight), points)
  }

}
