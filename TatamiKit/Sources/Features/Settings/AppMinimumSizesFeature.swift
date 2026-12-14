// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Sharing

/// Manages per-app minimum window size overrides and the session-wide automatic
/// minimum-size adaptation toggle. Mirrors `OverlayAwareAppsFeature` so Settings
/// reuses the same `AppPickerSheet` and installed-app metadata resolution flow.
@Reducer
public struct AppMinimumSizesFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  public enum Dimension: Hashable, Sendable {
    case width
    case height
  }

  public struct Row: Identifiable, Equatable, Sendable {

    // MARK: Lifecycle

    public init(
      app: MacApp,
      minWidth: Int?,
      minHeight: Int?,
    ) {
      self.app = app
      self.minWidth = minWidth
      self.minHeight = minHeight
    }

    // MARK: Public

    public var app: MacApp
    public var minWidth: Int?
    public var minHeight: Int?

    public var id: String {
      app.bundleIdentifier
    }

    public var bundleIdentifier: String {
      app.bundleIdentifier
    }

    public var hasDraft: Bool {
      !drafts.isEmpty
    }

    public func text(for dimension: Dimension) -> String {
      let value = dimension == .width ? minWidth : minHeight
      if let draft = drafts[dimension], draft.baseline == value {
        return draft.text
      }
      return value.map(String.init) ?? ""
    }

    // MARK: Internal

    var drafts = [Dimension: DimensionDraft]()

  }

  public enum MeasurementFeedback: Equatable, Sendable {
    case noVisibleWindow(bundleIdentifier: String)
  }

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init() { }

    // MARK: Public

    @Shared(.tatamiConfig) public var config
    public var isAppPickerPresented = false
    public var availableRunningApps = [MacApp]()
    @Presents public var alert: AlertState<Action.Alert>?
    public var suppressConfirmation = false
    public var knownApps = [String: MacApp]()
    public var measuringBundleId: String?
    public var measurementFeedback: MeasurementFeedback?

    public var rows: [Row] {
      config.settings.layout.appMinimumSizes.map { entry in
        let app = knownApps[entry.bundleIdentifier]
          ?? MacApp(bundleIdentifier: entry.bundleIdentifier, name: entry.bundleIdentifier)
        var row = Row(app: app, minWidth: entry.minWidth, minHeight: entry.minHeight)
        row.drafts = drafts[entry.bundleIdentifier] ?? [:]
        return row
      }
    }

    // MARK: Internal

    var drafts = [String: [Dimension: DimensionDraft]]()

  }

  public enum Action: Equatable {
    case alert(PresentationAction<Alert>)
    case confirmationSuppressionChanged(Bool)
    case onAppear
    case installedAppsResolved([MacApp])
    case addAppButtonTapped
    case appPickerDismissed
    case appPickerAppSelected(MacApp)
    case chooseAppFileTapped
    case adaptToAppMinimumSizesChanged(Bool)
    case dimensionTextChanged(bundleIdentifier: String, dimension: Dimension, text: String)
    case dimensionsCommitted(bundleIdentifier: String)
    case captureCurrentSizeTapped(bundleIdentifier: String)
    case currentSizeCaptured(bundleIdentifier: String, size: CGSize?)
    case appRemoveRequested(bundleIdentifier: String)

    public enum Alert: Equatable { case confirmRemoval(String) }
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .confirmationSuppressionChanged(let suppressed):
        state.suppressConfirmation = suppressed
        return .none

      case .onAppear:
        let registeredIds = state.config.settings.layout.appMinimumSizes.map(\.bundleIdentifier)
        let registered = Set(registeredIds)
        for app in runningApps.current() where registered.contains(app.bundleIdentifier) {
          state.knownApps[app.bundleIdentifier] = app
        }
        guard !registeredIds.isEmpty else { return .none }
        return .run { [runningApps] send in
          await send(.installedAppsResolved(await runningApps.resolveInstalled(registeredIds)))
        }
        .cancellable(id: CancelID.installedApps, cancelInFlight: true)

      case .installedAppsResolved(let apps):
        let registered = Set(state.config.settings.layout.appMinimumSizes.map(\.bundleIdentifier))
        for app in apps where registered.contains(app.bundleIdentifier) && state.knownApps[app.bundleIdentifier] == nil {
          state.knownApps[app.bundleIdentifier] = app
        }
        return .none

      case .addAppButtonTapped:
        let registered = Set(state.config.settings.layout.appMinimumSizes.map(\.bundleIdentifier))
        let running = runningApps.current().filter {
          !registered.contains($0.bundleIdentifier)
            && !MacApp.isTatami($0.bundleIdentifier)
        }
        for app in running { state.knownApps[app.bundleIdentifier] = app }
        state.availableRunningApps = running
        state.isAppPickerPresented = true
        return .none

      case .appPickerDismissed:
        state.isAppPickerPresented = false
        state.availableRunningApps = []
        return .none

      case .appPickerAppSelected(let app):
        guard !MacApp.isTatami(app.bundleIdentifier) else { return .none }
        state.isAppPickerPresented = false
        state.availableRunningApps = []
        state.knownApps[app.bundleIdentifier] = app
        _ = state.$config.withLock {
          $0.settings.layout.addAppMinimumSize(
            AppMinimumSize(bundleIdentifier: app.bundleIdentifier)
          )
        }
        return .none

      case .chooseAppFileTapped:
        return .run { [appChooser] send in
          if let app = await appChooser.choose() {
            await send(.appPickerAppSelected(app))
          }
        }

      case .adaptToAppMinimumSizesChanged(let enabled):
        state.$config.withLock {
          $0.settings.layout.adaptToAppMinimumSizes = enabled
        }
        return .none

      case .dimensionTextChanged(let bundleId, let dimension, let text):
        guard let current = state.config.settings.layout.appMinimumSizes.first(where: { $0.bundleIdentifier == bundleId })
        else { return .none }
        let baseline = dimension == .width ? current.minWidth : current.minHeight
        state.drafts[bundleId, default: [:]][dimension] = DimensionDraft(baseline: baseline, text: text)
        guard state.measuringBundleId == bundleId else { return .none }
        state.measuringBundleId = nil
        return .cancel(id: CancelID.measure)

      case .dimensionsCommitted(let bundleId):
        guard
          let drafts = state.drafts.removeValue(forKey: bundleId),
          drafts.values.contains(where: { $0.parsed != $0.baseline })
        else { return .none }
        let changed = state.$config.withLock { config in
          guard let current = config.settings.layout.appMinimumSizes.first(where: { $0.bundleIdentifier == bundleId })
          else { return false }
          func resolved(_ dimension: Dimension, _ saved: Int?) -> Int? {
            guard let draft = drafts[dimension], draft.baseline == saved else { return saved }
            return draft.parsed
          }
          let width = resolved(.width, current.minWidth)
          let height = resolved(.height, current.minHeight)
          guard width != current.minWidth || height != current.minHeight else { return false }
          config.settings.layout.updateAppMinimumSize(
            bundleIdentifier: bundleId,
            minWidth: width,
            minHeight: height,
          )
          return true
        }
        if changed, state.measurementFeedback == .noVisibleWindow(bundleIdentifier: bundleId) {
          state.measurementFeedback = nil
        }
        return .none

      case .captureCurrentSizeTapped(let bundleId):
        guard state.config.settings.layout.appMinimumSizes.contains(where: { $0.bundleIdentifier == bundleId }) else {
          return .none
        }
        state.measuringBundleId = bundleId
        if case .noVisibleWindow(let feedbackBundleId) = state.measurementFeedback, feedbackBundleId == bundleId {
          state.measurementFeedback = nil
        }
        return .run { [windowSnapshot] send in
          let keys = await windowSnapshot.discoverKeysOffMain([bundleId], true)
          guard !Task.isCancelled else { return }
          guard !keys.isEmpty else {
            await send(.currentSizeCaptured(bundleIdentifier: bundleId, size: nil))
            return
          }
          let visibleFrames = await windowSnapshot.onScreenWindowFramesOffMain(keys)
          guard !Task.isCancelled else { return }
          let matchedFrame: CGRect?
          if let visible = keys.compactMap({ visibleFrames[$0.windowID] }).first(where: { $0.width > 1 && $0.height > 1 }) {
            matchedFrame = visible
          } else {
            var resolved: CGRect?
            for key in keys {
              guard !Task.isCancelled else { return }
              if let frame = await windowSnapshot.windowFrameOffMain(key), frame.width > 1, frame.height > 1 {
                resolved = frame
                break
              }
            }
            matchedFrame = resolved
          }
          guard !Task.isCancelled else { return }
          await send(.currentSizeCaptured(bundleIdentifier: bundleId, size: matchedFrame?.size))
        }
        .cancellable(id: CancelID.measure, cancelInFlight: true)

      case .currentSizeCaptured(let bundleId, let size):
        guard state.measuringBundleId == bundleId else { return .none }
        state.measuringBundleId = nil
        guard state.config.settings.layout.appMinimumSizes.contains(where: { $0.bundleIdentifier == bundleId }) else {
          return .none
        }
        guard let size, size.width > 1, size.height > 1 else {
          state.measurementFeedback = .noVisibleWindow(bundleIdentifier: bundleId)
          return .none
        }
        state.measurementFeedback = nil
        state.drafts[bundleId] = nil
        state.$config.withLock {
          $0.settings.layout.updateAppMinimumSize(
            bundleIdentifier: bundleId,
            minWidth: Int(size.width.rounded()),
            minHeight: Int(size.height.rounded()),
          )
        }
        return .none

      case .appRemoveRequested(let bundleId):
        guard state.config.settings.layout.appMinimumSizes.contains(where: { $0.bundleIdentifier == bundleId }) else {
          return .none
        }
        let name = state.knownApps[bundleId]?.name ?? bundleId
        state.alert = AlertState { TextState("Remove \"\(name)\"?") } actions: {
          ButtonState(role: .destructive, action: .confirmRemoval(bundleId)) { TextState("Remove") }
          ButtonState(role: .cancel) { TextState("Cancel") }
        } message: {
          TextState(
            "Remove this app's saved minimum window size. Tatami will lay out its windows using the default split proportions."
          )
        }
        return .none

      case .alert(.presented(.confirmRemoval(let bundleId))):
        state.$config.withLock {
          $0.settings.layout.removeAppMinimumSize(bundleIdentifier: bundleId)
        }
        state.knownApps[bundleId] = nil
        state.drafts[bundleId] = nil
        if state.measurementFeedback == .noVisibleWindow(bundleIdentifier: bundleId) {
          state.measurementFeedback = nil
        }
        guard state.measuringBundleId == bundleId else { return .none }
        state.measuringBundleId = nil
        return .cancel(id: CancelID.measure)

      case .alert:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
    .persistentConfirmations(
      config: \.$config,
      alert: \.alert,
      action: \.alert,
      suppress: \.suppressConfirmation,
      kind: { action in
        switch action { case .confirmRemoval: .removeMinimumWindowSize }
      },
    )
  }

  // MARK: Internal

  /// Keep uncommitted field text separate from the live config. An external
  /// edit to the same axis wins, while edits to the other axis are preserved.
  struct DimensionDraft: Equatable, Sendable {
    let baseline: Int?
    let text: String

    var parsed: Int? {
      AppMinimumSize.normalizedDimension(Int(text.trimmingCharacters(in: .whitespacesAndNewlines)))
    }
  }

  @Dependency(\.runningApps) var runningApps
  @Dependency(\.appChooser) var appChooser
  @Dependency(\.windowSnapshot) var windowSnapshot

  // MARK: Private

  private enum CancelID {
    case installedApps
    case measure
  }

}
