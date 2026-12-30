<!-- LANGUAGE-LINKS:START -->
[English](README.md) · [한국어](docs/ko/README.md) · [日本語](docs/ja/README.md) · [简体中文](docs/zh-Hans/README.md) · [繁體中文](docs/zh-Hant/README.md)
<!-- LANGUAGE-LINKS:END -->

# Tatami <img src="Resources/Marketing/app-icon.png" align="right" height="128" />

[![Latest release](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest)
[![Download](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
[![License: AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](LICENSE)

A native macOS workspace manager with automatic BSP window tiling.

Bring back your editor, terminal, and preview with one shortcut. Need to check a message? Borrow chat alongside them.

A workspace remembers how its windows fit together. The name comes from *tatami* (畳), the mats that fit together to cover a room. Use keyboard shortcuts or trackpad gestures. Mission Control stays available with System Integrity Protection (SIP) on.

## See Tatami in action

[![Borrow chat, edit a poster, and return from review](web/tour.jpg)](https://tatami.pangmo5.dev/#demo)

New to Tatami? [Set up your first workspace with AI](https://tatami.pangmo5.dev/#demo-ai-start) or [browse demos by task](https://tatami.pangmo5.dev/#workspaces). Open **Steps and shortcuts** under a video to jump to a specific action.

Recorded with Tatami in a macOS VM. The apps, content, and key bindings are examples.

<details>
<summary>Settings and Guided Setup screenshots</summary>

<p align="center">
  <img src="Resources/Marketing/screenshots/overview.png" alt="Tatami settings, a borrowed notepad, and the workspace draft in Guided Setup." width="100%" />
</p>

<p align="center"><sub><a href="Resources/Marketing/screenshots/welcome.png">Welcome preview</a> ·
<a href="Resources/Marketing/screenshots/guided-setup.png">Guided Setup</a> ·
<a href="Resources/Marketing/screenshots/workspaces.png">Workspaces</a> ·
<a href="Resources/Marketing/screenshots/borrow.png">Borrow</a></sub></p>

</details>

## Why Tatami?

Give your editor a workspace of its own. If you switch between two browsers, put them in a Stack Group so each gets the full tile. If you need to see a preview as you write, put it beside the editor.

Use the same browser for research and code review? Assign it to both workspaces. If you only need it for a quick check, borrow its workspace and send it back when you’re done.

Give each workspace one key. In the demo, `3` means Chat. The modifiers tell Tatami what to do.

| Action | Demo shortcut | What changes |
| --- | --- | --- |
| Switch | `⌃⌥⇧3` | Open Chat and its layout. |
| Borrow | `⌃⌥⌘3` | Use Chat alongside your editor, then return it. |
| Assign | `⌥⇧⌘3` | Add the focused app to Chat and switch there. It stays in its other workspaces. |

[Watch all three actions](https://tatami.pangmo5.dev/#demo-workspace-keys). Change the modifiers in **Settings → Workspace Keys**. If Borrow asks where to put a workspace, press an arrow key. [Shortcut reference](docs/CONFIGURATION.md#settingsshortcuts)

> [!NOTE]
> Tatami manages one macOS Desktop per display. A workspace changes the apps and layout on that Desktop. You can still visit other Desktops and use native fullscreen.
>
> When you leave that Desktop, Tatami pauses on that display and remembers its layout. Selecting a workspace explicitly brings its apps and Shared Apps back to the managed Desktop. Those apps may leave native fullscreen on that display. Switching focus automatically won’t do this.

## Why I built Tatami

I liked how fast yabai felt, but a few features I wanted required turning off parts of SIP. At the time I used Mission Control too often for AeroSpace to fit. I ended up using FlashSpace to switch groups of apps and Rectangle to arrange their windows.

While [contributing to FlashSpace](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5), I [proposed linking window layouts to workspaces](https://github.com/wojciech-kulik/FlashSpace/discussions/9). The maintainer wanted to leave tiling to other tools. I still wanted one shortcut to bring back both the apps and their arrangement. That’s why I built Tatami.

## Features

### Workspaces

<a href="https://tatami.pangmo5.dev/#demo-workspaces" title="Watch video"><img align="right" src="web/workspaces.jpg" alt="Switch tasks and back" width="160" /></a>

- **Apps for each task** · Use the same editor in both a coding workspace and a writing workspace. Each keeps its own layout.
- **Switching workspaces** · Use a shortcut or a trackpad gesture to change workspaces. You can also jump back to the one you just left.
- **Trackpad gestures** · Assign an action to each direction of a three- or four-finger swipe. A swipe can open a specific workspace or profile.
- **Custom shortcuts** · The same modifiers work with Recent, Next, and Previous. Set a custom shortcut for any action that needs one.
- **Switching preferences** · Wrap from the last workspace to the first, skip empty workspaces, or switch when you focus an app.
- **Auto-open** · Choose which apps open with a workspace. If you close an app’s window, Tatami can reopen it the next time you return.
- **Workspaces on each display** · Pin a workspace to a display or open it wherever the pointer is. Tatami remembers the active and recent workspace on each display after a restart. Choose whether Next and Previous stay on one display or span all of them. Recent has its own setting.
- **Workspace Chains** · Link workspaces in a profile. The one you choose keeps focus. The rest open in priority order on their pinned displays or the next available display.
- **Moving across displays** · Move keyboard focus to another display or send the active app to another workspace.
- **Shared Apps** · Keep apps such as a calendar available in every workspace.
- **One app on two displays** · If two workspaces use the same app, the one you explicitly select takes its windows. Other apps stay put. A display left empty uses its own workspace history.

<br clear="right" />

### Window tiling (BSP)

<a href="https://tatami.pangmo5.dev/#demo-tiling" title="Watch video"><img align="right" src="web/tiling.jpg" alt="Open one more window" width="160" /></a>

- **Automatic tiling (BSP)** · A new window splits the tile you marked for insertion or the focused tile. With neither available, Tatami chooses the tile with the fewest splits leading to it.
- **Stack Groups** · Put related windows in one tile, even across apps. Use the window switcher to flip between them. A shared color identifies the group. [Watch the example](https://tatami.pangmo5.dev/#demo-stack-groups)
- **Window markers** · Turn on corner badges to identify stacked, shared, borrowed, always-on-top, and zoomed windows.
- **Keyboard controls** · With the recommended shortcuts, hold `ctrl + alt`. Press `h`, `j`, `k`, or `l` to move focus, an arrow key to swap tiles, or `=` or `-` to resize the focused tile.
- **Window switcher** · Tap the shortcut to switch immediately. Hold the modifier to see the apps and windows on the display under the pointer. Check their status and choose one with the keyboard or pointer. You can include Shared Apps.
- **Zoom and split direction** · Enlarge one window to fill the workspace or change the direction of a split.
- **Layout editing** · Rotate or mirror the layout in the editor. **Balance Layout** evens out rows and columns while keeping your splits. **Reset Layout** rebuilds the splits in the current tile order. Both keep stacks together.
- **Drag to arrange** · Drop a title bar in the center of another tile to swap or near its edge to insert. Drag the divider to change the proportions.
- **Saved layouts** · Tatami remembers each workspace’s splits and proportions when you switch tasks, relaunch the app, or wake your Mac.
- **Spacing** · Set the gaps between tiles and the margins around them.

<br clear="right" />

### Profiles

<a href="https://tatami.pangmo5.dev/#demo-profiles" title="Watch video"><img align="right" src="web/profiles.jpg" alt="Switch profiles" width="160" /></a>

- **Separate setups** · Keep different workspaces, app assignments, and shortcuts for each profile. Switch the whole set at once.
- **Switching profiles** · Choose a profile in the menu bar or use its shortcut. Tatami arranges each display and remembers the profile when you relaunch.
- **Display rules** · Switch automatically based on the number of displays or when you connect or disconnect a particular monitor. Tatami warns you if rules with the same priority overlap.
- **Profile icons** · Choose an SF Symbol for the sidebar, menu bar, and notification that appears when you switch profiles.
- **Copy or duplicate** · Choose **Copy from…** or **Duplicate** to preview the result. Pick the workspaces, apps, settings, and saved layouts you want to keep before applying changes.

<br clear="right" />

### Borrow: compose two workspaces

<a href="https://tatami.pangmo5.dev/#demo-borrow" title="Watch video"><img align="right" src="web/borrow.jpg" alt="Borrow a conversation" width="160" /></a>

Borrow brings over the workspace’s tiled windows. Windows set to Always on Top or Leave As Is stay out. If the workspace is already open on another display, Tatami points you there. A Scratchpad can follow your pointer across displays.

- **Side by side** · Borrow a workspace along any edge of the screen. Each side keeps its own layout and its own windows.
- **Resizing borrowed windows** · Resize a tile in the borrowed workspace. It keeps the new proportions when you return it.
- **Placement** · If Borrow asks where to put the windows, release the modifiers. Press `h`, `j`, `k`, `l`, or an arrow key to pick a side. Press `esc` to cancel. You can set a default side and size for all workspaces or just one.
- **Moving between workspaces** · Use directional focus or pick a tiled window from the combined switcher. With Mouse Follows Focus on, the pointer moves too. Select the borrowed workspace to switch to it. By default, repeating the Borrow shortcut returns it instead.
- **Borrowed window icons** · Show the workspace icon on borrowed windows so you can tell the two groups apart.
- **Scratchpads** · Keep a checklist or terminal ready to borrow. Scratchpads stay out of normal workspace switching and only open alongside another workspace. Calling one opens its tiled apps.
- **Bring a scratchpad here** · By default, calling an open scratchpad from another display moves the same windows to the pointer and restores the previous layout on the first display. Turn this off to keep the scratchpad where it is.

<br clear="right" />

### Always on Top

<a href="https://tatami.pangmo5.dev/#demo-shared" title="Watch video"><img align="right" src="web/shared.jpg" alt="Keep a status window visible" width="160" /></a>

- **One workspace or all of them** · Keep a window on top in one workspace, or add the app to Shared Apps and keep it on top in all of them.
- **Screen Recording permission** · Tatami uses ScreenCaptureKit to show a live view of the window above other apps. Clicks and drags go to the real window. System Integrity Protection (SIP) stays on.
- **Window order** · If several windows are set to Always on Top, the one you used most recently appears in front.
- **Leave As Is** · Leave the window where you put it, at its current size. The app can still open with the workspace, take keyboard focus, respond to Focus Follows Mouse, and appear in the window switcher. This mode needs no screen capture.

<br clear="right" />

### Focus & cursor

<a href="https://tatami.pangmo5.dev/#demo-focus" title="Watch video"><img align="right" src="web/focus.jpg" alt="Focus and pointer" width="160" /></a>

- **Pointer and keyboard focus** · With Focus Follows Mouse (FFM), type in the window under the pointer. Mouse Follows Focus (MFF) moves the pointer when you switch windows, including Always on Top windows, shared or otherwise, and windows set to Leave As Is.
- **After closing a window** · Return focus to the most recently used window that’s still open.
- **Hide the pointer** · You can hide the pointer while switching workspaces.

<br clear="right" />

### Interface & config

<a href="https://tatami.pangmo5.dev/#demo-cli" title="Watch video"><img align="right" src="web/cli.jpg" alt="Start from the terminal" width="160" /></a>

- **Languages** · Tatami follows your macOS language setting for the app. Choose English, Korean, Japanese, Simplified Chinese, or Traditional Chinese.
- **Menu bar** · Show the current workspace’s name or icon. You can show the profile name or icon alongside it.
- **On-Screen Feedback** · See the result on the display you changed when you switch workspaces or profiles, assign an app, arrange windows, use Always on Top, or borrow a workspace. Choose from nine positions and three sizes. A hook can send the same message to another tool.
- **Workspace icons** · Choose a per-workspace SF Symbol.
- **In-app settings** · Set up shortcuts, display rules, and hooks in the app, even if you never open a configuration file.
- **Settings search** · Press Command-F in Settings. Search by name, description, assigned shortcut, or abbreviations such as FFM and MFF. Select a result to jump to the highlighted control.
- **Shortcut syntax** · Write shortcuts in skhd format, such as `ctrl + alt - h`.
- **TOML configuration** · The default file is `~/.config/tatami/config.toml`. Tatami respects XDG paths and reloads supported settings when you save.
- **Hook editor** · Manage hooks for app events and on-screen feedback in **Settings → Hooks**. Set the executable, arguments, environment, working directory, and timeout for each hook. You can turn a hook off without deleting it.
- **CLI automation** · Use commands such as `tatami workspace activate <workspace>` and `tatami workspace list` in your scripts.
- **Update channels** · Choose stable releases only or opt in to Nightly previews. Sparkle handles updates.

<br clear="right" />

### Guided setup

<a href="https://tatami.pangmo5.dev/#demo-guided-setup" title="Watch video"><img align="right" src="web/guided-setup.jpg" alt="Try sample windows" width="160" /></a>

Choose **Build Workspaces**. On your first visit the AI options are open. If you already have apps in your workspaces, review them first or expand **Get AI Workspace Suggestions**.

Pick a few apps you use often. Tatami offers more tags as you choose. Use the optional note for details such as “Keep my editor and preview together. I only check chat occasionally.”

With an installed CLI, choose Codex, Claude Code, or Antigravity to request a draft directly. To keep the context of an existing conversation, copy the prompt into that chat and paste the reply back into Tatami.

[See a draft from the Codex CLI](https://tatami.pangmo5.dev/#demo-ai-start). The demo uses a real CLI with a prepared reply from a local test server. You can also [bring back a reply from an existing chat](https://tatami.pangmo5.dev/#demo-ai-draft) or use Apple Intelligence on a supported Mac.

To [set up workspaces by hand](https://tatami.pangmo5.dev/#demo-first-workspaces), expand **Set Up Manually Instead**. If you already have a setup, choose **Customize Workspaces**. Use **Add App** in each workspace. A single app is enough.

Sample windows stay inside Guided Setup. Live practice asks first and needs Accessibility access. Once you start, Tatami can open, hide, and arrange apps. Workspace and shortcut edits save immediately.

The prompt can include app names, bundle IDs, app roles, display names, available screen sizes, window counts and sizes, your tags, and any note you enter. Pick specific apps to limit the list.

Tatami does not capture window titles or screenshots for the prompt. A CLI may send the prompt to its provider. To check the text first, copy it and read it before pasting it into a chat.

<br clear="right" />

## Requirements

- macOS 14.0 or later
- Tatami needs **Accessibility** to move, resize, and focus windows. Open **Settings → General → Permissions** in Tatami to grant access.
- **Screen Recording** is optional. Allow it in the same section only if you use **Always on Top**. Relaunch Tatami after granting a new permission.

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

Use Xcode 27.2 with Swift 6.4 to build Tatami. The app itself runs on macOS 14 or later.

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

Tatami saves your settings, profiles, app assignments, and Shared Apps in `~/.config/tatami/config.toml` by default. Manage hooks in **Settings → Hooks** or under `[[hooks]]`. Give each command its executable path and pass arguments separately. Tatami picks up supported changes while running.

See the [configuration guide](docs/CONFIGURATION.md) for keys, defaults, and shortcut syntax.

For app-specific window behavior, including floating meeting controls and
Picture-in-Picture across workspace switches, see
[Troubleshooting](docs/TROUBLESHOOTING.md).

### Command line

Install the included `tatami` command in **Settings → General → Command Line → Install**. Tatami asks for an administrator password to add a link in `/usr/local/bin`. Keep Tatami open and run `tatami workspace list` to find your workspace names.

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

Replace `Design` and `Notes` with your workspace names. To return the borrowed workspace, run `tatami workspace dismiss-borrow`.

The [CLI reference](docs/CLI.md) covers JSON output, hooks, exit codes, and scripting. It’s also available [on the website](https://tatami.pangmo5.dev/cli.html).

## Tech stack

- **Swift Package Manager** · Product builds, dependencies, and tests
- **The Composable Architecture (TCA)** · App architecture
- **swift-sharing** · Cross-feature state sharing
- **swift-collections** · Ordered sets, dictionaries, and deques on tiling hot paths
- **swift-toml** · Config persistence
- **swift-subprocess** · Cancellable, bounded hook execution
- **swift-yyjson** · Fast JSON for the layout store and CLI protocol
- **Magnet** · Carbon-based global hotkeys
- **SFSafeSymbols** · Type-safe SF Symbol catalog
- **Sparkle** · App updates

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
