<!-- LANGUAGE-LINKS:START -->
[English](CLI.md) · [한국어](ko/CLI.md) · [日本語](ja/CLI.md) · [简体中文](zh-Hans/CLI.md) · [繁體中文](zh-Hant/CLI.md)
<!-- LANGUAGE-LINKS:END -->

# Tatami command-line reference

The `tatami` command controls the running Tatami app. Open Tatami before you start. You can close its settings window and leave it in the menu bar.

## Install

Go to **Settings → General → Command Line → Install** to create a symbolic link at `/usr/local/bin/tatami`. macOS asks for an administrator password when you install or remove it. Updating the app in place updates the CLI too. Reinstall the link if you move or rename the app.

Verify both the executable and the running app:

```sh
tatami --version     # bundled CLI version, no app connection required
tatami version       # version reported by the running Tatami app
```

Try [the demo script](https://tatami.pangmo5.dev/#demo-cli) with your own workspaces. Replace `Design` and `Notes` with names from the first command. The last command brings a second workspace alongside the first one.

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

If Tatami asks for a side, press an arrow key or H, J, K, or L. Use `tatami workspace dismiss-borrow` to return the borrowed workspace on the display under the pointer.

## Command overview

```text
tatami version [--json]

tatami profile list [--json]
tatami profile activate <profile> [--json]
tatami profile rename <profile> <new-name> [--json]
tatami profile duplicate <profile> [--name <name>] [--json]

tatami workspace list [--profile <profile>] [--json]
tatami workspace apps <workspace> [--profile <profile>] [--json]
tatami workspace activate <workspace> [--profile <profile>] [--json]
tatami workspace rename <workspace> <new-name> [--profile <profile>] [--json]
tatami workspace duplicate <workspace> [--profile <profile>] [--name <name>] [--json]
tatami workspace next [--json]
tatami workspace previous [--json]
tatami workspace recent [--json]
tatami workspace move-app <direction> [--json]
tatami workspace assign-app to <workspace> [--profile <profile>] [--json]
tatami workspace assign-app next [--json]
tatami workspace assign-app previous [--json]
tatami workspace assign-app recent [--json]
tatami workspace borrow from <workspace> [--json]
tatami workspace borrow next [--json]
tatami workspace borrow previous [--json]
tatami workspace borrow recent [--json]
tatami workspace dismiss-borrow [--json]

tatami window focus <direction> [--json]
tatami window cycle <direction> [--json]
tatami window resize <direction> [--json]
tatami window swap <direction> [--json]
tatami window toggle-fullscreen [--json]
tatami window toggle-floating [--json]
tatami window toggle-shared-floating [--json]
tatami display focus <direction> [--json]

tatami layout toggle-orientation [--json]
tatami layout balance [--json]
tatami layout reset [--json]
tatami layout toggle-tiling [--json]

tatami app toggle-workspace [--json]
tatami app toggle-shared [--json]

tatami hook list [--json]
```

Run `tatami help` or `tatami help <command>` to check the commands in your version. For help with a specific command, add `--help` at the end.

## Select profiles and workspaces

Every `<profile>` and `<workspace>` selector accepts either its current name or
UUID. A workspace name is resolved inside the active profile unless
`--profile` is supplied. A workspace UUID is globally unique and can therefore
select an inactive profile without `--profile`. `workspace borrow from` is the
exception: Borrow only accepts a workspace in the active profile, so switch
profiles first when necessary.

If a name is duplicated in the search scope, Tatami fails without changing
anything and prints every candidate UUID. Use one of those UUIDs to retry.

The original flat commands remain available as compatibility aliases for
existing scripts. They are intentionally hidden from root help so new usage is
organized by domain:

- `tatami list-workspaces` is `tatami workspace list` for the active profile.
- `tatami list-apps <workspace>` is `tatami workspace apps <workspace>` for the
  active profile.
- `tatami activate <workspace>` is `tatami workspace activate <workspace>` for
  the active profile.

Profile/workspace rename and duplicate commands update `config.toml`
transactionally. Duplication also copies saved layouts before publishing the
new config; a layout-copy failure leaves the configuration unchanged.

CLI duplication copies the complete item rather than opening the app's
selection sheet. `workspace duplicate` clears the new workspace's key
equivalent and explicit activate/assign/borrow shortcuts because the copy lives
in the same profile. `profile duplicate` clears the new profile's switch
shortcut and auto-activation rule, but keeps its workspaces' shortcuts because
workspace bindings are isolated by profile. Use Duplicate in the app when you
want to choose individual workspaces, apps, settings, or saved layouts.

<a id="run-dispatcher-commands-by-domain"></a>

## Which commands wait for a result?

Choose a command by what you want to control. The `profile`, `workspace`, `window`, `display`, `layout`, and `app` commands use the same actions as Tatami’s keyboard shortcuts and trackpad gestures.

`profile activate` and `workspace activate` wait for activation to finish. They return `completed` on success and report an error on failure. A Scratchpad opens only through Borrow. Use `workspace borrow from <workspace>` for it.

Most window and layout commands return `accepted` as soon as Tatami accepts the request. The window may stay put. For example, `window focus left` has nowhere to move focus if there’s no tile on the left.

Check the current state before repeating a toggle after a timeout or interruption. Running the command twice can undo the first change.

### Profiles and workspaces

| Command | Behavior |
| --- | --- |
| `profile activate <profile>` | Switch profiles and wait for activation to finish. |
| `workspace activate <workspace> [--profile …]` | Activate the workspace and its owning profile when necessary, then wait for completion. |
| `workspace next` / `previous` / `recent` | Switch to the next or previous workspace in the list, or return to the most recently used workspace. |
| `workspace move-app next` / `previous` | Move the focused app to the next or previous workspace and switch there. This removes its other assignments in the current profile. |
| `workspace assign-app to <workspace> [--profile …]` | Add the focused app without removing its existing workspace memberships, switch profiles when necessary, and activate the target. |
| `workspace assign-app next` / `previous` / `recent` | Add the focused app without removing existing memberships, then switch to the relative workspace. |
| `workspace borrow from <workspace>` | Borrow a workspace in the active profile. With a fixed edge it opens immediately. Otherwise Tatami asks which side to use. |
| `workspace borrow next` / `previous` / `recent` | Borrow the next, previous, or most recently used workspace. |
| `workspace dismiss-borrow` | Return the borrowed workspace on the display under the pointer. |

Persistent app membership and layout commands open a confirmation HUD by default. The command changes the configuration only after you confirm, then shows its result in the same HUD. Configure each action in Settings → General → Confirm Before Changes. "Don't ask again" disables only that action after confirming; cancelling leaves it enabled.

### Windows and displays

| Command | Behavior |
| --- | --- |
| `window focus left` / `right` / `up` / `down` | Focus a neighboring tiled window. |
| `window cycle next` / `previous` | Cycle inside the visible Tatami workspace. |
| `window resize grow` / `shrink` | Adjust the focused BSP split by one step. |
| `window swap left` / `right` / `up` / `down` | Swap the focused window with its neighbor. At the edge, adjust the split to put the window on the requested side. |
| `window toggle-fullscreen` | Zoom the focused window to fill its workspace. Run again to restore the layout. You stay on the same macOS Desktop. |
| `window toggle-floating` | Switch the focused app between Always on Top and Tiled in this workspace. Tatami adds it to the workspace if needed. Turning off Always on Top keeps it here. |
| `window toggle-shared-floating` | Toggle Always on Top across workspaces. Tatami adds the focused app to Shared Apps if needed. Turning off Always on Top keeps the app shared and tiles its windows. |
| `display focus next` / `previous` | Focus the workspace on an adjacent display. |

CLI and gesture window cycling is immediate. The held-modifier switcher session
is specific to a real global shortcut.

### Layout and tiling

| Command | Behavior |
| --- | --- |
| `layout toggle-orientation` | Toggle the focused split orientation. |
| `layout balance` | Even out rows and columns while keeping split directions, tile order, and stacks. Works with any Auto-balance setting. |
| `layout reset` | Rebuild the splits in the current tile order using `splitType`. Keep each stack together. |
| `layout toggle-tiling` | Pause or resume automatic tiling on every display. Workspace switching still works. |

If a script used `tatami layout balance` with Auto-balance off to rebuild the
layout, use `tatami layout reset` for that step. Both commands act on the
workspace containing the focused tile, including a borrowed workspace. If the
focused window is outside the tiled layout, neither command changes it.

### Focused app

| Command | Behavior |
| --- | --- |
| `app toggle-workspace` | Remove the focused app if it is already in the active workspace. Otherwise move it from any other workspace in the active profile into this one as Tiled. |
| `app toggle-shared` | Add the focused app to Shared Apps as Tiled, or remove it if it is already shared. |

### Hooks

`tatami hook list` reports every configured hook, including disabled and
invalid entries. Add, edit, delete, enable, or disable hooks from
**Settings → Hooks**, or edit `[[hooks]]` directly in `config.toml`. Hand edits
remain supported and are picked up live.

Supported events are `tatamiLaunched`, `profileChanged`, `workspaceActivated`,
and `hud`. `tatamiLaunched` is published once per Tatami process after startup
has resolved the active profile. Its payload contains that profile and omits
`previousProfile`, `workspace`, `display`, and `hud`. It is separate from the
startup `profileChanged` event, so hooks can subscribe to either or both. The
`hud` event mirrors compact action-feedback content for integrations such as
SketchyBar.

The Settings editor keeps the executable and every argument in separate
fields. They map directly to `command[0]` and its remaining argv values. Tatami
does not combine them into a shell command, split arguments on spaces,
interpret quotes, or expand variables. Choose a shell explicitly when shell
syntax is required, such as an executable of `/bin/zsh` with separate `-lc`
and script arguments. For fish, use the path returned by `which fish`, then add
`-c` and the command text as separate arguments. For example, `command ls`
bypasses a user-defined `ls` function. Tatami sends the hook event on standard
input, so a command that consumes standard input receives that JSON event.

The full event, standard-input, environment, working-directory, and timeout
contracts are documented in the
[configuration reference](https://tatami.pangmo5.dev/configuration.html#hooks).

## JSON output and exit status

Put `--json` at the end of the command. Use `tatami profile list --json`. Putting the option before the subcommand, as in `tatami --json profile list`, gives a usage error.

Examples:

```sh
tatami profile list --json
tatami workspace apps "Coding" --profile "Dual" --json
tatami window focus left --json
```

Successful JSON is written to standard output. A dispatcher result has this
shape:

```json
{
  "command": "window.focus.left",
  "title": "Focus left",
  "status": "accepted"
}
```

`command` and `status` are stable scripting fields; `title` follows the running
app's language and is for display.
Profile, workspace, app, hook, and mutation commands return structured objects
with their identifiers and relevant metadata rather than wrapping plain text.

After arguments have parsed, failures use `{"error":"…"}` on standard error
and exit nonzero. ArgumentParser usage/help diagnostics remain plain text. A new
CLI also rejects plain output from an older running Tatami when `--json` was
requested, instead of silently treating it as machine-readable data.

## Socket and development isolation

By default both processes use `tatami.socket` in the current user's Darwin
temporary directory. Set `TATAMI_SOCKET_PATH` to an absolute path to isolate a
development app/CLI pair; the app and CLI must receive exactly the same value.

```sh
socket="${TMPDIR%/}/tatami-example.socket"
TATAMI_SOCKET_PATH="$socket" /path/to/Tatami.app/Contents/MacOS/Tatami &
TATAMI_SOCKET_PATH="$socket" /path/to/tatami workspace list
```

The app owns the socket. If it is not running, the CLI exits nonzero and asks
whether Tatami is running.

## Scripting examples

Select by UUID and let `jq` validate the JSON contract:

```sh
profile_id="$(tatami profile list --json | jq -r '.[] | select(.isActive).id')"
tatami workspace list --profile "$profile_id" --json \
  | jq -r '.[] | [.id, .name, .kind] | @tsv'
```

Check that Tatami accepted the request before continuing the script.

```sh
if ! result="$(tatami layout balance --json)"; then
  printf 'Tatami layout command failed\n' >&2
  exit 1
fi
printf '%s\n' "$result" | jq -e '.status == "accepted"' >/dev/null
```
