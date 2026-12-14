// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import Dependencies
import Foundation

/// Field-tolerant decoding shared by every settings group: a *missing*
/// key falls back to its default so a hand-edited config still loads,
/// while a key that is present but doesn't parse (a typo'd value) is
/// surfaced through the error reporter instead of silently resetting —
/// the same treatment `HotKey` gives invalid shortcuts. The "Settings"
/// domain rides the config decode's report pass (see `TatamiConfigKey`),
/// so fixing the typo resolves the standing report on the next decode.
extension KeyedDecodingContainer {
  func decode<T: Decodable>(_ key: Key, default defaultValue: T) -> T {
    do {
      return try decode(T.self, forKey: key)
    } catch {
      if contains(key) {
        let path = (codingPath + [key]).map(\.stringValue).joined(separator: ".")
        @Dependency(\.errorReporter) var reporter
        reporter.report(
          "Settings",
          String(localized: "config.toml: '\(path)' has an invalid value — using the default"),
          ErrorReportClient.describe(error),
        )
      }
      return defaultValue
    }
  }

  /// Optional variant for fields where absence is meaningful (hotkeys —
  /// which report their own parse failures, so none is added here).
  func decodeIfValid<T: Decodable>(_ key: Key) -> T? {
    try? decode(T.self, forKey: key)
  }
}

// MARK: - AppSettings

/// Application-wide settings persisted in `config.toml`.
///
/// Grouped into nested tables (`[settings.layout]`, `[settings.focus]`,
/// …) so the TOML stays navigable instead of one flat blob. Each group
/// decodes field-by-field with a default, so a hand-edited config that
/// omits a key (or a whole group) still loads.
public struct AppSettings: Hashable, Sendable, Codable {

  // MARK: Lifecycle

  public init(
    general: General = General(),
    confirmations: Confirmations = Confirmations(),
    visibility: Visibility = Visibility(),
    menuBar: MenuBar = MenuBar(),
    hud: HUD = HUD(),
    marker: Marker = Marker(),
    layout: Layout = Layout(),
    focus: Focus = Focus(),
    switching: Switching = Switching(),
    gestures: Gestures = Gestures(),
    shortcuts: Shortcuts = Shortcuts(),
  ) {
    self.general = general
    self.confirmations = confirmations
    self.visibility = visibility
    self.menuBar = menuBar
    self.hud = hud
    self.marker = marker
    self.layout = layout
    self.focus = focus
    self.switching = switching
    self.gestures = gestures
    self.shortcuts = shortcuts
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    general = c.decode(.general, default: General())
    confirmations = c.decode(.confirmations, default: Confirmations())
    let generalKeys = try? c.nestedContainer(keyedBy: ConfirmationKey.self, forKey: .general)
    let switchingKeys = try? c.nestedContainer(keyedBy: ConfirmationKey.self, forKey: .switching)
    let legacy = (try? generalKeys?.decode(Bool.self, forKey: .confirmDestructiveActions))
      ?? (try? switchingKeys?.decode(Bool.self, forKey: .confirmAppAssignment))
    if let legacy {
      let explicit = try? c.nestedContainer(keyedBy: ConfirmationKind.self, forKey: .confirmations)
      for kind in ConfirmationKind.allCases where explicit?.contains(kind) != true {
        confirmations[kind] = legacy
      }
    }
    visibility = c.decode(.visibility, default: Visibility())
    menuBar = c.decode(.menuBar, default: MenuBar())
    hud = c.decode(.hud, default: HUD())
    marker = c.decode(.marker, default: Marker())
    layout = c.decode(.layout, default: Layout())
    focus = c.decode(.focus, default: Focus())
    switching = c.decode(.switching, default: Switching())
    gestures = c.decode(.gestures, default: Gestures())
    shortcuts = c.decode(.shortcuts, default: Shortcuts())
  }

  // MARK: Public

  public var general: General
  public var confirmations: Confirmations
  public var visibility: Visibility
  public var menuBar: MenuBar
  public var hud: HUD
  public var marker: Marker
  public var layout: Layout
  public var focus: Focus
  public var switching: Switching
  public var gestures: Gestures
  public var shortcuts: Shortcuts

  // MARK: Private

  private enum ConfirmationKey: String, CodingKey {
    case confirmAppAssignment
    case confirmDestructiveActions
  }

  private enum CodingKeys: String, CodingKey {
    case general
    case confirmations
    case visibility
    case menuBar
    case hud
    case marker
    case layout
    case focus
    case switching
    case gestures
    case shortcuts
  }

}

// MARK: AppSettings.Visibility

extension AppSettings {
  /// App-level visibility exceptions for utilities that own a persistent
  /// elevated overlay alongside ordinary layer-zero document windows.
  public struct Visibility: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(overlayAwareApps: [String] = []) {
      self.overlayAwareApps = Self.normalized(overlayAwareApps)
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      overlayAwareApps = Self.normalized(c.decode(.overlayAwareApps, default: []))
    }

    // MARK: Public

    /// Bundle identifiers whose ordinary windows may stay unhidden while the
    /// same process owns an on-screen, non-layer-zero top-level AX window.
    /// Tatami still excludes those background windows from focus automation.
    public private(set) var overlayAwareApps: [String]

    /// Adds one exact bundle identifier after trimming surrounding whitespace.
    /// Returns `false` for an empty or already-registered identifier.
    @discardableResult
    public mutating func addOverlayAwareApp(bundleId: String) -> Bool {
      let normalized = bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !normalized.isEmpty, !overlayAwareApps.contains(normalized) else { return false }
      overlayAwareApps.append(normalized)
      return true
    }

    public mutating func removeOverlayAwareApp(bundleId: String) {
      overlayAwareApps.removeAll { $0 == bundleId }
    }

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case overlayAwareApps
    }

    private static func normalized(_ bundleIds: [String]) -> [String] {
      var seen = Set<String>()
      return bundleIds.compactMap { raw in
        let bundleId = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleId.isEmpty, seen.insert(bundleId).inserted else { return nil }
        return bundleId
      }
    }

  }
}

// MARK: AppSettings.General

extension AppSettings {
  public struct General: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      launchAtLogin: Bool = false,
      checkForUpdatesAutomatically: Bool = true,
      checkInterval: UpdateCheckInterval = .daily,
      updateChannel: UpdateChannel = .stable,
      debugLogging: Bool = false,
    ) {
      self.launchAtLogin = launchAtLogin
      self.checkForUpdatesAutomatically = checkForUpdatesAutomatically
      self.checkInterval = checkInterval
      self.updateChannel = updateChannel
      self.debugLogging = debugLogging
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      launchAtLogin = c.decode(.launchAtLogin, default: false)
      checkForUpdatesAutomatically = c.decode(.checkForUpdatesAutomatically, default: true)
      checkInterval = c.decode(.checkInterval, default: .daily)
      updateChannel = c.decode(.updateChannel, default: .stable)
      debugLogging = c.decode(.debugLogging, default: false)
    }

    // MARK: Public

    /// Register Tatami as a login item so it starts at login.
    public var launchAtLogin: Bool
    public var checkForUpdatesAutomatically: Bool
    /// How often Sparkle checks for updates in the background.
    public var checkInterval: UpdateCheckInterval
    /// Explicit user preference for manual and scheduled checks, independent of the installed build.
    public var updateChannel: UpdateChannel
    /// When on, the diagnostic log file is opened and every
    /// instrumented hot-path appends a line. File at
    /// `~/.config/tatami/tatami.log`. Off by default — it churns disk
    /// and adds work on every window event.
    public var debugLogging: Bool

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case launchAtLogin
      case checkForUpdatesAutomatically
      case checkInterval
      case updateChannel
      case debugLogging
    }

  }
}

// MARK: AppSettings.MenuBar

extension AppSettings {
  public struct MenuBar: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      showWorkspaceIcon: Bool = true,
      showWorkspaceName: Bool = true,
      showProfileIcon: Bool = true,
      showProfileName: Bool = false,
    ) {
      self.showWorkspaceIcon = showWorkspaceIcon
      self.showWorkspaceName = showWorkspaceName
      self.showProfileIcon = showProfileIcon
      self.showProfileName = showProfileName
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      showWorkspaceIcon = c.decode(.showWorkspaceIcon, default: true)
      showWorkspaceName = c.decode(.showWorkspaceName, default: true)
      showProfileIcon = c.decode(.showProfileIcon, default: true)
      showProfileName = c.decode(.showProfileName, default: false)
    }

    // MARK: Public

    /// Show the active workspace's icon in the menu bar.
    public var showWorkspaceIcon: Bool
    /// Show the active workspace's name in the menu bar.
    public var showWorkspaceName: Bool
    /// Show the active profile's icon (only when more than one profile exists).
    public var showProfileIcon: Bool
    /// Show the active profile's name (only when more than one profile exists).
    public var showProfileName: Bool

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case showWorkspaceIcon
      case showWorkspaceName
      case showProfileIcon
      case showProfileName
    }

  }
}

// MARK: AppSettings.Marker

extension AppSettings {
  public struct Marker: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      floatingEnabled: Bool = true,
      floatingColorHex: String = MarkerPalette.floating,
      fullscreenEnabled: Bool = true,
      fullscreenColorHex: String = MarkerPalette.fullscreen,
      borrowEnabled: Bool = true,
      borrowColorHex: String = MarkerPalette.borrowed,
      sharedEnabled: Bool = true,
      sharedColorHex: String = MarkerPalette.shared,
      stackEnabled: Bool = true,
      stackColorHex: String = MarkerPalette.stacked,
      size: Double = 14,
      corner: MarkerCorner = .bottomTrailing,
      hideOnHover: Bool = true,
    ) {
      self.floatingEnabled = floatingEnabled
      self.floatingColorHex = floatingColorHex
      self.fullscreenEnabled = fullscreenEnabled
      self.fullscreenColorHex = fullscreenColorHex
      self.borrowEnabled = borrowEnabled
      self.borrowColorHex = borrowColorHex
      self.sharedEnabled = sharedEnabled
      self.sharedColorHex = sharedColorHex
      self.stackEnabled = stackEnabled
      self.stackColorHex = stackColorHex
      self.size = size
      self.corner = corner
      self.hideOnHover = hideOnHover
      paletteVersion = 1
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      floatingEnabled = c.decode(.floatingEnabled, default: true)
      floatingColorHex = c.decode(.floatingColorHex, default: MarkerPalette.floating)
      fullscreenEnabled = c.decode(.fullscreenEnabled, default: true)
      fullscreenColorHex = c.decode(.fullscreenColorHex, default: MarkerPalette.fullscreen)
      borrowEnabled = c.decode(.borrowEnabled, default: true)
      borrowColorHex = c.decode(.borrowColorHex, default: MarkerPalette.borrowed)
      sharedEnabled = c.decode(.sharedEnabled, default: true)
      sharedColorHex = c.decode(.sharedColorHex, default: MarkerPalette.shared)
      stackEnabled = c.decode(.stackEnabled, default: true)
      stackColorHex = c.decode(.stackColorHex, default: MarkerPalette.stacked)
      size = c.decode(.size, default: 14)
      corner = c.decode(.corner, default: .bottomTrailing)
      hideOnHover = c.decode(.hideOnHover, default: true)
      let savedVersion = c.decode(.paletteVersion, default: 0)
      if savedVersion < 1 {
        // Older writers saved their defaults without recording whether a user
        // chose them. Migrate each matching field and keep every other color.
        if floatingColorHex.uppercased() == "#FF9500" {
          floatingColorHex = MarkerPalette.floating
        }
        if fullscreenColorHex.uppercased() == "#007AFF" {
          fullscreenColorHex = MarkerPalette.fullscreen
        }
        if borrowColorHex.uppercased() == "#AF52DE" {
          borrowColorHex = MarkerPalette.borrowed
        }
      }
      paletteVersion = max(1, savedVersion)
    }

    // MARK: Public

    /// Show a corner dot on floating windows.
    public var floatingEnabled: Bool
    /// Floating-window dot color (`#RRGGBB` or `#RRGGBBAA`).
    public var floatingColorHex: String
    /// Show a corner dot on the zoomed (workspace fullscreen) window.
    public var fullscreenEnabled: Bool
    /// Fullscreen-window dot color (`#RRGGBB` or `#RRGGBBAA`).
    public var fullscreenColorHex: String
    /// Badge the windows of a borrowed block with the borrowed workspace's
    /// icon, so what's on loan is identifiable at a glance.
    public var borrowEnabled: Bool
    /// Borrow-marker badge color (`#RRGGBB` or `#RRGGBBAA`).
    public var borrowColorHex: String
    /// Show a separate badge identifying Shared App windows.
    public var sharedEnabled: Bool
    public var sharedColorHex: String
    /// Badge windows that currently share a tile through a stack group.
    public var stackEnabled: Bool
    /// Color for the workspace-wide stack of all assigned apps.
    public var stackColorHex: String
    /// Dot diameter in points.
    public var size: Double
    /// Which window corner the dot is pinned to.
    public var corner: MarkerCorner
    /// Fade the dot out while the cursor hovers over it, so it stops
    /// blocking the window's title-bar controls.
    public var hideOnHover: Bool

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case floatingEnabled
      case floatingColorHex
      case fullscreenEnabled
      case fullscreenColorHex
      case borrowEnabled
      case borrowColorHex
      case sharedEnabled
      case sharedColorHex
      case stackEnabled
      case stackColorHex
      case size
      case corner
      case hideOnHover
      case paletteVersion
    }

    /// Preserve deliberate selections of a legacy color on subsequent saves.
    private let paletteVersion: Int

  }
}

// MARK: - MarkerCorner

/// Which corner of the host window a `Marker` dot is pinned to.
public enum MarkerCorner: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case topLeading
  case topTrailing
  case bottomLeading
  case bottomTrailing

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .topLeading: "Top-left"
    case .topTrailing: "Top-right"
    case .bottomLeading: "Bottom-left"
    case .bottomTrailing: "Bottom-right"
    }
  }
}

// MARK: - HUDPosition

/// Where compact action feedback is anchored within each display's visible
/// frame. The interactive app/window switcher intentionally remains centered.
public enum HUDPosition: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case topLeading
  case top
  case topTrailing
  case leading
  case center
  case trailing
  case bottomLeading
  case bottom
  case bottomTrailing

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .topLeading: "Top-left"
    case .top: "Top"
    case .topTrailing: "Top-right"
    case .leading: "Left"
    case .center: "Center"
    case .trailing: "Right"
    case .bottomLeading: "Bottom-left"
    case .bottom: "Bottom"
    case .bottomTrailing: "Bottom-right"
    }
  }
}

// MARK: - HUDSize

/// Overall scale used by compact action feedback. `standard` maps to the
/// historical HUD dimensions so existing configurations keep their appearance.
public enum HUDSize: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case small
  case standard = "default"
  case large

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .small: "Small"
    case .standard: "Default"
    case .large: "Large"
    }
  }
}

// MARK: - AppSettings.HUD

extension AppSettings {
  public struct HUD: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      enabled: Bool = true,
      workspaceSwitch: Bool = true,
      windowCycle: Bool = true,
      profileSwitch: Bool = true,
      floating: Bool = true,
      appMembership: Bool = true,
      tilingPaused: Bool = true,
      fullscreen: Bool = true,
      layout: Bool = true,
      borrow: Bool = true,
      position: HUDPosition = .top,
      size: HUDSize = .standard,
      durationMs: Int = 900,
    ) {
      self.enabled = enabled
      self.workspaceSwitch = workspaceSwitch
      self.windowCycle = windowCycle
      self.profileSwitch = profileSwitch
      self.floating = floating
      self.appMembership = appMembership
      self.tilingPaused = tilingPaused
      self.fullscreen = fullscreen
      self.layout = layout
      self.borrow = borrow
      self.position = position
      self.size = size
      self.durationMs = durationMs
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      enabled = c.decode(.enabled, default: true)
      workspaceSwitch = c.decode(.workspaceSwitch, default: true)
      windowCycle = c.decode(.windowCycle, default: true)
      profileSwitch = c.decode(.profileSwitch, default: true)
      floating = c.decode(.floating, default: true)
      appMembership = c.decode(.appMembership, default: true)
      tilingPaused = c.decode(.tilingPaused, default: true)
      fullscreen = c.decode(.fullscreen, default: true)
      layout = c.decode(.layout, default: true)
      borrow = c.decode(.borrow, default: true)
      position = c.decode(.position, default: .top)
      size = c.decode(.size, default: .standard)
      durationMs = c.decode(.durationMs, default: 900)
    }

    // MARK: Public

    /// Master switch for every on-screen overlay.
    public var enabled: Bool
    /// Workspace name overlay when switching workspaces.
    public var workspaceSwitch: Bool
    /// Compact interactive app/window switcher shown while cycling windows.
    public var windowCycle: Bool
    /// Profile name overlay when switching profiles.
    public var profileSwitch: Bool
    /// Float state changes — per-workspace and shared.
    public var floating: Bool
    /// App added to / removed from a workspace or Shared Apps.
    public var appMembership: Bool
    /// Tiling paused / resumed.
    public var tilingPaused: Bool
    /// Fullscreen zoom entered / exited.
    public var fullscreen: Bool
    /// Feedback for balancing or resetting the layout.
    public var layout: Bool
    /// Borrowing a workspace into / out of the current composition.
    public var borrow: Bool
    /// Screen position used by compact action feedback. The interactive
    /// app/window switcher keeps its native centered placement.
    public var position: HUDPosition
    /// Overall scale of compact action feedback. The app/window switcher keeps
    /// its own fixed dimensions.
    public var size: HUDSize
    /// How long the overlay remains fully visible between its entrance and
    /// exit animations, in milliseconds. HUDs that carry a follow-up hint line
    /// linger twice as long.
    public var durationMs: Int

    /// Effective visibility for one HUD category — the master switch
    /// gates everything.
    public func shows(_ category: KeyPath<Self, Bool>) -> Bool {
      enabled && self[keyPath: category]
    }

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case enabled
      case workspaceSwitch
      case windowCycle
      case profileSwitch
      case floating
      case appMembership
      case tilingPaused
      case fullscreen
      case layout
      case borrow
      case position
      case size
      case durationMs
    }

  }
}

// MARK: - AppSettings.Layout

extension AppSettings {
  public struct Layout: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      gapInner: Int = 8,
      gapOuter: Int = 8,
      autoBalance: AutoBalanceMode = .none,
      splitType: SplitTypePreference = .auto,
      windowPlacement: WindowPlacement = .second,
      adaptToAppMinimumSizes: Bool = false,
      appMinimumSizes: [AppMinimumSize] = [],
    ) {
      self.gapInner = gapInner
      self.gapOuter = gapOuter
      self.autoBalance = autoBalance
      self.splitType = splitType
      self.windowPlacement = windowPlacement
      self.adaptToAppMinimumSizes = adaptToAppMinimumSizes
      self.appMinimumSizes = Self.normalizedMinimumSizes(appMinimumSizes)
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      gapInner = c.decode(.gapInner, default: 8)
      gapOuter = c.decode(.gapOuter, default: 8)
      // Bool autoBalance values from older configs decode as `.both`
      // (the Bool-true meaning) or `.none` (Bool-false). Hand-edited
      // configs use the enum decoder, which reports malformed present values.
      if let flag = try? c.decode(Bool.self, forKey: .autoBalance) {
        autoBalance = flag ? .both : .none
      } else {
        autoBalance = c.decode(.autoBalance, default: AutoBalanceMode.none)
      }
      splitType = c.decode(.splitType, default: .auto)
      windowPlacement = c.decode(.windowPlacement, default: .second)
      adaptToAppMinimumSizes = c.decode(.adaptToAppMinimumSizes, default: false)
      appMinimumSizes = Self.normalizedMinimumSizes(c.decode(.appMinimumSizes, default: []))
    }

    // MARK: Public

    /// Pixels between sibling windows inside a BSP/stack workspace.
    public var gapInner: Int
    /// Pixels between the outermost windows and the display work area.
    public var gapOuter: Int
    /// Which axes to rebalance after every insert/remove. Exposed as
    /// an enum instead of a Bool so users can balance just rows, just
    /// columns, or both.
    public var autoBalance: AutoBalanceMode
    /// How a leaf's split axis is chosen when the user hasn't pinned
    /// one via `--insert`. `.auto` uses the aspect-ratio heuristic.
    public var splitType: SplitTypePreference
    /// Which child of the new split holds the newly-inserted window.
    /// `.second` (default) puts new windows on the right / bottom of
    /// the new split.
    public var windowPlacement: WindowPlacement
    /// When enabled, Tatami observes windows that refuse to shrink to their
    /// target tiled frame during the session and adapts splits around them.
    public var adaptToAppMinimumSizes: Bool
    /// Explicit per-app minimum tiled dimensions (points) configured by the user.
    public private(set) var appMinimumSizes: [AppMinimumSize]

    public func encode(to encoder: Encoder) throws {
      var c = encoder.container(keyedBy: CodingKeys.self)
      try c.encode(gapInner, forKey: .gapInner)
      try c.encode(gapOuter, forKey: .gapOuter)
      try c.encode(autoBalance, forKey: .autoBalance)
      try c.encode(splitType, forKey: .splitType)
      try c.encode(windowPlacement, forKey: .windowPlacement)
      try c.encode(adaptToAppMinimumSizes, forKey: .adaptToAppMinimumSizes)
      if !appMinimumSizes.isEmpty {
        try c.encode(appMinimumSizes, forKey: .appMinimumSizes)
      }
    }

    /// Adds a per-app minimum size entry after trimming whitespace.
    /// Returns `false` if the bundle identifier is empty or already present.
    @discardableResult
    public mutating func addAppMinimumSize(_ entry: AppMinimumSize) -> Bool {
      let normalized = AppMinimumSize(
        bundleIdentifier: entry.bundleIdentifier,
        minWidth: entry.minWidth,
        minHeight: entry.minHeight,
      )
      guard
        !normalized.bundleIdentifier.isEmpty,
        !appMinimumSizes.contains(where: { $0.bundleIdentifier == normalized.bundleIdentifier })
      else { return false }
      appMinimumSizes.append(normalized)
      return true
    }

    /// Updates the minimum dimensions for an existing bundle identifier.
    /// Non-positive values clear the corresponding axis.
    public mutating func updateAppMinimumSize(
      bundleIdentifier: String,
      minWidth: Int?,
      minHeight: Int?,
    ) {
      let normalizedId = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
      guard let index = appMinimumSizes.firstIndex(where: { $0.bundleIdentifier == normalizedId }) else {
        return
      }
      appMinimumSizes[index].minWidth = AppMinimumSize.normalizedDimension(minWidth)
      appMinimumSizes[index].minHeight = AppMinimumSize.normalizedDimension(minHeight)
    }

    public mutating func removeAppMinimumSize(bundleIdentifier: String) {
      let normalizedId = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
      appMinimumSizes.removeAll { $0.bundleIdentifier == normalizedId }
    }

    /// Effective configured minimum size in points for `bundleId` (`.zero` when unconstrained).
    public func minimumSize(for bundleId: String) -> CGSize {
      appMinimumSizes.first(where: { $0.bundleIdentifier == bundleId })?.cgSize ?? .zero
    }

    /// Precomputed lookup table for fast O(1) layout walks.
    public func minimumSizeByBundleId() -> [String: CGSize] {
      var map = [String: CGSize]()
      map.reserveCapacity(appMinimumSizes.count)
      for entry in appMinimumSizes {
        let size = entry.cgSize
        if size.width > 0 || size.height > 0 {
          map[entry.bundleIdentifier] = size
        }
      }
      return map
    }

    // MARK: Private

    /// `windowOriginMode` (a yabai `window_origin_display` port) used to
    /// live here but was never read: Tatami's workspace-owns-display model
    /// subsumes it — a new window is tiled onto its workspace's display
    /// (pinned or dynamic) regardless of where it spawned. Old configs
    /// that still carry the key are ignored harmlessly.
    private enum CodingKeys: String, CodingKey {
      case gapInner
      case gapOuter
      case autoBalance
      case splitType
      case windowPlacement
      case adaptToAppMinimumSizes
      case appMinimumSizes
    }

    private static func normalizedMinimumSizes(_ entries: [AppMinimumSize]) -> [AppMinimumSize] {
      var seen = Set<String>()
      return entries.compactMap { raw in
        let normalized = AppMinimumSize(
          bundleIdentifier: raw.bundleIdentifier,
          minWidth: raw.minWidth,
          minHeight: raw.minHeight,
        )
        guard
          !normalized.bundleIdentifier.isEmpty,
          seen.insert(normalized.bundleIdentifier).inserted
        else { return nil }
        return normalized
      }
    }

  }
}

// MARK: - AppMinimumSize

/// Per-app minimum tiled window dimensions in points.
/// Either axis may be `nil` to constrain only width or only height.
public struct AppMinimumSize: Identifiable, Hashable, Sendable, Codable {

  // MARK: Lifecycle

  public init(
    bundleIdentifier: String,
    minWidth: Int? = nil,
    minHeight: Int? = nil,
  ) {
    self.bundleIdentifier = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
    self.minWidth = Self.normalizedDimension(minWidth)
    self.minHeight = Self.normalizedDimension(minHeight)
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    bundleIdentifier = try c.decode(String.self, forKey: .bundleIdentifier)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    minWidth = Self.normalizedDimension(c.decodeIfValid(.minWidth))
    minHeight = Self.normalizedDimension(c.decodeIfValid(.minHeight))
  }

  // MARK: Public

  public var bundleIdentifier: String
  public var minWidth: Int?
  public var minHeight: Int?

  public var id: String {
    bundleIdentifier
  }

  public var cgSize: CGSize {
    CGSize(width: CGFloat(minWidth ?? 0), height: CGFloat(minHeight ?? 0))
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(bundleIdentifier, forKey: .bundleIdentifier)
    try c.encodeIfPresent(Self.normalizedDimension(minWidth), forKey: .minWidth)
    try c.encodeIfPresent(Self.normalizedDimension(minHeight), forKey: .minHeight)
  }

  // MARK: Internal

  static func normalizedDimension(_ value: Int?) -> Int? {
    guard let value, value > 0 else { return nil }
    return value
  }

  // MARK: Private

  private enum CodingKeys: String, CodingKey {
    case bundleIdentifier
    case minWidth
    case minHeight
  }

}

// MARK: - AutoBalanceMode

/// Auto-balance axis selector. Picks which split axes the tree
/// re-equalizes after every insert/remove.
public enum AutoBalanceMode: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case none
  case horizontal
  case vertical
  case both

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .none: "Off"
    case .horizontal: "Rows only"
    case .vertical: "Columns only"
    case .both: "Both axes"
    }
  }
}

// MARK: - SplitTypePreference

/// Default split axis used when no per-leaf override is set.
public enum SplitTypePreference: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case auto
  case horizontal
  case vertical

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .auto: "Auto (by aspect)"
    case .horizontal: "Always horizontal"
    case .vertical: "Always vertical"
    }
  }
}

// MARK: - WindowPlacement

/// Which side of the new split holds the newly-inserted window.
public enum WindowPlacement: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case first
  case second

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .first: "Top / left"
    case .second: "Bottom / right"
    }
  }

  /// The `BSPNode` child slot this preference maps to.
  public var bspChild: BSPChild {
    self == .first ? .first : .second
  }
}

// MARK: - AppSettings.Focus

extension AppSettings {
  public struct Focus: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      mouseFollowsFocus: Bool = false,
      mouseHidesOnFocus: Bool = false,
      focusFollowsMouse: Bool = false,
      focusFollowsMouseDisableHotkey: FocusFollowsMouseModifier = .option,
      focusFollowsMouseIgnoreFullscreen: Bool = true,
      refocusOnClose: Bool = true,
    ) {
      self.mouseFollowsFocus = mouseFollowsFocus
      self.mouseHidesOnFocus = mouseHidesOnFocus
      self.focusFollowsMouse = focusFollowsMouse
      self.focusFollowsMouseDisableHotkey = focusFollowsMouseDisableHotkey
      self.focusFollowsMouseIgnoreFullscreen = focusFollowsMouseIgnoreFullscreen
      self.refocusOnClose = refocusOnClose
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      mouseFollowsFocus = c.decode(.mouseFollowsFocus, default: false)
      mouseHidesOnFocus = c.decode(.mouseHidesOnFocus, default: false)
      focusFollowsMouse = c.decode(.focusFollowsMouse, default: false)
      focusFollowsMouseDisableHotkey =
        c.decode(.focusFollowsMouseDisableHotkey, default: .option)
      focusFollowsMouseIgnoreFullscreen =
        c.decode(.focusFollowsMouseIgnoreFullscreen, default: true)
      refocusOnClose = c.decode(.refocusOnClose, default: true)
    }

    // MARK: Public

    public var mouseFollowsFocus: Bool
    public var mouseHidesOnFocus: Bool
    public var focusFollowsMouse: Bool
    public var focusFollowsMouseDisableHotkey: FocusFollowsMouseModifier
    /// When `focusFollowsMouse` is on, don't shift focus to a window that
    /// fills the whole display while staying on that display. Crossing into
    /// another display still focuses its full-screen / maximized window.
    public var focusFollowsMouseIgnoreFullscreen: Bool
    /// When the focused window in a workspace closes (and focus would
    /// otherwise be stranded on a now-windowless app), move focus to a
    /// remaining window in that workspace.
    public var refocusOnClose: Bool

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case mouseFollowsFocus
      case mouseHidesOnFocus
      case focusFollowsMouse
      case focusFollowsMouseDisableHotkey
      case focusFollowsMouseIgnoreFullscreen
      case refocusOnClose
    }

  }
}

// MARK: - AppSettings.Switching

extension AppSettings {
  public struct Switching: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      loop: Bool = true,
      skipEmpty: Bool = false,
      followAppFocus: Bool = true,
      cycleAcrossDisplays: Bool = false,
      recentAcrossDisplays: Bool = true,
      switchToRecentWhenEmpty: Bool = false,
      cycleSameAppWindows: Bool = false,
      includeSharedAppsInWindowSwitcher: Bool = true,
      toggleBorrowOnRepeat: Bool = true,
      bringScratchpadToPointerDisplay: Bool = true,
      borrowDefaultEdge: BorrowEdge? = nil,
      borrowFraction: Double = 0.4,
    ) {
      self.loop = loop
      self.skipEmpty = skipEmpty
      self.followAppFocus = followAppFocus
      self.cycleAcrossDisplays = cycleAcrossDisplays
      self.recentAcrossDisplays = recentAcrossDisplays
      self.switchToRecentWhenEmpty = switchToRecentWhenEmpty
      self.cycleSameAppWindows = cycleSameAppWindows
      self.includeSharedAppsInWindowSwitcher = includeSharedAppsInWindowSwitcher
      self.toggleBorrowOnRepeat = toggleBorrowOnRepeat
      self.bringScratchpadToPointerDisplay = bringScratchpadToPointerDisplay
      self.borrowDefaultEdge = borrowDefaultEdge
      self.borrowFraction = borrowFraction
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      loop = c.decode(.loop, default: true)
      skipEmpty = c.decode(.skipEmpty, default: false)
      followAppFocus = c.decode(.followAppFocus, default: true)
      cycleAcrossDisplays = c.decode(.cycleAcrossDisplays, default: false)
      recentAcrossDisplays = c.decode(.recentAcrossDisplays, default: true)
      switchToRecentWhenEmpty = c.decode(.switchToRecentWhenEmpty, default: false)
      cycleSameAppWindows = c.decode(.cycleSameAppWindows, default: false)
      includeSharedAppsInWindowSwitcher = c.decode(
        .includeSharedAppsInWindowSwitcher,
        default: true,
      )
      toggleBorrowOnRepeat = c.decode(.toggleBorrowOnRepeat, default: true)
      bringScratchpadToPointerDisplay = c.decode(.bringScratchpadToPointerDisplay, default: true)
      borrowDefaultEdge = c.decodeIfValid(.borrowDefaultEdge)
      borrowFraction = c.decode(.borrowFraction, default: 0.4)
    }

    // MARK: Public

    /// Wrap around from last→first (and first→last) when cycling.
    public var loop: Bool
    /// Skip workspaces with no running app when cycling next/previous.
    public var skipEmpty: Bool
    /// When an app is activated (cmd-tab etc.), switch to the workspace
    /// that owns it.
    public var followAppFocus: Bool
    /// Next/previous-workspace cycling spans every display's workspaces.
    /// When `false` (default), cycling stays within the workspaces on the
    /// display under the cursor.
    public var cycleAcrossDisplays: Bool
    /// Recent-workspace actions use global MRU across displays. On by
    /// default: "the workspace I was just in" reads as one idea across the
    /// whole desk, not one per monitor. Existing configs that wrote the key
    /// keep whatever they had.
    public var recentAcrossDisplays: Bool
    /// When the active workspace's last window closes (nothing tiled and
    /// no workspace-specific floating window left), switch to the recent
    /// workspace. Shared apps don't count — they join every workspace, so
    /// they can't anchor you to an empty one.
    public var switchToRecentWhenEmpty: Bool
    /// Window-cycle granularity. When `false` (default), next/previous-window
    /// cycling steps app-by-app — one representative window per app, so a
    /// press lands on the next app. When `true`, it visits every window
    /// individually, including multiple windows of the same app.
    public var cycleSameAppWindows: Bool
    /// Keep Shared Apps in the app/window switcher. During a Borrow composition
    /// their non-tiled windows join the host and borrowed tiled blocks.
    public var includeSharedAppsInWindowSwitcher: Bool
    /// Summoning the same workspace already borrowed on the interaction
    /// display dismisses that borrow instead of re-docking it.
    public var toggleBorrowOnRepeat: Bool
    /// Summoning a scratchpad on another display transfers its existing block.
    public var bringScratchpadToPointerDisplay: Bool
    /// Default edge a borrow docks to. `nil` → no default: a direction key is
    /// picked after the borrow combo. A per-workspace `borrowEdge` overrides.
    public var borrowDefaultEdge: BorrowEdge?
    /// The borrowed block's default share of the screen (0.1…0.9). A
    /// per-workspace `borrowFraction` overrides.
    public var borrowFraction: Double

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case loop
      case skipEmpty
      case followAppFocus
      case cycleAcrossDisplays
      case recentAcrossDisplays
      case switchToRecentWhenEmpty
      case cycleSameAppWindows
      case includeSharedAppsInWindowSwitcher
      case toggleBorrowOnRepeat
      case bringScratchpadToPointerDisplay
      case borrowDefaultEdge
      case borrowFraction
    }

  }
}

// MARK: - AppSettings.Gestures

extension AppSettings {
  public struct Gestures: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      enabled: Bool = false,
      threeFinger: GestureBindings = .workspaceSwitch,
      fourFinger: GestureBindings = GestureBindings(),
      threshold: Double = 0.3,
    ) {
      self.enabled = enabled
      self.threeFinger = threeFinger
      self.fourFinger = fourFinger
      self.threshold = Self.roundedThreshold(threshold)
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      enabled = c.decode(.enabled, default: false)
      if c.contains(.threeFinger) || c.contains(.fourFinger) {
        threeFinger = c.decode(.threeFinger, default: GestureBindings())
        fourFinger = c.decode(.fourFinger, default: GestureBindings())
      } else {
        // Legacy configs selected one finger count and hard-wired horizontal
        // swipes to workspace switching. Preserve that exact binding on the
        // selected finger count; leave the other count unbound.
        let legacyFingerCount = c.decode(.fingerCount, default: 3)
        threeFinger = legacyFingerCount == 4 ? GestureBindings() : .workspaceSwitch
        fourFinger = legacyFingerCount == 4 ? .workspaceSwitch : GestureBindings()
      }
      if let value = try? c.decode(Double.self, forKey: .threshold) {
        threshold = Self.roundedThreshold(value)
      } else if let sensitivity = try? c.decode(Double.self, forKey: .sensitivity) {
        // A short-lived dev build stored `sensitivity` (0–1, or an integer
        // percent) instead — map it back so those configs keep working.
        let normalized = sensitivity > 1 ? sensitivity / 100 : sensitivity
        threshold = Self.threshold(fromSensitivity: normalized)
      } else {
        threshold = 0.3
      }
    }

    // MARK: Public

    public static let recommended = Self(
      threeFinger: .init(left: .cyclePreviousWindow, right: .cycleNextWindow),
      fourFinger: .workspaceSwitch,
    )

    /// Enable the gesture event tap and dispatch configured bindings.
    public var enabled: Bool
    public var threeFinger: GestureBindings
    public var fourFinger: GestureBindings
    /// Accumulated normalized swipe distance required to trigger a switch
    /// (lower = more sensitive). Kept to two decimal places so the TOML
    /// stays clean — `0.3`, not float noise.
    public var threshold: Double

    /// User-facing sensitivity (0…1): the inverse of the swipe-distance
    /// threshold — higher sensitivity needs a shorter swipe. The single
    /// home for the threshold ↔ sensitivity mapping; the Settings slider
    /// and the legacy `sensitivity` config key both go through it.
    public var sensitivity: Double {
      get { ((0.9 - threshold) / 0.8).clamped(to: 0 ... 1) }
      set { threshold = Self.threshold(fromSensitivity: newValue) }
    }

    /// Two-decimal normalization shared by the initializer, decoder, and
    /// the Settings slider.
    public static func roundedThreshold(_ value: Double) -> Double {
      (value.clamped(to: 0.1 ... 0.9) * 100).rounded() / 100
    }

    public static func threshold(fromSensitivity sensitivity: Double) -> Double {
      roundedThreshold(0.9 - 0.8 * sensitivity.clamped(to: 0 ... 1))
    }

    public func action(
      for gesture: TrackpadGesture
    ) -> GestureAction {
      let bindings: GestureBindings
      switch gesture.fingerCount {
      case 3: bindings = threeFinger
      case 4: bindings = fourFinger
      default: return .none
      }
      return bindings[gesture.direction]
    }

    public func binding(for action: GestureAction) -> TrackpadGesture? {
      for count in [3, 4] {
        for direction in GestureDirection.allCases {
          let gesture = TrackpadGesture(fingerCount: count, direction: direction)
          if self.action(for: gesture) == action {
            return gesture
          }
        }
      }
      return nil
    }

    public func encode(to encoder: Encoder) throws {
      var c = encoder.container(keyedBy: CodingKeys.self)
      try c.encode(enabled, forKey: .enabled)
      try c.encode(threeFinger, forKey: .threeFinger)
      try c.encode(fourFinger, forKey: .fourFinger)
      try c.encode(Self.roundedThreshold(threshold), forKey: .threshold)
    }

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case enabled
      case threeFinger
      case fourFinger
      // Decode-only legacy key.
      case fingerCount
      case threshold
      case sensitivity
    }

  }

  public struct GestureBindings: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      left: GestureAction = .none,
      right: GestureAction = .none,
      up: GestureAction = .none,
      down: GestureAction = .none,
    ) {
      self.left = left
      self.right = right
      self.up = up
      self.down = down
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      left = c.decode(.left, default: .none)
      right = c.decode(.right, default: .none)
      up = c.decode(.up, default: .none)
      down = c.decode(.down, default: .none)
    }

    // MARK: Public

    public static let workspaceSwitch = Self(
      left: .nextWorkspace,
      right: .previousWorkspace,
    )

    public var left: GestureAction
    public var right: GestureAction
    public var up: GestureAction
    public var down: GestureAction

    public subscript(direction: GestureDirection) -> GestureAction {
      get {
        switch direction {
        case .left: left
        case .right: right
        case .up: up
        case .down: down
        }
      }
      set {
        switch direction {
        case .left: left = newValue
        case .right: right = newValue
        case .up: up = newValue
        case .down: down = newValue
        }
      }
    }

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case left
      case right
      case up
      case down
    }

  }
}

extension Comparable {
  func clamped(to range: ClosedRange<Self>) -> Self {
    Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
  }
}

// MARK: - AppSettings.Shortcuts

extension AppSettings {
  public struct Shortcuts: Hashable, Sendable, Codable {

    // MARK: Lifecycle

    public init(
      focusLeft: HotKey? = nil,
      focusRight: HotKey? = nil,
      focusUp: HotKey? = nil,
      focusDown: HotKey? = nil,
      switchToNextWorkspace: HotKey? = nil,
      switchToPreviousWorkspace: HotKey? = nil,
      switchToRecentWorkspace: HotKey? = nil,
      moveToNextWorkspace: HotKey? = nil,
      moveToPreviousWorkspace: HotKey? = nil,
      focusNextDisplay: HotKey? = nil,
      focusPreviousDisplay: HotKey? = nil,
      cycleNextWindow: HotKey? = nil,
      cyclePreviousWindow: HotKey? = nil,
      resizeGrow: HotKey? = nil,
      resizeShrink: HotKey? = nil,
      swapLeft: HotKey? = nil,
      swapRight: HotKey? = nil,
      swapUp: HotKey? = nil,
      swapDown: HotKey? = nil,
      toggleOrientation: HotKey? = nil,
      toggleFullscreen: HotKey? = nil,
      balance: HotKey? = nil,
      resetLayout: HotKey? = nil,
      toggleFloating: HotKey? = nil,
      toggleSharedFloating: HotKey? = nil,
      toggleSpaceActivated: HotKey? = nil,
      toggleFocusedAppInActiveWorkspace: HotKey? = nil,
      toggleAppInSharedApps: HotKey? = nil,
      keyEquivalentModifiers: [String] = ["ctrl", "alt"],
      assignModifiers: [String] = ["ctrl", "alt", "shift"],
      recentWorkspaceKey: String? = nil,
      nextWorkspaceKey: String? = nil,
      previousWorkspaceKey: String? = nil,
      assignRecentWorkspace: HotKey? = nil,
      assignNextWorkspace: HotKey? = nil,
      assignPreviousWorkspace: HotKey? = nil,
      borrowRecentWorkspace: HotKey? = nil,
      borrowNextWorkspace: HotKey? = nil,
      borrowPreviousWorkspace: HotKey? = nil,
      borrowModifiers: [String] = ["ctrl", "alt", "cmd"],
      dismissBorrow: HotKey? = nil,
    ) {
      self.focusLeft = focusLeft
      self.focusRight = focusRight
      self.focusUp = focusUp
      self.focusDown = focusDown
      self.switchToNextWorkspace = switchToNextWorkspace
      self.switchToPreviousWorkspace = switchToPreviousWorkspace
      self.switchToRecentWorkspace = switchToRecentWorkspace
      self.moveToNextWorkspace = moveToNextWorkspace
      self.moveToPreviousWorkspace = moveToPreviousWorkspace
      self.focusNextDisplay = focusNextDisplay
      self.focusPreviousDisplay = focusPreviousDisplay
      self.cycleNextWindow = cycleNextWindow
      self.cyclePreviousWindow = cyclePreviousWindow
      self.resizeGrow = resizeGrow
      self.resizeShrink = resizeShrink
      self.swapLeft = swapLeft
      self.swapRight = swapRight
      self.swapUp = swapUp
      self.swapDown = swapDown
      self.toggleOrientation = toggleOrientation
      self.toggleFullscreen = toggleFullscreen
      self.balance = balance
      self.resetLayout = resetLayout
      self.toggleFloating = toggleFloating
      self.toggleSharedFloating = toggleSharedFloating
      self.toggleSpaceActivated = toggleSpaceActivated
      self.toggleFocusedAppInActiveWorkspace = toggleFocusedAppInActiveWorkspace
      self.toggleAppInSharedApps = toggleAppInSharedApps
      self.keyEquivalentModifiers = keyEquivalentModifiers
      self.assignModifiers = assignModifiers
      self.recentWorkspaceKey = recentWorkspaceKey
      self.nextWorkspaceKey = nextWorkspaceKey
      self.previousWorkspaceKey = previousWorkspaceKey
      self.assignRecentWorkspace = assignRecentWorkspace
      self.assignNextWorkspace = assignNextWorkspace
      self.assignPreviousWorkspace = assignPreviousWorkspace
      self.borrowRecentWorkspace = borrowRecentWorkspace
      self.borrowNextWorkspace = borrowNextWorkspace
      self.borrowPreviousWorkspace = borrowPreviousWorkspace
      self.borrowModifiers = borrowModifiers
      self.dismissBorrow = dismissBorrow
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      focusLeft = c.decodeIfValid(.focusLeft)
      focusRight = c.decodeIfValid(.focusRight)
      focusUp = c.decodeIfValid(.focusUp)
      focusDown = c.decodeIfValid(.focusDown)
      switchToNextWorkspace = c.decodeIfValid(.switchToNextWorkspace)
      switchToPreviousWorkspace = c.decodeIfValid(.switchToPreviousWorkspace)
      switchToRecentWorkspace = c.decodeIfValid(.switchToRecentWorkspace)
      moveToNextWorkspace = c.decodeIfValid(.moveToNextWorkspace)
      moveToPreviousWorkspace = c.decodeIfValid(.moveToPreviousWorkspace)
      focusNextDisplay = c.decodeIfValid(.focusNextDisplay)
      focusPreviousDisplay = c.decodeIfValid(.focusPreviousDisplay)
      cycleNextWindow = c.decodeIfValid(.cycleNextWindow)
      cyclePreviousWindow = c.decodeIfValid(.cyclePreviousWindow)
      resizeGrow = c.decodeIfValid(.resizeGrow)
      resizeShrink = c.decodeIfValid(.resizeShrink)
      swapLeft = c.decodeIfValid(.swapLeft)
      swapRight = c.decodeIfValid(.swapRight)
      swapUp = c.decodeIfValid(.swapUp)
      swapDown = c.decodeIfValid(.swapDown)
      toggleOrientation = c.decodeIfValid(.toggleOrientation)
      toggleFullscreen = c.decodeIfValid(.toggleFullscreen)
      balance = c.decodeIfValid(.balance)
      resetLayout = c.decodeIfValid(.resetLayout)
      toggleFloating = c.decodeIfValid(.toggleFloating)
      toggleSharedFloating = c.decodeIfValid(.toggleSharedFloating)
      toggleSpaceActivated = c.decodeIfValid(.toggleSpaceActivated)
      toggleFocusedAppInActiveWorkspace = c.decodeIfValid(.toggleFocusedAppInActiveWorkspace)
      toggleAppInSharedApps = c.decodeIfValid(.toggleAppInSharedApps)
      keyEquivalentModifiers = c.decode(.keyEquivalentModifiers, default: ["ctrl", "alt"])
      assignModifiers = c.decode(.assignModifiers, default: ["ctrl", "alt", "shift"])
      recentWorkspaceKey = c.decodeIfValid(.recentWorkspaceKey)
      nextWorkspaceKey = c.decodeIfValid(.nextWorkspaceKey)
      previousWorkspaceKey = c.decodeIfValid(.previousWorkspaceKey)
      assignRecentWorkspace = c.decodeIfValid(.assignRecentWorkspace)
      assignNextWorkspace = c.decodeIfValid(.assignNextWorkspace)
      assignPreviousWorkspace = c.decodeIfValid(.assignPreviousWorkspace)
      borrowRecentWorkspace = c.decodeIfValid(.borrowRecentWorkspace)
      borrowNextWorkspace = c.decodeIfValid(.borrowNextWorkspace)
      borrowPreviousWorkspace = c.decodeIfValid(.borrowPreviousWorkspace)
      borrowModifiers = c.decode(.borrowModifiers, default: ["ctrl", "alt", "cmd"])
      dismissBorrow = c.decodeIfValid(.dismissBorrow)
    }

    // MARK: Public

    // Directional focus
    public var focusLeft: HotKey?
    public var focusRight: HotKey?
    public var focusUp: HotKey?
    public var focusDown: HotKey?

    // Workspace navigation
    public var switchToNextWorkspace: HotKey?
    public var switchToPreviousWorkspace: HotKey?
    public var switchToRecentWorkspace: HotKey?

    // Move the focused app to an adjacent workspace (relocate + switch)
    public var moveToNextWorkspace: HotKey?
    public var moveToPreviousWorkspace: HotKey?

    // Focus the workspace active on the next / previous display
    public var focusNextDisplay: HotKey?
    public var focusPreviousDisplay: HotKey?

    // Window cycling
    public var cycleNextWindow: HotKey?
    public var cyclePreviousWindow: HotKey?

    // BSP operations
    public var resizeGrow: HotKey?
    public var resizeShrink: HotKey?
    public var swapLeft: HotKey?
    public var swapRight: HotKey?
    public var swapUp: HotKey?
    public var swapDown: HotKey?
    public var toggleOrientation: HotKey?
    public var toggleFullscreen: HotKey?
    public var balance: HotKey?
    public var resetLayout: HotKey?

    /// Misc toggles
    public var toggleFloating: HotKey?
    /// Same structure as `toggleFloating`, but on Shared Apps: not shared
    /// yet → added as shared floating; already shared → flip `floating`
    /// only (membership stays).
    public var toggleSharedFloating: HotKey?
    public var toggleSpaceActivated: HotKey?
    /// Toggle the focused window's app's membership in the active
    /// workspace's registered set.
    public var toggleFocusedAppInActiveWorkspace: HotKey?
    /// Toggle the focused window's app in Shared Apps (added tiled).
    public var toggleAppInSharedApps: HotKey?
    /// Modifier combo (skhd tokens, e.g. `["ctrl", "alt"]`) that, together
    /// with a workspace's `keyEquivalent`, activates it — the default
    /// workspace-switch shortcut. Empty disables the auto-binding.
    public var keyEquivalentModifiers: [String]
    /// Modifier combo that, with a workspace's `keyEquivalent`, assigns the
    /// focused app to that workspace (the default Assign shortcut). Empty
    /// disables it. Distinct from the switch modifier so one workspace key
    /// drives both: switch (⌃⌥key) and assign (⌃⌥⇧key).
    public var assignModifiers: [String]
    /// Single-char key equivalents for workspace navigation: switch-modifier +
    /// this key runs the action, unless the matching explicit shortcut below
    /// overrides it.
    public var recentWorkspaceKey: String?
    public var nextWorkspaceKey: String?
    public var previousWorkspaceKey: String?
    /// Explicit overrides of the assign / borrow combos for the nav targets
    /// (the switch override is `switchTo…Workspace` above).
    public var assignRecentWorkspace: HotKey?
    public var assignNextWorkspace: HotKey?
    public var assignPreviousWorkspace: HotKey?
    public var borrowRecentWorkspace: HotKey?
    public var borrowNextWorkspace: HotKey?
    public var borrowPreviousWorkspace: HotKey?
    /// Modifier combo that, with a workspace's `keyEquivalent`, starts a borrow
    /// of that workspace — then a direction key (h/j/k/l or arrows) places it.
    /// Empty disables it.
    public var borrowModifiers: [String]
    /// Dismiss the active borrow on the pointer display.
    public var dismissBorrow: HotKey?

    // MARK: Private

    private enum CodingKeys: String, CodingKey {
      case focusLeft
      case focusRight
      case focusUp
      case focusDown
      case switchToNextWorkspace
      case switchToPreviousWorkspace
      case switchToRecentWorkspace
      case moveToNextWorkspace
      case moveToPreviousWorkspace
      case focusNextDisplay
      case focusPreviousDisplay
      case cycleNextWindow
      case cyclePreviousWindow
      case resizeGrow
      case resizeShrink
      case swapLeft
      case swapRight
      case swapUp
      case swapDown
      case toggleOrientation
      case toggleFullscreen
      case balance
      case resetLayout
      case toggleFloating
      case toggleSharedFloating
      case toggleSpaceActivated
      case toggleFocusedAppInActiveWorkspace
      case toggleAppInSharedApps
      case keyEquivalentModifiers
      case assignModifiers
      case borrowModifiers
      case recentWorkspaceKey
      case nextWorkspaceKey
      case previousWorkspaceKey
      case assignRecentWorkspace
      case assignNextWorkspace
      case assignPreviousWorkspace
      case borrowRecentWorkspace
      case borrowNextWorkspace
      case borrowPreviousWorkspace
      case dismissBorrow
    }

  }
}

extension AppSettings.Shortcuts {
  /// The starter shortcut set seeded into a *fresh* config (no `config.toml`
  /// on disk yet), so a new install is usable out of the box instead of every
  /// action needing to be recorded by hand. Applied only as the fresh-install
  /// seed (see `TatamiConfigKey`), never as a decode fallback: an existing
  /// config that omits — or deliberately clears — a shortcut keeps it unbound.
  ///
  /// Scheme: `⌃⌥` drives the many window/tile ops (focus, swap, resize,
  /// orientation, fullscreen, balance, reset). Workspace switching uses `⌃⌥⇧` and
  /// *assign* to `⌥⇧⌘`, so a workspace's one-key equivalent never collides
  /// with a `⌃⌥` focus key. Window cycling rides the otherwise-free `⌥Tab`.
  public static let recommended = AppSettings.Shortcuts(
    focusLeft: HotKey(parsing: "ctrl + alt - h"),
    focusRight: HotKey(parsing: "ctrl + alt - l"),
    focusUp: HotKey(parsing: "ctrl + alt - k"),
    focusDown: HotKey(parsing: "ctrl + alt - j"),
    moveToNextWorkspace: HotKey(parsing: "ctrl + alt + shift - ]"),
    moveToPreviousWorkspace: HotKey(parsing: "ctrl + alt + shift - ["),
    focusNextDisplay: HotKey(parsing: "ctrl + alt + shift - right"),
    focusPreviousDisplay: HotKey(parsing: "ctrl + alt + shift - left"),
    cycleNextWindow: HotKey(parsing: "alt - tab"),
    cyclePreviousWindow: HotKey(parsing: "alt + shift - tab"),
    resizeGrow: HotKey(parsing: "ctrl + alt - ="),
    resizeShrink: HotKey(parsing: "ctrl + alt - -"),
    swapLeft: HotKey(parsing: "ctrl + alt - left"),
    swapRight: HotKey(parsing: "ctrl + alt - right"),
    swapUp: HotKey(parsing: "ctrl + alt - up"),
    swapDown: HotKey(parsing: "ctrl + alt - down"),
    toggleOrientation: HotKey(parsing: "ctrl + alt - s"),
    toggleFullscreen: HotKey(parsing: "ctrl + alt - return"),
    balance: HotKey(parsing: "ctrl + alt - e"),
    resetLayout: HotKey(parsing: "ctrl + alt - r"),
    toggleFloating: HotKey(parsing: "alt + cmd - return"),
    toggleSharedFloating: HotKey(parsing: "alt + shift + cmd - return"),
    toggleSpaceActivated: HotKey(parsing: "ctrl + alt + shift + cmd - z"),
    toggleFocusedAppInActiveWorkspace: HotKey(parsing: "ctrl + alt - /"),
    toggleAppInSharedApps: HotKey(parsing: "ctrl + alt + shift - /"),
    keyEquivalentModifiers: ["ctrl", "alt", "shift"],
    assignModifiers: ["alt", "shift", "cmd"],
    recentWorkspaceKey: "\\",
    nextWorkspaceKey: ".",
    previousWorkspaceKey: ",",
    borrowModifiers: ["ctrl", "alt", "cmd"],
    dismissBorrow: HotKey(parsing: "ctrl + alt + cmd - /"),
  )
}

// MARK: - UpdateChannel

public enum UpdateChannel: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case stable
  case nightly

  public static let guidance: LocalizedStringResource =
    "Nightly includes experimental builds. Switching back to Stable keeps your current build until a newer stable release is available."

  public var id: String {
    rawValue
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .stable: "Stable"
    case .nightly: "Nightly"
    }
  }
}

// MARK: - UpdateCheckInterval

/// How often Sparkle checks for updates in the background.
public enum UpdateCheckInterval: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
  case hourly
  case daily
  case weekly

  // MARK: Public

  public var id: String {
    rawValue
  }

  public var seconds: TimeInterval {
    switch self {
    case .hourly: 3600
    case .daily: 86400
    case .weekly: 604_800
    }
  }

  public var displayName: LocalizedStringResource {
    switch self {
    case .hourly: "Every hour"
    case .daily: "Every day"
    case .weekly: "Every week"
    }
  }
}

// MARK: - FocusFollowsMouseModifier

/// Modifier key that temporarily suspends `focusFollowsMouse`.
public enum FocusFollowsMouseModifier: String, Codable, Hashable, Sendable, CaseIterable {
  case none
  case option = "Alt"
  case command = "Cmd"
  case control = "Ctrl"
  case shift = "Shift"

  public var displayName: LocalizedStringResource {
    switch self {
    case .none: "None"
    case .option: "Option (⌥)"
    case .command: "Command (⌘)"
    case .control: "Control (⌃)"
    case .shift: "Shift (⇧)"
    }
  }
}
