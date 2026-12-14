<!-- LANGUAGE-LINKS:START -->
[English](README.md) · [한국어](docs/ko/README.md) · [日本語](docs/ja/README.md) · [简体中文](docs/zh-Hans/README.md) · [繁體中文](docs/zh-Hant/README.md)
<!-- LANGUAGE-LINKS:END -->

# Tatami <img src="Resources/Marketing/app-icon.png" align="right" height="128" />

[![Latest release](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest)
[![Download](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
[![License: AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](LICENSE)

A macOS workspace manager with BSP window tiling.

*Tatami* (畳) are traditional Japanese floor mats, fitted together to cover a room.
Tatami brings that idea to your Mac, fitting windows together into a workspace.

Tatami groups your apps into virtual workspaces you switch between with a
keystroke or a configurable trackpad gesture, and tiles their windows
automatically with a binary space partitioning (BSP) engine. No SIP changes and no shell
scripting required.

## See Tatami in action

[![Make room for the whole workflow.](web/tour.jpg)](https://tatami.pangmo5.dev/#demo)

**[Watch the complete workflow](https://tatami.pangmo5.dev/#demo)**: design, write,
review, borrow a follow-up, automate a focus session, and adapt to a second display.
Real Tatami window management; demo apps and sample content. The displayed
shortcuts are this demo's configured bindings.

<details>
<summary>Settings and Guided Setup screenshots</summary>

<p align="center">
  <img src="Resources/Marketing/screenshots/overview.png" alt="Tatami Guided Setup, profile and workspace settings, and a scratchpad borrowed beside a tiled workspace." width="100%" />
</p>

<p align="center"><sub>Full size:
<a href="Resources/Marketing/screenshots/guided-setup.png">Guided Setup</a> ·
<a href="Resources/Marketing/screenshots/workspaces.png">Workspaces</a> ·
<a href="Resources/Marketing/screenshots/borrow.png">Borrow</a></sub></p>

</details>

## Why Tatami?

When a task spans several apps, finding and arranging its windows becomes work of its
own. Tatami keeps those apps and their layout together in a workspace you can return to.

- Give writing, coding, or reviewing its own workspace. Automatic BSP tiling makes room as windows open. Return to the apps and layout you left, ready to pick up the task.
- Workspace switching and window focus stay responsive during project builds and other CPU-heavy work.
- Borrow a reference or conversation workspace beside the current task, or keep a window visible with Always on Top. Borrowed layout changes stay with the workspace when you return it. Shared Apps can keep an always-on-top window with you across workspaces.
- Configure workspaces and shortcuts in native settings. Go further with display-aware profiles, TOML, the CLI, and hooks. Each gives you another way to control the same workspaces.

## Why I built Tatami

Before building Tatami, I went back and forth between yabai, AeroSpace, and FlashSpace +
Rectangle, looking for a setup that suited me. I loved yabai's speed and capabilities,
but some features I wanted involved partially disabling SIP. AeroSpace's workspace
behavior at the time did not fit how heavily I used Mission Control. I liked how
FlashSpace combined app hiding with virtual workspaces whose apps were assigned in
advance. I used Rectangle for window arrangement.

I [contributed to
FlashSpace](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5)
and [proposed](https://github.com/wojciech-kulik/FlashSpace/discussions/9) connecting
window layouts to its workspaces. The maintainer chose to keep workspace management
focused and leave tiling to other tools. I respected that direction, but kept wanting to
explore how workspaces and window management could work together in one app.

I wanted powerful workspace and window controls that felt fast and responsive, while
keeping Mission Control in my daily workflow. Tatami grew from that wish: apps, layouts,
displays, and automation that work together, with native settings and no SIP changes.

## Features

### Workspaces

<a href="https://tatami.pangmo5.dev/#demo-workspaces" title="Watch video"><img align="right" src="web/workspaces.jpg" alt="Move between tasks" width="160" /></a>

- **Virtual workspaces:** Group apps with per-workspace assignments.
- **Flexible switching:** Use a hotkey, trackpad gesture, or recent-workspace action.
- **Configurable gestures:** Bind every direction of a three- or four-finger swipe to any shortcut action, including profile- and workspace-specific commands.
- **One key per workspace:** Hold the switch, assign, or borrow modifier with a **key equivalent**. The same keys also drive recent, next, and previous targets, while any action can take an explicit override.
- **Optional switching behaviors:** Enable loop-around, skip-empty, or follow-app-focus.
- **Auto-open:** Launch assigned apps when a workspace activates and reopen them on re-entry if their window was closed.
- **Per-display workspaces:** Pin a workspace to a display or have dynamic workspaces open under the mouse. Each display keeps its own active and recent workspace across relaunches, while next/previous and recent navigation can independently stay local or span every display.
- **Workspace chains:** Link an ordered set of workspaces inside a profile. Switching to any member restores available companions in chain priority, honoring connected display pins and Chain Dynamic placement while focus stays with the workspace you chose.
- **Cross-display control:** Jump focus between displays or move the focused app to another workspace.
- **Shared apps:** Add apps that should join every workspace.
- **Selection priority:** Apps registered in several workspaces follow the workspace you explicitly select, even across displays. Other windows stay in their workspace; an emptied display uses its own history.

<br clear="right" />

### Window tiling (BSP)

<a href="https://tatami.pangmo5.dev/#demo-tiling" title="Watch video"><img align="right" src="web/tiling.jpg" alt="Let new windows find their place" width="160" /></a>

- **Automatic BSP layout:** Insert new windows beside the current insertion target or focused tile. Use the shallowest tile when neither is available.
- **Stack Groups:** Group related or multi-window apps in a workspace so their tiled windows share a single tile and flip in place without shrinking the layout, with group colors shown in the window switcher ([watch demo](https://tatami.pangmo5.dev/#demo-stack-groups)).
- **Window corner markers:** Optional corner badges identify stacked, shared, borrowed, always-on-top, and zoomed windows at a glance.
- **Keyboard operations:** With the recommended bindings, use `ctrl + alt` with `h`, `j`, `k`, or `l` to focus, arrow keys to swap, and `=` or `-` to grow or shrink the focused tile.
- **Interactive window switching:** Tap the window-switch shortcut for an immediate switch, or hold its modifier for a compact app / window switcher. It stays scoped to the display under the pointer, can include Shared Apps, shows each window's current state, and lets you choose the exact target with the keyboard or pointer.
- **Zoom and splits:** Fill the workspace with one window or toggle split orientation.
- Rotate or mirror the layout in the editor. **Balance** evens out rows and columns while keeping your splits. **Reset Layout** rebuilds the splits in the current tile order. Both keep stacks together.
- **Drag editing:** Swap or re-insert a window with a live placement preview. Manual edge resizing synchronizes back into the tree.
- **Persistent layouts:** Keep each workspace's tree and ratios across workspace switches, relaunches, and system sleep.
- **Configurable spacing:** Set inner and outer gaps.

<br clear="right" />

### Profiles

<a href="https://tatami.pangmo5.dev/#demo-profiles" title="Watch video"><img align="right" src="web/profiles.jpg" alt="Switch the complete setup" width="160" /></a>

- **Independent profiles:** Group workspaces and switch the whole set at once. Each profile keeps its own workspaces, app assignments, and shortcuts.
- **Fast profile switching:** Switch by hotkey or from the menu bar. Every display re-tiles for the new profile, and Tatami returns to the right profile after relaunch.
- **Display-aware activation:** Auto-activate a profile by monitor count or by specific displays being connected or disconnected. Tatami warns when rules overlap at the same priority.
- **Profile identity:** Give each profile an SF Symbol shown in the sidebar, menu bar, and profile-switch feedback.
- **Reuse an existing setup:** **Copy from** and **Duplicate** share one preview where you keep or skip each workspace, app, setting, and saved layout before anything changes.

<br clear="right" />

### Borrow: compose two workspaces

<a href="https://tatami.pangmo5.dev/#demo-borrow" title="Watch video"><img align="right" src="web/borrow.jpg" alt="Bring a conversation alongside" width="160" /></a>

- **Side-by-side composition:** Pull another workspace beside the current one, dock it to any screen edge, and tile both blocks independently. Windows cannot cross the boundary.
- **Live and bidirectional:** The borrowed block is the real workspace, so edits persist back to it.
- **Directional placement:** Press the borrow modifier with a workspace key, then use `h`, `j`, `k`, `l`, or an arrow. You can also set a default edge and size globally or per workspace.
- **Cross-boundary focus and switching:** Directional focus and MFF move between blocks. Host and borrowed tiled windows share one app / window switching order until the borrowed workspace is returned. Activating a borrowed workspace switches to it fully, borrowing it again returns it by default, and `esc` cancels placement.
- **Visible ownership:** Borrowed windows show the borrowed workspace's icon.
- **Scratchpads:** Borrow-only workspaces stay out of regular switching, never activate alone, and auto-open their apps when summoned.
- **Summon here:** By default, calling an open scratchpad from another display moves its existing block to the pointer display and restores its previous host. Turn this off in Settings to keep its current placement.

<br clear="right" />

### Always on Top

<a href="https://tatami.pangmo5.dev/#demo-shared" title="Watch video"><img align="right" src="web/shared.jpg" alt="One status window across tasks" width="160" /></a>

- **Per-workspace or shared:** Keep an app on top in one workspace or add it to Shared Apps to keep it on top everywhere.
- **No SIP changes:** Tatami uses always-on-top ScreenCaptureKit mirrors, then hands you the real window when you interact with it.
- **Predictable stacking:** Multiple always-on-top windows stack by focus recency. This requires Screen Recording permission.
- **Leave As Is:** Keep an app as a workspace member for auto-open, focus, focus-follows-mouse, and window switching while preserving its current position and size. This mode needs no mirroring or Screen Recording.

<br clear="right" />

### Focus & cursor

<a href="https://tatami.pangmo5.dev/#demo-focus" title="Watch video"><img align="right" src="web/focus.jpg" alt="Focus follows your intent" width="160" /></a>

- **Two explicit focus models:** Focus-follows-mouse gives the window under the pointer keyboard focus. Mouse-follows-focus moves the pointer after Tatami changes windows, including switching to Always on Top, Shared Always on Top, or Leave As Is windows.
- **Close-window refocus:** Return to the most recently used remaining window.
- **Cursor control:** Optionally hide the cursor during a workspace switch.

<br clear="right" />

### Interface & config

<a href="https://tatami.pangmo5.dev/#demo-cli" title="Watch video"><img align="right" src="web/cli.jpg" alt="Build a focus session with the CLI" width="160" /></a>

- **Five interface languages:** Use Tatami in English, Korean, Japanese, Simplified Chinese, or Traditional Chinese, following your macOS app-language preference.
- **Customizable menu bar:** Show the active workspace icon or name and, when relevant, the active profile icon or name.
- **Adaptive on-screen feedback:** Compact spring feedback confirms workspace, profile, Always on Top, membership, layout, and Borrow actions on the display they affect. Choose one of nine positions and three sizes, or mirror the same localized payload to another surface with a HUD hook.
- **Workspace icons:** Choose a per-workspace SF Symbol.
- **Native settings:** Configure Tatami in SwiftUI.
- **Settings search:** Press Command-F in Settings to find a control by its name, description, configured shortcut, or abbreviations such as FFM and MFF. Select a result to reveal and highlight it.
- **skhd-style shortcuts:** For example, `ctrl + alt - h`.
- **Plain TOML:** Edit `~/.config/tatami/config.toml` with XDG support and live reloads.
- **Native hook editor:** Add, edit, delete, enable, or disable lifecycle and action-feedback hooks in **Settings → Hooks**, including their executable, argv, environment, working directory, and timeout.
- **Scriptable CLI:** Use domain commands such as `tatami workspace activate <workspace>` and `tatami workspace list`.
- **Update channels** let you stay on stable releases or opt in to Nightly previews through Sparkle.

<br clear="right" />

### Guided setup

<a href="https://tatami.pangmo5.dev/#demo-guided-setup" title="Watch video"><img align="right" src="web/guided-setup.jpg" alt="Learn by doing" width="160" /></a>

- **Learn with your own apps:** Watch the interactive Welcome walkthrough first, then build workspaces around the tasks you move between. With your permission, Tatami gathers apps onto each display's managed Desktop and guides you through live exercises on your Mac.
- **Built from this Mac:** Pick your frequent apps and workflow tags, let Guided Setup inspect open windows and connected displays, or group apps by hand.
- **Optional AI planning:** Generate a task-oriented proposal directly from a local coding agent (Codex, Claude Code, Antigravity), copy and paste a prompt with any external AI, or use on-device Apple Intelligence on supported Macs. AI output remains a proposal until you apply it.
- **Live practice on your Mac:** Step through animated previews and hands-on lessons for tiling, Stack Groups, drag-to-place and swap, focus and mouse behavior, Borrow, scratchpads, and window rules. Unconfigured features stay non-destructive with animated overviews.
- **Draft first, apply when ready:** Practice and adjust your draft before saving to `config.toml`, or confirm before switching into live practice. Reopen Guided Setup any time from **Settings → General**.

<br clear="right" />

## Requirements

- macOS 14.0 or later
- Accessibility permission
  (System Settings → Privacy & Security → Accessibility)
- Screen Recording permission, only if you use Always on Top. Those windows'
  always-on-top mirrors are ScreenCaptureKit captures
  (System Settings → Privacy & Security → Screen Recording)

## Installation

### Homebrew

```sh
brew install --cask pangmo5/tap/tatami
```

Or download the signed & notarized `.dmg` from the
[latest release](https://github.com/PangMo5/Tatami/releases/latest). Each
release also links its exact corresponding source archive.

### Update channels

Homebrew and the main download both install the stable release. To try
upcoming changes in the same signed app, open **Settings → General → Updates**
and choose **Nightly** under **Update channel**. Both channels offer newer
stable releases. Switching back to **Stable** stops preview updates and keeps
your current build until a newer stable release is available.

### Build from source

Use Xcode 27.2 with its Swift 6.4 toolchain. The app runs on macOS
14 or later; its runtime requirement is separate from the tools needed to build it.

```sh
mise install
make run
make test
```

`make build` creates `.build/app/debug/Tatami.app` without launching it. Local
builds use an Apple Development signing identity to preserve permission grants
across rebuilds. Set `CODESIGN_IDENTITY` in `.mise.local.toml` to select a specific
certificate. Open `Package.swift` in Xcode to browse the package.

## Configuration and automation

### Configuration

Settings live in `~/.config/tatami/config.toml`, grouped into tables such as
`[settings.layout]`, `[settings.focus]`, `[settings.gestures]`,
`[settings.shortcuts]`, and so on. Workspaces, their app assignments, and
shared apps are stored in the same file. Lifecycle hooks can be managed in
**Settings → Hooks** or as `[[hooks]]` entries in the file. The GUI keeps the
executable and each argv value separate rather than treating `command` as a
shell string. Edits made in the app or by hand are picked up live.

See [docs/CONFIGURATION.md](docs/CONFIGURATION.md) for the full reference:
every key, its default, and the shortcut syntax.

For app-specific window behavior, including floating meeting controls and
Picture-in-Picture across workspace switches, see
[Troubleshooting](docs/TROUBLESHOOTING.md).

### Command line

Tatami ships a `tatami` CLI inside the app bundle. Install it from
**Settings → General → Command Line → Install**. This symlinks `tatami` into
`/usr/local/bin` (you'll be asked for your password once). Then:

```sh
tatami workspace list
tatami workspace activate "Browser"
tatami profile activate "Dual"
tatami window focus left
tatami layout balance
```

The CLI covers profile/workspace management, hook inspection, stable JSON
output, and the same focus, layout, app, tiling, cycling, and Borrow commands
available to trackpad gestures, organized under domain subcommands. Tatami must
be running.

Read the [full CLI reference](docs/CLI.md), or view its live web rendering on
[tatami.pangmo5.dev](https://tatami.pangmo5.dev/cli.html).

> [!NOTE]
> Tatami manages **one ordinary macOS Desktop per monitor**. Its workspaces switch apps and layouts inside that Desktop. You can still use other macOS Desktops and native fullscreen; explicitly calling a Tatami workspace returns its target monitor to the managed Desktop.

## Tech stack

- **Swift Package Manager:** Product builds, dependencies, and tests
- **The Composable Architecture (TCA):** App architecture
- **swift-sharing:** Cross-feature state sharing
- **swift-collections:** Ordered sets, dictionaries, and deques on tiling hot paths
- **swift-toml:** Config persistence
- **swift-subprocess:** Cancellable, bounded hook execution
- **swift-yyjson:** Fast JSON for the layout store and CLI protocol
- **Magnet:** Carbon-based global hotkeys
- **SFSafeSymbols:** Type-safe SF Symbol catalog
- **Sparkle:** App updates

## Acknowledgements

Tatami is inspired by [FlashSpace] by Wojciech Kulik (the virtual
workspace-switching concept) and [yabai] by koekeishiya (the window-tiling
model). See [NOTICE.md](NOTICE.md) for attribution and
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for dependency licenses.

## Support development

If you find Tatami useful, you can support its development with a coffee.

<a href="https://buymeacoffee.com/pangmo5"><img src="https://pangmo5.dev/buy-me-a-coffee.png" alt="Support development on Buy Me a Coffee" width="144"></a>

## License

[AGPL-3.0-only](LICENSE).

[FlashSpace]: https://github.com/wojciech-kulik/FlashSpace
[yabai]: https://github.com/koekeishiya/yabai
