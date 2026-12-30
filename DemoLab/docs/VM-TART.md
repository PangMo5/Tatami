# Recording in a Tart VM

The dedicated `tatami-demo` guest isolates personal windows, preferences and
permissions from the shoot. The project walkthroughs use macOS 27.2.1, a fixed
1920×1200 primary display, the installed Tatami app, and eight fixture apps.
A guest-side virtual display provides a second real screen; see
[MULTI-DISPLAY.md](MULTI-DISPLAY.md).

## Prepare the guest

The host needs Apple silicon, Xcode 27.2 with Swift 6.4, and Tart with `exec`
support. The guest needs the Tart agent, Command Line Tools, and a copy of
Tatami. Run host commands from the repository root in a mise shell. The
examples assume `~/DemoLab` on the guest.

```sh
swift build --package-path Tools -c release
Tools/.build/release/tatami-tools vm-bootstrap
```

Bootstrap fixes the display at `1920x1200px` with `--no-display-refit`, so moving
the host's VM window cannot change the recording canvas. The lab share mounts
at `/Volumes/My Shared Files/demolab`.

Place the Tatami build in the lab share before provisioning:

```sh
ditto /Applications/Tatami.app DemoLab/.build/Tatami.app
TATAMI_APP="/Volumes/My Shared Files/demolab/.build/Tatami.app" \
  Tools/.build/release/tatami-tools vm-provision
```

Provisioning accepts `TATAMI_DMG` instead of `TATAMI_APP` as well. SwiftPM builds
on the guest's local disk, not the shared filesystem. App bundling registers
every fixture with LaunchServices so Tatami can resolve assigned bundle IDs.

Open the guest through its VM window or Screen Sharing. Grant missing access
through System Settings, following [PERMISSIONS.md](PERMISSIONS.md). Test both
the recorder and Tatami's Always on Top path. The current agent launch path
has capture/input access; a new image or launcher must be checked separately.
Do not edit TCC database rows or treat a recorder-only warm-up as proof of
Tatami's mirroring permission.

## Record an explicit batch

For `ai-start`, put the official `codex` executable on the recording guest's
PATH. This scene needs direct launch and the [loopback example](../README.md#a-small-set-of-useful-apps)
provided by `tatami-tools capture`. Leave personal accounts out of the guest.
Check that the guest and Tatami resolve the same Codex executable. The
driver verifies the isolated launch and locates the button by its executable
path so a change in the account badge cannot redirect a click.
Record `ai-draft` in a separate batch without a detected CLI or an available
Apple Intelligence model so the existing conversation controls are visible.

```sh
# Host: sync current sources and rebuild in the guest.
Tools/.build/release/tatami-tools vm-sync

# Guest: each scene gets fresh lab data and preferences suppression.
tart exec tatami-demo /Users/admin/DemoLab/.build/tools/tatami-tools capture \
  --root /Users/admin/DemoLab --continue-on-error \
  --output /Users/admin/DemoLab/recordings/review-batch

# Host: a new destination, retaining originals and all provenance sidecars.
GUEST_DIR=DemoLab/recordings/review-batch \
  Tools/.build/release/tatami-tools vm-fetch-recordings DemoLab/recordings/review-batch

Tools/.build/release/tatami-tools export --takes DemoLab/recordings/review-batch \
  --output ~/Downloads/TatamiDemoLab-review
```

Use `--scenes tour cli desk` to rehearse a subset. Capture never overwrites an
existing take. `--continue-on-error` preserves failures, cleans between scenes,
and exits nonzero if any scene failed. `capture-report.json` names every result.
The exporter checks a passed take against the scene frozen at capture time.
You can revise a title, summary, or existing caption or chapter text. Record
a new take if the UI, typed input, actions, assertions, or timing changes.

Check free space on both machines before recording, fetching, building, and
encoding. The guest disk image can grow on the host even if the guest reports
plenty of space. Leave room for the original recordings, the transfer archive,
and export intermediates. Stop before starting another batch if space is low.
Run heavy encoding and compilation separately from capture. The VM and host
share CPU resources, and dropped frames are measured per display.

## Rendering health and VM ownership

Select the recording VM by its exact configured name. Other projects can use Tart at the same time. Inspect the VM inventory and confirm which task owns the target before stopping or restarting it; never select the first running VM or terminate all Tart processes. Preserve the target VM's shares, display settings, and in-flight capture files.

Before a batch, exercise both a scrolling Guided Setup preview and a confirmation HUD entering, changing content, and disappearing. Inspect the transitions frame by frame in a short recording, not only settled screenshots. Repeat this check after a graphics error or a change to the VM session. An idle-screen recorder warm-up does not cover these paths.

If a preview, material, or HUD becomes black or magenta, reject the take and preserve the original movie, scene, timestamps, and VM logs. Compare the camera original with the export, and obtain separate PNG screenshots inside the guest. When possible, reproduce the same scene with a previously known app build. These comparisons distinguish export defects from failures already present in the VM's graphics or capture path.

Check the guest's WindowServer and application logs for GPU hangs or aborted Metal command buffers. Finish or abort the recording cleanly before restarting only the owned VM. Then repeat the same scrolling and HUD transitions before starting another batch. Restart recovery is evidence about the VM session, not proof that a particular app change or concurrent VM caused the failure.

Do not hide corruption by cropping frames, disabling product effects, or repeatedly recording until a sampled still happens to look correct. A restart or a windowed launch is not an acceptance check by itself. Decoder success, OCR success, low frame loss, and passing state assertions can all coexist with visibly corrupt content. Reject even brief black remnants during appearance, scrolling, resizing, and dismissal.

Use the owned VM's name explicitly when collecting graphics diagnostics:

```sh
tart list
tart exec tatami-demo /usr/bin/log show --last 15m --style compact \
  --predicate '(process == "WindowServer" OR process == "Tatami") AND (eventMessage CONTAINS[c] "GPU" OR eventMessage CONTAINS[c] "Metal")'
```

## Shared-filesystem correctness

Both directions use a uniquely named archive. Rewriting the same file through
virtiofs was observed to expose stale bytes or a stale inode after the host
moved an earlier take. A new archive name removes that reuse path.

Source sync mirrors only managed source directories, so deleted Swift files
cannot survive in the guest. It preserves `.build` and recordings. Fetch proves
the share identity with a unique marker, compares guest/host archive SHA256,
and extracts into a new local destination. It includes movies, captions,
timeline, take metadata, frozen scene JSON and the batch report.

## Finish or preserve the image

```sh
tart exec tatami-demo /Users/admin/DemoLab/.build/DemoLab/bin/democtl quit
tart exec tatami-demo /Users/admin/DemoLab/.build/DemoLab/bin/democtl display disconnect
tart exec tatami-demo /Users/admin/DemoLab/.build/DemoLab/bin/democtl restore
```

`restore` replaces the preferences domain and verifies the result against the
pre-recording snapshot before clearing it. If verification fails, keep the
backup and resolve the mismatch before recording again. A manual `defaults
import` can leave demo-only keys behind.
Original personal-host Tatami preferences are not involved. A stopped, verified
guest can be preserved with `tart clone`; keep originals and evidence outside
the VM before retiring any recording image.

## Verified boundary

The lab exercises ScreenCaptureKit, native input and Accessibility readback,
tiling, Borrow, and two independently captured guest displays. It can verify
workspace chains and profile activation on display connect and disconnect.
Hardware docks, physical gestures, mixed-DPI and HDR monitors, and new guest
OS versions need their own checks. See [COVERAGE.md](COVERAGE.md) for the
separate native macOS fullscreen reproduction.
