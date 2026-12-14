<!-- LANGUAGE-LINKS:START -->
[English](CONFIGURATION.md) · [한국어](ko/CONFIGURATION.md) · [日本語](ja/CONFIGURATION.md) · [简体中文](zh-Hans/CONFIGURATION.md) · [繁體中文](zh-Hant/CONFIGURATION.md)
<!-- LANGUAGE-LINKS:END -->

# Configuration

Tatami reads its configuration from:

```
~/.config/tatami/config.toml
```

The path is XDG-aware. If `$XDG_CONFIG_HOME` is set, the file lives at
`$XDG_CONFIG_HOME/tatami/config.toml`. The file is created on first launch and
written back whenever you change something in the app. Hand edits are picked up
live, so you can keep it in your dotfiles and edit it in your editor.

External writers must either participate in `NSFileCoordinator` or write a
temporary file and atomically replace `config.toml`. Tatami detects and rejects
an atomic replacement that races one of its own configuration transactions.
In-place writers that keep the live file descriptor open across a rename (for
example, opening `config.toml`, then continuing to truncate or write that same
descriptor while another process replaces the path) are not supported: POSIX
rename cannot redirect future writes on an already-open descriptor to the new
file. Editors that save through a temporary file and atomic replace satisfy the
supported contract.

Prefer a guided start? Tatami's first launch opens **Guided Setup**, which
introduces core workflows in an interactive Welcome preview, builds a workspace
draft from open apps, connected displays, or optional AI planning, and offers
guided live practice on your Mac. It writes this file only when you confirm live
practice or choose **Apply Setup**. Run it again from **Settings → General →
Run Guided Setup**.

The file has four top-level parts:

- **`[settings.*]`:** Global preferences described below
- **`[[sharedApps]]`:** Apps that are part of every workspace, either tiled or kept on top
- **`[[profiles]]`:** Workspaces and their app assignments
- **`[[hooks]]`:** Programs triggered by Tatami lifecycle and action-feedback events

## Search Settings

Press Command-F while Settings is open, or use its search field. Search matches the current interface language, English setting names, descriptions, configured shortcut symbols, and aliases such as FFM and MFF. Multiple words must all match the same setting. Selecting a result opens its category, scrolls to the control, and highlights it. Clear the field or press Escape there to return to the category list.

Search covers Settings controls and section names. It does not search workspace names, app assignments, hook contents, or arbitrary configuration values.

## Shortcut syntax

Shortcuts use an skhd-style string: zero or more modifiers joined by `+`, then
` - `, then the key.

```
ctrl + alt - h
alt + shift - tab
ctrl + alt + shift + cmd - z
```

Modifiers: `ctrl`, `alt` (option), `shift`, `cmd`. Keys are letters, digits,
`tab`, `return`, arrow keys (`left`/`right`/`up`/`down`), punctuation, etc.

## `[settings.general]`

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `launchAtLogin` | bool | `false` | Register Tatami as a login item so it starts at login. |
| `updateChannel` | string | `"stable"` | Use `"stable"` for stable releases only or `"nightly"` to include public previews. Missing or invalid values select `"stable"`. |
| `checkForUpdatesAutomatically` | bool | `true` | Periodically check for updates on the selected channel. |
| `checkInterval` | string | `"daily"` | Background update-check frequency: `hourly`, `daily`, or `weekly`. |
| `debugLogging` | bool | `false` | Append diagnostic events to `~/.config/tatami/tatami.log`. Truncated when first enabled. |

### Update channels

Choose **Stable** or **Nightly** in **Settings → General → Updates**.
Installing a Nightly disk image leaves your channel preference unchanged.
Switching back to **Stable** stops preview offers and keeps your current
build until a newer stable release is available.

The release workflow checks `main` daily. It publishes a Nightly preview only
when the app differs from both the latest stable release and the last
successful Nightly. Documentation changes alone never trigger a preview.

Your update channel and check frequency are independent. Even with automatic
checks off, you can choose **Check for Updates…** at any time.

## `[settings.confirmations]`

Choose confirmations for each action independently. Every option is enabled by default. Selecting "Don't ask again" and confirming disables only that action. Cancelling keeps the preference unchanged. Older global confirmation settings are migrated to these options; explicitly configured options take precedence.

| Key | Default | Action |
| --- | --- | --- |
| `addWorkspaceApp` | `true` | Add apps to workspaces |
| `moveWorkspaceApp` | `true` | Move apps between workspaces |
| `removeWorkspaceApp` | `true` | Remove apps from workspaces |
| `floatWorkspaceApp` | `true` | Keep workspace apps always on top |
| `tileWorkspaceApp` | `true` | Tile workspace apps |
| `unmanageWorkspaceApp` | `true` | Leave workspace apps as is |
| `addSharedApp` | `true` | Add Shared Apps |
| `removeSharedApp` | `true` | Remove Shared Apps |
| `floatSharedApp` | `true` | Keep Shared Apps always on top |
| `tileSharedApp` | `true` | Tile Shared Apps |
| `unmanageSharedApp` | `true` | Leave Shared Apps as is |
| `deleteWorkspace` | `true` | Delete workspaces |
| `deleteProfile` | `true` | Delete profiles |
| `deleteWorkspaceChain` | `true` | Delete workspace chains |
| `deleteHook` | `true` | Delete hooks |
| `removeOverlayException` | `true` | Remove overlay exceptions |
| `copyWorkspace` | `true` | Copy workspace settings |
| `copyProfile` | `true` | Copy profile settings |
| `resetSetup` | `true` | Start Guided Setup over |
| `reloadSetup` | `true` | Reload the Guided Setup draft |
| `applySetup` | `true` | Apply the Guided Setup draft |
| `applySetupRecommendation` | `true` | Apply a setup recommendation |
| `deleteSetupWorkspace` | `true` | Delete workspaces from the setup draft |
| `deleteSetupProfile` | `true` | Delete profiles from the setup draft |
| `uninstallCLI` | `true` | Uninstall the CLI |

## `[settings.visibility]`

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `overlayAwareApps` | string[] | `[]` | Bundle IDs of apps that own persistent elevated controls. When a registered process has an on-screen top-level AX window on a nonzero WindowServer layer, Tatami leaves the process unhidden but excludes its ordinary windows from focus, cycling, layout, drag, and membership actions. The windows can still appear in Mission Control. |

This is an explicit per-app exception, not a blanket floating-window rule. A
registered app follows normal hide behavior whenever no matching elevated
top-level window is present. Tatami re-evaluates it during each workspace or
Borrow visibility transaction.

```toml
[settings.visibility]
overlayAwareApps = ["notion.id"]
```

For symptoms, app examples, and the Settings UI workflow, see
[Troubleshooting](https://github.com/PangMo5/Tatami/blob/main/docs/TROUBLESHOOTING.md#a-floating-control-disappears-or-brings-its-app-back).

## `[settings.menuBar]`

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `showWorkspaceIcon` | bool | `true` | Show the active workspace's icon in the menu bar. |
| `showWorkspaceName` | bool | `true` | Show the active workspace's name in the menu bar. |
| `showProfileIcon` | bool | `true` | Show the active profile's icon (only when more than one profile exists). |
| `showProfileName` | bool | `false` | Show the active profile's name (only when more than one profile exists). |

## `[settings.hud]`

Brief on-screen feedback confirming actions. The configuration table keeps its
historical `hud` name for compatibility; the app calls this **On-Screen
Feedback**. `enabled` is the master switch, and the remaining keys choose which
actions show feedback.

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `enabled` | bool | `true` | Master switch for all on-screen feedback. |
| `workspaceSwitch` | bool | `true` | Workspace name when switching. |
| `windowCycle` | bool | `true` | Compact app/window switcher while holding the window-switch shortcut modifier. Continue with the shortcut or arrow keys; commit with Return, modifier release, or a click; cancel with Escape. A quick press does not show it. |
| `profileSwitch` | bool | `true` | Profile name when switching profiles (manual or auto). |
| `floating` | bool | `true` | Always-on-top state changes for both workspace apps and Shared Apps. The key name is retained for compatibility. |
| `appMembership` | bool | `true` | App added to / removed from a workspace or Shared Apps. |
| `tilingPaused` | bool | `true` | Tiling paused / resumed. |
| `fullscreen` | bool | `true` | Fullscreen zoom entered / exited. |
| `borrow` | bool | `true` | Borrow or return a workspace, plus the direction-pick hint. |
| `layout` | bool | `true` | Show feedback for Balance and Reset Layout. |
| `position` | string | `"top"` | Screen position for compact action feedback: `topLeading`, `top`, `topTrailing`, `leading`, `center`, `trailing`, `bottomLeading`, `bottom`, or `bottomTrailing`. The interactive app/window switcher stays centered independently. |
| `size` | string | `"default"` | Overall size of compact action feedback: `small`, `default`, or `large`. The interactive app/window switcher keeps its fixed size. |
| `durationMs` | int | `900` | How long feedback remains fully visible between its entrance and exit animations, in milliseconds. Feedback with a follow-up hint stays twice as long. |

## `[settings.layout]`

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `gapInner` | int | `8` | Pixels between adjacent tiled windows. |
| `gapOuter` | int | `8` | Pixels between the tiles and the screen edge. |
| `autoBalance` | string | `"none"` | Choose what to balance when you add or remove a window. Leave it off (`none`) or balance rows (`horizontal`), columns (`vertical`), or both (`both`). Restored windows keep their saved proportions. Legacy `true` and `false` map to `both` and `none` respectively. |
| `splitType` | string | `"auto"` | Split direction for new windows and Reset Layout. Choose `auto` to follow the shape of the available space, `horizontal` for rows, or `vertical` for columns. |
| `windowPlacement` | string | `"second"` | Which child of the new split holds the inserted window: `first` (top/left) or `second` (bottom/right). |
| `adaptToAppMinimumSizes` | bool | `false` | Automatically adjust splits during the current session when an app refuses to shrink to its tiled frame. Observed minimums stay in memory and are not written to `config.toml`. |
| `appMinimumSizes` | table[] | `[]` | Per-app minimum window size overrides (`[[settings.layout.appMinimumSizes]]`) respected by tiling and Borrow placement. Each entry has `bundleIdentifier` plus optional `minWidth` and `minHeight` in points. |

```toml
[[settings.layout.appMinimumSizes]]
bundleIdentifier = "com.tinyspeck.slackmacgap"
minWidth = 760
```

### Balance and Reset Layout

**Balance** keeps the current splits and evens out both rows and columns.
A stack counts as one tile. Windows in fullscreen zoom are excluded.
Three tiles side by side get equal widths. If the left column contains two
tiles, one above the other, and the right column contains one tile, each
column gets half the width. The two tiles on the left share the height equally.
Gaps and minimum window sizes still apply.

**Reset Layout** rebuilds the splits in tile order. With two or more tiles,
the first takes half the available space. Tatami keeps dividing the remaining space in half until
the last tile fills what is left. Each split follows `splitType`. Both commands
keep each stack together and work independently of `autoBalance`.

### Window and layout restoration

Re-entering a workspace or restoring saved windows keeps manually adjusted proportions, including when Auto-balance is enabled. Auto-balance still applies when new windows are inserted.

Borrow uses the same saved layout. Tatami loads that layout before accepting window notifications that could otherwise replace it with a new default layout. This preserves split directions, proportions, and fullscreen zoom when a borrowed workspace is opened after relaunch.

Tatami remembers split directions, proportions, and fullscreen zoom separately for each
workspace. When windows close or arrive one at a time, the remaining windows fill the
available space while Tatami keeps the missing layout slots. Reopened windows can return
to those slots. An explicit layout change, such as resizing, rearranging, or toggling
fullscreen zoom, replaces that saved layout with the current windows.

macOS and each app decide which windows reopen. Tatami applies the remembered layout to
windows they provide; it does not reopen documents itself. These macOS settings control
different situations:

- **Close windows when quitting an application**, in **System Settings → Desktop &
  Dock**: turn this off to let supporting apps reopen their windows when you launch them
  again. When it is on, an app can open a fresh window instead.
- **Reopen windows when logging back in**, in the logout, restart, or shutdown dialog:
  select this to ask macOS to reopen apps and windows at the next login. Enable Tatami’s
  **Launch at Login**, or open Tatami after logging in, to apply its layouts.

Tatami matches layout slots by app and window order, not by document name. If an app
changes the order in which it recreates windows, a different document can occupy a saved
slot. A fresh window can also reuse an old slot. A workspace’s **Auto Open** setting
launches its apps separately from macOS document restoration.

## `[settings.focus]`

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `mouseFollowsFocus` | bool | `false` | Move the pointer to the focused window when you change focus, switch apps, windows or workspaces, close the focused window, swap tiles, change split direction, or enter or exit fullscreen zoom. Always on Top and Leave As Is use the live window frame. When you activate an app from the Dock or Spotlight, the pointer follows the window macOS brings forward. The pointer stays put for clicks, drag operations (including swaps, splits and snap-backs), Grow, Shrink, Balance and Reset Layout. |
| `mouseHidesOnFocus` | bool | `false` | Hide the cursor on a workspace switch until the mouse moves. |
| `focusFollowsMouse` | bool | `false` | Focus whatever window sits under the cursor as it moves. |
| `refocusOnClose` | bool | `true` | When the focused window closes and focus would be stranded on a now-windowless app, move focus to the most recently used remaining window in the workspace (falling back through recency). |
| `focusFollowsMouseIgnoreFullscreen` | bool | `true` | While focus-follows-mouse is on, skip full-screen or maximized windows within the same display. Moving to another display still changes focus. |
| `focusFollowsMouseDisableHotkey` | string | `"Alt"` | Modifier that temporarily suspends focus-follows-mouse: `None`, `Alt`, `Cmd`, `Ctrl`, `Shift`. |

FFM and MFF work across displays without moving their workspaces. When `focusFollowsMouseIgnoreFullscreen` is on, only full-screen or maximized windows on the same display are excluded. Moving the pointer to another display still focuses its window. MFF uses the visible window's position, even if accessibility geometry is not ready. A missing or superseded window does not receive a cursor warp.

## `[settings.switching]`

Tatami manages **one ordinary macOS Desktop per monitor**. Its workspaces switch apps and layouts inside that Desktop. You can still use other macOS Desktops and native fullscreen; explicitly calling a Tatami workspace returns its target monitor to the managed Desktop.

Tatami starts in the menu bar. Choose Settings from its menu to open the main window.

Each display uses the first ordinary macOS Desktop Tatami successfully observes for it in that app session. Visiting another Desktop or native fullscreen preserves the layout and pauses management only for that display. Explicitly selecting a workspace returns its target display to the managed Desktop before activation. Its app windows and Shared Apps on other ordinary Desktops of that monitor also move to the managed Desktop. This includes windows that return to a different Desktop after leaving fullscreen. Windows assigned to all Desktops keep that assignment. Native fullscreen windows belonging to the requested workspace or Shared Apps on that display leave fullscreen; unrelated apps and other displays keep their fullscreen state. Automatic app focus and background restoration do not perform this return or exit fullscreen. If Tatami starts while a display is fullscreen, the first explicit workspace selection uses its first ordinary Desktop. A configured macOS Switch to Desktop shortcut is required for Desktop navigation; Tatami restores its original enabled state after use. If preparation fails, the workspace selection stops and reports the failure. Deleting the managed Desktop allows adoption of the current surviving ordinary Desktop after a valid observation. Unavailable Space observations preserve the layout and binding. Desktop bindings reset on relaunch.

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `loop` | bool | `true` | Wrap from the last workspace back to the first (and vice versa). |
| `skipEmpty` | bool | `false` | Skip workspaces with no running app when switching next/previous. |
| `followAppFocus` | bool | `true` | Activating an app switches to the workspace that owns it. With separate native Spaces, dynamic workspaces follow the app's keyboard-focus display; explicit workspace shortcuts still use the pointer display. |
| `cycleAcrossDisplays` | bool | `false` | Switch next/previous workspace across every display instead of only the display under the cursor. The key name is retained for compatibility. |
| `recentAcrossDisplays` | bool | `true` | Use one global recent-workspace history across every display. If the target is already visible on another display, focus it there instead of moving it. Set it to `false` for a strict per-display history. |
| `switchToRecentWhenEmpty` | bool | `false` | When the active workspace's last window closes with nothing tiled and no workspace-specific always-on-top window, switch to the recent workspace. Shared apps do not count because they join every workspace. |
| `cycleSameAppWindows` | bool | `false` | Next/previous-window switching granularity. `false` (default) switches app-by-app and recalls each app's most-recent window. `true` visits every window, including multiple windows of the same app. The active workspace's Tiled, Always on Top, and Leave As Is windows participate; while Borrow is active, the host and borrowed tiled blocks form one switching order. The key name is retained for compatibility. |
| `includeSharedAppsInWindowSwitcher` | bool | `true` | Include Shared Apps in the app/window switcher. During Borrow, shared non-tiled windows join the host and borrowed tiled blocks; `false` excludes every Shared App from switching everywhere. |
| `toggleBorrowOnRepeat` | bool | `true` | Borrowing a workspace already beside the current one returns it and restores the host. `false` moves the borrowed workspace instead. |
| `bringScratchpadToPointerDisplay` | bool | `true` | Move a scratchpad already borrowed on another display to the display under the pointer, restoring its previous host. Turn this off to keep the existing placement and show where it is open. |
| `borrowDefaultEdge` | string? | _(unset)_ | Where a borrow docks by default: `top`, `bottom`, `left`, `right`. Unset → the borrow combo waits for a direction key (h/j/k/l or arrows). A workspace's `borrowEdge` overrides this. |
| `borrowFraction` | double | `0.4` | The borrowed block's share of the screen along the split axis (0.1…0.9). A workspace's `borrowFraction` overrides this. |

`bringScratchpadToPointerDisplay` applies only to scratchpads borrowed on another display. It transfers the existing block instead of creating another copy. Ordinary workspaces already visible elsewhere stay there, and Tatami shows their location. Repeating a summon on the same display still follows `toggleBorrowOnRepeat`: return by default, or re-dock and focus when that option is off. Borrow requires a current host workspace on the destination display.

Scratchpads auto-open their tiled apps; Always on Top and Leave As Is assignments do not join the borrowed block. A call made during a workspace activation waits for that activation to finish and keeps the display chosen at the time of the call. A newer selection supersedes pending focus, and sleep, screen lock, or native fullscreen prevents late results from moving focus.

Keyboard window switching remembers recent focus separately for each workspace
while Tatami is running. Tap and release the next-window shortcut to return to
the last-used app or window. Hold its modifier to browse the list; its order
stays fixed until you release or cancel. Switching workspaces or rearranging
tiles preserves that workspace's history. Window-switching gestures keep their
directional layout order.

## `[settings.gestures]`

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `enabled` | bool | `false` | Recognize configured three- and four-finger trackpad swipes. |
| `threshold` | double | `0.3` | Swipe distance required before the bound action runs (lower = more sensitive). Kept to two decimal places. |
| `threeFinger` | table | left → `nextWorkspace`, right → `previousWorkspace` | Actions for three-finger `left`, `right`, `up`, and `down` swipes. Missing directions are `none`. |
| `fourFinger` | table | all directions → `none` | Actions for four-finger `left`, `right`, `up`, and `down` swipes. |

Each direction stores one action string. The app's nested action menu is the
easiest way to configure profile/workspace actions because it writes their
stable UUIDs for you.

```toml
[settings.gestures]
enabled = true
threshold = 0.3

[settings.gestures.threeFinger]
left = "nextWorkspace"
right = "previousWorkspace"
up = "toggleFullscreen"
down = "none"

[settings.gestures.fourFinger]
left = "focusPreviousDisplay"
right = "focusNextDisplay"
up = "activateProfile:00000000-0000-0000-0000-000000000001"
down = "activateWorkspace:00000000-0000-0000-0000-000000000010"
```

Available fixed action strings:

- **Workspaces:** `nextWorkspace`, `previousWorkspace`, `recentWorkspace`, `moveAppToNextWorkspace`, `moveAppToPreviousWorkspace`, `assignAppToRecentWorkspace`, `assignAppToNextWorkspace`, `assignAppToPreviousWorkspace`
- **Focus and displays:** `focusNextDisplay`, `focusPreviousDisplay`, `focusLeft`, `focusRight`, `focusUp`, `focusDown`
- **Window switching:** `cycleNextWindow`, `cyclePreviousWindow`
- **Layout:** `growWindow`, `shrinkWindow`, `swapLeft`, `swapRight`, `swapUp`, `swapDown`, `toggleOrientation`, `toggleFullscreen`, `balanceLayout`, `resetLayout`
- **Apps and tiling:** `toggleFloating`, `toggleSharedFloating`, `toggleTiling`, `toggleAppInWorkspace`, `toggleAppInSharedApps` (`floating` remains the stable configuration identifier for **Always on Top**)
- **Borrow:** `borrowRecentWorkspace`, `borrowNextWorkspace`, `borrowPreviousWorkspace`, `dismissBorrow`
- **Unbound:** `none`

Target-specific actions append a stable identifier:
`activateWorkspace:<workspace UUID>`, `assignAppToWorkspace:<workspace UUID>`,
`borrowWorkspace:<workspace UUID>`, or `activateProfile:<profile UUID>`.
Borrowing a specific workspace is available while its profile is active;
activating or assigning to a workspace can switch to its owning profile first.

Legacy configurations with `fingerCount = 3` or `4` migrate automatically:
left/right keep their previous next/previous-workspace behavior on that finger
count, and the other directions and finger count remain unbound.

## `[settings.marker]`

Corner markers identify zoomed, always-on-top, borrowed, and Shared App windows. The Shared App badge appears beside any status dot.

On upgrade, saved legacy default marker colors automatically switch to Catppuccin Mocha. Other saved colors stay as they are.

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `fullscreenEnabled` | bool | `true` | Dot on a workspace-zoomed window when its marked corner is visible. |
| `fullscreenColorHex` | string | `"#89B4FA"` | Fullscreen dot color (`#RRGGBB`). |
| `stackEnabled` | bool | `true` | Show a badge on windows that share a tile in a stack group. |
| `stackColorHex` | string | `"#A6E3A1"` | All-app stack color (`#RRGGBB`). |
| `floatingEnabled` | bool | `true` | Dot on always-on-top windows, always visible so their state is clear at a glance. |
| `floatingColorHex` | string | `"#FAB387"` | Always-on-top dot color (`#RRGGBB`). |
| `borrowEnabled` | bool | `true` | Badge each borrowed window with its workspace icon while the borrow is on screen. |
| `borrowColorHex` | string | `"#CBA6F7"` | Borrow badge color (`#RRGGBB`). |
| `sharedEnabled` | bool | `true` | Show a separate Shared App badge. |
| `sharedColorHex` | string | `"#94E2D5"` | Shared App badge color (`#RRGGBB`). |
| `size` | double | `14` | Dot diameter in points. The borrow badge is drawn larger so its glyph stays legible. |
| `corner` | string | `"bottomTrailing"` | Window corner the dot anchors to: `topLeading`, `topTrailing`, `bottomLeading`, `bottomTrailing`. |
| `hideOnHover` | bool | `true` | Fade the dot while the cursor is over it. |

## `[settings.shortcuts]`

Most values are skhd-style shortcut strings (see above). Omitting a key leaves
that action unbound. A brand-new config (no `config.toml` yet) is seeded with a
recommended starter set. See [Recommended defaults](#recommended-defaults).
You can freely re-record or clear every shortcut. The exceptions are the three
`*Modifiers` arrays below, which drive the per-workspace **key equivalent** model.

### Workspace keys (switch / assign / borrow)

Instead of binding three separate shortcuts per workspace, give each workspace a
single one-character **key equivalent** (`keyEquivalent` on the workspace) and
hold it with one of three global modifier combos to choose the action:

| Key | Type | Default | Action |
| --- | --- | --- | --- |
| `keyEquivalentModifiers` | string[] | `["ctrl", "alt"]` | + a workspace's key → **switch** to it |
| `assignModifiers` | string[] | `["ctrl", "alt", "shift"]` | + a workspace's key → **assign** the focused app to it and switch there |
| `borrowModifiers` | string[] | `["ctrl", "alt", "cmd"]` | + a workspace's key → **borrow** it into the current screen |

Modifier tokens are `ctrl`, `alt`, `shift`, `cmd`. An empty array disables that
action's key-equivalent combo (so a bare key can't hijack typing).

The **Default** column above is the fallback used when the key is missing from
an *existing* config. A fresh install instead seeds the recommended combos
`keyEquivalentModifiers = ["ctrl", "alt", "shift"]` and
`assignModifiers = ["alt", "shift", "cmd"]` (see [Recommended defaults](#recommended-defaults)).

The same three modifiers also drive the **recent / next / previous** navigation
targets, each with its own key:

| Key | Type | Description |
| --- | --- | --- |
| `recentWorkspaceKey` | string? | Key for the recent workspace (held with the switch / assign / borrow modifier). |
| `nextWorkspaceKey` | string? | Key for the next workspace. |
| `previousWorkspaceKey` | string? | Key for the previous workspace. |

Any action above can be given an **explicit override** shortcut, which wins over
the modifier + key combo:

- Per workspace: `activateShortcut`, `assignAppShortcut`, `borrowShortcut` (see workspaces below).
- **Per navigation target:** `switchTo{Recent,Next,Previous}Workspace`, `assign{Recent,Next,Previous}Workspace`, and `borrow{Recent,Next,Previous}Workspace`. All use skhd strings.

Workspace key equivalents and explicit workspace shortcuts are active only in
their profile, so different profiles may reuse the same keys. Global shortcuts
remain global and are checked against every profile. Copy and Duplicate also
validate the selected shortcut changes before saving them into the target
profile.

Borrowing waits for a direction key (h/j/k/l or arrows) to place the workspace,
unless a default edge is set (`settings.switching.borrowDefaultEdge` or the
workspace's `borrowEdge`). `dismissBorrow` returns a borrowed workspace and
restores the host to full screen.

### Action shortcuts

| Key | Action |
| --- | --- |
| `focusLeft` / `focusRight` / `focusUp` / `focusDown` | Move focus to the tile in that direction (crosses into a borrowed block at the edge) |
| `swapLeft` / `swapRight` / `swapUp` / `swapDown` | Swap the focused tile in that direction |
| `resizeGrow` / `resizeShrink` | Grow or shrink the focused tile at its parent split, following either left/right or top/bottom orientation |
| `toggleOrientation` | Toggle the focused tile's visible split. Fullscreen windows keep their saved positions; a lone tiled window has no split to change. |
| `toggleFullscreen` | Zoom the focused window to fill the workspace |
| `balance` | Even out row heights and column widths while keeping the current splits. |
| `resetLayout` | Rebuild the splits in the current tile order using `splitType`. Keep each stack together. |
| `cycleNextWindow` / `cyclePreviousWindow` | Switch apps or windows inside the visible Tatami workspace. Unlike Command-Tab, this excludes unrelated running apps; unlike Command-backtick, it can cross between apps. |
| `moveToNextWorkspace` / `moveToPreviousWorkspace` | Move the focused app to the next/previous workspace and follow it there |
| `dismissBorrow` | Return the borrowed workspace and restore the host to full screen |
| `focusNextDisplay` / `focusPreviousDisplay` | Focus the active workspace on the next/previous display (loops around) |
| `toggleFloating` | Keep the focused app on top in the active workspace, adding it there if needed. Use the action again to return it to Tiled. |
| `toggleSharedFloating` | Keep the focused app on top everywhere, adding it to Shared Apps if needed. Turning it off changes it to shared *Tiled*. Use `toggleAppInSharedApps` to remove membership. |
| `toggleFocusedAppInActiveWorkspace` | Add the focused window's app to the active workspace (or remove it if already a member) |
| `toggleAppInSharedApps` | Add the focused app to Shared Apps (tiled into every workspace), or remove it if already shared |
| `toggleSpaceActivated` | Pause/resume tiling |

### Recommended defaults

A brand-new config (no `config.toml` yet) is seeded with a usable starter
scheme so actions work out of the box. `⌃⌥` drives the window/tile operations.
workspace **switch** moves to `⌃⌥⇧` and **assign** to `⌥⇧⌘`, so a workspace's
one-key equivalent never collides with a `⌃⌥` focus key. Anything here can be
re-recorded or cleared.

Existing configurations keep their Balance shortcut and leave Reset Layout
unbound. To add the recommended shortcut, record `⌃⌥R` under **Settings → Tiling →
Move & Resize** or add `resetLayout = "ctrl + alt - r"` under `[settings.shortcuts]`.

| Action | Shortcut |
| --- | --- |
| Focus left / down / up / right | `⌃⌥H` · `⌃⌥J` · `⌃⌥K` · `⌃⌥L` |
| Swap left / down / up / right | `⌃⌥←` · `⌃⌥↓` · `⌃⌥↑` · `⌃⌥→` |
| Grow / shrink | `⌃⌥=` · `⌃⌥-` |
| Toggle orientation | `⌃⌥S` |
| Toggle fullscreen | `⌃⌥⏎` |
| Balance | `⌃⌥E` |
| Reset Layout | `⌃⌥R` |
| Switch to next / previous window | `⌥⇥` · `⌥⇧⇥` |
| Toggle Always on Top | `⌥⌘⏎` |
| Toggle Shared Always on Top | `⌥⇧⌘⏎` |
| Toggle tiling (pause) | `⌃⌥⇧⌘Z` |
| Toggle app in workspace | `⌃⌥/` |
| Toggle app in Shared Apps | `⌃⌥⇧/` |
| Move app to previous / next workspace | `⌃⌥⇧[` · `⌃⌥⇧]` |
| Focus previous / next display | `⌃⌥⇧←` · `⌃⌥⇧→` |
| Return Borrowed Workspace | `⌃⌥⌘/` |
| Recent / next / previous workspace key | `\` · `.` · `,` |

Workspace **switch / assign / borrow** combine the modifiers above with each
workspace's key equivalent and with the recent / next / previous keys.

## `[[sharedApps]]`

Apps listed here are part of **every** workspace. Each carries a `layout`:
`tiled` (the default, tiles into each workspace's layout), `floating` (shown as
**Always on Top** in the app; untiled and kept above the tiles everywhere via a
mirror), or `unmanaged` (shown as **Leave As Is**; left exactly where it is
while remaining a member, but never tiled or mirrored). Each also has an
optional `autoOpen` (bool, default `false`) that launches or reopens the app
on workspace activation when it has no on-screen window, and an auto-written
`iconPath` (string, machine-managed and not meant to be set by hand).

```toml
[[sharedApps]]
bundleIdentifier = "com.apple.iphonesimulator"
name = "Simulator"
layout = "floating"      # untiled, always on top, available in every workspace

[[sharedApps]]
bundleIdentifier = "com.apple.Music"
name = "Music"
layout = "tiled"         # tiled into every workspace's layout (default)

[[sharedApps]]
bundleIdentifier = "com.colliderli.iina"
name = "IINA"
layout = "unmanaged"     # left alone as a member, but never tiled or mirrored
```

Always-on-top windows stay above the layout without disabling SIP: Tatami mirrors them
onto its own always-on-top panels via ScreenCaptureKit, which needs the
**Screen Recording** permission (Settings → General → Permissions). The mirror
hides and capture stops whenever the always-on-top app itself has focus.
`unmanaged` apps need no such permission because the real window is never touched.

On multiple displays, each shared tiled window has one physical display owner. Ownership uses the greatest overlap with full screen bounds, retaining the existing owner for ties. A live window stranded outside every screen after an arrangement or resolution change belongs to the nearest connected screen so normal tiling can recover it. Tiling still uses the smaller work area to leave room for the menu bar and Dock. A currently hidden window whose geometry is still inside an attached screen does not become a new tile merely because its frame is available. Unavailable placement geometry preserves existing membership.

Drag a shared tiled window to another monitor to insert it above, below, left, or right of a tile in that monitor's active host workspace. An empty host accepts it as the first tile. Borrowed blocks are not destinations. Cross-monitor drops never swap; center drops within the same tree still swap. The selected display owns that live window until it closes or that display disconnects, so an app restoring an old frame cannot undo the move.

Editable in the app under **Workspaces → Shared Apps** (Tiled / Always on Top / Leave As Is).

Create **Stack Groups** in a workspace or under **Shared Apps**. Pick one or more apps. Their existing and new tiled windows share one tile in each workspace on each display. Removing a group separates only the tiles joined automatically. Named groups receive a stable color shown in the group list, on window badges, and in Window Switching.

Each app belongs to one group within a workspace or within Shared Apps. Expand **Apps in Other Groups** to move an app. The change takes effect when you save. When the on-device model is available, Apple Intelligence suggests an activity name using the selected apps’ names and bundle metadata.

Enable **Stack All Assigned Apps** to put every tiled app assigned to the workspace in one tile. Turn it off to use the workspace’s named groups again. Always on Top and Leave As Is keep their own behavior.

Dragging within a workspace moves the entire stack tile. Dragging a shared window across displays moves only that window and joins the matching group on the destination when it exists.

Use `[[profiles.workspaces.stackGroups]]` inside a workspace and `[[sharedStackGroups]]` at the top level for shared groups. To group all assigned tiled apps, set `stackAllAssignedApps = true` in the workspace.

```toml
[[sharedStackGroups]]
id = "67CF7EF3-9976-4CD9-B5E3-2A42C0ABB955"
name = "Reference"
bundleIdentifiers = ["com.apple.Music", "com.example.Reader"]
```


Legacy configs with `[[floatingApps]]` migrate automatically on first load:
each entry becomes a shared app with `layout = "floating"`. A pre-1.4 `floating`
bool on any app or shared app also migrates (`true` → `floating`, else `tiled`).

## `[[hooks]]`

Hooks run a program when Tatami publishes one of these events:

- `tatamiLaunched`: published once per Tatami process after startup has
  resolved the active profile. Matching hooks receive that profile;
  `previousProfile`, `workspace`, and `display` are absent. The event is not
  replayed for hooks added later in the same process.
- `profileChanged`: the active profile selection changed. On startup,
  `previousProfile` is absent.
- `workspaceActivated`: a workspace activation published its visible state on
  a display. Failed or timed-out activations do not emit it.
- `hud`: compact action feedback was published. It carries the exact localized
  title, SF Symbol name, optional subtitle, duration, position, size, and
  optional target display sent to Tatami's HUD, so external surfaces such as
  SketchyBar can render the same feedback.

The startup `tatamiLaunched` and `profileChanged` events are separate. Configure
either or both depending on whether the hook needs process startup or profile
lifecycle changes.

Open **Settings → Hooks** to add, edit, delete, enable, or disable hooks. The
editor exposes the executable, each argument, working directory, timeout, and
environment variables as separate fields. It writes the same `[[hooks]]`
entries documented below, so editing `config.toml` by hand remains fully
supported and external changes are still picked up live.

**Run Test** validates and executes the current editor draft once with a sample
event. It does not add or update the hook and does not write `config.toml`;
choose **Save** separately to keep the draft.

```toml
[[hooks]]
id = "notify-context"
event = "workspaceActivated"
enabled = true
command = ["/Users/me/.config/tatami/hooks/notify-context", "--compact"]
timeoutMs = 5000
workingDirectory = "/Users/me"
environment = { MODE = "desktop" }
```

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | _(required)_ | Unique diagnostic identifier using ASCII letters, numbers, `.`, `_`, or `-` (up to 64 characters). |
| `event` | string | _(required)_ | `tatamiLaunched`, `profileChanged`, `workspaceActivated`, or `hud`. |
| `enabled` | bool | `true` | Whether this hook runs. Disabled hooks remain visible to `tatami hook list`. |
| `command` | string[] | _(required)_ | Executable followed by its arguments. Each element is one argv value. |
| `timeoutMs` | int | `5000` | Runtime limit from 100 through 300000 milliseconds. |
| `workingDirectory` | string? | Tatami config directory | Absolute path, or a path beginning with `~/`. |
| `environment` | table | `{}` | Values added to the app's inherited environment. Tatami context values below take precedence. |

Tatami executes `command` directly; it does not invoke a shell, split words,
interpret quotes, or expand variables. The Settings editor preserves the same
contract: the executable is `command[0]`, and every argument row becomes one
subsequent argv value. To use shell syntax, opt in explicitly, for example
`command = ["/bin/zsh", "-lc", "your pipeline"]`. With fish, use the path from
`which fish` and keep the flag and command separate, such as
`command = ["/opt/homebrew/bin/fish", "-c", "command ls"]`. Tatami sends the
event JSON on standard input, so a command that reads standard input receives
that event. An executable containing `/` is treated as a path (with leading
`~/` expanded); a bare name is resolved from the app's inherited `PATH`. An
absolute executable path is the most predictable choice when Tatami was opened
from Finder.

Each hook receives one versioned JSON object on standard input. The object has
`schemaVersion`, `event`, `occurredAt`, `profile`, and, when applicable,
`previousProfile`, `workspace`, `display`, and `hud`. The `hud` object contains
`title`, `symbolIconName`, `subtitle`, optional `subtitleSymbolIconName`,
`durationMs`, `position`, and `size`. Every HUD event carries the resolved
`display` when Tatami can identify its screen; a workspace-chain switch emits
one event per affected display, with that display's own workspace feedback.
`durationMs` is the fully visible dwell interval; an external surface adds its
own entrance and exit outside that interval. Tatami also sets these convenience
variables:

- `TATAMI_HOOK_ID`, `TATAMI_HOOK_EVENT`
- `TATAMI_PROFILE_ID`, `TATAMI_PROFILE_NAME`
- `TATAMI_WORKSPACE_ID`, `TATAMI_WORKSPACE_NAME`, `TATAMI_WORKSPACE_KIND`
  for a workspace event
- `TATAMI_DISPLAY_UUID`, `TATAMI_DISPLAY_NAME` when a display is known
- `TATAMI_HUD_TITLE`, `TATAMI_HUD_SYMBOL_ICON_NAME`, `TATAMI_HUD_SUBTITLE`,
  `TATAMI_HUD_SUBTITLE_SYMBOL_ICON_NAME`, `TATAMI_HUD_DURATION_MS`,
  `TATAMI_HUD_POSITION`, and `TATAMI_HUD_SIZE` for a `hud` event. Optional
  values are omitted rather than set to an empty string.

For example, a SketchyBar bridge can subscribe with `event = "hud"` and point
`command` at a small executable script that forwards these `TATAMI_HUD_*`
variables to a custom SketchyBar event. Because the values are also available
as JSON on standard input, integrations that need structured optional fields do
not have to parse environment-variable conventions. HUDs reporting a hook's
own failure or recovery are intentionally not republished as `hud` events; this
prevents a failing HUD hook from recursively launching itself.

Standard output and error are each limited to 64 KiB. A nonzero exit, signal,
spawn error, excessive output, or timeout is reported under Problems and in the
debug log when debug logging is enabled. Hook failures never roll back or block
the profile/workspace change. Hook commands run in an isolated process session.
On timeout or app shutdown, Tatami first sends a graceful termination and then
force-kills remaining descendants, including shell background-job groups. A
hook must not detach itself into a new process session. If a newer event arrives
while the same hook `id` is still running, both published events run
independently; only the newest invocation updates that hook's standing Problem.
Changing, disabling, or removing a hook cancels executions of the old definition
and clears its standing Problem.

## `[[profiles]]` and workspaces

A profile is a named bundle of workspaces. You can define several and switch
between them (a switch re-tiles every display for the new profile), and a
profile can **auto-activate** based on which monitors are connected. Which
profile is currently active, the workspace history for each display, and the
global workspace recency order are session state stored in
`profile-session.json` next to `config.toml`, never written into `config.toml`
itself. On launch, Tatami restores the last manual profile unconditionally. A
profile with display conditions is restored only while those conditions still
match; otherwise the normal auto-activation resolver chooses the best match.

Profiles keep independent workspaces, so their apps and settings can drift
apart. The app can reconcile them without hand-editing: **Copy from…** in a
profile's or workspace's detail shows a reviewable diff of the apps and
settings that differ and copies only the changes you keep checked.

```toml
[[profiles]]
id = "00000000-0000-0000-0000-000000000001"
name = "Default"
symbolIconName = "rectangle.stack"     # optional: SF Symbol (sidebar / menu bar / switch feedback)
shortcut = "ctrl + alt + cmd - 1"      # optional: hotkey to switch to this profile

# Optional: auto-activate this profile when the connected displays match. All
# set conditions apply together (AND). Omit the table for manual switching only.
[profiles.autoActivation]
displayCount = ">=2"                        # "==N" | ">=N" | "<=N"
whenConnectedMatch = "contains"             # "contains" (present) | "exactly" (set ==)
whenConnected = ["37D8832A-…::IP1640"]      # these must be connected
whenDisconnected = ["0E769C72-…::Projector"] # these must be unplugged

[[profiles.workspaces]]
id = "00000000-0000-0000-0000-000000000010"
name = "Browser"
symbolIconName = "safari.fill"        # any SF Symbol name
kind = "normal"                        # "normal" | "scratchpad" (borrow-only)
excludeFromCycle = false               # true: skip in Next/Previous workspace switching
keyEquivalent = "b"                    # switch/assign/borrow modifier + this key
borrowEdge = "right"                   # optional: dock to this edge when borrowed
displayHint = "Built-in Retina Display"           # optional: pin to a display ("<uuid>::<name>" or "<name>")
appToFocusBundleId = "app.zen-browser.zen"        # optional: focus this app on activation

[[profiles.workspaces.apps]]
bundleIdentifier = "app.zen-browser.zen"
name = "Zen Browser"
autoOpen = false                       # launch on activation if not running
layout = "tiled"                       # "tiled" | "floating" | "unmanaged"

[[profiles.workspaces]]
id = "00000000-0000-0000-0000-000000000011"
name = "Code"
kind = "normal"
displayHint = "37D8832A-…::Studio Display"

# Optional symmetric workspace chain. It stores workspace identity only;
# destinations come from each workspace's pin and the pointer at switch time.
[[profiles.workspaceChains]]
id = "00000000-0000-0000-0000-000000000100"
name = "Coding"                        # optional, for the Settings UI
workspaceIds = [
  "00000000-0000-0000-0000-000000000010",
  "00000000-0000-0000-0000-000000000011",
]
# Optional: ignore this pinned workspace's pin when it is placed as a
# companion by this chain. The workspace's ordinary activation is unchanged.
dynamicWorkspaceIds = ["00000000-0000-0000-0000-000000000011"]
```

Profile fields:

| Key | Type | Description |
| --- | --- | --- |
| `id` | UUID | Stable identifier. |
| `name` | string | Display name. |
| `symbolIconName` | string? | SF Symbol shown for the profile in the sidebar, menu bar, and profile-switch feedback. Omit for the default `rectangle.stack`. |
| `shortcut` | string? | skhd-style hotkey that switches to this profile. |
| `autoActivation` | table? | Auto-activate when the connected displays match (keys below). Omit for manual only. A present table with no conditions is a catch-all that matches any configuration. |
| `workspaceChains` | table[] | Symmetric workspace groups that switch together across displays. Destinations are resolved at activation time, not stored in the chain. Omit when unused. |

**`[profiles.autoActivation]`:** All keys are optional and combined with AND. When several
profiles match, the most specific wins. `exactly` outranks `contains`, more
conditions rank higher, and ties go to the earlier profile:

| Key | Type | Description |
| --- | --- | --- |
| `displayCount` | string? | Connected-monitor count: `"==1"`, `">=2"`, `"<=1"`. |
| `whenConnected` | string[]? | Displays that must be connected (`"<uuid>::<name>"` or `"<name>"`). |
| `whenConnectedMatch` | string | `"contains"` by default, where listed displays must be present and extras are allowed, or `"exactly"`, where the connected set equals the list. |
| `whenDisconnected` | string[]? | Displays that must be unplugged. |

**`[[profiles.workspaceChains]]`:** A chain is a symmetric group with no anchor
or parent. It stores an ordered list of stable workspace UUIDs, never display
slots. A workspace may belong to at most one chain in a profile, every chain
needs at least two unique entries, and every entry must reference a normal
workspace in that profile. Renaming a workspace is safe.

Only the workspace the user actually switched to starts a chain. Restores made
by that chain do not recursively start another chain. The workspace explicitly
selected by the user is mandatory: Tatami places it with the same pin, pointer,
and global-Recent rules as a standalone activation. Other entries restore first
and the triggering workspace restores last, so focus stays on the user's
selection.

Display placement is deliberately not a static config validation rule. Tatami
resolves it against the displays connected at that moment. After reserving the
triggering workspace, Tatami considers every other member from top to bottom in
`workspaceIds` order. A pinned member uses its configured display when that
display is connected and free. A disconnected pin is skipped instead of being
moved to an unrelated display. An ordinarily dynamic member uses the next
available display, with dynamic placement starting at the pointer display.
`dynamicWorkspaceIds` can give that same chain-only behavior to a pinned
workspace without changing its ordinary pin. If a pin overlaps a display
already claimed by a higher-priority member, or no display remains, that member
is skipped and Tatami continues down the list. This makes `workspaceIds` the
deterministic priority order instead of requiring one display per member.

Chain Dynamic companions claim free displays before the ordinary fallback.
Displays still outside the resolved chain then use the usual restore order:
recent valid history, then a workspace pinned to that display, then an unused
dynamic workspace. Invalid workspace references and cross-chain membership
conflicts remain visible for repair, and their chains do not execute.

Workspace-chain fields:

| Key | Type | Description |
| --- | --- | --- |
| `id` | UUID | Stable chain identifier. Must be unique within the profile. |
| `name` | string? | Optional label shown in Settings; it does not affect activation. |
| `workspaceIds` | UUID[] | Two or more unique normal-workspace IDs in deterministic conflict-resolution order. |
| `dynamicWorkspaceIds` | UUID[]? | Subset of `workspaceIds` whose pinned workspaces use the next free display while being placed as chain companions. Omit when unused. |

Workspace fields:

| Key | Type | Description |
| --- | --- | --- |
| `id` | UUID | Stable identifier. |
| `name` | string | Display name. |
| `symbolIconName` | string? | SF Symbol used in the menu bar / sidebar. |
| `kind` | string | `normal` (default) or `scratchpad`. A scratchpad is **borrow-only**: it is excluded from regular switching, never activates alone, and auto-opens its apps when borrowed beside another workspace. |
| `excludeFromCycle` | bool | When `true`, Next/Previous workspace switching (and adjacent move, assign, and borrow actions) skip this workspace. You can still activate it directly by shortcut, menu, or CLI, and it remains available in Recent workspace. Default `false`. |
| `keyEquivalent` | string? | One-character key for this workspace, held with the switch / assign / borrow modifiers (see `[settings.shortcuts]`). Omit to disable key-equivalent actions for it. |
| `activateShortcut` | string? | Explicit override for the switch combo. |
| `assignAppShortcut` | string? | Explicit override for the assign combo (add the focused app, keeping its other memberships, and switch here). |
| `borrowShortcut` | string? | Explicit override for the borrow combo. |
| `borrowEdge` | string? | Override the default borrow edge for this workspace: `top`, `bottom`, `left`, `right`. Omit to use `settings.switching.borrowDefaultEdge` (or the direction-pick when that's unset). |
| `borrowFraction` | double? | Override the borrowed-block size for this workspace (0.1…0.9). Omit to use `settings.switching.borrowFraction`. |
| `appToFocusBundleId` | string? | Bundle ID of the assigned app to focus on activation. Omit for most-recently-used. |
| `displayHint` | string? | Pin the workspace to a display using `"<uuid>::<name>"` or just `"<name>"`. Omit to open the workspace on the display under the mouse. Falls back to the primary display when the pinned monitor is absent. When a dynamic workspace leaves a display, Tatami refills that display from its own history, but only with a workspace pinned to it or a dynamic one no other display is using. A workspace pinned to a monitor that is currently disconnected is never pulled in. When nothing qualifies, the display is left empty on purpose. |

An app can be registered in several workspaces. Activating a workspace gives it priority for those apps even when they are visible on another display. Registration stays unchanged. Other windows remain in the previous workspace; if none remain, that display uses its existing workspace history to find a replacement. Automatic replacements do not take the apps back.

This priority applies to the app's registered windows, rather than assigning individual documents to different workspaces. Shared Apps are excluded and continue to join every workspace. Priority is tracked while Tatami is running; the app-owner claims themselves are not saved across relaunches. Saved workspace layouts and display history are persisted separately.

App assignment fields:

| Key | Type | Description |
| --- | --- | --- |
| `bundleIdentifier` | string | The app's bundle ID. |
| `name` | string | Display name. |
| `autoOpen` | bool | Launch the app when the workspace activates and reopen it on re-entry if its window was closed. |
| `layout` | string | `tiled` (**Tiled** in the app), `floating` (**Always on Top**; untiled and mirrored above the tiles), or `unmanaged` (**Leave As Is**; left in place and still a member, with no tiling, mirroring, or Screen Recording). Migrated from the pre-1.4 `floating` bool. |
| `iconPath` | string? | Cached path to the app's icon, written automatically. You don't set this by hand. |
