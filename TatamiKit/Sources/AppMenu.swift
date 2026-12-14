// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

// MARK: - MenuBarLabelContent

/// Template images depend only on these values. In particular, focus moves,
/// title changes and configuration edits outside this projection need no
/// rasterization.
public struct MenuBarLabelContent: Hashable, Sendable {
  public let hasErrors: Bool
  public let profileSymbol: String?
  public let profileName: String?
  public let workspaceSymbol: String?
  public let workspaceName: String?
}

// MARK: - AppMenuItems

public struct AppMenuItems: Equatable, Sendable {
  public struct Item: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let symbolIconName: String?
  }

  public var workspaces = [Item]()
  public var scratchpads = [Item]()
  public var profiles = [Item]()
  public let activeWorkspaceID: Workspace.ID?
  public let activeProfileID: Profile.ID?
}

extension AppFeature.State {
  public var menuBarLabel: MenuBarLabelContent {
    let preferences = config.settings.menuBar
    let profile = config.activeProfile
    let workspace = activation.primaryActiveWorkspaceID.flatMap { profile?.workspaces[id: $0] }
    let multiple = config.profiles.count > 1
    let profileIcon = multiple && preferences.showProfileIcon ? profile?.symbolIconName ?? "rectangle.stack" : nil
    let profileName = multiple && preferences.showProfileName ? profile?.name : nil
    let workspaceName = preferences.showWorkspaceName ? workspace?.name : nil
    let needsIcon = profileIcon == nil && profileName == nil && workspaceName == nil && errorReports.isEmpty
    return MenuBarLabelContent(
      hasErrors: !errorReports.isEmpty,
      profileSymbol: profileIcon,
      profileName: profileName,
      workspaceSymbol: preferences.showWorkspaceIcon
        ? workspace?.symbolIconName ?? "square.stack.3d.up.fill"
        : needsIcon ? "square.stack.3d.up.fill" : nil,
      workspaceName: workspaceName,
    )
  }

  public var menuItems: AppMenuItems {
    let profile = config.activeProfile
    var items = AppMenuItems(activeWorkspaceID: activation.primaryActiveWorkspaceID, activeProfileID: profile?.id)
    for workspace in profile?.workspaces ?? [] {
      let item = AppMenuItems.Item(id: workspace.id, name: workspace.name, symbolIconName: workspace.symbolIconName)
      if workspace.kind == .scratchpad {
        items.scratchpads.append(item)
      } else {
        items.workspaces.append(item)
      }
    }
    if config.profiles.count > 1 {
      items.profiles = config.profiles.map { .init(id: $0.id, name: $0.name, symbolIconName: $0.symbolIconName) }
    }
    return items
  }
}
