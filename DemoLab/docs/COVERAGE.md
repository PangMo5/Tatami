# Demo coverage and verification

The [publication inventory](../publication.json) lists an opening film and
32 focused demonstrations. Each locale has its own Tatami UI, fixture content,
typed input, captions, and capture assertions. Select takes for each language
by checking the recorded actions and capture quality before export.

## Captured coverage

| Collection | Films | Demonstrated behavior |
| --- | --- | --- |
| Workspaces | 4 | One key with three modifier sets, direct/recent/ordered switching, auto-open/reopen, and app assignment changes. |
| Profiles and displays | 5 | Profile switching, GUI profile duplication, selective workspace copying, two-screen chains, cross-display focus, automatic profile activation on connect/disconnect. |
| Tiling and focus | 9 | Insert/close, swap, split orientation, resize/balance, drag, workspace zoom, directional focus, MFF/FFM, held/quick window switcher, Stack Groups, native visual layout editor. |
| Borrow | 3 | Conversation alongside work, persistent scratchpad, edge selection, cross-block focus, full activation and return. |
| Window modes | 3 | Per-workspace Always on Top, Shared Always on Top, interactive mirrors, Leave As Is and its inclusion in the window switcher. |
| Automation | 3 | Real CLI output, a multi-command focus-session script, lifecycle/HUD hooks, atomic TOML edits with live reload. |
| Guided Setup | 5 | A first draft with an installed CLI, Welcome samples, two workspaces built by hand, live practice with consent, Settings search, and a pasted proposal with Stack Groups and a scratchpad. |

The opening film starts with a poster, editor, and terminal. Borrow Chat,
read the meeting time, save the edit, and return Chat. Run the poster checks
in Review and switch back. Check the saved headline, all three review checks,
and the window identities and frames after both returns.

`workspace-keys` shows three uses of the same destination key. Switching
changes the whole workspace. Borrow places Chat beside the draft. Adding
the editor to Chat keeps its original assignment too. `membership` separately
demonstrates moving an app and removing its old assignment. The automation
films run actual CLI commands and hook processes. The display films change
the guest's display configuration.

The profile, workspace-switching and drag films switch between tasks that
are already open. The auto-open film shows the cost of launching an app or
reopening a closed window.
For a manual profile change, check which app receives keyboard input on both
sides of the switch. The expected windows can already be at the correct
coordinates behind a full-size window from the outgoing profile. Verify the
complete visible set and frontmost app as well as the restored layout.

`ai-start` starts with two empty workspaces. Select Editor, Docs and Canvas,
then choose Writing & Research before requesting a Codex draft.
Check that Writing contains the pair and Design review contains only Canvas.
Verify that accepting the draft leaves the desktop unchanged. After consent,
check all three assignments and the visible editor and document windows.
`ai-draft` starts with an existing configuration and shows the clipboard route.

`first-workspaces` starts with two empty workspaces. Open manual setup
before recording. Add Editor to Write, reopen the editor, then assign
Canvas to Review from Manage All Apps. Check the draft and the desktop
before agreeing to practice. Both assignments must be absent from the live
configuration until consent. Afterward, verify both assignments and check
that only the editor is visible.

The `unmanaged` scene opens Chat and Terminal before recording so that the
viewer sees two workspace switches with Monitor at a fixed frame. Its badge must
be visible after the drag, hidden behind Chat and Terminal, and visible again
each time the switcher brings Monitor forward. Inspect the transitions in the
recording too. The position of the window alone cannot establish visibility.
For a cold launch check, also run the same steps without opening Chat or Build
in setup. Their first windows can grow from a small frame to cover Monitor.

## Evidence and acceptance

Every accepted take must pass its real action/state/layout assertions, match the
current localized capture actions and timing, and lose at most 1% of frames per output.
Text-only revisions preserve the source scene hash and add the edited scene hash.
Exports check the whole MP4, H.264/yuv420p encoding, editorial duration/size
budgets, first-caption timing and the shared movie/timeline clock.

The export's `evidence/` directory contains frozen scene JSON, capture
metadata, subtitles, timing, and sampled frames. Keep OCR results and browser
checks with the batch they evaluated. A successful export alone cannot verify
that text is readable, a mirror updates, or a link seeks to the right action.

Film colors come from the website dark palette. Caption fonts are selected for
the recorded language. Media URLs include the delivery hash, so a replacement
movie and its poster cannot silently mix with the previous generation.

## Coverage limits

- **Native macOS fullscreen return:** the published `fullscreen` film shows
  Tatami workspace zoom and restore. Test native fullscreen separately with
  `scenes/native-fullscreen.json`. An earlier take (`recordings/v4-edge1/fullscreen*`)
  left both windows at full-workspace size. The new VM check restored the original
  Canvas and Docs frames after both operations. The cause of the earlier failure
  remains unconfirmed.
- **Physical gestures:** Guided Setup demonstrates its interactive Welcome preview,
  live-practice consent, and real keyboard shortcuts. Physical three/four-finger
  recognition is not claimed from the VM.
- **AI:** the CLI film uses a loopback test provider. The clipboard film
  uses a prepared reply and stops at the draft. Neither film exercises a
  live model or a signed-in account.
- **Multiple monitors:** two guest-side CoreGraphics displays were enumerated,
  managed and independently captured, then aligned by timestamp. This does not
  establish physical dock, mixed-DPI, HDR or cable behavior. The private helper
  lives only in Demo Lab and needs validation on another guest OS version.
- **Coverage:** the collection covers the main interactions above. It is not
  exhaustive QA for every preference, language, update flow or hardware variant.

## Capture defects corrected

The driver now preserves numeric-pad/function identity on arrow events. An A/B
probe on the same registered hotkey isolated that missing input metadata.
[Apple's numericPad documentation](https://developer.apple.com/documentation/appkit/nsevent/modifierflags-swift.struct/numericpad)
describes arrow-key identity. Native controls are scrolled into view before
clicks; covered normal-stacking windows are selected through Tatami's real
switcher. Source sync and fetch use unique archives to remove virtiofs filename
reuse, and fetch verifies guest/host hashes.

The old claim that a macOS VM could never have a second display was incorrect.
The working guest-side API is documented in
[DeskPad's CoreGraphics interface](https://github.com/Stengo/DeskPad/blob/main/DeskPad/CGVirtualDisplayPrivate.h).
See [MULTI-DISPLAY.md](MULTI-DISPLAY.md) for the actual setup and reproduction.

The membership film cancels one move, verifies the original assignment, then confirms a move and verifies removal from the original workspace. Always on Top receives the first click without preactivation and confirms both layout changes. Workspace copying confirms an overwrite and shows the disabled matching source. The AI example explicitly confirms draft replacement while checking that the desktop layout remains unchanged.

The offline OCR audit accepts `--cpu-only` to select supported CPU compute devices explicitly when hardware acceleration fails. Recognition accuracy, sampling, and pass criteria stay the same; the report records the selected compute mode.

## Graphics corruption reproduction

A September 2026 recording investigation reproduced scrolling-preview corruption with both Tatami 1.13.0 and the 1.14.0 candidate in the same running VM. Separate guest PNG screenshots also contained magenta regions, so final MP4 encoding was not the origin. Guest WindowServer and Tatami logs reported GPU hangs, aborted Metal command buffers, and display-space flushing for GPU recovery.

After restarting only the Tatami VM, the same preview and HUD checks passed in both windowed and headless modes. This does not establish that headless mode, concurrent VMs, or a specific app revision caused the graphics failure. Another project's VM remained running throughout. The older delivered 1.13.0 videos being clean did not prove that the same build would remain clean in a later unhealthy VM session.

The earlier refreshed demo batch passed structural, decoder, and OCR checks but was subsequently rejected by visual review. Treat those automated checks as separate evidence, not a final visual pass. Keep the affected recordings for diagnosis and require renewed visual acceptance before treating replacements as publication-ready. See the VM recording guide for the recovery and review procedure.
