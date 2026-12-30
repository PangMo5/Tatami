# Tatami Demo Lab

Demo Lab records Tatami in a dedicated Mac. Eight local apps share a project
about a riverside photo walk. Tatami handles their real windows, shortcuts,
focus, and layouts. Nobody needs an account or a live conversation to
reproduce the shoot.

## Publication contract

[`publication.json`](publication.json) is the inventory and editorial budget.
It maps each scene to its website section and limits duration and delivery size.

The opening film starts with a missing detail on a poster. Borrow Chat to
check the time, save the edit while the answer is visible, then press the same
shortcut to return Chat. Switch to Review and back. The two returns must
restore the same three windows to their original positions.

Give each feature film a question someone could have while working. Begin
with the relevant windows visible, show the real input, and leave time to
read the result. Put setup work in pre-roll. Preserve the interaction timing,
including the wait for a response. Use the [coverage map](docs/COVERAGE.md)
to choose a film and see what the recording can establish.

## Capture → export → review → install locally

Use the existing dedicated Tart VM, not your everyday desktop. `reset` and
`seed` quit Tatami and change its preferences in whichever machine runs them.
Config and layout files are isolated under `.build/lab/`; the preferences domain
is backed up separately and can be restored with `democtl restore`.

```sh
# Host: run from the repository root.
mise exec -- swift build --package-path Tools -c release
TOOL=Tools/.build/release/tatami-tools
mise exec -- "$TOOL" vm-sync

# Guest: a fresh seed for every scene. Existing takes are never overwritten.
mise exec -- tart exec tatami-demo /Users/admin/DemoLab/.build/tools/tatami-tools capture \
  --root /Users/admin/DemoLab --output /Users/admin/DemoLab/recordings/publish

# Host: fetch that exact batch, including originals, metadata and scene snapshots.
GUEST_DIR=DemoLab/recordings/publish mise exec -- "$TOOL" vm-fetch-recordings DemoLab/recordings/publish

# Host: new output directory; no ambiguous “latest take” selection.
mise exec -- "$TOOL" export --takes DemoLab/recordings/publish --output ~/Downloads/TatamiDemoLab-review

# Open index.html and inspect playback, opening frames, actions and every feature.
# Install the verified bundle into this checkout only; this does not push or deploy.
mise exec -- "$TOOL" install-assets ~/Downloads/TatamiDemoLab-review
```

The host needs Xcode 27.2 with Swift 6.4, `tart`, `mpv` with libass and libx264,
`ffmpeg` with libx264 and `ffprobe`. Run host commands from the repository root. The guest needs Xcode
Command Line Tools. For `ai-start`, install the Codex CLI on the guest PATH
and leave it signed out. Source sync carries the compiled automation executable, so
the guest does not download packages. The recorder remains an independent
SwiftPM package outside Tatami's product dependency graph.

Automation uses `swift-subprocess`, ArgumentParser, SwiftSoup, Hummingbird, Swift Service Lifecycle,
`swift-markdown`, `swift-cmark` and Swift Crypto. Foundation handles JSON and
property lists. Capture acceptance, localization units and editorial budgets
remain Tatami-specific rules. `Tools/Package.resolved` pins the dependency graph.

The export host also needs Fontconfig. Before encoding, the lab verifies the requested font family and coverage of every caption character. The OCR audit separately compares overlaid narration with the narration timeline.

## A small set of useful apps

| Workspace | Apps | Actual work |
| --- | --- | --- |
| Code | Canvas + Editor + Terminal | Update the event time in the editor and see the saved poster change. |
| Studio | Canvas + Docs + Editor | Keep a preview in view while switching between two references in a Stack Group. |
| Design | Canvas + Docs | Change the theme, inspect the saved draft, or export a PNG. |
| Write | Editor + Docs | Read the brief, edit the headline, save the draft. |
| Review | Review + Docs | Read saved copy, run checks, comment and approve. |
| Chat | Chat | Type and send a local demo reply. |
| Build | Terminal | Execute the real Tatami CLI and bundled automation scripts. |
| Notes (Borrow only) | Notes | Add a follow-up and complete a checklist item. |
| Focus | Canvas + Notes | Work with a per-workspace Always on Top note. |
| Shared app | Monitor | Follow project status or inspect events from real Tatami hooks. |

All eight apps use persisted local data. Saving changes what Review and Canvas
read. The Canvas export writes an actual image. Notes and messages survive
workspace switches. Terminal executes an explicit command allowlist and bundled
scripts, and hooks receive Tatami's real environment.

`ai-start` runs the installed Codex CLI through Tatami. The capture tool binds
a test provider to an ephemeral loopback port for the duration of the take.
The guest launcher creates a configuration in an empty, temporary `CODEX_HOME`.
The driver checks the process ID and configuration before clicking the Codex
button. The provider accepts an anonymous prompt containing the fixture apps
and returns the scene’s `exampleRecommendation`. Record this scene through
`tatami-tools capture`. An ordinary Tatami launch cannot run the example.

`ai-draft` demonstrates the clipboard path. After copying the prompt, the
driver places a sample reply on the guest pasteboard. Both films label the
sample answer. Neither measures a model’s response time or suggestion quality.
Keep the example workspace and stack names in `Localization/Films.json`.
`localize-scenes` translates the names in both replies and their corresponding
UI and assignment checks. In the CLI scene, select only Editor, Docs and
Canvas. The driver checks the executable path shown in the button’s help text
against the first Codex executable on the capture process’s PATH.

## Capture and assertions

A scene has two phases:

- `setup` runs **before** recording: teardown, app launches, workspace warm-up,
  fixture state and layout preparation.
- `steps` are the visible demonstration. `openingApps` must have visible windows
  with stable geometry before the recorder starts. `autoopen` is the deliberate
  exception: a short empty opening is the point of that feature.

The capture gate checks system permission/settings windows before recording and
around every action. It also sees a permission dialog that is behind another
window. Resolve that dialog; do not crop it out or suppress the error.

For `first-workspaces`, `seed --starter-workspaces --keep-window` uses
[two empty tasks](config/tatami-starter.toml.in) so the app picker and
live-practice consent are exercised from a blank draft. Use the demo guest
for this scene too. The last step saves real workspace assignments there.

**Recorder access is not Tatami access.** Earlier takes contained a stale
Tatami Screen Recording request despite the recorder passing `doctor`.
Tatami's Always on Top uses its own ScreenCaptureKit stream. A throwaway recorder
warm-up alone cannot validate that path. Warm up the `shared` scene and inspect
its actual monitor before accepting it. The default shared Monitor no longer
auto-opens in every scene; `shared` explicitly launches it off camera.

`waitWindows` waits for the named apps and stable window geometry.
`saveLayout` / `assertLayout` compare the same window IDs and their bounds after
workspace switches, Borrow returns, and zoom restoration. Missing or additional
windows and coordinate changes beyond 4 points fail the take.

`key` and `hold` generate their own keycasts from the actual input. Published
scenes may not use a `keys` label to pretend a CLI operation was a keystroke.
The recorder refuses startup without an encoded frame, and gives the scene its
first-frame monotonic timestamp so subtitles share the movie's clock.

## Presentation

The camera keeps the full desktop. Exports place a 168 px band above it for
the chapter, narration, and keys. A single display fills 1920×1200 below
the band for a 1920×1368 movie. Two displays share 1920×600 below the band
for a 1920×768 movie. Check that the menu bar, confirmation panels, and
controls remain visible throughout a transition.

Use `posterSeconds` for a specific frame or `posterCaptionIndex` to follow
the same caption across languages. The exporter checks the selected frame
against the caption fades. Each poster has its own content hash, so changing
it leaves the movie URL alone.

Caption edits may reuse an original only when every recorded action, typed input,
assertion and delay is unchanged. The exporter verifies the frozen scene hash and
compares those actions before replacing narration on the original timeline.
Original and edited scenes and timelines are both included in the evidence.

Every take has:

- `.mov`: clean camera original.
- `.ass`: editable narration and actual keycast timing.
- `.timeline.json`: all events with start/end times.
- `.take.json`: pass/fail, scene hash, Tatami version, locale, per-output frame/drop counts, capture epochs and overlay mode.
- `.scene.json`: the exact scene bytes frozen when recording began.

A failed take stays available for diagnosis but cannot enter the exporter.
Exports require a verified capture contract, clean narration, at most 1%
dropped frames, timely opening captions and matching movie/timeline duration.
The output must fit its time/size budget, use H.264/yuv420p, and survive a complete
FFmpeg decode. `faststart` places the MP4 header before the media payload.
The exporter renders the captions to a temporary lossless file. It uses the
opening keyframe for the first step and verifies a keyframe at or immediately
before each later step in the localized MP4.

The export bundle includes a playback gallery, posters, sampled evidence frames,
source/delivery hashes and all sidecars. Automated acceptance does not replace
watching the action: in particular, shared-window mirroring and focus targets
still need visible verification. Website players use native controls and
`preload="none"`; playback is deliberate and only one video plays at a time.
The opening poster loads immediately. Each playlist shares its thumbnail
with the player as it approaches the viewport. Check a direct link to an
inactive tab, a quick tab change before the first frame, and a page with
scripts disabled. A failed media request should reveal the steps and let
the viewer retry the selected step.
Each film links to its related configuration keys. Its expandable steps use
the recorded timeline for that language. Test a jump from an unloaded player,
then jump between adjacent steps while the video plays. Check the displayed
frame and key labels. The browser can finish seeking before it presents a new frame.
Arrow keys, Home/End and per-film links work without opening a disclosure.
On a phone, check the current caption under the player while the list is
closed, including after pausing on a step.

For two-screen capture, the suite connects a real guest-side virtual display,
records each display independently, and aligns them by first-frame timestamps.
See [the verified VM setup](docs/MULTI-DISPLAY.md).

## Work on one scene

Run the capture commands inside the dedicated guest:

```sh
.build/DemoLab/bin/democtl doctor
.build/DemoLab/bin/democtl reset
.build/DemoLab/bin/democtl seed
.build/DemoLab/bin/democtl scene tour --dry-run    # prints setup and visible steps
.build/DemoLab/bin/democtl take tour --output recordings/iteration/tour.mov
# Host: after fetching that batch; run from the repository root.
Tools/.build/release/tatami-tools export --takes DemoLab/recordings/iteration \
  --output ~/Downloads/TatamiDemoLab-iteration --scenes tour
```

`democtl scene` rehearses with a live overlay. Recorded `take` defaults to
`--overlay off`; only that mode is accepted for publication. The live rehearsal
panel is not the export design. `subtitle burn` can render the sidecar into a
viewing copy, but use `tatami-tools export` for budget checks, web encoding and evidence.

Finish with `democtl quit`, `democtl display disconnect`, and `democtl restore` in the guest.
Original host preferences and host Tatami are not involved in the VM workflow.

## Development and reference

```sh
mise exec -- swift test --package-path Tools --no-parallel
mise exec -- swift run --package-path Tools tatami-tools build-tool-notices --check
mise exec -- swift run --package-path Tools tatami-tools bundle-apps
DEMOLAB_LOCALIZATION_DIR="$PWD/DemoLab/.build/DemoLab/Localization" \
  mise exec -- swift test --package-path DemoLab --no-parallel
```

- [Scene vocabulary](docs/SCENES.md)
- [VM setup](docs/VM-TART.md)
- [Permissions](docs/PERMISSIONS.md)
- [Real multi-display capture](docs/MULTI-DISPLAY.md)

## Five-language production

The supported languages are `en`, `ko`, `ja`, `zh-Hans` and `zh-Hant`.
`Localization/Localizable.xcstrings` owns fixture UI and seeded content;
`Localization/Films.json` owns film titles, narration and scripted human input.
`Localization/Interface.json` owns the review gallery. The product's existing
catalog supplies native Tatami AX labels when a stable control identifier is
not available. User-chosen app, workspace and profile names remain unchanged.

```sh
Tools/.build/release/tatami-tools localize-scenes
Tools/.build/release/tatami-tools vm-sync
# Inside the guest:
.build/tools/tatami-tools capture --locale ko --output recordings/ko-batch
# After fetching that explicit batch to the host:
Tools/.build/release/tatami-tools export --locale ko --takes DemoLab/recordings/ko-batch --output ~/Downloads/Tatami-ko
```

Each recording seeds the fixture and Tatami language together. Human input and
its assertions come from the same reviewed text. CLI commands and their actual
machine output remain unchanged. The final delivery is 30 fps, so the batch
also captures at 30 fps without unnecessary 60 fps sampling.

`tatami-tools record-locales` identifies missing or rejected takes for each locale.
It never treats an English capture as proof of a translated UI. A failed scene
stays available for diagnosis; another language can continue independently.

Check small utility windows at every recorded size. Leave the title, the
action being performed, and its result readable when another app appears.

For a local website preview that outlives the terminal command, run
`Tools/.build/release/tatami-tools preview-site --background` from the repository root.

On a Mac, pass the printed preview URL to the WebKit playback check.
It opens each film from a step link before loading any video, then checks
every step against the localized manifest at desktop and phone widths.

```sh
mise exec -- swift DemoLab/scripts/audit-playback.swift "$PREVIEW_URL"
```

Append locale codes such as `ko ja` for a shorter run. The check uses a
temporary WebKit data store and permits scripted playback. It compares the
first frame after each jump with the selected transcript step. Check real
clicks, keyboard navigation, and the browser's playback policy separately.

To check the site's video delivery locally, build the site into `dist` and
start `wrangler dev --local` with the version in the site deployment workflow.
Wrangler indexes the MP4 sizes in that directory before bundling the Worker.
Run `node --test web/worker/videos.test.mjs` and pass the local Worker URL to
the same WebKit check. A `Range: bytes=0-1` request should return `206` and
two bytes for both `/tour.mp4` and `/media/ko/tour.mp4`.
