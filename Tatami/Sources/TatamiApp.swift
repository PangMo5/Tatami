// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Darwin
import SwiftUI
import TatamiKit

// MARK: - TatamiApp

@main
struct TatamiApp: App {

  // MARK: Lifecycle

  init() {
    Self.applyProcessPathOverrides()
    _appStore = State(initialValue: Store(initialState: AppFeature.State()) {
      AppFeature()
    })
  }

  // MARK: Internal

  var body: some Scene {
    MenuBarExtra {
      MenuBarContentView(store: appStore)
    } label: {
      MenuBarLabel(store: appStore)
    }
    .menuBarExtraStyle(.menu)

    Window("Tatami", id: "main") {
      AppRootView(store: appStore)
        .regularWhileOpen(id: "main", coordinator: windowActivation)
    }
    .defaultSize(width: 1040, height: 720)
    .windowResizability(.contentMinSize)
    .opensOnlyOnRequest()
    .commands {
      // Standard ⌘, opens the main Tatami window (the Workspaces / Settings /
      // About tab view).
      CommandGroup(replacing: .appSettings) {
        OpenSettingsButton()
      }
    }

    Window("Guided Setup", id: "onboarding") {
      OnboardingView(
        store: appStore.scope(state: \.onboarding, action: \.onboarding),
        activation: appStore.scope(state: \.activation, action: \.activation),
      )
      .regularWhileOpen(id: "onboarding", coordinator: windowActivation)
    }
    .defaultSize(width: 1240, height: 872)
    .windowResizability(.contentMinSize)
    .opensOnlyOnRequest()
  }

  // MARK: Private

  @NSApplicationDelegateAdaptor(ConfigTerminationDelegate.self) private var appDelegate

  @State private var appStore: StoreOf<AppFeature>

  @State private var windowActivation = WindowActivationCoordinator()

  /// Development-only launch isolation used by side-by-side builds. Applying
  /// these before `AppFeature.State` is constructed keeps both the config and
  /// CLI socket away from an installed Tatami instance.
  private static func applyProcessPathOverrides() {
    let arguments = CommandLine.arguments
    for (flag, environmentKey) in [
      ("--tatami-config-home", "XDG_CONFIG_HOME"),
      ("--tatami-socket-path", "TATAMI_SOCKET_PATH"),
    ] {
      guard
        let index = arguments.firstIndex(of: flag),
        arguments.indices.contains(index + 1),
        arguments[index + 1].hasPrefix("/")
      else { continue }
      setenv(environmentKey, arguments[index + 1], 1)
    }
  }

}

// MARK: - Explicit window presentation

extension Scene {
  /// Settings and Guided Setup are requested by UI or the onboarding reducer;
  /// they must not activate another native Space just because Tatami starts.
  fileprivate func opensOnlyOnRequest() -> some Scene {
    // SceneBuilder has no buildEither. Its public availability bridge keeps
    // this OS-specific modifier branch behind one stable scene type.
    var scene = SceneBuilder.buildLimitedAvailability(self)
    if #available(macOS 15.0, *) {
      scene = SceneBuilder.buildLimitedAvailability(
        defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled)
      )
    }
    return SceneBuilder.buildOptional(scene)
  }
}

// MARK: - WindowActivationCoordinator

@MainActor
private final class WindowActivationCoordinator {

  // MARK: Lifecycle

  init() {
    beginMenuBarActivity()
  }

  // MARK: Internal

  func appeared(_ id: String) {
    visibleWindowIDs.insert(id)
    endMenuBarActivity()
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
  }

  func disappeared(_ id: String) {
    visibleWindowIDs.remove(id)
    if visibleWindowIDs.isEmpty {
      NSApp.setActivationPolicy(.accessory)
      beginMenuBarActivity()
    }
  }

  // MARK: Private

  private var visibleWindowIDs = Set<String>()
  private var menuBarActivity: NSObjectProtocol?

  /// An LSUIElement app with no visible window is otherwise a strong App Nap
  /// candidate. Tatami is still an interactive window manager in that state:
  /// global hotkeys and gestures are user-requested work that must begin
  /// promptly. Keep only the menu-bar-only lifetime classified as
  /// user-initiated, while allowing the Mac itself to idle-sleep normally.
  private func beginMenuBarActivity() {
    guard menuBarActivity == nil else { return }
    menuBarActivity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep,
      reason: "Tatami is waiting for interactive window-management commands",
    )
  }

  private func endMenuBarActivity() {
    guard let menuBarActivity else { return }
    ProcessInfo.processInfo.endActivity(menuBarActivity)
    self.menuBarActivity = nil
  }

}

// MARK: - RegularWhileOpen

private struct RegularWhileOpen: ViewModifier {
  let id: String
  let coordinator: WindowActivationCoordinator

  func body(content: Content) -> some View {
    content
      .onAppear { coordinator.appeared(id) }
      .onDisappear { coordinator.disappeared(id) }
  }
}

extension View {
  fileprivate func regularWhileOpen(
    id: String,
    coordinator: WindowActivationCoordinator,
  ) -> some View {
    modifier(RegularWhileOpen(id: id, coordinator: coordinator))
  }
}

// MARK: - OpenSettingsButton

/// Opens the main window. A dedicated view so it can read the `openWindow`
/// environment action from inside `.commands`.
private struct OpenSettingsButton: View {
  var body: some View {
    Button("Settings…") {
      openWindow(id: "main")
      NSApp.activate(ignoringOtherApps: true)
    }
    .keyboardShortcut(",", modifiers: .command)
  }

  @Environment(\.openWindow) private var openWindow
}

// MARK: - ConfigTerminationDelegate

@MainActor
private final class ConfigTerminationDelegate: NSObject, NSApplicationDelegate {

  // MARK: Internal

  func applicationShouldSaveSecureApplicationState(_: NSApplication) -> Bool {
    false
  }

  func applicationShouldRestoreSecureApplicationState(_: NSApplication) -> Bool {
    false
  }

  func applicationDidFinishLaunching(_: Notification) {
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(requestRelaunch),
      name: .tatamiRelaunchRequested,
      object: nil,
    )
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if readyToRelaunch {
      return .terminateNow
    }
    guard !isCheckingWrites else { return .terminateLater }
    isCheckingWrites = true
    Task {
      let shouldQuit = await confirmQuitAfterFlushing()
      isCheckingWrites = false
      sender.reply(toApplicationShouldTerminate: shouldQuit)
    }
    return .terminateLater
  }

  // MARK: Private

  private var isCheckingWrites = false
  private var readyToRelaunch = false

  @objc
  private func requestRelaunch() {
    guard !isCheckingWrites, !readyToRelaunch else { return }
    isCheckingWrites = true
    Task {
      defer { isCheckingWrites = false }
      guard await confirmQuitAfterFlushing() else { return }
      do {
        try startRelaunchProcess()
        readyToRelaunch = true
        NSApp.terminate(nil)
      } catch {
        let alert = NSAlert()
        alert.messageText = String(localized: "Could not reopen Tatami")
        alert.informativeText = error.localizedDescription
        alert.runModal()
      }
    }
  }

  private func confirmQuitAfterFlushing() async -> Bool {
    guard let failure = await flushConfigurationWrites() else { return true }
    let alert = NSAlert()
    alert.messageText = String(localized: "Configuration could not be saved")
    alert.informativeText = failure
    alert.addButton(withTitle: String(localized: "Keep Tatami Open"))
    alert.addButton(withTitle: String(localized: "Quit Without Saving"))
    return alert.runModal() == .alertSecondButtonReturn
  }

  private func startRelaunchProcess() throws {
    // The replacement must see flushed config and a free CLI socket. The
    // independent helper observes exit before launching the same app.
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = [
      "-c",
      """
      remaining=100
      while kill -0 "$1" 2>/dev/null; do
        [ "$remaining" -gt 0 ] || exit 1
        remaining=$((remaining - 1))
        /bin/sleep 0.05
      done
      shift
      exec /usr/bin/open -n "$@"
      """,
      "tatami-relaunch",
      String(getpid()),
      Bundle.main.bundlePath,
    ]
    let launchArguments = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
    if !launchArguments.isEmpty {
      process.arguments?.append("--args")
      process.arguments?.append(contentsOf: launchArguments)
    }
    try process.run()
  }

}
