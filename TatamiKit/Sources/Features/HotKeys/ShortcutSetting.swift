// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

// MARK: - ShortcutSetting

/// Settings and registration share each action's storage location. Only these
/// fields can be recorded globally. Per-workspace shortcuts belong to a profile.
public struct ShortcutSetting: Sendable {

  // MARK: Lifecycle

  fileprivate init(_ action: HotKeyAction, _ path: WritableKeyPath<AppSettings.Shortcuts, HotKey?> & Sendable) {
    self.action = action
    self.path = path
  }

  // MARK: Public

  public static let moveFocusedAppToNextWorkspace = Self(.moveFocusedAppToNextWorkspace, \.moveToNextWorkspace)
  public static let moveFocusedAppToPreviousWorkspace = Self(.moveFocusedAppToPreviousWorkspace, \.moveToPreviousWorkspace)
  public static let focusNextDisplay = Self(.focusNextDisplay, \.focusNextDisplay)
  public static let focusPreviousDisplay = Self(.focusPreviousDisplay, \.focusPreviousDisplay)
  public static let focusLeft = Self(.focusLeft, \.focusLeft)
  public static let focusRight = Self(.focusRight, \.focusRight)
  public static let focusUp = Self(.focusUp, \.focusUp)
  public static let focusDown = Self(.focusDown, \.focusDown)
  public static let cycleNextWindow = Self(.cycleNextWindow, \.cycleNextWindow)
  public static let cyclePreviousWindow = Self(.cyclePreviousWindow, \.cyclePreviousWindow)
  public static let resizeGrow = Self(.resizeGrow, \.resizeGrow)
  public static let resizeShrink = Self(.resizeShrink, \.resizeShrink)
  public static let swapLeft = Self(.swapLeft, \.swapLeft)
  public static let swapRight = Self(.swapRight, \.swapRight)
  public static let swapUp = Self(.swapUp, \.swapUp)
  public static let swapDown = Self(.swapDown, \.swapDown)
  public static let toggleOrientation = Self(.toggleOrientation, \.toggleOrientation)
  public static let toggleFullscreen = Self(.toggleFullscreen, \.toggleFullscreen)
  public static let balance = Self(.balance, \.balance)
  public static let resetLayout = Self(.resetLayout, \.resetLayout)
  public static let toggleFloating = Self(.toggleFloating, \.toggleFloating)
  public static let toggleSharedFloating = Self(.toggleSharedFloating, \.toggleSharedFloating)
  public static let toggleSpaceActivated = Self(.toggleSpaceActivated, \.toggleSpaceActivated)
  public static let toggleFocusedAppInActiveWorkspace = Self(
    .toggleFocusedAppInActiveWorkspace,
    \.toggleFocusedAppInActiveWorkspace,
  )
  public static let toggleAppInSharedApps = Self(.toggleAppInSharedApps, \.toggleAppInSharedApps)
  public static let dismissBorrow = Self(.dismissBorrow, \.dismissBorrow)

  public let action: HotKeyAction

  // MARK: Internal

  static let standalone: [Self] = [
    .moveFocusedAppToNextWorkspace,
    .moveFocusedAppToPreviousWorkspace,
    .focusNextDisplay,
    .focusPreviousDisplay,
    .focusLeft,
    .focusRight,
    .focusUp,
    .focusDown,
    .cycleNextWindow,
    .cyclePreviousWindow,
    .resizeGrow,
    .resizeShrink,
    .swapLeft,
    .swapRight,
    .swapUp,
    .swapDown,
    .toggleOrientation,
    .toggleFullscreen,
    .balance,
    .resetLayout,
    .toggleFloating,
    .toggleSharedFloating,
    .toggleSpaceActivated,
    .toggleFocusedAppInActiveWorkspace,
    .toggleAppInSharedApps,
    .dismissBorrow,
  ]

  // MARK: Fileprivate

  fileprivate let path: WritableKeyPath<AppSettings.Shortcuts, HotKey?> & Sendable

}

// MARK: - WorkspaceNavigationOperation

public enum WorkspaceNavigationOperation: CaseIterable, Sendable {
  case activate
  case assign
  case borrow

  fileprivate var modifiers: WritableKeyPath<AppSettings.Shortcuts, [String]> {
    switch self {
    case .activate: \.keyEquivalentModifiers
    case .assign: \.assignModifiers
    case .borrow: \.borrowModifiers
    }
  }
}

// MARK: - WorkspaceNavigationTarget

public enum WorkspaceNavigationTarget: CaseIterable, Sendable {
  case recent
  case next
  case previous

  // MARK: Public

  public func shortcut(for operation: WorkspaceNavigationOperation) -> ShortcutSetting {
    switch (self, operation) {
    case (.recent, .activate): .init(.switchToRecentWorkspace, \.switchToRecentWorkspace)
    case (.recent, .assign): .init(.assignFocusedAppToRecentWorkspace, \.assignRecentWorkspace)
    case (.recent, .borrow): .init(.borrowRecentWorkspace, \.borrowRecentWorkspace)
    case (.next, .activate): .init(.switchToNextWorkspace, \.switchToNextWorkspace)
    case (.next, .assign): .init(.assignFocusedAppToNextWorkspace, \.assignNextWorkspace)
    case (.next, .borrow): .init(.borrowNextWorkspace, \.borrowNextWorkspace)
    case (.previous, .activate): .init(.switchToPreviousWorkspace, \.switchToPreviousWorkspace)
    case (.previous, .assign): .init(.assignFocusedAppToPreviousWorkspace, \.assignPreviousWorkspace)
    case (.previous, .borrow): .init(.borrowPreviousWorkspace, \.borrowPreviousWorkspace)
    }
  }

  // MARK: Fileprivate

  fileprivate var key: WritableKeyPath<AppSettings.Shortcuts, String?> {
    switch self {
    case .recent: \.recentWorkspaceKey
    case .next: \.nextWorkspaceKey
    case .previous: \.previousWorkspaceKey
    }
  }
}

extension AppSettings.Shortcuts {
  public internal(set) subscript(_ field: ShortcutSetting) -> HotKey? {
    get { self[keyPath: field.path] }
    set { self[keyPath: field.path] = newValue }
  }

  public internal(set) subscript(_ target: WorkspaceNavigationTarget) -> String? {
    get { self[keyPath: target.key] }
    set { self[keyPath: target.key] = newValue }
  }

  public internal(set) subscript(modifiers operation: WorkspaceNavigationOperation) -> [String] {
    get { self[keyPath: operation.modifiers] }
    set { self[keyPath: operation.modifiers] = newValue }
  }
}

extension HotKey {
  /// Global capture must leave ordinary typing alone. Function and navigation
  /// keys can stand on their own, while printable keys need a modifier.
  public var canRecordGlobally: Bool {
    carbonModifiers != 0 || (96...122).contains(carbonKeyCode)
  }
}
