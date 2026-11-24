<!-- SPDX-FileCopyrightText: 2026 PangMo5 and contributors -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

Write repository guidance, documentation, and commit subjects/bodies in English.

## Shared guidance and personal memory

- Keep conventions needed by all contributors in repository-owned guidance, not only in an agent's personal memory. Update the relevant guidance when a shared rule changes.
- Keep personal preferences and machine-specific details in private local memory, outside repository-wide instructions.
- Keep `AGENTS.md` concise, actionable, and durable. Exclude verbose explanations, task histories, and facts likely to become stale; put version-specific findings, measurements, and temporary status in issues or reports.

For user-facing copy, follow [docs/LOCALIZATION.md](docs/LOCALIZATION.md). Keep agent guidance in English; translate only explicitly listed user documentation.

## Version control and development environment

- Use Jujutsu (`jj`) for local history, changes, and bookmarks. Keep the colocated Git repository for GitHub interoperability; use `jj git fetch` and `jj git push` for remote operations.
- Run development commands through `mise exec --` (or an activated mise shell). `.mise.toml` pins SwiftFormat and selects the Xcode version in `.xcode-version` without changing the system-wide selection.
- `Package.swift` owns the app, libraries, CLI, and tests. Use `make build` / `make run` to package the app, and `make test` for Swift Testing. Keep bundle assembly and signing in `tatami-tools bundle-product`; no generated Xcode project is required.
- Pass `--no-parallel` to the package test runner. Tests with blocking concurrency probes control their own interleavings and must not exhaust the shared cooperative executor by running the entire suite concurrently.
- Keep `TatamiVersion.current` in `TatamiCLIProtocol/Sources/TatamiVersion.swift` as the shared product version for the app, CLI, website, and releases.
- Keep the linked SDK distinct from the minimum supported OS. Packaging must verify every architecture's SDK/deployment metadata, embedded CLI Info.plist, runtime dependencies, signatures, and entitlements. SwiftPM build-tree paths must not remain in distributed binaries.
- Keep `.swiftformat` aligned with Airbnb's Swift style configuration, preserving the repository's license header and Swift language mode. Run `make format` and `make lint` before submitting Swift changes.

## Workspaces and native Desktops

- Manage one ordinary macOS Desktop per physical display. Tatami workspaces are app and layout contexts within that Desktop, not additional native Spaces.
- Keep a surviving managed Desktop binding fixed. Visiting another Desktop or native fullscreen preserves that display's layouts and pauses its management; unaffected displays keep operating. Unknown Space observations never authorize destructive reconciliation.
- Explicit workspace selection returns the target display and its requested apps to the managed Desktop before activation and tiling, leaving those apps' native fullscreen on that display when necessary. Preserve unrelated apps, other displays and windows assigned to all Desktops. Automatic/background events must not perform these native mutations.
- With separate native Spaces, route automatic app-focus activation using fresh native keyboard-focus display evidence. Explicit workspace commands keep their captured pointer placement; a pointer on another display must not redirect an app-focus activation.

## Guided Setup

- Review Guided Setup whenever a user-facing Tatami feature is added, removed, or changed. Update the affected Welcome scenes, previews, and live exercises in the same change. Keep the demonstrated input, visible result, and localized copy aligned with the product. Remove obsolete scenes and instructions.
- Keep the [Welcome tour sequence](TatamiKit/Sources/Features/Onboarding/OnboardingTourSequence.swift) aligned with the [live exercise inventory](TatamiKit/Sources/Features/Onboarding/OnboardingLiveExercise.swift). Show each exercise once through its visible behavior. Chain related actions through a shared scene and provide accessible descriptions. Teach action HUDs in live practice. Keep the [coverage test](TatamiTests/Sources/OnboardingLiveExerciseTests.swift) passing.
- Keep Welcome playback in a sample environment. Ask for consent before live exercises change the user's windows or display setup. Verify affected scenes and exercises in Tart using the [VM recording guide](DemoLab/docs/VM-TART.md).
- Reuse production layout geometry for preview frames. Show the configured input in live practice and derive success from native windows, displays, focus, or command results.
- Resolve Welcome input cues from the setup draft's effective shortcuts and gesture bindings. Establish the action that opens, closes, or moves a sample window before showing its result.

## Performance and responsiveness

- Reserve the main thread for input, UI state, and AppKit presentation. Run potentially blocking AX/WindowServer IPC, file I/O, parsing, and image processing on appropriate workers.
- Do not assume `async` or `Task` moves work off-main. Check actual isolation, synchronous calls, and locks that the main thread may wait for.
- Preserve request ownership across suspension. Cancellation, app relaunches, window replacement, and workspace changes must prevent stale results from changing focus or presentation.
- Never hold a lock needed by UI readers across IPC or I/O. Preserve atomic persistence and concurrent-edit guarantees when changing execution boundaries.
- Share or coalesce repeated queries and keep input sequences deterministic. Give caches explicit invalidation rules; an unavailable result is not authoritative emptiness.
- Keep focus, clicks, and scrolling connected to the real window. Mirrors, animations, and loading states must not trap input or expose stale content. With FFM disabled, mirrors may remain on hover, but the first click or drag must reach the real window without an extra activation click. Retain the initial input until native focus and presentation are verified, then preserve OS gesture ownership through mouse-up. Background scrolling must not require keyboard focus.
- Measure the reported interaction sequence. Separate input handling, external work, and final presentation; passing tests or CLI completion times do not establish perceived responsiveness.
- Prefer fixing ownership, state, redundant work, or execution boundaries over delays, debouncing, or throttling that worsen responsiveness. Coalesce redundant work without postponing immediate input feedback whenever possible.
- Use timing controls only when the interaction or external system requires them, with evidence for the chosen behavior and latency cost. Do not use arbitrary delays, retries, or silent fallbacks to hide a broken contract or bottleneck.

## Demo recording

- Review website demo scenes (`DemoLab/scenes/`), published localized videos and manifests (`web/`), marketing screenshots (`Resources/Marketing/screenshots/`), and website copy (`Localization/Web.json`) whenever a user-facing feature or UI changes. Refresh affected media across all supported locales, or explicitly track the refresh as a follow-up, so `localize-scenes` and `build-site` hashes stay aligned.
- Follow [the VM recording guide](DemoLab/docs/VM-TART.md) for VM ownership and rendering checks. Passing action assertions, decoding, OCR, and frame-drop checks does not establish visual correctness.
- Target Tart VMs by exact name. Other projects may have active VMs; never stop all Tart processes or select the first running VM. Confirm ownership before restarting a guest.
