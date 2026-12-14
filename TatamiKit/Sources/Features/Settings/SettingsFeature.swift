// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation

/// Each edit updates just its field in the latest shared configuration. The
/// feature also owns navigation, shortcut validation and OS interactions.
@Reducer
public struct SettingsFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  public enum Pane: String, CaseIterable, Identifiable, Sendable {
    case general
    case tiling
    case workspaces
    case workspaceKeys
    case focusMouse
    case gestures
    case appearance
    case hooks

    public var id: String {
      rawValue
    }
  }

  public struct SearchSelection: Equatable, Sendable {
    public let id: String
    public let request: UInt64
  }

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init() { }

    // MARK: Public

    @Shared(.tatamiConfig) public var config
    public var pane: Pane? = .general
    public var searchText = ""
    public var searchSelection: SearchSelection?
    public var isCLIReferencePresented = false
    public var confirmationGroup: ConfirmationKind.Group?
    public var cli = CLIStatus()
    public var hooks = HookSettingsFeature.State()
    public var overlayAwareApps = OverlayAwareAppsFeature.State()
    public var appMinimumSizes = AppMinimumSizesFeature.State()
    /// Default `true` to avoid a "not granted" flash before the first read.
    public var hasAXPermission = true
    /// Same flash-avoidance default as `hasAXPermission`.
    public var hasScreenRecordingPermission = true
    public var suppressConfirmation = false
    @Presents public var alert: AlertState<Action.Alert>?

    /// SwiftUI observes these only in the sidebar. Keep text input independent
    /// of form rendering and use the latest config for shortcut aliases.
    public var isSearching: Bool {
      !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var searchResults: [SettingsSearchItem] {
      guard isSearching else { return [] }
      return SettingsSearch.results(for: searchText, in: SettingsSearchCatalog.items(config: config))
    }

    /// A projected writable field lets BindingReducer apply a single change
    /// atomically instead of replacing a potentially stale AppSettings copy.
    public subscript<Value: Sendable & Equatable>(
      setting path: WritableKeyPath<AppSettings, Value> & Sendable
    ) -> Value {
      get { config.settings[keyPath: path] }
      set {
        guard config.settings[keyPath: path] != newValue else { return }
        $config.withLock { $0.settings[keyPath: path] = newValue }
      }
    }

    // MARK: Internal

    var searchRequest: UInt64 = 0

  }

  public enum Action: BindableAction {
    case binding(BindingAction<State>)
    case paneSelected(Pane?)
    case searchResultSelected(SettingsSearchItem)
    case sectionRequested(Pane)
    case guidedSetupTapped
    case revealDebugLogTapped
    case shortcutRecorded(ShortcutSetting, HotKey?)
    case navigationKeyRecorded(WorkspaceNavigationTarget, String?)
    case modifierChanged(WorkspaceNavigationOperation, token: String, enabled: Bool)
    case gestureSelected(TrackpadGesture, GestureAction)
    case confirmationChanged(ConfirmationKind, Bool)
    /// View appeared — read current status and observe permission changes.
    case task
    case refreshCLIStatus
    case cliStatusLoaded(CLIStatus)
    case installCLITapped
    case hooks(HookSettingsFeature.Action)
    case overlayAwareApps(OverlayAwareAppsFeature.Action)
    case appMinimumSizes(AppMinimumSizesFeature.Action)
    case uninstallCLITapped
    /// A trust-DB change (or app re-activation) — re-read permission status.
    case accessibilityChanged
    case screenRecordingChanged
    case grantAccessibilityTapped
    case openAccessibilitySettingsTapped
    case grantScreenRecordingTapped
    case openScreenRecordingSettingsTapped
    case relaunchTapped
    case checkForUpdatesTapped
    /// A shortcut recorder started (`true`) / stopped (`false`) capturing.
    case shortcutRecordingChanged(Bool)
    case confirmationSuppressionChanged(Bool)
    case alert(PresentationAction<Alert>)

    // MARK: Public

    public enum Alert: Equatable {
      case confirmUninstall
    }
  }

  public var body: some ReducerOf<Self> {
    CombineReducers {
      BindingReducer()
      Scope(state: \.hooks, action: \.hooks) {
        HookSettingsFeature()
      }
      Scope(state: \.overlayAwareApps, action: \.overlayAwareApps) {
        OverlayAwareAppsFeature()
      }
      Scope(state: \.appMinimumSizes, action: \.appMinimumSizes) {
        AppMinimumSizesFeature()
      }
      Reduce { state, action in
        switch action {
        case .binding:
          return .none

        case .paneSelected(let pane):
          guard state.pane != pane else { return .none }
          state.pane = pane
          state.searchSelection = nil
          return .none

        case .searchResultSelected(let item):
          guard let pane = Pane(rawValue: item.pane) else { return .none }
          state.pane = pane
          state.searchRequest &+= 1
          state.searchSelection = SearchSelection(id: item.id, request: state.searchRequest)
          return .none

        case .sectionRequested(let pane):
          state.searchText = ""
          state.searchSelection = nil
          state.pane = pane
          return .none

        case .guidedSetupTapped:
          return .none

        case .revealDebugLogTapped:
          return .run { [appCommands] _ in await appCommands.revealDebugLog() }

        case .shortcutRecorded(let field, let key):
          guard state.config.settings.shortcuts[field] != key else { return .none }
          if let key, !key.canRecordGlobally || state.config.shortcutConflict(for: key, excluding: field.action) != nil {
            return .none
          }
          state.$config.withLock { $0.settings.shortcuts[field] = key }
          return .none

        case .navigationKeyRecorded(let target, let key):
          guard state.config.settings.shortcuts[target] != key else { return .none }
          if let key, state.config.navigationKeyEquivalentConflict(for: key, target: target) != nil {
            return .none
          }
          state.$config.withLock { $0.settings.shortcuts[target] = key }
          return .none

        case .modifierChanged(let operation, let token, let enabled):
          state.$config.withLock { config in
            var modifiers = config.settings.shortcuts[modifiers: operation].filter { $0 != token }
            if enabled {
              modifiers.append(token)
            }
            config.settings.shortcuts[modifiers: operation] = modifiers
          }
          return .none

        case .gestureSelected(let gesture, let action):
          guard
            gesture.fingerCount == 3 || gesture.fingerCount == 4,
            action.isAvailable(in: state.config),
            state.config.settings.gestures.action(for: gesture) != action
          else { return .none }
          state.$config.withLock { config in
            if gesture.fingerCount == 3 {
              config.settings.gestures.threeFinger[gesture.direction] = action
            } else {
              config.settings.gestures.fourFinger[gesture.direction] = action
            }
          }
          return .none

        case .confirmationChanged(let kind, let enabled):
          state.$config.withLock { $0.settings.confirmations[kind] = enabled }
          return .none

        case .confirmationSuppressionChanged(let suppressed):
          state.suppressConfirmation = suppressed
          return .none

        case .task:
          state.hasAXPermission = accessibility.isTrusted()
          state.hasScreenRecordingPermission = screenRecording.isGranted()
          return .merge(
            .send(.refreshCLIStatus),
            .send(.overlayAwareApps(.onAppear)),
            .send(.appMinimumSizes(.onAppear)),
            .run { [accessibility] send in
              // Trust-DB change / app re-activation → re-read permission
              // status (the re-activation tick also covers coming back from
              // the Screen Recording pane of System Settings).
              for await _ in accessibility.changes() {
                await send(.accessibilityChanged)
              }
            }
            .cancellable(id: CancelID.accessibility, cancelInFlight: true),
            .run { [screenRecording] send in
              for await _ in screenRecording.changes() {
                await send(.screenRecordingChanged)
              }
            }
            .cancellable(id: CancelID.screenRecording, cancelInFlight: true),
          )

        case .refreshCLIStatus:
          return .run { [cliInstaller] send in
            let status = await cliInstaller.status()
            guard !Task.isCancelled else { return }
            await send(.cliStatusLoaded(status))
          }
          .cancellable(id: CancelID.cliStatus, cancelInFlight: true)

        case .cliStatusLoaded(let status):
          state.cli = status
          return .none

        case .installCLITapped:
          return .run { [cliInstaller] send in
            await cliInstaller.install()
            await send(.refreshCLIStatus)
          }

        case .uninstallCLITapped:
          state.alert = AlertState {
            TextState("Uninstall tatami CLI?")
          } actions: {
            ButtonState(role: .destructive, action: .confirmUninstall) {
              TextState("Uninstall")
            }
            ButtonState(role: .cancel) {
              TextState("Cancel")
            }
          } message: {
            TextState("Removes the tatami symlink from /usr/local/bin. You can reinstall it anytime from here.")
          }
          return .none

        case .alert(.presented(.confirmUninstall)):
          return .run { [cliInstaller] send in
            await cliInstaller.uninstall()
            await send(.refreshCLIStatus)
          }

        case .alert:
          return .none

        case .accessibilityChanged:
          state.hasAXPermission = accessibility.isTrusted()
          state.hasScreenRecordingPermission = screenRecording.isGranted()
          return .none

        case .screenRecordingChanged:
          state.hasScreenRecordingPermission = screenRecording.isGranted()
          return .none

        case .grantAccessibilityTapped:
          return .run { [accessibility] _ in
            await accessibility.requestAccess()
            await accessibility.openSettings()
          }

        case .openAccessibilitySettingsTapped:
          return .run { [accessibility] _ in await accessibility.openSettings() }

        case .grantScreenRecordingTapped:
          return .run { [screenRecording] _ in
            await screenRecording.requestAccess()
            await screenRecording.openSettings()
          }

        case .openScreenRecordingSettingsTapped:
          return .run { [screenRecording] _ in await screenRecording.openSettings() }

        case .relaunchTapped:
          return .run { [accessibility] _ in await accessibility.relaunch() }

        case .checkForUpdatesTapped:
          return .run { @MainActor [appCommands, updater, config = state.$config] _ in
            appCommands.activate()
            updater.checkForUpdates(UpdatePreferences(config.wrappedValue.settings.general))
          }

        case .shortcutRecordingChanged(let recording):
          return .run { [hotKeys] _ in await hotKeys.setRecording(recording) }

        case .hooks:
          return .none

        case .overlayAwareApps:
          return .none

        case .appMinimumSizes:
          return .none
        }
      }
    }
    .ifLet(\.$alert, action: \.alert)
    .persistentConfirmations(
      config: \.$config,
      alert: \.alert,
      action: \.alert,
      suppress: \.suppressConfirmation,
      kind: { action in
        switch action { case .confirmUninstall: .uninstallCLI }
      },
    )
  }

  // MARK: Internal

  @Dependency(\.appCommands) var appCommands
  @Dependency(\.cliInstaller) var cliInstaller
  @Dependency(\.accessibility) var accessibility
  @Dependency(\.screenRecording) var screenRecording
  @Dependency(\.updater) var updater
  @Dependency(\.hotKeys) var hotKeys

  // MARK: Private

  private enum CancelID {
    case accessibility
    case cliStatus
    case screenRecording
  }

}
