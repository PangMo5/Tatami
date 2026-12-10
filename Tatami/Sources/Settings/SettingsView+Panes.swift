// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

/// The settings panes, one `@ViewBuilder` per sidebar entry — split out of
/// `SettingsView.swift` so the shell (sidebar + helpers) and the form content
/// stay separately navigable.
extension SettingsView {
  @ContentBuilder
  var generalPane: some View {
    Section("General") {
      Toggle(isOn: setting(\.general.launchAtLogin)) {
        Text("Launch at login")
        Text("Start Tatami automatically when you log in.")
      }
      .settingsSearchTarget("general.launchAtLogin")
    }
    .settingsSearchTarget("section.general.general")

    Section("Guided Setup") {
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          Text("Review Tatami's Core Workflow")
          Text("Practice with this Mac's apps and displays, then apply any changes together.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Button("Run Guided Setup…", action: onStartOnboarding)
      }
    }
    .settingsSearchTarget("section.general.guided-setup")

    Section("Permissions") {
      HStack {
        Image(systemName: store.hasAXPermission ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
          .foregroundStyle(store.hasAXPermission ? .green : .orange)
        VStack(alignment: .leading) {
          Text("Accessibility")
          Text(store.hasAXPermission
            ? "Granted — Tatami can move, resize, and focus windows."
            : "Required for tiling. Enable it in System Settings, then relaunch.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        if store.hasAXPermission {
          Button("Open System Settings") { store.send(.openAccessibilitySettingsTapped) }
        } else {
          Button("Grant…") { store.send(.grantAccessibilityTapped) }
        }
      }
      HStack {
        Image(systemName: store.hasScreenRecordingPermission ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
          .foregroundStyle(store.hasScreenRecordingPermission ? .green : .orange)
        VStack(alignment: .leading) {
          Text("Screen Recording")
          Text(store.hasScreenRecordingPermission
            ? "Granted — floating windows can be mirrored above the tiles."
            : "Needed only for floating windows: their always-on-top mirrors are screen captures.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        if store.hasScreenRecordingPermission {
          Button("Open System Settings") { store.send(.openScreenRecordingSettingsTapped) }
        } else {
          Button("Grant…") { store.send(.grantScreenRecordingTapped) }
        }
      }
      if !store.hasAXPermission || !store.hasScreenRecordingPermission {
        HStack {
          Text("macOS only applies a new grant after a relaunch.")
            .font(.caption)
            .foregroundStyle(.secondary)
          Spacer()
          Button("Relaunch Tatami") { store.send(.relaunchTapped) }
        }
      }
    }
    .settingsSearchTarget("section.general.permissions")

    Section("Updates") {
      Toggle(isOn: setting(\.general.checkForUpdatesAutomatically)) {
        Text("Check for updates automatically")
        Text("Periodically check for new Tatami releases.")
      }
      .settingsSearchTarget("general.checkForUpdatesAutomatically")
      Picker(selection: setting(\.general.checkInterval)) {
        ForEach(UpdateCheckInterval.allCases) { interval in
          Text(interval.displayName).tag(interval)
        }
      } label: {
        Text("Check frequency")
      }
      .settingsSearchTarget("general.checkInterval")
      .disabled(!config.settings.general.checkForUpdatesAutomatically)
      Button("Check for Updates…") {
        // Same as the menu bar item: Sparkle's own activation is conditional,
        // so assert the foreground from inside the click event.
        NSApp.activate(ignoringOtherApps: true)
        store.send(.checkForUpdatesTapped)
      }
    }
    .settingsSearchTarget("section.general.updates")

    Section("Command Line") {
      HStack {
        Image(systemName: store.cli.isInstalled ? "checkmark.circle.fill" : "terminal")
          .foregroundStyle(store.cli.isInstalled ? .green : .secondary)
        VStack(alignment: .leading) {
          Text("tatami CLI")
          Text(cliStatusDetail)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        if store.cli.viaHomebrew {
          Text("Homebrew").foregroundStyle(.secondary)
        } else if store.cli.isInstalled {
          Button("Uninstall") { store.send(.uninstallCLITapped) }
        } else {
          Button("Install…") { store.send(.installCLITapped) }
            .disabled(!store.cli.isBundled)
        }
      }
      Text(
        "Symlinks `tatami` into /usr/local/bin for terminal scripting. For example: `tatami workspace list`, `tatami workspace activate <workspace>`."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
      Button {
        isCLIReferencePresented = true
      } label: {
        Label("View CLI Guide…", systemImage: "book.pages")
      }
      .buttonStyle(.link)
    }
    .settingsSearchTarget("section.general.command-line")

    ConfirmationSettingsSection(settings: Binding(
      get: { config.settings.confirmations },
      set: { value in $config.withLock { $0.settings.confirmations = value } },
    ))
    .settingsSearchTarget("general.confirmations")

    Section("Debug") {
      Toggle(isOn: setting(\.general.debugLogging)) {
        Text("Debug logging")
        Text("Append diagnostic events to ~/.config/tatami/tatami.log. Off by default.")
      }
      .settingsSearchTarget("general.debugLogging")
      if config.settings.general.debugLogging {
        HStack {
          Text("Log file")
            .foregroundStyle(.secondary)
          Spacer()
          Button("Reveal in Finder") {
            let url = ConfigLocation.directory
              .appendingPathComponent("tatami.log", isDirectory: false)
            NSWorkspace.shared.activateFileViewerSelecting([url])
          }
        }
      }
    }
    .settingsSearchTarget("section.general.debug")
  }

  @ContentBuilder
  var tilingPane: some View {
    Section("Layout") {
      Picker(selection: setting(\.layout.autoBalance)) {
        ForEach(AutoBalanceMode.allCases) { mode in
          Text(mode.displayName).tag(mode)
        }
      } label: {
        Text("Auto-balance")
        Text("Equalize every split whenever a window is added or removed.")
      }
      .settingsSearchTarget("layout.autoBalance")
      Picker(selection: setting(\.layout.splitType)) {
        ForEach(SplitTypePreference.allCases) { type in
          Text(type.displayName).tag(type)
        }
      } label: {
        Text("Split direction")
        Text("Default axis when a new window splits an existing tile.")
      }
      .settingsSearchTarget("layout.splitType")
      Picker(selection: setting(\.layout.windowPlacement)) {
        ForEach(WindowPlacement.allCases) { place in
          Text(place.displayName).tag(place)
        }
      } label: {
        Text("New window placement")
        Text("Which side of the new split holds the inserted window.")
      }
      .settingsSearchTarget("layout.windowPlacement")
    }
    .settingsSearchTarget("section.tiling.layout")

    Section("Gaps") {
      CommitOnChangeStepper(
        external: config.settings.layout.gapInner,
        range: 0 ... 100,
        detail: "Space between adjacent tiled windows.",
        label: { "Inner gap: \($0) px" },
        commit: { v in $config.withLock { $0.settings.layout.gapInner = v } },
      )
      .settingsSearchTarget("layout.gapInner")
      CommitOnChangeStepper(
        external: config.settings.layout.gapOuter,
        range: 0 ... 100,
        detail: "Space between the tiles and the screen edge.",
        label: { "Outer gap: \($0) px" },
        commit: { v in $config.withLock { $0.settings.layout.gapOuter = v } },
      )
      .settingsSearchTarget("layout.gapOuter")
    }
    .settingsSearchTarget("section.tiling.gaps")

    Section {
      Toggle(
        isOn: Binding(
          get: { config.settings.layout.adaptToAppMinimumSizes },
          set: { store.send(.appMinimumSizes(.adaptToAppMinimumSizesChanged($0))) },
        )
      ) {
        Text("Adapt to app minimum sizes automatically")
        Text("Applies automatically to all apps during this session whenever an app cannot shrink to its tiled frame.")
      }
      .settingsSearchTarget("layout.adaptToAppMinimumSizes")

      ForEach(store.appMinimumSizes.rows) { row in
        AppMinimumSizeRow(
          row: row,
          isMeasuring: store.appMinimumSizes.measuringBundleId == row.bundleIdentifier,
          showsNoWindowNote: store.appMinimumSizes.measurementFeedback
            == .noVisibleWindow(bundleIdentifier: row.bundleIdentifier),
          onCommit: { minWidth, minHeight in
            store.send(.appMinimumSizes(.minimumSizeChanged(
              bundleIdentifier: row.bundleIdentifier,
              minWidth: minWidth,
              minHeight: minHeight,
            )))
          },
          onCaptureCurrentSize: {
            store.send(.appMinimumSizes(.captureCurrentSizeTapped(bundleIdentifier: row.bundleIdentifier)))
          },
          onRemove: {
            store.send(.appMinimumSizes(.appRemoveRequested(bundleIdentifier: row.bundleIdentifier)))
          },
        )
      }
    } header: {
      HStack {
        Text("Minimum Window Sizes")
        Spacer()
        Button {
          store.send(.appMinimumSizes(.addAppButtonTapped))
        } label: {
          Label("Add", systemImage: "plus.circle")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
      }
    } footer: {
      VStack(alignment: .leading, spacing: 4) {
        if store.appMinimumSizes.rows.isEmpty {
          Text("No custom app minimums yet.")
        }
        Text(
          "Click + to set a custom minimum width or height for a specific app. Custom sizes override automatic adaptation. Leave a field empty to keep an axis flexible."
        )
      }
    }
    .settingsSearchTarget("section.tiling.minimum-window-sizes")

    Section("Move & Resize") {
      shortcut("Swap left", .swapLeft, \.swapLeft)
        .settingsSearchTarget("shortcuts.swapLeft")
      shortcut("Swap right", .swapRight, \.swapRight)
        .settingsSearchTarget("shortcuts.swapRight")
      shortcut("Swap up", .swapUp, \.swapUp)
        .settingsSearchTarget("shortcuts.swapUp")
      shortcut("Swap down", .swapDown, \.swapDown)
        .settingsSearchTarget("shortcuts.swapDown")
      shortcut("Grow", .resizeGrow, \.resizeGrow)
        .settingsSearchTarget("shortcuts.resizeGrow")
      shortcut("Shrink", .resizeShrink, \.resizeShrink)
        .settingsSearchTarget("shortcuts.resizeShrink")
      shortcut(
        "Toggle orientation",
        .toggleOrientation,
        \.toggleOrientation,
        description: "Flip the split between the focused window and its neighbour (side-by-side ↔ stacked).",
      )
      .settingsSearchTarget("shortcuts.toggleOrientation")
      shortcut(
        "Toggle fullscreen",
        .toggleFullscreen,
        \.toggleFullscreen,
        description: "Zoom the focused window to fill the workspace. Tatami can keep several windows zoomed at once.",
      )
      .settingsSearchTarget("shortcuts.toggleFullscreen")
      shortcut(
        "Balance",
        .balance,
        \.balance,
        description: "Follow Auto-balance; Off rebuilds the BSP layout.",
      )
      .settingsSearchTarget("shortcuts.balance")
    }
    .settingsSearchTarget("section.tiling.move-resize")

    Section("Toggles") {
      shortcut(
        "Toggle floating",
        .toggleFloating,
        \.toggleFloating,
        description: "Float the focused app in the active workspace (added here as floating if it wasn't assigned); toggle again to re-tile it.",
      )
      .settingsSearchTarget("shortcuts.toggleFloating")
      shortcut(
        "Toggle shared floating",
        .toggleSharedFloating,
        \.toggleSharedFloating,
        description: "Float the focused app everywhere — joins Shared Apps as floating if it isn't shared yet. Toggling off flips it to shared tiled; leaving Shared Apps is the membership toggle in Workspaces.",
      )
      .settingsSearchTarget("shortcuts.toggleSharedFloating")
      shortcut(
        "Toggle tiling (pause)",
        .toggleSpaceActivated,
        \.toggleSpaceActivated,
        description: "Pause or resume tiling for the active workspace. While paused, windows keep their current frames.",
      )
      .settingsSearchTarget("shortcuts.toggleSpaceActivated")
    }
    .settingsSearchTarget("section.tiling.toggles")
  }

  @ContentBuilder
  var focusMousePane: some View {
    Section("Focus") {
      Toggle(isOn: setting(\.focus.mouseFollowsFocus)) {
        Text("Mouse follows focus (MFF)")
        Text(
          "Keep the pointer attached to the window Tatami focuses. It moves after directional focus, app/window cycling, workspace changes, open/close refocus, or a Swap that relocates the focused tile. Floating and Ignore-mode cycle targets use their live window frame. Clicking a window preserves the click position."
        )
      }
      .settingsSearchTarget("focus.mouseFollowsFocus")
      Toggle(isOn: setting(\.focus.mouseHidesOnFocus)) {
        Text("Hide cursor on focus")
        Text("Hide the cursor on a workspace switch until you move the mouse.")
      }
      .settingsSearchTarget("focus.mouseHidesOnFocus")
      Toggle(isOn: setting(\.focus.refocusOnClose)) {
        Text("Refocus when a window closes")
        Text(
          "Move focus to a remaining window in the workspace when the focused one closes — so closing a chat window hands focus back to your editor instead of stranding it."
        )
      }
      .settingsSearchTarget("focus.refocusOnClose")
    }
    .settingsSearchTarget("section.focusMouse.focus")

    Section("Focus Follows Mouse (FFM)") {
      Toggle(isOn: setting(\.focus.focusFollowsMouse)) {
        Text("Focus follows mouse (FFM)")
        Text("When the pointer moves over a managed window, give that window keyboard focus.")
      }
      .settingsSearchTarget("focus.focusFollowsMouse")
      Toggle(isOn: setting(\.focus.focusFollowsMouseIgnoreFullscreen)) {
        Text("Ignore full-screen windows")
        Text("Don't shift focus to a window that fills the whole display as the cursor passes over it.")
      }
      .settingsSearchTarget("focus.focusFollowsMouseIgnoreFullscreen")
      .disabled(!config.settings.focus.focusFollowsMouse)
      Picker(selection: setting(\.focus.focusFollowsMouseDisableHotkey)) {
        ForEach(FocusFollowsMouseModifier.allCases, id: \.self) { modifier in
          Text(modifier.displayName).tag(modifier)
        }
      } label: {
        Text("Suspend with modifier")
        Text("Hold this key to temporarily pause focus-follows-mouse.")
      }
      .settingsSearchTarget("focus.focusFollowsMouseDisableHotkey")
      .disabled(!config.settings.focus.focusFollowsMouse)
    }
    .settingsSearchTarget("section.focusMouse.focus-follows-mouse-ffm")

    Section("Directional Focus") {
      shortcut("Focus left", .focusLeft, \.focusLeft)
        .settingsSearchTarget("shortcuts.focusLeft")
      shortcut("Focus right", .focusRight, \.focusRight)
        .settingsSearchTarget("shortcuts.focusRight")
      shortcut("Focus up", .focusUp, \.focusUp)
        .settingsSearchTarget("shortcuts.focusUp")
      shortcut("Focus down", .focusDown, \.focusDown)
        .settingsSearchTarget("shortcuts.focusDown")
    }
    .settingsSearchTarget("section.focusMouse.directional-focus")
  }

  @ContentBuilder
  var workspacesPane: some View {
    Section("Workspace Switching") {
      Toggle(isOn: setting(\.switching.loop)) {
        Text("Loop around")
        Text("Wrap from the last workspace back to the first (and vice versa).")
      }
      .settingsSearchTarget("switching.loop")
      Toggle(isOn: setting(\.switching.skipEmpty)) {
        Text("Skip empty workspaces")
        Text("Ignore workspaces with no running apps when cycling next/previous.")
      }
      .settingsSearchTarget("switching.skipEmpty")
      Toggle(isOn: setting(\.switching.followAppFocus)) {
        Text("Follow app focus")
        Text("Switching to an app activates the workspace it belongs to.")
      }
      .settingsSearchTarget("switching.followAppFocus")
      Toggle(isOn: setting(\.switching.cycleAcrossDisplays)) {
        Text("Cycle across all displays")
        Text("Next/previous workspace cycles through every display's workspaces instead of just the one under the cursor.")
      }
      .settingsSearchTarget("switching.cycleAcrossDisplays")
      Toggle(isOn: setting(\.switching.recentAcrossDisplays)) {
        Text("Recent workspace crosses displays")
        Text(
          "Recent actions combine every display's workspace history into one global MRU. Off only uses the current display's recent workspace."
        )
      }
      .settingsSearchTarget("switching.recentAcrossDisplays")
      Toggle(isOn: setting(\.switching.switchToRecentWhenEmpty)) {
        Text("Back to recent when empty")
        Text(
          "When the last window in the active workspace closes, switch to the recent workspace. Shared apps don't count — they join every workspace anyway."
        )
      }
      .settingsSearchTarget("switching.switchToRecentWhenEmpty")
    }
    .settingsSearchTarget("section.workspaces.workspace-switching")

    Section("Window Cycling") {
      Toggle(isOn: setting(\.switching.cycleSameAppWindows)) {
        Text("Cycle through every window")
        Text(
          "Step through each window individually, including multiple windows of the same app. Off cycles app-by-app and recalls each app's most-recent window inside the visible Tatami context."
        )
      }
      .settingsSearchTarget("switching.cycleSameAppWindows")
      Toggle(isOn: setting(\.switching.includeSharedAppsInWindowSwitcher)) {
        Text("Include Shared Apps")
        Text(
          "Keep Shared Apps in the app/window switcher. During Borrow, they join the host and borrowed tiled blocks."
        )
      }
      .settingsSearchTarget("switching.includeSharedAppsInWindowSwitcher")
      shortcut(
        "Cycle next window",
        .cycleNextWindow,
        \.cycleNextWindow,
        description: "Move focus to the next app or window in the visible Tatami context, including Floating and Ignore-mode members. A borrowed tiled block joins its host's cycle until dismissed. Unlike ⌘Tab, unrelated running apps stay out; unlike ⌘`, Tatami can cross between apps. With “Cycle through every window” off, it steps app-by-app and recalls each app's most-recent window.",
      )
      .settingsSearchTarget("shortcuts.cycleNextWindow")
      shortcut(
        "Cycle previous window",
        .cyclePreviousWindow,
        \.cyclePreviousWindow,
        description: "Move focus to the previous app or window in the visible Tatami context, including Floating and Ignore-mode members. A borrowed tiled block joins its host's cycle until dismissed. Unlike ⌘Tab, unrelated running apps stay out; unlike ⌘`, Tatami can cross between apps. With “Cycle through every window” off, it steps app-by-app and recalls each app's most-recent window.",
      )
      .settingsSearchTarget("shortcuts.cyclePreviousWindow")
    }
    .settingsSearchTarget("section.workspaces.window-cycling")

    Section("Move App & Displays") {
      shortcut(
        "Move app to next workspace",
        .moveFocusedAppToNextWorkspace,
        \.moveToNextWorkspace,
        description: "Move the focused app to the next workspace and follow it there.",
      )
      .settingsSearchTarget("shortcuts.moveToNextWorkspace")
      shortcut(
        "Move app to previous workspace",
        .moveFocusedAppToPreviousWorkspace,
        \.moveToPreviousWorkspace,
        description: "Move the focused app to the previous workspace and follow it there.",
      )
      .settingsSearchTarget("shortcuts.moveToPreviousWorkspace")
      shortcut(
        "Focus next display",
        .focusNextDisplay,
        \.focusNextDisplay,
        description: "Focus the active workspace on the next display (loops around).",
      )
      .settingsSearchTarget("shortcuts.focusNextDisplay")
      shortcut(
        "Focus previous display",
        .focusPreviousDisplay,
        \.focusPreviousDisplay,
        description: "Focus the active workspace on the previous display (loops around).",
      )
      .settingsSearchTarget("shortcuts.focusPreviousDisplay")
      shortcut(
        "Toggle app in workspace",
        .toggleFocusedAppInActiveWorkspace,
        \.toggleFocusedAppInActiveWorkspace,
        description: "Add the focused app to the active workspace, or remove it if it's already assigned.",
      )
      .settingsSearchTarget("shortcuts.toggleFocusedAppInActiveWorkspace")
      shortcut(
        "Toggle app in Shared Apps",
        .toggleAppInSharedApps,
        \.toggleAppInSharedApps,
        description: "Add the focused app to Shared Apps (tiled into every workspace), or remove it if it's already shared.",
      )
      .settingsSearchTarget("shortcuts.toggleAppInSharedApps")
    }
    .settingsSearchTarget("section.workspaces.move-app-displays")

    Section("Borrow") {
      Toggle(isOn: setting(\.switching.bringScratchpadToPointerDisplay)) {
        Text("Bring scratchpads to the pointer display")
        Text("Summon a scratchpad here even when it is already open on another display.")
      }
      .settingsSearchTarget("switching.bringScratchpadToPointerDisplay")
      Toggle(isOn: setting(\.switching.toggleBorrowOnRepeat)) {
        Text("Dismiss when summoned again")
        Text("Calling the same workspace already borrowed on this display returns it and restores the host workspace.")
      }
      .settingsSearchTarget("switching.toggleBorrowOnRepeat")
      Picker(
        selection: Binding(
          get: { config.settings.switching.borrowDefaultEdge },
          set: { e in $config.withLock { $0.settings.switching.borrowDefaultEdge = e } },
        )
      ) {
        Text("Ask (pick a direction)").tag(BorrowEdge?.none)
        Divider()
        ForEach(BorrowEdge.allCases, id: \.self) { edge in
          Text(edge.displayName).tag(BorrowEdge?.some(edge))
        }
      } label: {
        Text("Default direction")
        Text(
          "Where a borrow docks. “Ask” means press a direction (h/j/k/l or arrows) after the borrow combo. A workspace can override this."
        )
      }
      .pickerStyle(.menu)
      Picker(
        selection: Binding(
          get: { config.settings.switching.borrowFraction },
          set: { f in $config.withLock { $0.settings.switching.borrowFraction = f } },
        )
      ) {
        ForEach([0.3, 0.4, 0.5, 0.6, 0.7], id: \.self) { f in
          Text("\(Int((f * 100).rounded()))%").tag(f)
        }
      } label: {
        Text("Default size")
        Text("The borrowed workspace's share of the screen. A workspace can override this.")
      }
      .pickerStyle(.menu)
      shortcut(
        "Dismiss borrow",
        .dismissBorrow,
        \.dismissBorrow,
        description: "Return the borrowed workspace and restore the current one to full screen.",
      )
      .settingsSearchTarget("shortcuts.dismissBorrow")
    }
    .settingsSearchTarget("section.workspaces.borrow")

    Section {
      ForEach(store.overlayAwareApps.apps, id: \.bundleIdentifier) { app in
        HStack {
          AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
            .frame(width: 22, height: 22)
          VStack(alignment: .leading, spacing: 2) {
            Text(app.name)
              .font(.body)
            if app.name != app.bundleIdentifier {
              Text(app.bundleIdentifier)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
          Spacer()
          Button(role: .destructive) {
            store.send(
              .overlayAwareApps(
                .appRemoveRequested(bundleIdentifier: app.bundleIdentifier)
              )
            )
          } label: {
            Image(systemName: "minus.circle.fill")
              .foregroundStyle(.red)
          }
          .buttonStyle(.borderless)
        }
      }
    } header: {
      HStack {
        Text("Apps With Floating Controls")
        Spacer()
        Button {
          store.send(.overlayAwareApps(.addAppButtonTapped))
        } label: {
          Label("Add", systemImage: "plus.circle")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
      }
    } footer: {
      VStack(alignment: .leading, spacing: 4) {
        if store.overlayAwareApps.apps.isEmpty {
          Text("No apps yet. Tap + to assign one.")
        }
        Text(
          "Keep an app unhidden only while it owns an on-screen floating control outside the normal window layer. Its ordinary windows stay out of Tatami focus, cycling, layout, and membership actions until you activate that workspace again. They may remain visible in Mission Control."
        )
      }
    }
    .settingsSearchTarget("section.workspaces.apps-with-floating-controls")
  }

  @ContentBuilder
  var workspaceKeysPane: some View {
    Section {
      modifierToggleRow(
        "Switch modifier",
        \.keyEquivalentModifiers,
        description: "Held with a key equivalent to switch workspaces. Each workspace's key is set in its own settings; the built-in targets below cover recent / next / previous. Clear it to disable key-equivalent switching.",
      )
      .settingsSearchTarget("shortcuts.keyEquivalentModifiers")
      modifierToggleRow(
        "Assign modifier",
        \.assignModifiers,
        description: "Held with a workspace's key equivalent to assign the focused app to it.",
      )
      .settingsSearchTarget("shortcuts.assignModifiers")
      modifierToggleRow(
        "Borrow modifier",
        \.borrowModifiers,
        description: "Held with a workspace's key equivalent to borrow it into the current screen — then a direction key places it.",
      )
      .settingsSearchTarget("shortcuts.borrowModifiers")
    } header: {
      Text("Modifiers")
    } footer: {
      Text("These combine with each workspace's own key equivalent to switch, assign, or borrow it.")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .settingsSearchTarget("section.workspaceKeys.modifiers")

    Section {
      navTarget(
        "Recent workspace",
        description: "The previously active workspace.",
        key: \.recentWorkspaceKey,
        switchAction: .switchToRecentWorkspace,
        switchOverride: \.switchToRecentWorkspace,
        assignAction: .assignFocusedAppToRecentWorkspace,
        assignOverride: \.assignRecentWorkspace,
        borrowAction: .borrowRecentWorkspace,
        borrowOverride: \.borrowRecentWorkspace,
      )
      .settingsSearchTarget("shortcuts.recentWorkspaceKey")
      navTarget(
        "Next workspace",
        description: "The next workspace in the cycle.",
        key: \.nextWorkspaceKey,
        switchAction: .switchToNextWorkspace,
        switchOverride: \.switchToNextWorkspace,
        assignAction: .assignFocusedAppToNextWorkspace,
        assignOverride: \.assignNextWorkspace,
        borrowAction: .borrowNextWorkspace,
        borrowOverride: \.borrowNextWorkspace,
      )
      .settingsSearchTarget("shortcuts.nextWorkspaceKey")
      navTarget(
        "Previous workspace",
        description: "The previous workspace in the cycle.",
        key: \.previousWorkspaceKey,
        switchAction: .switchToPreviousWorkspace,
        switchOverride: \.switchToPreviousWorkspace,
        assignAction: .assignFocusedAppToPreviousWorkspace,
        assignOverride: \.assignPreviousWorkspace,
        borrowAction: .borrowPreviousWorkspace,
        borrowOverride: \.borrowPreviousWorkspace,
      )
      .settingsSearchTarget("shortcuts.previousWorkspaceKey")
    } header: {
      Text("Built-in Targets")
    } footer: {
      Text(
        "Recent / next / previous behave like workspaces: one key each, combined with the modifiers above. Record an explicit shortcut to override any of them."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .settingsSearchTarget("section.workspaceKeys.built-in-targets")
  }

  @ContentBuilder
  var gesturesPane: some View {
    Section("Trackpad") {
      Toggle(isOn: setting(\.gestures.enabled)) {
        Text("Enable trackpad gestures")
        Text("Run a Tatami action when a configured three- or four-finger swipe is recognized.")
      }
      .settingsSearchTarget("gestures.enabled")

      // `Gestures.sensitivity` owns the threshold ↔ sensitivity mapping
      // (inverse of the swipe distance: higher = shorter swipe). Buffered so
      // a drag doesn't write the @Shared config — and re-render the whole
      // Form — on every tick (same rationale as CommitOnChangeStepper).
      CommitOnEndSlider(
        title: "Sensitivity",
        external: config.settings.gestures.sensitivity,
        range: 0 ... 1,
        step: 0.0125,
        minLabel: "Low",
        maxLabel: "High",
        detail: "How far you must swipe before the bound action runs. Higher sensitivity needs a shorter swipe.",
        readout: { "\(Int(($0 * 100).rounded()))%" },
        commit: { setting(\.gestures.sensitivity).wrappedValue = $0 },
      )
      .disabled(!config.settings.gestures.enabled)
    }
    .settingsSearchTarget("section.gestures.trackpad")

    GestureBindingsSection(
      title: "Three-Finger Swipes",
      bindings: setting(\.gestures.threeFinger),
      isEnabled: config.settings.gestures.enabled,
      config: config,
    )

    GestureBindingsSection(
      title: "Four-Finger Swipes",
      bindings: setting(\.gestures.fourFinger),
      isEnabled: config.settings.gestures.enabled,
      config: config,
    )
  }

  @ContentBuilder
  var appearancePane: some View {
    Section {
      Toggle(isOn: setting(\.menuBar.showWorkspaceIcon)) {
        Text("Show workspace icon")
        Text("Display the active workspace's icon in the menu bar.")
      }
      .settingsSearchTarget("menuBar.showWorkspaceIcon")
      Toggle(isOn: setting(\.menuBar.showWorkspaceName)) {
        Text("Show workspace name")
        Text("Display the active workspace's name in the menu bar.")
      }
      .settingsSearchTarget("menuBar.showWorkspaceName")
      Toggle(isOn: setting(\.menuBar.showProfileIcon)) {
        Text("Show profile icon")
        Text("Display the active profile's icon — only when you have more than one profile.")
      }
      .settingsSearchTarget("menuBar.showProfileIcon")
      Toggle(isOn: setting(\.menuBar.showProfileName)) {
        Text("Show profile name")
        Text("Display the active profile's name — only when you have more than one profile.")
      }
      .settingsSearchTarget("menuBar.showProfileName")
    } header: {
      Text("Menu Bar")
    } footer: {
      Text("What the menu bar item shows. With everything off it falls back to a single icon.")
        .font(.caption).foregroundStyle(.secondary)
    }
    .settingsSearchTarget("section.appearance.menu-bar")

    Section("Overlay") {
      Toggle(isOn: setting(\.hud.enabled)) {
        Text("Show HUD")
        Text("Brief on-screen overlay confirming actions. The toggles below pick which.")
      }
      .settingsSearchTarget("hud.enabled")
      Group {
        HUDPositionPicker(selection: setting(\.hud.position))
          .settingsSearchTarget("hud.position")
        Picker(selection: setting(\.hud.size)) {
          ForEach(HUDSize.allCases) { size in
            Text(size.displayName).tag(size)
          }
        } label: {
          Text("Feedback size")
          Text("Adjust the overall size of action feedback.")
        }
        .settingsSearchTarget("hud.size")
        .pickerStyle(.segmented)
        Toggle(isOn: setting(\.hud.workspaceSwitch)) {
          Text("Workspace switch")
          Text("The workspace's name when you switch to it.")
        }
        .settingsSearchTarget("hud.workspaceSwitch")
        Toggle(isOn: setting(\.hud.windowCycle)) {
          Text("Window cycling")
          Text(
            "A compact app or window switcher while cycling. Use the shortcut or arrow keys, Return, Escape, modifier release, or the pointer."
          )
        }
        .settingsSearchTarget("hud.windowCycle")
        Toggle(isOn: setting(\.hud.profileSwitch)) {
          Text("Profile switch")
          Text("The profile's name when you switch profiles (manual or auto).")
        }
        .settingsSearchTarget("hud.profileSwitch")
        Toggle(isOn: setting(\.hud.floating)) {
          Text("Floating changes")
          Text("Floated / tiled — per-workspace and shared.")
        }
        .settingsSearchTarget("hud.floating")
        Toggle(isOn: setting(\.hud.appMembership)) {
          Text("App membership")
          Text("App added to or removed from a workspace or Shared Apps.")
        }
        .settingsSearchTarget("hud.appMembership")
        Toggle(isOn: setting(\.hud.tilingPaused)) {
          Text("Tiling pause")
          Text("Tiling paused / resumed.")
        }
        .settingsSearchTarget("hud.tilingPaused")
        Toggle(isOn: setting(\.hud.fullscreen)) {
          Text("Fullscreen zoom")
          Text("A window zoomed to the workspace, or back.")
        }
        .settingsSearchTarget("hud.fullscreen")
        Toggle(isOn: setting(\.hud.layout)) {
          Text("Layout commands")
          Text("Commands without a visual cue of their own (balance).")
        }
        .settingsSearchTarget("hud.layout")
        Toggle(isOn: setting(\.hud.borrow)) {
          Text("Borrow")
          Text("Borrowing a workspace in beside another, or returning it.")
        }
        .settingsSearchTarget("hud.borrow")
        CommitOnChangeStepper(
          external: config.settings.hud.durationMs,
          range: 300 ... 3000,
          step: 100,
          detail: "How long the overlay remains fully visible. Entrance and exit animations are not counted. HUDs with a follow-up hint stay twice as long.",
          label: { "Duration: \($0) ms" },
          commit: { v in $config.withLock { $0.settings.hud.durationMs = v } },
        )
        .settingsSearchTarget("hud.durationMs")
      }
      .disabled(!config.settings.hud.enabled)
      .padding(.leading, 12)
    }
    .settingsSearchTarget("section.appearance.overlay")

    Section("Window Markers") {
      Toggle(isOn: setting(\.marker.fullscreenEnabled)) {
        Text("Mark fullscreen window")
        Text("Show a small color dot on the workspace's zoomed window.")
      }
      .settingsSearchTarget("marker.fullscreenEnabled")
      ColorPicker(
        "Fullscreen color",
        selection: borderColorBinding(\.marker.fullscreenColorHex),
        supportsOpacity: false,
      )
      .settingsSearchTarget("marker.fullscreenColorHex")
      .disabled(!config.settings.marker.fullscreenEnabled)

      Toggle(isOn: setting(\.marker.stackEnabled)) {
        Text("Mark stacked windows")
        Text("Show a badge on windows that share a tile in a stack group.")
      }
      .settingsSearchTarget("marker.stackEnabled")
      ColorPicker(
        "All-app stack color",
        selection: borderColorBinding(\.marker.stackColorHex),
        supportsOpacity: false,
      )
      .settingsSearchTarget("marker.stackColorHex")
      .disabled(!config.settings.marker.stackEnabled)

      Toggle(isOn: setting(\.marker.floatingEnabled)) {
        Text("Mark floating windows")
        Text("Show a small color dot on floating windows (per-workspace or shared), so a mirror reads as floating at a glance.")
      }
      .settingsSearchTarget("marker.floatingEnabled")
      ColorPicker(
        "Floating color",
        selection: borderColorBinding(\.marker.floatingColorHex),
        supportsOpacity: false,
      )
      .settingsSearchTarget("marker.floatingColorHex")
      .disabled(!config.settings.marker.floatingEnabled)

      Toggle(isOn: setting(\.marker.borrowEnabled)) {
        Text("Mark borrowed windows")
        Text("Badge the windows of a borrowed block with the borrowed workspace's icon, so what's on loan is clear at a glance.")
      }
      .settingsSearchTarget("marker.borrowEnabled")
      ColorPicker(
        "Borrow color",
        selection: borderColorBinding(\.marker.borrowColorHex),
        supportsOpacity: false,
      )
      .settingsSearchTarget("marker.borrowColorHex")
      .disabled(!config.settings.marker.borrowEnabled)

      Toggle(isOn: setting(\.marker.sharedEnabled)) {
        Text("Mark Shared Apps")
        Text("Show a separate badge on Shared App windows.")
      }
      .settingsSearchTarget("marker.sharedEnabled")
      ColorPicker(
        "Shared marker color",
        selection: borderColorBinding(\.marker.sharedColorHex),
        supportsOpacity: false,
      )
      .settingsSearchTarget("marker.sharedColorHex")
      .disabled(!config.settings.marker.sharedEnabled)

      CommitOnChangeStepper(
        external: config.settings.marker.size,
        range: 8 ... 28,
        label: { "Dot size: \(Int($0)) pt" },
        commit: { v in $config.withLock { $0.settings.marker.size = v } },
      )
      .settingsSearchTarget("marker.size")

      Picker(selection: setting(\.marker.corner)) {
        ForEach(MarkerCorner.allCases) { corner in
          Text(corner.displayName).tag(corner)
        }
      } label: {
        Text("Dot position")
        Text("Window corner where the dot is anchored.")
      }
      .settingsSearchTarget("marker.corner")
      Toggle(isOn: setting(\.marker.hideOnHover)) {
        Text("Fade on hover")
        Text("Hide the dot while the cursor is over it.")
      }
      .settingsSearchTarget("marker.hideOnHover")
    }
    .settingsSearchTarget("section.appearance.window-markers")
  }

  /// One-line status describing where the CLI is (or would be) installed.
  var cliStatusDetail: String {
    let cli = store.cli
    if cli.viaHomebrew {
      return String(localized: "Installed via Homebrew at \(cli.homebrewPath)")
    } else if cli.isInstalled {
      return String(localized: "Installed at \(cli.symlinkPath)")
    } else if cli.isBundled {
      return String(localized: "Not installed — will symlink to \(cli.symlinkPath)")
    } else {
      return String(localized: "Not bundled with this build")
    }
  }

  /// A navigation target (recent / next / previous) shown like a workspace:
  /// one key equivalent plus a Switch / Assign / Borrow row, each combining
  /// that key with its global modifier and overridable by an explicit shortcut.
  @ContentBuilder
  func navTarget(
    _ title: LocalizedStringResource,
    description: LocalizedStringResource,
    key keyKP: WritableKeyPath<AppSettings.Shortcuts, String?>,
    switchAction: HotKeyAction,
    switchOverride: WritableKeyPath<AppSettings.Shortcuts, HotKey?>,
    assignAction: HotKeyAction,
    assignOverride: WritableKeyPath<AppSettings.Shortcuts, HotKey?>,
    borrowAction: HotKeyAction,
    borrowOverride: WritableKeyPath<AppSettings.Shortcuts, HotKey?>,
  ) -> some View {
    let shortcuts = config.settings.shortcuts
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
          Text(description).font(.caption).foregroundStyle(.secondary)
        }
        Spacer(minLength: 12)
        Text("Key equivalent").font(.caption).foregroundStyle(.secondary)
        KeyEquivalentRecorder(
          key: shortcuts[keyPath: keyKP],
          modifierSymbols: "",
          accessibilityLabel: "Key equivalent: \(String(localized: title))",
          conflict: {
            keyEquivalentConflict(
              $0,
              switch: switchAction,
              switchOverride: shortcuts[keyPath: switchOverride],
              assign: assignAction,
              assignOverride: shortcuts[keyPath: assignOverride],
              borrow: borrowAction,
              borrowOverride: shortcuts[keyPath: borrowOverride],
            )
          },
          onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
        ) { newKey in $config.withLock { $0.settings.shortcuts[keyPath: keyKP] = newKey } }
      }
      navDerivedRow("Switch", context: title, \.keyEquivalentModifiers, keyKP, switchOverride, switchAction)
      navDerivedRow("Assign", context: title, \.assignModifiers, keyKP, assignOverride, assignAction)
      navDerivedRow("Borrow", context: title, \.borrowModifiers, keyKP, borrowOverride, borrowAction)
    }
  }

  /// One action row under a nav target: the derived combo (its modifier + the
  /// target's key) and an explicit-shortcut override beside it.
  @ContentBuilder
  func navDerivedRow(
    _ label: LocalizedStringResource,
    context: LocalizedStringResource,
    _ modifiersKP: WritableKeyPath<AppSettings.Shortcuts, [String]>,
    _ keyKP: WritableKeyPath<AppSettings.Shortcuts, String?>,
    _ overrideKP: WritableKeyPath<AppSettings.Shortcuts, HotKey?>,
    _ action: HotKeyAction,
  ) -> some View {
    let shortcuts = config.settings.shortcuts
    let mods = HotKey.modifierSymbols(from: shortcuts[keyPath: modifiersKP])
    let key = shortcuts[keyPath: keyKP]
    let combo = (key?.isEmpty == false) && !mods.isEmpty ? mods + HotKey.keySymbol(forName: key ?? "") : ""
    let hasOverride = shortcuts[keyPath: overrideKP] != nil
    HStack(spacing: 10) {
      Text(label)
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(width: 56, alignment: .leading)
      ComboCapsule(text: combo, dimmed: hasOverride)
      Text("or").font(.caption).foregroundStyle(.tertiary)
      ShortcutRecorder(
        hotKey: shortcuts[keyPath: overrideKP],
        accessibilityLabel: "\(String(localized: label)): \(String(localized: context))",
        conflict: { config.shortcutConflict(for: $0, excluding: action) },
        onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
      ) { hotKey in $config.withLock { $0.settings.shortcuts[keyPath: overrideKP] = hotKey } }
      Spacer()
    }
    .padding(.leading, 12)
  }

  /// Conflict title for a candidate key equivalent. The key generates three
  /// combos — switch / assign / borrow modifier + key — each checked against
  /// every other binding (excluding this target's matching action). Nil when
  /// all three are free / unbound.
  func keyEquivalentConflict(
    _ char: String,
    switch switchAction: HotKeyAction,
    switchOverride: HotKey?,
    assign assignAction: HotKeyAction,
    assignOverride: HotKey?,
    borrow borrowAction: HotKeyAction,
    borrowOverride: HotKey?,
  ) -> String? {
    config.navigationKeyEquivalentConflict(
      for: char,
      switchAction: switchAction,
      switchOverride: switchOverride,
      assignAction: assignAction,
      assignOverride: assignOverride,
      borrowAction: borrowAction,
      borrowOverride: borrowOverride,
    )
  }

  /// A labeled row of modifier toggle buttons (⌃⌥⇧⌘) editing one modifier
  /// list (e.g. switch vs assign).
  func modifierToggleRow(
    _ title: LocalizedStringResource,
    _ keyPath: WritableKeyPath<AppSettings.Shortcuts, [String]>,
    description: LocalizedStringResource,
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title)
        Spacer(minLength: 16)
        modifierToggle("⌃", "ctrl", keyPath)
        modifierToggle("⌥", "alt", keyPath)
        modifierToggle("⇧", "shift", keyPath)
        modifierToggle("⌘", "cmd", keyPath)
      }
      Text(description)
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// One compact toggle button for a modifier token (e.g. `"ctrl"`),
  /// reflecting / editing membership in the given modifier list.
  func modifierToggle(
    _ symbol: String,
    _ token: String,
    _ keyPath: WritableKeyPath<AppSettings.Shortcuts, [String]>,
  ) -> some View {
    Toggle(symbol, isOn: Binding(
      get: { config.settings.shortcuts[keyPath: keyPath].contains(token) },
      set: { on in
        $config.withLock { c in
          var mods = c.settings.shortcuts[keyPath: keyPath].filter { $0 != token }
          if on {
            mods.append(token)
          }
          c.settings.shortcuts[keyPath: keyPath] = mods
        }
      },
    ))
    .toggleStyle(.button)
  }

  @ContentBuilder
  func shortcut(
    _ title: LocalizedStringResource,
    _ action: HotKeyAction,
    _ keyPath: WritableKeyPath<AppSettings.Shortcuts, HotKey?>,
    description: LocalizedStringResource? = nil,
  ) -> some View {
    // Plain centered HStack rather than LabeledContent: the latter aligns
    // its label to the text baseline, which floats the title above the
    // taller (24pt) recorder capsule.
    let recorder = HStack {
      Text(title)
      Spacer(minLength: 16)
      ShortcutRecorder(
        hotKey: config.settings.shortcuts[keyPath: keyPath],
        accessibilityLabel: title,
        conflict: { config.shortcutConflict(for: $0, excluding: action) },
        onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
      ) { hotKey in
        $config.withLock { $0.settings.shortcuts[keyPath: keyPath] = hotKey }
      }
    }
    // Non-obvious actions get a caption below the recorder, matching the
    // toggle/picker rows; self-explanatory directional ones pass none.
    if let description {
      VStack(alignment: .leading, spacing: 4) {
        recorder
        Text(description)
          .font(.caption)
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    } else {
      recorder
    }
  }
}

// MARK: - GestureBindingsSection

private struct GestureBindingsSection: View {
  let title: LocalizedStringResource
  @Binding var bindings: AppSettings.GestureBindings

  let isEnabled: Bool
  let config: AppConfig

  var body: some View {
    Section(title) {
      GestureBindingPicker(
        direction: .left,
        selection: $bindings.left,
        config: config,
      )
      GestureBindingPicker(
        direction: .right,
        selection: $bindings.right,
        config: config,
      )
      GestureBindingPicker(
        direction: .up,
        selection: $bindings.up,
        config: config,
      )
      GestureBindingPicker(
        direction: .down,
        selection: $bindings.down,
        config: config,
      )
    }
    .disabled(!isEnabled)
  }
}

// MARK: - GestureBindingPicker

private struct GestureBindingPicker: View {

  // MARK: Internal

  let direction: GestureDirection
  @Binding var selection: GestureAction

  let config: AppConfig

  var body: some View {
    LabeledContent {
      Menu {
        ForEach(GestureAction.Category.allCases) { category in
          if !category.actions.isEmpty {
            Section(category.title) {
              ForEach(category.actions) { action in
                actionButton(action)
              }
            }
          }
        }
        if !config.profiles.isEmpty {
          Section("Profiles & Workspaces") {
            ForEach(config.profiles) { profile in
              Menu(profile.name) {
                actionButton(.activateProfile(profile.id))
                if !profile.workspaces.isEmpty {
                  Divider()
                  ForEach(profile.workspaces) { workspace in
                    Menu(workspace.name) {
                      actionButton(.activateWorkspace(workspace.id))
                      actionButton(.assignAppToWorkspace(workspace.id))
                      if profile.id == config.activeProfile?.id {
                        actionButton(.borrowWorkspace(workspace.id))
                      }
                    }
                  }
                }
              }
            }
          }
        }
        if !selection.isAvailable(in: config) {
          Section("Unavailable") {
            actionButton(selection)
          }
        }
      } label: {
        Text(selection.title(in: config))
      }
      .menuStyle(.borderlessButton)
      .fixedSize(horizontal: true, vertical: false)
    } label: {
      Label {
        Text(direction.title)
      } icon: {
        Image(systemName: direction.symbolName)
      }
    }
  }

  // MARK: Private

  private func actionButton(_ action: GestureAction) -> some View {
    Button {
      selection = action
    } label: {
      if action == selection {
        Label {
          Text(action.title(in: config))
        } icon: {
          Image(systemName: "checkmark")
        }
      } else {
        Text(action.title(in: config))
      }
    }
  }

}

// MARK: - HUDPositionPicker

/// A miniature display makes the nine screen positions spatially clear
/// without turning a compact Settings row into a nine-item text menu.
private struct HUDPositionPicker: View {

  // MARK: Internal

  @Binding var selection: HUDPosition

  var body: some View {
    LabeledContent {
      Grid(horizontalSpacing: 4, verticalSpacing: 4) {
        GridRow {
          positionButton(.topLeading)
          positionButton(.top)
          positionButton(.topTrailing)
        }
        GridRow {
          positionButton(.leading)
          positionButton(.center)
          positionButton(.trailing)
        }
        GridRow {
          positionButton(.bottomLeading)
          positionButton(.bottom)
          positionButton(.bottomTrailing)
        }
      }
      .padding(6)
      .background(
        Color.primary.opacity(0.035),
        in: RoundedRectangle(cornerRadius: 8, style: .continuous),
      )
      .overlay {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
      }
    } label: {
      VStack(alignment: .leading, spacing: 2) {
        Text("Feedback position")
        Text(
          "Choose where action feedback appears on each display. The app/window switcher stays centered."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }
    }
  }

  // MARK: Private

  private func positionButton(_ position: HUDPosition) -> some View {
    let isSelected = selection == position
    return Button {
      selection = position
    } label: {
      Image(systemName: symbolName(for: position))
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
        .frame(width: 30, height: 24)
        .contentShape(.rect)
        .background(
          isSelected
            ? Color.accentColor.opacity(0.18)
            : Color.primary.opacity(0.045),
          in: RoundedRectangle(cornerRadius: 5, style: .continuous),
        )
        .overlay {
          RoundedRectangle(cornerRadius: 5, style: .continuous)
            .strokeBorder(
              isSelected ? Color.accentColor.opacity(0.48) : Color.clear,
              lineWidth: 1,
            )
        }
    }
    .buttonStyle(.plain)
    .help(String(localized: position.displayName))
    .accessibilityLabel(Text(position.displayName))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func symbolName(for position: HUDPosition) -> String {
    switch position {
    case .topLeading: "arrow.up.left"
    case .top: "arrow.up"
    case .topTrailing: "arrow.up.right"
    case .leading: "arrow.left"
    case .center: "circle.fill"
    case .trailing: "arrow.right"
    case .bottomLeading: "arrow.down.left"
    case .bottom: "arrow.down"
    case .bottomTrailing: "arrow.down.right"
    }
  }

}

// MARK: - AppMinimumSizeRow

private struct AppMinimumSizeRow: View {

  // MARK: Internal

  let row: AppMinimumSizesFeature.Row
  let isMeasuring: Bool
  let showsNoWindowNote: Bool
  let onCommit: (_ minWidth: Int?, _ minHeight: Int?) -> Void
  let onCaptureCurrentSize: () -> Void
  let onRemove: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        appLabel
        Spacer()
        dimensionFields
        captureButton
        removeButton
      }
      if showsNoWindowNote {
        Text("Open a window for this app to capture its current size.")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .onChange(of: row.minWidth, initial: true) { _, newValue in
      widthText = Self.formatDimension(newValue)
    }
    .onChange(of: row.minHeight, initial: true) { _, newValue in
      heightText = Self.formatDimension(newValue)
    }
    .onChange(of: focusedField) { previous, current in
      if previous != nil, current != previous {
        commitDimensions()
      }
    }
  }

  // MARK: Private

  private enum Field: Hashable {
    case width
    case height
  }

  @State private var widthText = ""
  @State private var heightText = ""
  @FocusState private var focusedField: Field?

  private var appLabel: some View {
    HStack(spacing: 10) {
      AppIcon(bundleIdentifier: row.app.bundleIdentifier, iconPath: row.app.iconPath)
        .frame(width: 22, height: 22)
      VStack(alignment: .leading, spacing: 2) {
        Text(row.app.name)
          .font(.body)
        if row.app.name != row.app.bundleIdentifier {
          Text(row.app.bundleIdentifier)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    }
  }

  private var dimensionFields: some View {
    HStack(spacing: 4) {
      Text("W")
        .font(.caption)
        .foregroundStyle(.secondary)
      TextField(text: $widthText, prompt: Text("Auto")) {
        Text("Minimum width in points")
      }
      .labelsHidden()
      .textFieldStyle(.roundedBorder)
      .monospacedDigit()
      .multilineTextAlignment(.trailing)
      .frame(width: 62)
      .focused($focusedField, equals: .width)
      .onSubmit(commitDimensions)
      Text("×")
        .font(.caption)
        .foregroundStyle(.secondary)
      Text("H")
        .font(.caption)
        .foregroundStyle(.secondary)
      TextField(text: $heightText, prompt: Text("Auto")) {
        Text("Minimum height in points")
      }
      .labelsHidden()
      .textFieldStyle(.roundedBorder)
      .monospacedDigit()
      .multilineTextAlignment(.trailing)
      .frame(width: 62)
      .focused($focusedField, equals: .height)
      .onSubmit(commitDimensions)
      Text("px")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }

  private var captureButton: some View {
    Button(action: onCaptureCurrentSize) {
      if isMeasuring {
        ProgressView()
          .controlSize(.small)
      } else {
        Text("Use Current Size")
      }
    }
    .buttonStyle(.bordered)
    .controlSize(.small)
    .disabled(isMeasuring)
  }

  private var removeButton: some View {
    Button(role: .destructive, action: onRemove) {
      Image(systemName: "minus.circle.fill")
        .foregroundStyle(.red)
    }
    .buttonStyle(.borderless)
  }

  private static func parseDimension(_ raw: String) -> Int? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let value = Int(trimmed), value > 0 else { return nil }
    return value
  }

  private static func formatDimension(_ value: Int?) -> String {
    guard let value else { return "" }
    return "\(value)"
  }

  private func commitDimensions() {
    let parsedWidth = Self.parseDimension(widthText)
    let parsedHeight = Self.parseDimension(heightText)
    widthText = Self.formatDimension(parsedWidth)
    heightText = Self.formatDimension(parsedHeight)
    if parsedWidth != row.minWidth || parsedHeight != row.minHeight {
      onCommit(parsedWidth, parsedHeight)
    }
  }

}
