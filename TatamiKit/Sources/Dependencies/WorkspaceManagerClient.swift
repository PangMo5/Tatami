// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import Dependencies
import DependenciesMacros
import Foundation
import OSLog

// MARK: - WorkspaceManagerClient

/// Side-effect surface for "make this workspace active". Activation uses
/// a show-before-hide policy:
///
///  1. unhide every app belonging to the target workspace
///  2. unhide every app in `sharedApps`
///  3. hide every other regular running app on the same display (the
///     unassigned ones included)
///  4. focus the workspace's preferred app
///
/// The BSP tile pass runs separately (`WindowTilerClient`) after the
/// show/hide step completes, on the assumption that windows already
/// belong to the right Spaces.
@DependencyClient
struct WorkspaceManagerClient: Sendable {
  var activate: @Sendable (ActivationRequest) async -> Void
  /// Hide `bundleIds` on one display, leaving every other display alone.
  ///
  /// The hide pass inside `activate` is scoped to the display being activated,
  /// so a display a workspace *leaves* never gets one. When a Borrow host is
  /// pulled to another monitor, that leaves the borrowed windows stranded on
  /// the vacated display with nothing to ever take them down. This returns
  /// them explicitly instead of relying on the vacated display happening to
  /// be refilled.
  /// Returns true only after the display's hide phase reached a committed end.
  /// Cancellation before that point returns false so reducer state remains
  /// paired with the still-visible windows.
  var returnBorrowed: @Sendable (_ bundleIds: Set<String>, _ display: DisplayName) async -> Bool = {
    _, _ in true
  }

  /// Off-main check for whether re-invoking an already-active workspace on the
  /// focused display would produce no visible state change (no apps to open,
  /// unhide, or hide; focus already inside the workspace; tiled frames aligned).
  /// Returns `false` when uncertain so needed cleanup is never suppressed.
  var isAlreadySettled: @Sendable (WorkspaceSettlementCheck) async -> Bool = { _ in false }
}

// MARK: - CursorHideSink

/// Reads as `@Dependency(\.mouse).hideUntilMouseMoves`. Surfaced via a
/// dedicated `Sendable` thunk so `WorkspaceManagerClient.live` can
/// invoke the cursor-hide side effect without reaching for a
/// singleton.
private struct CursorHideSink: Sendable {
  let invoke: @MainActor @Sendable () -> Void
}

// MARK: - ActivationRequest

struct ActivationRequest: Sendable, Hashable {

  // MARK: Lifecycle

  init(
    workspace: Workspace,
    sharedApps: [SharedApp],
    targetDisplay: DisplayName?,
    setFocus: Bool = true,
    mouseHidesOnFocus: Bool = false,
    windowKeyToFocus: WindowKey? = nil,
    borrowedApps: [AppAssignment] = [],
    managedBundleIds: Set<String> = [],
    knownWindows: Set<WindowKey> = [],
    retainedBundleIds: Set<String> = [],
    nativeFullscreenWindows: [DesktopSpaces.FullscreenWindow] = [],
  ) {
    self.workspace = workspace
    self.sharedApps = sharedApps
    self.targetDisplay = targetDisplay
    self.setFocus = setFocus
    self.mouseHidesOnFocus = mouseHidesOnFocus
    self.windowKeyToFocus = windowKeyToFocus
    self.borrowedApps = borrowedApps
    self.managedBundleIds = managedBundleIds
    self.knownWindows = knownWindows
    self.retainedBundleIds = retainedBundleIds
    self.nativeFullscreenWindows = nativeFullscreenWindows
  }

  // MARK: Internal

  struct WindowEvidence: Sendable {
    var onScreen: [WindowServerWindow]
    var existingKnownWindows: Set<WindowKey>
  }

  var workspace: Workspace
  var sharedApps: [SharedApp]
  /// Display this activation targets. `nil` → all displays.
  var targetDisplay: DisplayName?
  var setFocus: Bool
  /// Mouse-follows-focus warps the cursor *after* the BSP tile pass (so
  /// it lands on the window's final tiled position), so it's handled by
  /// the activation reducer — not here.
  var mouseHidesOnFocus: Bool
  /// "Most recently used" focus target (no pinned app): the exact window
  /// to raise, so focus lands on the window the user last used — not just
  /// the app's main window. Nil → fall back to the app-level target.
  var windowKeyToFocus: WindowKey?
  /// Apps of a borrowed workspace to also keep visible during a composition
  /// (the borrowed block's windows must stay up alongside the host's).
  var borrowedApps = [AppAssignment]()
  /// The Tatami-managed "universe": every bundle id registered to a workspace
  /// in the active profile, plus shared apps. When non-empty, the hide pass
  /// only hides apps in this set — an app the user never registered (a floating
  /// utility, a system dialog) is left alone. Supplied on *borrow* activations
  /// (borrow in / release); a plain switch passes an empty set → legacy "hide
  /// every non-kept app".
  var managedBundleIds = Set<String>()
  /// Windows already tracked by the reducer. A hidden app's windows disappear
  /// from an on-screen WindowServer snapshot, but an exact match in an all-
  /// windows snapshot means `unhide()` is sufficient — replaying Dock-style
  /// reopen at the same time can destroy/recreate the existing window.
  var knownWindows = Set<WindowKey>()
  /// Apps owned by another visible/planned display must survive this hide
  /// pass, including Leave As Is windows whose physical frame stayed here.
  var retainedBundleIds = Set<String>()
  /// Remaining native fullscreen windows belong to unrelated apps or monitors.
  /// Process-wide hiding or app-level focus must not disturb them.
  var nativeFullscreenWindows = [DesktopSpaces.FullscreenWindow]()

  /// A single-display switch only consumes window evidence when it can
  /// reopen a running app. A Borrow also needs hidden-window identities;
  /// derive both views from one census so they cannot disagree across reads.
  func windowEvidence(
    multipleDisplays: Bool,
    read: @Sendable (CGWindowListOption) async -> [WindowServerWindow]? = windowServerWindowsIfAvailable,
  ) async -> WindowEvidence? {
    let checksReopen = borrowedApps.contains(where: \.autoOpen)
      || (setFocus && (workspace.apps.contains(where: \.autoOpen) || sharedApps.contains(where: \.autoOpen)))
    guard checksReopen || (multipleDisplays && targetDisplay != nil) else { return nil }
    if checksReopen, !knownWindows.isEmpty {
      guard let windows = await read([.optionAll, .excludeDesktopElements]) else { return nil }
      let owners = Dictionary(windows.map { ($0.id, $0.surface.ownerPID) }, uniquingKeysWith: { first, _ in first })
      return WindowEvidence(
        onScreen: windows.filter(\.isOnScreen),
        existingKnownWindows: knownWindows.filter { owners[$0.windowID] == $0.pid },
      )
    }
    guard let windows = await read([.optionOnScreenOnly, .excludeDesktopElements]) else { return nil }
    return WindowEvidence(onScreen: windows, existingKnownWindows: [])
  }

}

// MARK: - WorkspaceSettlementCheck

struct WorkspaceSettlementCheck: Sendable, Hashable {
  var workspace: Workspace
  var sharedApps: [SharedApp]
  var targetDisplay: DisplayName
  var retainedBundleIds: Set<String>
  var nativeFullscreenWindows: [DesktopSpaces.FullscreenWindow]
  var expectedTreeWindows: Set<WindowKey>
  var expectedFrames: [WindowKey: CGRect]
  var isTilingPaused: Bool
  var tiledBundleIds: Set<String>
  var protectedWindowKeys: Set<WindowKey>
}

// MARK: - WorkspaceSettlementSnapshot

struct WorkspaceSettlementSnapshot: Sendable, Equatable {
  struct RunningApp: Sendable, Equatable {
    var bundleId: String
    var pid: pid_t
    var isHidden: Bool
    var isFinder: Bool
    var isBackgrounded: Bool
    var isOverlayPreserved: Bool
  }

  var runningApps: [RunningApp]
  var frontmostApp: RunningApp?
  var focusedWindowKey: WindowKey?
  var onScreenFrames: [CGWindowID: CGRect]
  var onScreenOwnerPids: Set<pid_t>
  /// Multi-display only: PIDs whose layer-0 on-screen windows live exclusively
  /// on `targetDisplay`. `nil` on single-display setups.
  var pidsExclusivelyOnTargetDisplay: Set<pid_t>?
  /// Live resizable keys discovered for `tiledBundleIds`, or `nil` when tiling
  /// is paused.
  var discoveredTiledKeys: Set<WindowKey>?
}

// MARK: - WorkspaceManagerClient + DependencyKey

extension WorkspaceManagerClient: DependencyKey {

  // MARK: Internal

  static let liveValue = WorkspaceManagerClient.live()

  static let testValue = WorkspaceManagerClient(
    activate: { _ in },
    returnBorrowed: { _, _ in true },
    isAlreadySettled: { _ in false },
  )
  static let previewValue = WorkspaceManagerClient(
    activate: { request in
      logger.debug("[preview] activate \(request.workspace.name)")
    },
    returnBorrowed: { bundleIds, display in
      logger.debug("[preview] returnBorrowed \(bundleIds) from \(display.name)")
      return true
    },
    isAlreadySettled: { _ in false },
  )

  static func live() -> WorkspaceManagerClient {
    // Resolve the cursor-hide side effect through the dependency
    // system instead of a singleton. `withDependencies(_:)` reads the
    // current scope at call time — so test overrides of `\.mouse`
    // still win.
    let cursorHide = CursorHideSink {
      @Dependency(\.mouse) var mouse
      mouse.hideUntilMouseMoves()
    }
    return _live(cursorHide: cursorHide)
  }

  static func shouldAutoOpen(
    hasVisibleWindow: Bool,
    hasHiddenKnownWindow: Bool,
  ) -> Bool {
    !hasVisibleWindow && !hasHiddenKnownWindow
  }

  /// Whether auto-open may send a *reopen* to an app, as opposed to launching
  /// one that isn't running.
  ///
  /// A background activation (a vacated-display refill, a followAppFocus jump)
  /// must never hand keyboard focus away. `OpenConfiguration.activates = false`
  /// is not enough: a reopen makes many apps activate themselves from
  /// `applicationShouldHandleReopen`, and the user's cursor then follows that
  /// focus onto another monitor. A running app's windows come back through the
  /// unhide pass regardless, so the reopen buys nothing there.
  ///
  /// `summoned` overrides all of it. A Borrow forces auto-open on every app of
  /// the workspace it summons, and it carries `setFocus: false` only because it
  /// focuses the borrowed block itself — reading that as "background" left a
  /// scratchpad's apps unopened.
  static func shouldReopenRunningApp(
    summoned: Bool,
    setFocus: Bool,
    isRunning: Bool,
  ) -> Bool {
    summoned || setFocus || !isRunning
  }

  /// Pure decision shared by live settlement probing and unit tests. Returns
  /// `true` only when re-running activation + tiling would produce no visible
  /// change on `check.targetDisplay`.
  static func evaluateSettlement(
    _ check: WorkspaceSettlementCheck,
    snapshot: WorkspaceSettlementSnapshot,
    frameTolerance: CGFloat = 2,
  ) -> Bool {
    settlementMissReason(check, snapshot: snapshot, frameTolerance: frameTolerance) == nil
  }

  /// Returns `nil` when re-running activation + tiling would produce no visible
  /// change on `check.targetDisplay`, or a concise diagnostic reason explaining
  /// why full activation is required.
  static func settlementMissReason(
    _ check: WorkspaceSettlementCheck,
    snapshot: WorkspaceSettlementSnapshot,
    frameTolerance: CGFloat = 2,
  ) -> String? {
    let workspaceBundleIds = Set(check.workspace.apps.map(\.bundleIdentifier))
    let sharedBundleIds = Set(check.sharedApps.map(\.bundleIdentifier))
    let keepVisible = workspaceBundleIds.union(sharedBundleIds)
    let runningByBundle = Dictionary(grouping: snapshot.runningApps, by: \.bundleId)
    let isAnyWorkspaceAppRunning = snapshot.runningApps.contains {
      workspaceBundleIds.contains($0.bundleId)
    }

    // 1. Auto-open apps (workspace + shared) must already be running with a
    //    visible window, otherwise activation would launch or reopen them.
    let autoOpenBundleIds = Set(
      check.workspace.apps.filter(\.autoOpen).map(\.bundleIdentifier)
        + check.sharedApps.filter(\.autoOpen).map(\.bundleIdentifier)
    )
    for bundleId in autoOpenBundleIds {
      let instances = runningByBundle[bundleId] ?? []
      guard
        !instances.isEmpty,
        instances.contains(where: { snapshot.onScreenOwnerPids.contains($0.pid) })
      else { return "autoOpen(\(bundleId))" }
    }

    // 2. Workspace and shared apps must not be hidden or background-excluded.
    for app in snapshot.runningApps where keepVisible.contains(app.bundleId) {
      if app.isHidden {
        return "hiddenMember(\(app.bundleId))"
      }
      if app.isBackgrounded {
        return "backgroundedMember(\(app.bundleId))"
      }
    }

    // 3. No visible non-workspace app on `targetDisplay` that activation would hide.
    for app in snapshot.runningApps {
      if MacApp.isTatami(app.bundleId) {
        continue
      }
      if keepVisible.contains(app.bundleId) || check.retainedBundleIds.contains(app.bundleId) {
        continue
      }
      if app.isFinder, !isAnyWorkspaceAppRunning {
        continue
      }
      if check.nativeFullscreenWindows.contains(where: { $0.pid == app.pid }) {
        continue
      }
      if app.isHidden || app.isOverlayPreserved {
        continue
      }
      if let exclusivePids = snapshot.pidsExclusivelyOnTargetDisplay {
        if !exclusivePids.contains(app.pid) {
          continue
        }
      } else if !snapshot.onScreenOwnerPids.contains(app.pid) {
        // On a single display, a windowless regular app (such as desktop-only
        // Finder) has no visible window to clear.
        continue
      }
      return "visibleUnrelated(\(app.bundleId))"
    }

    // 4. Focus must already belong to this workspace (and its pinned focus app
    //    if configured and visible).
    if isAnyWorkspaceAppRunning {
      guard
        let frontmost = snapshot.frontmostApp,
        keepVisible.contains(frontmost.bundleId),
        !frontmost.isHidden,
        !frontmost.isBackgrounded
      else { return "frontmost(\(snapshot.frontmostApp?.bundleId ?? "nil"))" }

      if
        let pinned = check.workspace.appToFocusBundleId,
        (runningByBundle[pinned] ?? []).contains(where: { snapshot.onScreenOwnerPids.contains($0.pid) }),
        frontmost.bundleId != pinned
      {
        return "pinnedFocus(\(pinned)!=frontmost:\(frontmost.bundleId))"
      }

      if let focusedKey = snapshot.focusedWindowKey {
        if check.protectedWindowKeys.contains(focusedKey) {
          return "focusedProtected(\(focusedKey.bundleId)#\(focusedKey.windowID))"
        }
        if
          check.tiledBundleIds.contains(focusedKey.bundleId),
          !check.expectedTreeWindows.contains(focusedKey)
        {
          return "focusedUntracked(\(focusedKey.bundleId)#\(focusedKey.windowID))"
        }
      }
    } else if snapshot.frontmostApp?.isFinder != true {
      return "emptyWorkspaceFrontmost(\(snapshot.frontmostApp?.bundleId ?? "nil"))"
    }

    // 5. Tiled window set and non-zoomed frames must already match the layout.
    if !check.isTilingPaused {
      for key in check.expectedTreeWindows {
        if snapshot.onScreenFrames[key.windowID] == nil {
          return "missingTile(\(key.bundleId)#\(key.windowID))"
        }
      }
      if let discovered = snapshot.discoveredTiledKeys {
        for key in discovered where !check.protectedWindowKeys.contains(key) {
          if
            !check.expectedTreeWindows.contains(key),
            snapshot.onScreenFrames[key.windowID] != nil
          {
            return "untrackedTile(\(key.bundleId)#\(key.windowID))"
          }
        }
      }
      for (key, targetFrame) in check.expectedFrames {
        guard
          WindowTilerClient.frameWritePlan(
            current: snapshot.onScreenFrames[key.windowID],
            target: targetFrame,
            tolerance: frameTolerance,
          ) == .none
        else { return "frameDrift(\(key.bundleId)#\(key.windowID))" }
      }
    }

    return nil
  }

  // MARK: Private

  private static let applicationLookupWorker = BlockingWorkQueue(label: "dev.PangMo5.Tatami.application-lookup")

  private static func _live(cursorHide: CursorHideSink) -> WorkspaceManagerClient {
    WorkspaceManagerClient(
      activate: { request in
        @Dependency(\.debugLog) var debugLog
        @Dependency(\.overlayAwareness) var overlayAwareness
        let workspaceBundleIds = Set(request.workspace.apps.map(\.bundleIdentifier))
        let sharedBundleIds = Set(request.sharedApps.map(\.bundleIdentifier))
        let borrowedBundleIds = Set(request.borrowedApps.map(\.bundleIdentifier))
        let keepVisible = workspaceBundleIds.union(sharedBundleIds).union(borrowedBundleIds)
        let managedBundleIds = request.managedBundleIds

        @MainActor
        func activateOnMain() async {
          let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated
          }
          async let identities = applicationProcessIdentifiers(running)
          let multipleDisplays = NSScreen.screens.count > 1
          let windows = await request.windowEvidence(multipleDisplays: multipleDisplays)
          let processIDs = await identities
          guard !Task.isCancelled else { return }
          // A target/shared/borrowed app is an ordinary visible member again.
          // Clear the background exclusion before unhide/focus can emit AX or
          // NSWorkspace activation notifications for it.
          for bundleId in keepVisible {
            overlayAwareness.clearBackgroundedBundle(bundleId)
          }
          let isAnyWorkspaceAppRunning = running.contains {
            workspaceBundleIds.contains($0.bundleIdentifier ?? "")
          }

          // 0. Auto-open: (re)open assigned apps that have neither a visible
          //    window nor a known hidden window. A hidden app drops out of an
          //    on-screen-only snapshot; treating that as "windowless" replays
          //    Dock-style reopen and `unhide()` together, which can make apps
          //    such as KakaoTalk destroy/recreate an otherwise reusable window.
          let onScreenOwnerPids = Set(windows?.onScreen.map { $0.surface.ownerPID } ?? [])
          let runningByBundle = Dictionary(grouping: running) { $0.bundleIdentifier ?? "" }
          /// `summoned` marks an app the user just asked to come up: a Borrow
          /// forces auto-open on every app of the workspace it summons. Those
          /// are exempt from the reopen gate below, because a borrow carries
          /// `setFocus: false` for an unrelated reason — it focuses the
          /// borrowed block itself rather than letting the manager pick — and
          /// reading that as "background restore" left a scratchpad's apps
          /// unopened.
          func autoOpenIfNeeded(_ bundleId: String, summoned: Bool = false) async {
            let instances = runningByBundle[bundleId] ?? []
            let hasVisibleWindow = instances.contains {
              processIDs[$0].map(onScreenOwnerPids.contains) ?? false
            }
            let hasHiddenKnownWindow = instances.contains { instance in
              instance.isHidden
                && windows?.existingKnownWindows.contains {
                  $0.pid == processIDs[instance]
                    && $0.bundleId == bundleId
                } == true
            }
            if
              !shouldAutoOpen(
                hasVisibleWindow: hasVisibleWindow,
                hasHiddenKnownWindow: hasHiddenKnownWindow,
              )
            {
              if hasHiddenKnownWindow {
                debugLog.log("Manager", "unhide known window \(bundleId) — skip reopen")
              }
              return
            }
            guard
              Self.shouldReopenRunningApp(
                summoned: summoned,
                setFocus: request.setFocus,
                isRunning: !instances.isEmpty,
              )
            else {
              debugLog.log(
                "Manager",
                "autoOpen \(bundleId): background activation — unhide only",
              )
              return
            }
            guard instances.isEmpty || windows != nil else {
              debugLog.log("Manager", "autoOpen \(bundleId): visibility unavailable — unhide only")
              return
            }
            guard
              let url = await Self.applicationLookupWorker.run({
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId)
              })
            else {
              debugLog.log("Manager", "autoOpen \(bundleId): no app URL — skipped")
              return
            }
            guard !Task.isCancelled else { return }
            debugLog.log("Manager", "autoOpen \(bundleId) (running=\(!instances.isEmpty))")
            let config = NSWorkspace.OpenConfiguration()
            // On a followAppFocus switch (setFocus=false) auto-open must not
            // steal the foreground: re-opening an already-running auto-open app
            // (e.g. Dia) would `openApplication`-activate it and raise it over
            // the app the user just switched to (Comet). Only a deliberate
            // switch (setFocus=true) lets a launched app come to front; there
            // the focus block still owns the final focus.
            config.activates = request.setFocus
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
              if let error {
                logger.error(
                  "open \(bundleId, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
              }
            }
          }
          for app in request.workspace.apps where app.autoOpen {
            await autoOpenIfNeeded(app.bundleIdentifier)
          }
          // Borrowed apps auto-open too (a borrowed workspace should bring its
          // apps up when summoned); performBorrow forces this on for a
          // scratchpad so all of its apps open.
          for app in request.borrowedApps where app.autoOpen {
            await autoOpenIfNeeded(app.bundleIdentifier, summoned: true)
          }
          // Shared apps are present in every workspace, so an auto-open one is
          // (re)opened on any activation — this is what restores a minimized
          // shared app now that focus no longer de-minimizes it.
          for app in request.sharedApps where app.autoOpen {
            await autoOpenIfNeeded(app.bundleIdentifier)
          }

          guard !Task.isCancelled else { return }
          // Resolve the focus target among the workspace's own apps.
          // No pinned app ("Most recently used") → the MRU window's app;
          // last registered app only as a final fallback.
          let focusBundleId = request.workspace.appToFocusBundleId
            ?? request.windowKeyToFocus?.bundleId
            ?? request.workspace.apps.last?.bundleIdentifier
          let appsToShow = running.filter { keepVisible.contains($0.bundleIdentifier ?? "") }
          // The MRU focus target can be a transient (unregistered) window —
          // folded into the host's tree this session and restored on a borrow
          // return. It isn't in `keepVisible`/`appsToShow`, but it's on screen and
          // is the window the user last used, so honor it directly from the
          // running set instead of falling back to a registered app.
          let toFocus = appsToShow.first { $0.bundleIdentifier == focusBundleId }
            ?? request.windowKeyToFocus.flatMap { mru in
              running.first { processIDs[$0] == mru.pid }
            }
            ?? appsToShow.first { workspaceBundleIds.contains($0.bundleIdentifier ?? "") }

          // 1. Show the workspace + floating apps and focus FIRST, before
          //    hiding anything. Hiding first lets macOS surface Finder (or
          //    another leftover app) as frontmost, which then steals focus.
          for app in appsToShow where app.isHidden {
            app.unhide()
          }
          if request.setFocus, let toFocus {
            // unhide → raise → activate: just unhiding + activate leaves
            // the window behind Finder, so raise the main window via AX
            // before activating to land focus reliably.
            debugLog.log(
              "Manager",
              "focus \(toFocus.bundleIdentifier ?? "?") "
                + "(preferred=\(focusBundleId ?? "nil"))",
            )
            // Raise the exact MRU window when it belongs to the focused app;
            // otherwise fall back to the app's main window. For the MRU case,
            // force it to the front via SLPS: an accessory app's
            // NSRunningApplication.activate() doesn't reliably transfer the
            // frontmost application (especially for a window on a secondary
            // display), which left a workspace switch focused on the wrong app.
            if
              let mruKey = request.windowKeyToFocus,
              mruKey.bundleId == toFocus.bundleIdentifier,
              processIDs[toFocus] == mruKey.pid,
              !request.nativeFullscreenWindows.contains(where: { $0.windowID == mruKey.windowID && $0.pid == mruKey.pid })
            {
              await focusWindow(
                pid: mruKey.pid,
                windowID: mruKey.windowID,
                forceFront: true,
              )
            } else if let pid = processIDs[toFocus] {
              // No specific target window (no MRU / pin yet) — front the app's
              // main window via SLPS too. Plain activate() didn't transfer the
              // frontmost app on a secondary display, so a switch to e.g. a
              // Figma workspace there left keyboard focus (and window cycling)
              // on the previous display's workspace.
              await focusAppFront(
                pid: pid,
                excludingWindowIDs: Set(request.nativeFullscreenWindows.filter { $0.pid == pid }.map(\.windowID)),
              )
            } else {
              // A pidless application can still support AppKit activation,
              // but cannot be addressed through Accessibility.
              debugLog.log("Manager", "focus app without resolved process \(focusBundleId ?? "?")")
              toFocus.activate()
            }
          } else if request.setFocus {
            // Empty workspace — none of its apps are running, so nothing
            // above took focus. Hand it to Finder BEFORE the hide pass:
            // hiding the frontmost app with no successor makes macOS
            // reactivate (and *unhide*) the previously active app, so the
            // outgoing workspace's window resurfaces and followAppFocus
            // chases it right back ("switch to empty Coding bounced to
            // AI"). Finder is the app the hide pass below deliberately
            // leaves visible for exactly this empty-desktop case.
            debugLog.log(
              "Manager",
              "focus → Finder (no workspace app running, empty desktop)",
            )
            running.first { $0.isFinder }?
              .activate()
          }
          guard !Task.isCancelled else { return }

          // 2. Hide everything else. Finder is special-cased: only hide
          //    it when a workspace app is actually running — otherwise
          //    we'd be left on an empty desktop.
          //
          // Multi-display: scope the hide pass to apps whose windows live on
          // this workspace's target display, so switching one display's
          // workspace leaves the *other* display's active workspace visible.
          // (Single display → `nil` → hide globally as before.) Because
          // `hide()` is app-level, a PID spanning displays is excluded from the
          // hide set and stays visible; per-window hiding is unavailable here.
          let pidsOnTargetDisplay: Set<pid_t>?
          if NSScreen.screens.count > 1, let target = request.targetDisplay {
            // A display may have connected during show/focus after a single-
            // display request skipped the census. Never hide globally then.
            let scopedWindows =
              if !multipleDisplays, windows == nil {
                await windowServerWindowsIfAvailable([.optionOnScreenOnly, .excludeDesktopElements])
              } else {
                windows?.onScreen
              }
            guard !Task.isCancelled else { return }
            pidsOnTargetDisplay = scopedWindows.map { Self.pidsExclusively(onDisplay: target, in: $0) } ?? []
          } else {
            pidsOnTargetDisplay = nil
          }

          var hiddenCount = 0
          var overlayPreserved = [String]()
          var hideCandidates = [(NSRunningApplication, OverlayAwareProcess)]()
          for app in running {
            guard let bundleId = app.bundleIdentifier, !bundleId.isEmpty else { continue }
            if MacApp.isTatami(bundleId) {
              continue
            }
            if keepVisible.contains(bundleId) || request.retainedBundleIds.contains(bundleId) {
              continue
            }
            // Borrow-scoped: only hide apps Tatami actually manages somewhere.
            // An app the user never registered — a floating utility, a system
            // dialog, a one-off window — is never ours to hide, so a borrow in
            // or release leaves it where it is. (Empty set → legacy hide-
            // everything for plain switches that don't supply the universe.)
            if !managedBundleIds.isEmpty, !managedBundleIds.contains(bundleId) {
              continue
            }
            if app.isFinder, !isAnyWorkspaceAppRunning {
              continue
            }
            guard let pid = processIDs[app] else { continue }
            guard !request.nativeFullscreenWindows.contains(where: { $0.pid == pid }) else { continue }
            if
              let pidsOnTargetDisplay,
              !pidsOnTargetDisplay.contains(pid)
            {
              continue
            }
            let process = OverlayAwareProcess(
              bundleId: bundleId,
              pid: pid,
            )
            if app.isHidden {
              overlayAwareness.processDidHide(process.pid)
              continue
            }
            hideCandidates.append((app, process))
          }

          // Suppress interaction before the async evidence read. The lease is
          // transaction-scoped so cancellation cannot leave a stale process
          // excluded after a newer workspace switch supersedes this one.
          let evaluation = overlayAwareness.beginEvaluation(hideCandidates.map(\.1))
          defer { overlayAwareness.endEvaluation(evaluation) }
          let processesToPreserve = await overlayAwareness.processesToKeepVisible(
            evaluation,
            hideCandidates.map(\.1),
          )
          guard !Task.isCancelled else { return }
          let committedPreserves = overlayAwareness.commitEvaluation(
            evaluation,
            processesToPreserve,
          )
          for (app, process) in hideCandidates {
            if app.isTerminated {
              overlayAwareness.clearBackgroundedProcess(process.pid)
              continue
            }
            if app.isHidden {
              overlayAwareness.processDidHide(process.pid)
              continue
            }
            if committedPreserves.contains(process) {
              overlayPreserved.append(process.bundleId)
              continue
            }
            // Keep background ownership across hide/unhide. Overlay controls
            // can recreate themselves and reveal their ordinary windows.
            let didHide = app.hide()
            hiddenCount += 1
            if didHide || app.isHidden {
              overlayAwareness.processDidHide(process.pid)
            } else if overlayAwareness.promoteBackgrounded(evaluation, process) {
              // `hide()` can complete asynchronously. Promote this process to
              // persistent suppression before the evaluation lease ends; the
              // next visibility transaction or termination clears it.
              debugLog.log(
                "OverlayAware",
                "hide pending \(process.bundleId) pid=\(process.pid); retain suppression until the next visibility transaction",
              )
            }
          }

          if request.mouseHidesOnFocus {
            cursorHide.invoke()
          }

          debugLog.log(
            "Manager",
            "showHide ws=\(request.workspace.name) "
              + "display=\(request.targetDisplay?.name ?? "all") "
              + "shown=\(appsToShow.compactMap(\.bundleIdentifier)) hide=\(hiddenCount) "
              + "overlayPreserved=\(overlayPreserved.sorted()) "
              + "displayScoped=\(pidsOnTargetDisplay != nil)",
          )
        }

        await activateOnMain()
      },
      returnBorrowed: { bundleIds, display in
        @Dependency(\.debugLog) var debugLog
        @Dependency(\.overlayAwareness) var overlayAwareness
        guard !bundleIds.isEmpty else { return true }

        @MainActor
        func returnOnMain() async -> Bool {
          guard !Task.isCancelled else { return false }
          let onScreenWindows = await windowServerWindows([.optionOnScreenOnly, .excludeDesktopElements])
          guard !Task.isCancelled else { return false }
          // Same exclusivity rule as the activation hide pass: an app with a
          // window on another monitor is left alone, because `hide()` is
          // process-wide and would blank that monitor too. Read *after* the
          // host's windows have been retiled onto their new display, or the
          // host app still looks exclusive to the display it just left.
          let exclusive = Self.pidsExclusively(onDisplay: display, in: onScreenWindows)
          var hiddenCount = 0
          var hideCandidates = [(NSRunningApplication, OverlayAwareProcess)]()
          let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated
          }
          let processIDs = await applicationProcessIdentifiers(running)
          guard !Task.isCancelled else { return false }
          for app in running {
            guard
              let bundleId = app.bundleIdentifier,
              let pid = processIDs[app],
              bundleIds.contains(bundleId),
              !MacApp.isTatami(bundleId),
              exclusive.contains(pid),
              !app.isHidden
            else { continue }
            let process = OverlayAwareProcess(
              bundleId: bundleId,
              pid: pid,
            )
            hideCandidates.append((app, process))
          }
          let evaluation = overlayAwareness.beginEvaluation(hideCandidates.map(\.1))
          defer { overlayAwareness.endEvaluation(evaluation) }
          let processesToPreserve = await overlayAwareness.processesToKeepVisible(
            evaluation,
            hideCandidates.map(\.1),
          )
          guard !Task.isCancelled else { return false }
          let committedPreserves = overlayAwareness.commitEvaluation(
            evaluation,
            processesToPreserve,
          )
          for (app, process) in hideCandidates {
            if app.isTerminated {
              overlayAwareness.clearBackgroundedProcess(process.pid)
              continue
            }
            if app.isHidden {
              overlayAwareness.processDidHide(process.pid)
              continue
            }
            if committedPreserves.contains(process) {
              continue
            }
            let didHide = app.hide()
            hiddenCount += 1
            if didHide || app.isHidden {
              overlayAwareness.processDidHide(process.pid)
            } else if overlayAwareness.promoteBackgrounded(evaluation, process) {
              debugLog.log(
                "OverlayAware",
                "return hide pending \(process.bundleId) pid=\(process.pid); retain suppression until the next visibility transaction",
              )
            }
          }
          debugLog.log(
            "Manager",
            "returnBorrowed display=\(display.name) "
              + "bundles=\(bundleIds.sorted()) hide=\(hiddenCount)",
          )
          return true
        }

        return await returnOnMain()
      },
      isAlreadySettled: { check in
        @Dependency(\.debugLog) var debugLog
        @Dependency(\.overlayAwareness) var overlayAwareness
        @Dependency(\.windowSnapshot) var windowSnapshot
        let log = debugLog
        let overlay = overlayAwareness
        let snapshotClient = windowSnapshot
        guard !Task.isCancelled else { return false }

        @MainActor
        func checkOnMain() async -> Bool {
          let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated
          }
          let frontmostNSApp = NSWorkspace.shared.frontmostApplication
          let isMultiDisplay = NSScreen.screens.count > 1
          let frontmostSnapshotApp = snapshotClient.frontmostApp()

          async let onScreenWindowsTask = windowServerWindowsIfAvailable([.optionOnScreenOnly, .excludeDesktopElements])
          async let processIDsTask = applicationProcessIdentifiers(running)
          async let focusedWindowTask: WindowKey? = { [snapshotClient] in
            guard let frontmostSnapshotApp else { return nil }
            return await snapshotClient.focusedWindowKeyOffMain(frontmostSnapshotApp)
          }()
          async let discoveredTiledTask: Set<WindowKey>? = { [snapshotClient] in
            guard !check.isTilingPaused, !check.tiledBundleIds.isEmpty else { return nil }
            let keys = await snapshotClient.stableCachedKeysOffMain(Array(check.tiledBundleIds), true)
            return Set(keys)
          }()

          guard let onScreenWindows = await onScreenWindowsTask else {
            log.log("Activate", "reinvoke-check ws=\(check.workspace.name) dirty=windowServerUnavailable")
            return false
          }
          let processIDs = await processIDsTask
          let focusedWindowKey = await focusedWindowTask
          let discoveredTiledKeys = await discoveredTiledTask
          guard !Task.isCancelled else { return false }

          var onScreenFrames = [CGWindowID: CGRect]()
          var onScreenOwnerPids = Set<pid_t>()
          for entry in onScreenWindows where entry.surface.layer == 0 {
            onScreenFrames[entry.id] = entry.surface.frame
            onScreenOwnerPids.insert(entry.surface.ownerPID)
          }

          let pidsExclusivelyOnTargetDisplay: Set<pid_t>? = isMultiDisplay
            ? Self.pidsExclusively(onDisplay: check.targetDisplay, in: onScreenWindows)
            : nil

          var runningApps = [WorkspaceSettlementSnapshot.RunningApp]()
          runningApps.reserveCapacity(running.count)
          var frontmostApp: WorkspaceSettlementSnapshot.RunningApp?
          for app in running {
            guard
              let bundleId = app.bundleIdentifier,
              !bundleId.isEmpty,
              let pid = processIDs[app]
            else { continue }
            let isBackgrounded = overlay.isBackgroundedProcess(pid)
            let entry = WorkspaceSettlementSnapshot.RunningApp(
              bundleId: bundleId,
              pid: pid,
              isHidden: app.isHidden,
              isFinder: app.isFinder,
              isBackgrounded: isBackgrounded,
              isOverlayPreserved: isBackgrounded,
            )
            runningApps.append(entry)
            if app == frontmostNSApp {
              frontmostApp = entry
            }
          }

          let snapshot = WorkspaceSettlementSnapshot(
            runningApps: runningApps,
            frontmostApp: frontmostApp,
            focusedWindowKey: focusedWindowKey,
            onScreenFrames: onScreenFrames,
            onScreenOwnerPids: onScreenOwnerPids,
            pidsExclusivelyOnTargetDisplay: pidsExclusivelyOnTargetDisplay,
            discoveredTiledKeys: discoveredTiledKeys,
          )
          if let reason = Self.settlementMissReason(check, snapshot: snapshot) {
            log.log("Activate", "reinvoke-check ws=\(check.workspace.name) dirty=\(reason)")
            return false
          }
          log.log("Activate", "reinvoke-check ws=\(check.workspace.name) settled")
          return true
        }

        return await checkOnMain()
      },
    )
  }

  /// PIDs whose on-screen, layer-0 windows live exclusively on the named
  /// display. `NSRunningApplication.hide()` is process-wide, so hiding a PID
  /// with another window on a different monitor would blank that monitor too.
  /// A spanning app therefore stays visible; that is the least surprising
  /// behavior available without per-window native-Space control.
  @MainActor
  private static func pidsExclusively(
    onDisplay ref: DisplayName,
    in windows: [WindowServerWindow],
  ) -> Set<pid_t> {
    guard
      let primary = DisplayResolver.primaryScreen(),
      let screen = DisplayResolver.connectedScreen(for: ref)
    else { return [] }
    // CGWindowList bounds are top-left / Quartz, primary-anchored. Convert the
    // target screen's Cocoa frame into that space (same flip as ScreenGeometry).
    let primaryHeight = primary.frame.height
    let f = screen.frame
    let target = CGRect(
      x: f.origin.x,
      y: primaryHeight - f.origin.y - f.height,
      width: f.width,
      height: f.height,
    )
    return Self.pidsExclusively(in: target, windows: windows)
  }

  private static func pidsExclusively(
    in target: CGRect,
    windows: [WindowServerWindow],
  ) -> Set<pid_t> {
    var locations = [pid_t: (target: Bool, elsewhere: Bool)]()
    for entry in windows {
      guard entry.surface.layer == 0 else { continue }
      let pid = entry.surface.ownerPID
      let frame = entry.surface.frame
      let isOnTarget = target.contains(CGPoint(x: frame.midX, y: frame.midY))
      var location = locations[pid] ?? (target: false, elsewhere: false)
      if isOnTarget {
        location.target = true
      } else {
        location.elsewhere = true
      }
      locations[pid] = location
    }
    return Set(locations.compactMap { pid, location in
      location.target && !location.elsewhere ? pid : nil
    })
  }

}

extension DependencyValues {
  var workspaceManager: WorkspaceManagerClient {
    get { self[WorkspaceManagerClient.self] }
    set { self[WorkspaceManagerClient.self] = newValue }
  }
}

extension NSRunningApplication {
  var isFinder: Bool {
    bundleIdentifier == MacApp.finderBundleId
  }
}

private let logger = Logger(subsystem: "dev.PangMo5.Tatami", category: "WorkspaceManager")
