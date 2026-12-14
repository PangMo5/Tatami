// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import Dependencies
import DependenciesMacros
import SwiftUI

// MARK: - WhatsNewClient

/// One-time "What's New" window shown on the first launch after an update.
/// Keeps the release's main feature highlights scannable, with the full
/// bundled changelog one click away.
///
/// Gated on the bundle version vs the last version that showed notes
/// (UserDefaults, app-local state — deliberately not in the dotfiles
/// config). Fresh installs record the version silently: nothing was
/// migrated, so there is nothing to explain.
@DependencyClient
struct WhatsNewClient: Sendable {
  /// Show the post-update notes when the app version changed since the
  /// last launch. `hasExistingConfig` distinguishes an update (show) from
  /// a fresh install (record only).
  var showIfNeeded: @Sendable (_ hasExistingConfig: Bool) async -> Void
}

// MARK: DependencyKey

extension WhatsNewClient: DependencyKey {
  static let liveValue = WhatsNewClient { hasExistingConfig in
    await WhatsNewController.shared.showIfNeeded(hasExistingConfig: hasExistingConfig)
  }

  static let testValue = WhatsNewClient(showIfNeeded: { _ in })
  static let previewValue = testValue
}

extension DependencyValues {
  var whatsNew: WhatsNewClient {
    get { self[WhatsNewClient.self] }
    set { self[WhatsNewClient.self] = newValue }
  }
}

// MARK: - WhatsNewController

@MainActor
private final class WhatsNewController: NSObject, NSWindowDelegate {

  // MARK: Internal

  static let shared = WhatsNewController()

  func windowWillClose(_ notification: Notification) {
    // Both the red close button and Done must release the hosting view.
    guard let closing = notification.object as? NSWindow, closing === window else { return }
    window = nil
  }

  func showIfNeeded(hasExistingConfig: Bool) {
    // A preview build may share the next stable release's marketing version.
    // Leave the stable history intact, regardless of the selected update channel.
    let info = Bundle.main.infoDictionary
    guard
      info?["TatamiBuildChannel"] as? String != UpdateChannel.nightly.rawValue,
      let current = info?["CFBundleShortVersionString"] as? String,
      !current.isEmpty
    else { return }
    let lastShown = UserDefaults.standard.string(forKey: Self.lastShownKey)
    guard lastShown != current else { return }
    UserDefaults.standard.set(current, forKey: Self.lastShownKey)
    // Fresh install: no migrated config, nothing to explain.
    guard hasExistingConfig else { return }
    // Patch releases share their minor's feature wave — someone who saw
    // 1.4.0's window must not get the identical one again on 1.4.1.
    if let lastShown, majorMinor(lastShown) == majorMinor(current) {
      return
    }

    let window = NSWindow(
      contentRect: .zero,
      styleMask: [.titled, .closable, .fullSizeContentView],
      backing: .buffered,
      defer: false,
    )
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.level = .floating
    window.contentView = NSHostingView(
      rootView: WhatsNewView(version: current, onDone: { [weak window] in window?.close() })
    )
    window.setContentSize(WhatsNewView.size)
    window.center()
    self.window = window
    // LSUIElement app: bring the notes forward explicitly.
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  // MARK: Private

  private static let lastShownKey = "whatsNew.lastShownVersion"

  private var window: NSWindow?

  /// "1.3.1" → "1.3" — the granularity at which What's New content exists.
  private func majorMinor(_ version: String) -> String {
    version.split(separator: ".").prefix(2).joined(separator: ".")
  }

}

// MARK: - WhatsNewView

/// Notes for the *current* release — update alongside each version whose
/// changes deserve a first-launch heads-up.
private struct WhatsNewView: View {

  // MARK: Internal

  static let size = NSSize(width: 540, height: 380)

  let version: String
  let onDone: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          VStack(alignment: .leading, spacing: 4) {
            Text("What's New in Tatami \(version)")
              .font(.title.weight(.semibold))
            Text("Switching workspaces is faster, and tiling feels more responsive during long sessions.")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }

          // MARK: Feature highlights
          VStack(alignment: .leading, spacing: 14) {
            Label("Highlights", systemImage: "sparkles")
              .font(.headline)

            item(
              icon: "equal.circle",
              title: "Balance or Reset Your Layout",
              detail: "Your Balance Layout shortcut evens out rows and columns while keeping splits and stacks. Assign Reset Layout in Settings → Tiling to rebuild the arrangement.",
            )
            item(
              icon: "arrow.up.left.and.arrow.down.right",
              title: "More Reliable Window Resizing",
              detail: "Windows return to their tiles more reliably after you zoom them in macOS or drag an outer edge. Drag a shared edge to adjust the split.",
            )
            item(
              icon: "moon.stars",
              title: "Try Nightly Builds",
              detail: "Stable is still the default. Choose Nightly in Settings → General → Updates to try experimental builds.",
            )
          }
          .padding(.horizontal, 6)
        }
      }

      HStack {
        Button("View Full Changelog…") { showChangelog = true }
        Spacer()
        Button("Done", action: onDone)
          .keyboardShortcut(.defaultAction)
      }
    }
    .padding(22)
    .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    .sheet(isPresented: $showChangelog) {
      ChangelogView()
    }
  }

  // MARK: Private

  @State private var showChangelog = false

  private func item(
    icon: String,
    title: LocalizedStringResource,
    detail: LocalizedStringResource,
  ) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon)
        .font(.title3)
        .foregroundStyle(.tint)
        .frame(width: 22)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.headline)
        Text(detail)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

}
