// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ApplicationServices
import ComposableArchitecture
import Foundation
import OrderedCollections
import Sharing

/// Tracks the active workspace per display, owns per-workspace BSP
/// trees, and dispatches activation + window-layout side effects.
///
/// The reducer plays the event-loop role: window create/destroy/focus
/// notifications arrive, the BSP tree mutates, and the new layout is
/// flushed through `WindowTilerClient`. Workspace switching is layered
/// on top via `WorkspaceManagerClient` (show/hide policy).
@Reducer
public struct WorkspaceActivationFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  public struct CLIActivationRequest: Equatable, Sendable {

    // MARK: Lifecycle

    public init(
      id: UUID = UUID(),
      target: Target,
      complete: @escaping @Sendable (_ error: String?) -> Void,
    ) {
      self.id = id
      self.target = target
      self.complete = complete
    }

    // MARK: Public

    public enum Target: Equatable, Sendable {
      case profile(Profile.ID)
      case workspace(Workspace.ID)
    }

    public let id: UUID
    public let target: Target
    public let complete: @Sendable (_ error: String?) -> Void

    public static func ==(lhs: Self, rhs: Self) -> Bool {
      lhs.id == rhs.id && lhs.target == rhs.target
    }

  }

  public struct CLIActivationBinding: Equatable, Sendable {
    public let requestID: UUID
    public let activationGeneration: UInt64
  }

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init() { }

    // MARK: Public

    /// Latest manual resize / move geometry, captured while the user drags
    /// and flushed to the tree on mouse-up (`.windowDragEnded`). Committing
    /// at the true drag-end (rather than on a time guess) avoids re-tiling
    /// the siblings under the cursor mid-drag, which made dragging jumpy.
    public struct PendingDrag: Equatable, Sendable {
      public var key: WindowKey
      public var frame: CGRect
    }

    /// The drop decision computed live (cursor-based) during a window drag,
    /// frozen at the last `windowMoved` so the mouse-up commit matches the
    /// previewed overlay exactly.
    public struct PendingDrop: Equatable, Sendable {
      public var dragged: WindowKey
      public var target: WindowKey
      public var zone: DropZone
    }

    public struct SharedWindowDrop: Equatable, Sendable {
      public var dragged: WindowKey
      public var source: Workspace.ID
      public var destination: Workspace.ID
      public var display: DisplayName
      public var target: WindowKey?
      public var zone: DropZone?
    }

    /// A direction-pick in progress. Capturing the pointer display together
    /// with the target keeps the eventual edge keystroke on the monitor where
    /// the user started the borrow, even if focus changes while the chord is
    /// armed.
    public struct BorrowCapture: Equatable, Sendable {
      public var display: DisplayName
      public var workspaceId: Workspace.ID
    }

    /// The deliberate focus/MFF completion still owed by a Borrow transaction.
    /// A cold app may publish its first WindowServer surface only after the
    /// initial reveal/discovery has completed, so composition membership alone
    /// is not enough to distinguish that first late window from an ordinary
    /// replacement window in a long-lived Borrow.
    public struct PendingBorrowCompletion: Equatable, Sendable {
      public var workspaceId: Workspace.ID
      public var generation: UInt64
    }

    /// A native-style keyboard window-cycle session. The focused window does
    /// not move while the shortcut modifier is held; repeated presses only
    /// advance `selected`, and releasing the modifier commits exactly once.
    public struct WindowCycleSession: Equatable, Sendable {
      public var workspaceId: Workspace.ID
      public var windows: [WindowKey]
      public var selected: WindowKey
      /// The system-focused window when the session began, when it belongs to
      /// the scoped display. Nil is valid when focus is on Desktop, Tatami, or
      /// another display; the directional edge then seeds the first selection.
      public var focusedWindow: WindowKey?
      public var byWindow: Bool
      public var display: DisplayName?
      public var holdModifiers: HotKeyModifiers
      public var isHUDVisible: Bool

      var onScreenFrames: [CGWindowID: CGRect]? = nil
    }

    /// What the in-flight manual drag will commit at mouse-up. One enum
    /// instead of three optionals: the commit outcomes are mutually
    /// exclusive, and the old triple admitted stale combinations (e.g. a
    /// pending drop with no dragged window) by construction.
    public enum DragState: Equatable, Sendable {
      case idle
      /// A resize drag — mouse-up syncs the tree ratio to the new frame.
      case resizing(PendingDrag)
      /// A move drag with a frozen drop decision (target tile + zone).
      case dropping(PendingDrop)
      case transferring(SharedWindowDrop)
      /// A move drag with nothing committed yet — mouse-up re-tiles to
      /// snap the window back to its slot.
      case moving(WindowKey)
    }

    /// Independent lifecycle reasons that freeze destructive window-membership
    /// updates. They may overlap: a sleeping Mac commonly wakes to a still-
    /// locked screen, and reconciliation must wait for both edges to clear.
    public enum LayoutSuspensionReason: Equatable, Hashable, Sendable {
      case screenLock
      case sessionInactive
      case systemSleep
      case displaysUnavailable
    }

    public struct DeferredBorrow: Equatable, Sendable {
      var workspaceId: Workspace.ID
      var edge: BorrowEdge
      var display: DisplayName
      var profileId: Profile.ID
    }

    @Shared(.tatamiConfig) public var config
    public var activeWorkspacesByDisplay = [DisplayName: Workspace.ID]()
    /// Explicit placements own the live window until it closes or its display
    /// disconnects. App-restored frames cannot undo a completed user drop.
    public var sharedWindowDisplayOwners = [WindowKey: DisplayName]()
    public var appWorkspaceOwners = [String: Workspace.ID]()
    public var pendingAppClaims = Set<Workspace.ID>()
    public var appOwnershipGeneration: UInt64 = 0
    public var displacedAppWorkspaces = Set<Workspace.ID>()
    public var borrowHydrationsByDisplay = [DisplayName: PendingBorrowCompletion]()
    public var deferredBorrow: DeferredBorrow?
    /// Per-display "most recent" workspace, for switch-to-recent on the
    /// display the user is currently on (multi-monitor aware).
    public var previousWorkspacesByDisplay = [DisplayName: Workspace.ID]()
    /// Last display each workspace was activated on (including dynamic /
    /// unpinned ones), so cycling can scope dynamic workspaces to the monitor
    /// they were last on.
    public var lastActiveDisplay = [Workspace.ID: DisplayName]()
    /// Per-display MRU list of workspaces shown on it (newest first). Unlike
    /// `activeWorkspacesByDisplay`, this survives disconnects and app restarts,
    /// so each monitor can restore its last workspace and walk older valid ones
    /// when the newest was removed from config or is already in use.
    public var displayWorkspaceHistory = [DisplayName: [Workspace.ID]]()
    /// Global persisted MRU of workspaces (newest first), for restart/reconnect
    /// fallback to the last-used dynamic workspace not in use elsewhere.
    public var workspaceMRU = [Workspace.ID]()
    /// Displays connected as of the last reconfigure, to detect which ones are
    /// newly plugged in on the next change.
    public var connectedDisplays = Set<DisplayName>()
    /// Reconnect restores to run one-at-a-time through the single (latest-wins)
    /// activation slot — dequeued as each activation completes.
    public var pendingDisplayRestores = [DisplayAssignment]()
    /// The workspace to focus once its restore lands — set by a focused
    /// profile restore or workspace-chain switch so the user's chosen workspace
    /// is the last plan entry. Cleared as soon as that restore is processed.
    public var focusWorkspaceOnRestore: Workspace.ID?
    /// A hotkey/menu switch asks Tatami to focus the final member. App-focus
    /// activation already owns keyboard focus, so its chain preserves that
    /// focus while still restoring the same member last.
    public var finalRestoreTakesFocus = true
    public var finalRestoreFollowsCursor = false
    /// Profile switches already present a summary HUD, while a workspace-chain
    /// switch still needs the ordinary workspace HUD on its final focused
    /// member. This flag distinguishes those two users of the same queue.
    public var suppressFocusedRestoreHUD = false
    /// The display that owns keyboard focus (or the latest explicit display
    /// focus transfer). The cursor is used only while this is unknown: once an
    /// exact managed window focuses, its workspace/display ownership is the
    /// authoritative interaction context.
    public var focusedDisplay: DisplayName?
    public var isActivating = false
    public var activationGeneration: UInt64 = 0
    public var activeActivationGeneration: UInt64?
    /// CLI activation replies are completed only after the activation tail (and
    /// every profile display restore) finishes.
    public var pendingCLIActivation: CLIActivationRequest?
    public var pendingCLIActivationBinding: CLIActivationBinding?
    /// A work-area change that arrived during activation. The activation owns
    /// its target display's writer, so the global reflow is committed once that
    /// transaction completes instead of polling or racing it.
    public var pendingDisplayGeometryReflow = false
    /// Window notifications received while activation owns the authoritative
    /// show/hide + layout transaction. Record only the affected bundles and
    /// reconcile them once the gate opens instead of rescanning every workspace
    /// app after a fixed delay.
    public var pendingWindowSyncBundleIds = Set<String>()
    /// WindowServer termination/invisibility edges received while activation
    /// owns the tree writer. One post-activation snapshot catches the finished
    /// tree up without replaying a stale visibility edge after a window reappears.
    public var pendingWindowServerPrune = false
    public var pendingForegroundAdoption = false
    /// Live WindowServer surfaces observed leaving the screen through an 816
    /// invisibility edge. The edge can arrive after activation has already
    /// moved the display mapping away from the outgoing tree, so keep the exact
    /// key until reinsertion. If the same surface returns, its app can restore
    /// the old frame after Tatami's first layout write; presentation
    /// convergence must remain armed across that delayed restore.
    public var windowServerHiddenWindows = Set<WindowKey>()
    /// Exact 815 returns waiting for their owning bundle reconciliation to
    /// publish membership. `armPresentationMonitoring` intentionally accepts
    /// only tree members, so an unhidden surface that is not inserted yet must
    /// carry this intent into the completed sync transaction.
    public var pendingWindowServerPresentationWindows = Set<WindowKey>()
    /// AX discovery is synchronous IPC on a worker. Keep one request per bundle
    /// in flight and mark any notification that arrives during it dirty; its
    /// completion immediately launches one trailing refresh. This is real
    /// latest-state coalescing without a scheduler-dependent time debounce.
    public var windowSyncBundleIdsInFlight = Set<String>()
    public var dirtyWindowSyncBundleIds = Set<String>()
    /// Windows whose app-owned post-reveal frame restoration should converge
    /// back to the current BSP tile. They stay armed while visible so apps
    /// that restore geometry in several stages cannot escape after one repair.
    public var presentationConvergenceWindows = Set<WindowKey>()
    /// Full WindowServer verification is single-flight. Requests that arrive
    /// during a snapshot collapse into one immediate trailing read, preserving
    /// a post-snapshot geometry edge without enumerating every surface once per
    /// AX callback.
    public var isPresentationSnapshotInFlight = false
    public var dirtyPresentationSnapshotWindows = Set<WindowKey>()
    /// Every frame writer receives a monotonic generation before its effect
    /// starts. Presentation snapshots wait until all writers finish and reject
    /// results captured before a newer writer, preventing a stale repair from
    /// canceling the layout it was supposed to verify.
    public var layoutWriteGeneration: UInt64 = 0
    public var activeLayoutWriteGenerations = Set<UInt64>()
    /// Consecutive failed convergence writes. A hard app size constraint must
    /// not create an unbounded AX feedback loop; a fresh authoritative layout
    /// resets the budget.
    public var presentationRepairAttempts = [WindowKey: Int]()
    /// A pointer-driven focus must repair geometry without subsequently
    /// centering the pointer. Kept separately from the convergence membership
    /// so the event path stays immediate without losing click semantics.
    public var presentationPreservesPointerWindows = Set<WindowKey>()
    /// The workspace the in-flight activation is switching to. Cycling
    /// anchors here (falling back to the *completed* active workspace) so
    /// rapid next/previous presses advance from the switch in progress —
    /// anchoring at the completed one re-targeted the same slow workspace
    /// on every press, which read as the cycle being stuck on it.
    public var activatingWorkspaceID: Workspace.ID?
    /// Physical display provenance captured for `activatingWorkspaceID`.
    /// Rapid navigation only anchors at an in-flight workspace when that
    /// activation belongs to the same pointer display as the new command.
    public var activatingDisplay: DisplayName?
    /// Runtime-only "pause tiling" flag. Workspace switching keeps
    /// running while tiling is paused; flipped by `togglePaused`.
    public var isTilingPaused = false
    /// Desktop ownership is per physical display, independent of profiles.
    public var desktops = ManagedDesktops()
    public var appFocusDesktopRequestID: UInt64 = 0
    public var pendingAppFocusDesktopRequest: AppFocusDesktopRequest?
    public var pendingManagedDesktopActivation: ManagedDesktopActivation?
    public var deferredDesktopRestores = [DisplayName: DisplayAssignment]()
    /// Active lifecycle gates that make AX/WindowServer membership snapshots
    /// temporarily non-authoritative.
    public var layoutSuspensionReasons = Set<LayoutSuspensionReason>()
    /// The pre-suspend tree identities and the bundle reconciliations still
    /// outstanding after wake. Keeping this gate through the reconciliation
    /// also catches teardown events queued by WindowServer until after
    /// `didWake`.
    public var isRecoveringSystemLayout = false
    public var suspendedLayoutWindows = [Workspace.ID: Set<WindowKey>]()
    public var pendingSystemLayoutBundleIds = Set<String>()
    /// Per-workspace BSP tree of window keys, kept in-memory only.
    public var tilingTrees = [Workspace.ID: BSPNode<WindowKey>]()
    /// Sticky per-workspace insertion point. The next window inserted
    /// lands next to this one (and the `insertDirection` carried on its
    /// leaf decides north/east/south/west/stack). Updated by focus
    /// events.
    public var insertionPoint = [Workspace.ID: WindowKey]()
    /// Per-workspace most-recently-used window order — front is most recent,
    /// session-only, pruned to the live tree. Written by focus events and
    /// never reset by tree updates (unlike `insertionPoint`), so it drives
    /// both "restore last window" on activation and the refocus target when
    /// the focused window closes — fall back through the list to the next
    /// most-recent window that's still on screen.
    public var mruWindows = [Workspace.ID: [WindowKey]]()
    /// Keyboard switcher recency for each workspace, including Floating,
    /// Leave As Is, and Shared Apps. Unlike the tree-only restoration MRU,
    /// this history covers every eligible switcher window and survives layout
    /// reordering and workspace switches during the current app session.
    public var windowSwitcherMRU = [Workspace.ID: [WindowKey]]()
    /// Last exact focus reported by the merged app/AX event stream. App
    /// activation and AX observers can report the same focus several times,
    /// sometimes after the cursor has already moved away. Only a transition
    /// away from this key may trigger observed mouse-follows-focus behavior.
    public var lastObservedFocusedWindow: WindowKey?
    /// A programmatic focus caused by a tree edit still owes one unconditional
    /// center warp. AX focus echoes must leave that ordered effect in place
    /// instead of replacing it with the ordinary click-preserving
    /// `skipIfCursorInside` behavior.
    public var pendingCenterWarps = [Workspace.ID: WindowKey]()
    /// Per-workspace set of fullscreen-zoomed windows. Tatami-specific
    /// multi-window fullscreen: each member is trimmed from the tree
    /// before layout and rendered at the workspace's work area. Several
    /// can be active at once; focus determines which sits on top
    /// visually. Persisted via `LayoutSnapshot.fullscreenZoomedBundleIds`.
    /// Parent-zoom is *not* tracked here — that one lives inside the
    /// tree leaves directly.
    public var fullscreenZoomed = [Workspace.ID: Set<WindowKey>]()
    /// Persisted zoom slots that could not resolve during a transiently empty
    /// startup discovery. The first later sync that sees the matching live
    /// occurrences promotes them into `fullscreenZoomed`.
    public var unresolvedFullscreenZoomSlots = [Workspace.ID: Set<SlotID>]()
    /// Keep the saved shape while windows are absent or still arriving.
    /// A partial discovery must not replace a complete persisted layout.
    public var pendingLayoutRestorations = [Workspace.ID: LayoutSnapshot]()
    /// Live bindings retained across partial restoration; a surviving second
    /// window must not become occurrence zero when the first disappears.
    public var layoutRestorationBindings = [Workspace.ID: [SlotID: WindowKey]]()
    /// Active composition per display — a host workspace plus borrowed
    /// blocks. Absent → that display shows its host alone (default behavior).
    public var compositionsByDisplay = [DisplayName: Composition]()
    /// Monotonic identity of the Borrow transaction currently owning each
    /// display. Async reveal/discovery results must match this generation
    /// before they can publish a tree or focus a block.
    public var borrowGenerationByDisplay = [DisplayName: UInt64]()
    /// A fresh Borrow keeps its completion intent until focus/MFF actually
    /// finishes. Empty initial hydration must not consume it: the first live
    /// window sync resumes the same generation-validated transaction.
    public var pendingBorrowCompletionByDisplay = [
      DisplayName: PendingBorrowCompletion
    ]()
    /// A display topology change arrived while the layout was suspended and
    /// still has to be reconciled. Behind the lock/sleep shield macOS drops and
    /// re-adds monitors on its own, so the reconcile is replayed once against
    /// the settled topology instead of being run per intermediate report.
    public var pendingDisplayTopologyReconcile = false
    /// Workspace and pointer display awaiting a direction key; nil when not
    /// capturing. Set by the borrow combo; a direction keystroke commits the
    /// borrow at that edge without re-resolving its monitor mid-chord.
    public var borrowCapture: BorrowCapture?
    public var windowCycleSession: WindowCycleSession?
    /// The first held shortcut owns its pointer display even while the
    /// asynchronous focused-window lookup is still in flight. Later presses
    /// reuse this value instead of racing to retarget the session.
    public var pendingWindowCycleDisplay: DisplayName?
    /// Warned about missing Screen Recording once already (per session) —
    /// floating windows silently lose their always-on-top mirrors without
    /// it, so the first activation that needs mirrors surfaces a system
    /// prompt + HUD instead of failing quietly.
    public var didWarnMissingScreenRecording = false
    public var drag = DragState.idle
    /// Runtime minimum window sizes observed during this session when
    /// `adaptToAppMinimumSizes` is enabled. Never persisted to `config.toml`.
    public var observedMinimumSizes = ObservedMinimumSizes()
    /// Layout write generations spawned by an automatic minimum-size adaptation
    /// reflow, preventing any single layout pass from chaining more than one
    /// automatic re-layout.
    public var autoAdaptedLayoutGenerations = Set<UInt64>()
    /// Monotonic recency order of explicit user window actions (creation,
    /// drag-drop, swap, move-to-workspace). Used only as a tie-breaker when
    /// minimum window sizes overflow available space. Never updated on focus,
    /// FFM, hover, or window cycling.
    public var windowActionOrder = [WindowKey: UInt64]()
    public var nextWindowActionSequence: UInt64 = 0

    public var isLayoutSuspended: Bool {
      !layoutSuspensionReasons.isEmpty
    }

    /// The active workspace on the keyboard-focused display. Falls
    /// back to any active workspace (single-display, or before `focusedDisplay`
    /// is known). Focused-window operations resolve through this; pointer-scoped
    /// workspace navigation uses `interactionDisplay` at its entry action.
    public var primaryActiveWorkspaceID: Workspace.ID? {
      if let id = activeWorkspace(on: focusedDisplay) {
        return id
      }
      return activeWorkspacesByDisplay.values.first
    }

    public var layoutWorkspaceIDs: Set<Workspace.ID> {
      visibleWorkspaceIDs.filter { canManageWorkspace($0) }
    }

    /// The display that owns a live workspace. Placement is derived from the
    /// display/workspace graph, never from the cursor.
    public func displayShowing(_ workspaceId: Workspace.ID) -> DisplayName? {
      if let display = activeWorkspacesByDisplay.first(where: { $0.value == workspaceId })?.key {
        return display
      }
      return compositionsByDisplay.first(where: { _, composition in
        composition.host == workspaceId
          || composition.borrowed.contains(where: { $0.workspace == workspaceId })
      })?.key
    }

    // MARK: Internal

    struct PendingAssignment: Equatable, Sendable {
      let request: AssignmentConfirmationRequest
      let bundleID: String
      let appName: String
      let edit: MembershipEdit
      let baseline: AppConfig
      let primaryWorkspaceID: Workspace.ID?
      let originProfileID: Profile.ID?
      let activationGeneration: UInt64
    }

    /// AX notifications for a window being written describe the same
    /// unsettled transition. Defer those keys to the writer's verification,
    /// without blocking the first correction on an independent display.
    var presentationWrites = [UInt64: Set<WindowKey>]()

    var windowServerReadInFlight = false
    var queuedWindowEvents = OrderedSet<SLSWindowEvent>()
    var queuedWindowContext: WindowServerEventSnapshot?

    var pendingPrioritizedBundleByWorkspace = [Workspace.ID: String]()

    /// In-flight off-main settlement check for focused-display workspace
    /// re-invocation. Superseded or cancelled by any newer activation/switch.
    var pendingReinvocationCheck: PendingReinvocationCheck?
    var reinvocationCheckGeneration: UInt64 = 0

    var pointerDrivenFocusRevision: UInt64 = 0

    /// Startup restoration cannot authorize layout work before its first
    /// native Desktop observation completes.
    var isWaitingForInitialDesktopObservation = false

    var membershipRequestID: UUID?
    var pendingAssignment: PendingAssignment?

    /// Every workspace with windows intentionally visible right now, including
    /// borrowed blocks (which are not values of `activeWorkspacesByDisplay`).
    var visibleWorkspaceIDs: Set<Workspace.ID> {
      var ids = Set(activeWorkspacesByDisplay.values)
      for composition in compositionsByDisplay.values {
        ids.insert(composition.host)
        ids.formUnion(composition.borrowed.map(\.workspace))
      }
      return ids
    }

    /// The Tatami-managed universe: every bundle id registered to a workspace
    /// in the active profile, plus shared apps. Borrow activations pass this to
    /// the hide pass so an unregistered floating app isn't swept away with the
    /// managed ones; a plain switch passes an empty set and keeps the original
    /// "hide everything unassigned" behavior.
    var managedBundleIds: Set<String> {
      var ids = Set(config.sharedApps.map(\.bundleIdentifier))
      for workspace in config.activeProfile?.workspaces ?? [] {
        for app in workspace.apps { ids.insert(app.bundleIdentifier) }
      }
      return ids
    }

    func minimumSizeLookup() -> @Sendable (WindowKey) -> CGSize {
      observedMinimumSizes.minimumSizeLookup(layout: config.settings.layout)
    }

    func overflowPriorityLookup() -> @Sendable (WindowKey) -> UInt64 {
      let order = windowActionOrder
      return { key in order[key] ?? 0 }
    }

    mutating func recordWindowAction(_ key: WindowKey) {
      nextWindowActionSequence &+= 1
      windowActionOrder[key] = nextWindowActionSequence
    }

    mutating func recordWindowActions(_ keys: some Sequence<WindowKey>) {
      for key in keys {
        recordWindowAction(key)
      }
    }

    mutating func transferWindowActionOrder(from oldKey: WindowKey, to newKey: WindowKey) {
      if let priority = windowActionOrder.removeValue(forKey: oldKey) {
        windowActionOrder[newKey] = priority
      }
    }

    mutating func pruneWindowActionOrder(removing keys: Set<WindowKey>) {
      guard !keys.isEmpty, !windowActionOrder.isEmpty else { return }
      var liveKeys = Set<WindowKey>()
      for tree in tilingTrees.values {
        liveKeys.formUnion(tree.windows)
      }
      for key in keys where !liveKeys.contains(key) {
        windowActionOrder.removeValue(forKey: key)
      }
    }

    func canManageWorkspace(_ id: Workspace.ID) -> Bool {
      if
        let pending = pendingManagedDesktopActivation,
        pending.workspace.id == id || displayShowing(id)?.matches(pending.display) == true
      {
        return false
      }
      return desktops.isAvailable(on: displayShowing(id))
    }

    func canManageWindow(_ key: WindowKey) -> Bool {
      if
        let pending = pendingManagedDesktopActivation,
        workspaceOwning(key) == nil,
        focusedDisplay?.matches(pending.display) == true
      {
        return false
      }
      return workspaceOwning(key).map { canManageWorkspace($0) }
        ?? desktops.isAvailable(on: focusedDisplay)
    }

    /// Match a physical display rather than relying on `DisplayName`'s exact
    /// dictionary key. Runtime display identities may gain a UUID after state
    /// was restored from a legacy name-only configuration.
    func activeWorkspace(on display: DisplayName?) -> Workspace.ID? {
      workspace(on: display, in: activeWorkspacesByDisplay)
    }

    /// Resolve the Borrow composition on one physical display. Runtime pointer
    /// identities can carry a UUID while restored state still uses the legacy
    /// name-only key, so exact dictionary lookup alone is not sufficient.
    func composition(on display: DisplayName?) -> Composition? {
      guard let display else { return nil }
      if let exact = compositionsByDisplay[display] {
        return exact
      }
      let matches = compositionsByDisplay.filter { key, _ in key.matches(display) }
      guard matches.count == 1 else { return nil }
      return matches.first?.value
    }

    func previousWorkspace(on display: DisplayName?) -> Workspace.ID? {
      workspace(on: display, in: previousWorkspacesByDisplay)
    }

    /// The in-flight target only participates in navigation on the display
    /// where its activation started. Without this provenance, a slow switch
    /// on monitor B can become the cycle anchor for a new command on monitor A.
    func activatingWorkspace(on display: DisplayName?) -> Workspace.ID? {
      guard let activatingWorkspaceID else { return nil }
      guard let display else { return activatingWorkspaceID }
      guard let activatingDisplay, activatingDisplay.matches(display) else {
        return nil
      }
      return activatingWorkspaceID
    }

    /// Publish one completed activation under the current live display key.
    /// Restored session state can still be keyed by a legacy name-only display;
    /// keeping both that key and the later UUID key makes dictionary iteration
    /// choose an arbitrary active/recent workspace for the same monitor.
    /// Collapse every matching key before writing the canonical live identity.
    mutating func recordCompletedActivation(
      workspaceId: Workspace.ID,
      display: DisplayName,
    ) -> [DisplayName] {
      var knownDisplays = Set(activeWorkspacesByDisplay.keys)
      knownDisplays.formUnion(previousWorkspacesByDisplay.keys)
      knownDisplays.formUnion(displayWorkspaceHistory.keys)
      knownDisplays.formUnion(lastActiveDisplay.values)
      knownDisplays.formUnion(connectedDisplays)
      knownDisplays.insert(display)
      let knownUUIDDisplaysWithName = knownDisplays.filter {
        $0.uuid != nil && $0.name == display.name
      }
      let canonicalDisplay =
        if display.uuid != nil {
          display
        } else if
          knownUUIDDisplaysWithName.count == 1,
          let known = knownUUIDDisplaysWithName.first
        {
          known
        } else {
          display
        }
      // Name fallback is intentionally non-transitive: uuid-A matches a
      // name-only key, and that key matches uuid-B, while A and B are distinct.
      // Merge a legacy key only when its name identifies at most one known
      // UUID display; otherwise preserving the ambiguous key is safer than
      // collapsing two identical-model monitors into one dictionary entry.
      let isAlias: (DisplayName) -> Bool = { key in
        if key == canonicalDisplay {
          return true
        }
        guard key.name == canonicalDisplay.name else { return false }
        guard key.uuid == nil || canonicalDisplay.uuid == nil else { return false }
        return knownUUIDDisplaysWithName.count <= 1
      }
      let priority: (DisplayName) -> Int = { key in
        if key == canonicalDisplay {
          return 0
        }
        if key.uuid == nil {
          return 1
        }
        return 2
      }
      let matchingActiveKeys = activeWorkspacesByDisplay.keys
        .filter(isAlias)
        .sorted { priority($0) < priority($1) }
      let eligibleWorkspaceIDs = config.activeProfile.map { profile in
        Set(profile.workspaces.filter { $0.kind != .scratchpad }.map(\.id))
      }
      let isEligible: (Workspace.ID) -> Bool = { id in
        eligibleWorkspaceIDs?.contains(id) ?? true
      }
      let previousActive = matchingActiveKeys
        .compactMap { activeWorkspacesByDisplay[$0] }
        .first(where: isEligible)

      let matchingPreviousKeys = previousWorkspacesByDisplay.keys
        .filter(isAlias)
        .sorted { priority($0) < priority($1) }
      let preservedPrevious = matchingPreviousKeys
        .compactMap { previousWorkspacesByDisplay[$0] }
        .first { $0 != workspaceId && isEligible($0) }

      let matchingHistoryKeys = displayWorkspaceHistory.keys
        .filter(isAlias)
        .sorted { priority($0) < priority($1) }
      var mergedHistory = [Workspace.ID]()
      for key in matchingHistoryKeys {
        for id in displayWorkspaceHistory[key] ?? [] where !mergedHistory.contains(id) {
          mergedHistory.append(id)
        }
      }

      for key in matchingActiveKeys {
        activeWorkspacesByDisplay.removeValue(forKey: key)
      }
      for key in matchingPreviousKeys {
        previousWorkspacesByDisplay.removeValue(forKey: key)
      }
      for key in matchingHistoryKeys {
        displayWorkspaceHistory.removeValue(forKey: key)
      }

      if let previous = previousActive, previous != workspaceId {
        previousWorkspacesByDisplay[canonicalDisplay] = previous
      } else if let preservedPrevious {
        previousWorkspacesByDisplay[canonicalDisplay] = preservedPrevious
      }

      // Invariant: a workspace is on exactly one physical display. Matching
      // keys above were aliases for this display; only non-matching owners are
      // real displays vacated by a dynamic workspace move.
      let emptiedByMove = activeWorkspacesByDisplay.compactMap { other, id in
        id == workspaceId && !isAlias(other) ? other : nil
      }
      for other in emptiedByMove {
        activeWorkspacesByDisplay.removeValue(forKey: other)
      }

      activeWorkspacesByDisplay[canonicalDisplay] = workspaceId
      lastActiveDisplay[workspaceId] = canonicalDisplay
      let matchingLastActiveIDs = lastActiveDisplay.compactMap { id, lastDisplay in
        isAlias(lastDisplay) ? id : nil
      }
      for id in matchingLastActiveIDs {
        lastActiveDisplay[id] = canonicalDisplay
      }

      mergedHistory.removeAll { $0 == workspaceId }
      mergedHistory.insert(workspaceId, at: 0)
      displayWorkspaceHistory[canonicalDisplay] = mergedHistory
      workspaceMRU.removeAll { $0 == workspaceId }
      workspaceMRU.insert(workspaceId, at: 0)
      return emptiedByMove
    }

    /// Reconcile runtime display keys onto the latest live identities before
    /// deciding whether the physical topology changed. A display whose legacy
    /// name-only identity gains a UUID is the same monitor, not an unplug/plug.
    /// Name fallback is accepted only when it is unambiguous on both sides, so
    /// two identical-model displays are never collapsed into one key.
    mutating func reconcileDisplayTopology(
      liveDisplays: [DisplayName]
    ) -> (
      changed: Bool,
      newlyConnected: Set<DisplayName>,
      disconnectedBorrowedWorkspaceIDs: [Workspace.ID],
    ) {
      let previousConnected = connectedDisplays
      let liveConnected = Set(liveDisplays)
      sharedWindowDisplayOwners = sharedWindowDisplayOwners.filter { _, display in
        liveDisplays.contains(where: { $0.matches(display) })
      }

      let canonicalLiveDisplay: (DisplayName) -> DisplayName? = { display in
        if let exact = liveDisplays.first(where: { $0 == display }) {
          return exact
        }
        let candidates = liveDisplays.filter { $0.matches(display) }
        guard candidates.count == 1, let candidate = candidates.first else {
          return nil
        }
        if display.uuid == nil || candidate.uuid == nil {
          let previousUUIDCount = previousConnected.count {
            $0.uuid != nil && $0.name == display.name
          }
          let liveUUIDCount = liveDisplays.count {
            $0.uuid != nil && $0.name == display.name
          }
          guard previousUUIDCount <= 1, liveUUIDCount <= 1 else { return nil }
        }
        return candidate
      }

      let resolvedPrevious = previousConnected.compactMap(canonicalLiveDisplay)
      let changed = resolvedPrevious.count != previousConnected.count
        || Set(resolvedPrevious) != liveConnected
      let newlyConnected = liveConnected.subtracting(resolvedPrevious)

      func rekeyConnected<Value>(
        _ source: [DisplayName: Value]
      ) -> [DisplayName: Value] {
        var result = [DisplayName: Value]()
        for (key, value) in source {
          guard let live = canonicalLiveDisplay(key) else { continue }
          if result[live] == nil || key == live {
            result[live] = value
          }
        }
        return result
      }

      activeWorkspacesByDisplay = rekeyConnected(activeWorkspacesByDisplay)
      previousWorkspacesByDisplay = rekeyConnected(previousWorkspacesByDisplay)

      // Connected aliases merge into one live MRU while disconnected entries
      // remain persisted for a later reconnect.
      let oldHistory = displayWorkspaceHistory
      var canonicalHistory = oldHistory.filter {
        canonicalLiveDisplay($0.key) == nil
      }
      for live in liveDisplays {
        let matchingKeys = oldHistory.keys
          .filter { canonicalLiveDisplay($0) == live }
          .sorted { lhs, rhs in
            if lhs == live {
              return true
            }
            if rhs == live {
              return false
            }
            return lhs.description < rhs.description
          }
        var merged = [Workspace.ID]()
        for key in matchingKeys {
          for id in oldHistory[key] ?? [] where !merged.contains(id) {
            merged.append(id)
          }
        }
        if !merged.isEmpty {
          canonicalHistory[live] = merged
        }
      }
      displayWorkspaceHistory = canonicalHistory

      lastActiveDisplay = lastActiveDisplay.compactMapValues(canonicalLiveDisplay)

      let disconnectedBorrowedWorkspaceIDs = compositionsByDisplay
        .filter { canonicalLiveDisplay($0.key) == nil }
        .values
        .flatMap { $0.borrowed.map(\.workspace) }
      compositionsByDisplay = rekeyConnected(compositionsByDisplay)
      pendingBorrowCompletionByDisplay = rekeyConnected(
        pendingBorrowCompletionByDisplay
      )
      var canonicalBorrowGenerations = [DisplayName: UInt64]()
      for (display, generation) in borrowGenerationByDisplay {
        guard let live = canonicalLiveDisplay(display) else { continue }
        canonicalBorrowGenerations[live] = max(
          canonicalBorrowGenerations[live, default: 0],
          generation,
        )
      }
      borrowGenerationByDisplay = canonicalBorrowGenerations

      focusedDisplay = focusedDisplay.flatMap(canonicalLiveDisplay)
      activatingDisplay = activatingDisplay.flatMap(canonicalLiveDisplay)
      if var capture = borrowCapture {
        if let live = canonicalLiveDisplay(capture.display) {
          capture.display = live
          borrowCapture = capture
        }
      }
      if var session = windowCycleSession, let display = session.display {
        session.display = canonicalLiveDisplay(display)
        windowCycleSession = session
      }
      pendingDisplayRestores = pendingDisplayRestores.compactMap { assignment in
        guard let live = canonicalLiveDisplay(assignment.display) else { return nil }
        var assignment = assignment
        assignment.display = live
        return assignment
      }

      var canonicalDeferredRestores = rekeyConnected(deferredDesktopRestores)
      for display in canonicalDeferredRestores.keys {
        canonicalDeferredRestores[display]?.display = display
      }
      deferredDesktopRestores = canonicalDeferredRestores

      connectedDisplays = liveConnected
      return (changed, newlyConnected, disconnectedBorrowedWorkspaceIDs)
    }

    /// The composed workspace (borrowed block or host) that should own a
    /// window of `bundleId` — by tree membership when `key` is known, else by
    /// app registration in a borrowed workspace (so a brand-new borrowed
    /// window routes to its block before it syncs in). Falls back to the
    /// active workspace, so every non-composed path is byte-identical to
    /// before.
    func composedOwner(bundleId: String, key: WindowKey?) -> Workspace.ID? {
      if let owner = appOwner(bundleId) {
        return owner
      }
      if let key {
        for comp in compositionsByDisplay.values {
          for slot in comp.borrowed
            where tilingTrees[slot.workspace]?.windows.contains(key) == true
          {
            return slot.workspace
          }
          if tilingTrees[comp.host]?.windows.contains(key) == true {
            return comp.host
          }
        }
      }
      guard
        let display = focusedDisplay,
        let comp = compositionsByDisplay[display]
      else { return primaryActiveWorkspaceID }
      for slot in comp.borrowed
        where config.activeProfile?.workspaces[id: slot.workspace]?
        .apps.contains(where: { $0.bundleIdentifier == bundleId }) == true
      {
        return slot.workspace
      }
      return comp.host
    }

    /// Route bundle-only AX events without assuming they came from the cursor's
    /// monitor. Every visible tree owner is reconciled: a shared/multi-member
    /// app can have windows on several displays, and its create/destroy event
    /// carries no window identity with which to choose only one. Before the
    /// first window enters a tree, every visible registration owner is used.
    /// The focused composition fallback is only for an app with no visible
    /// ownership evidence yet.
    func workspacesForSync(bundleId: String) -> [Workspace.ID] {
      if let owner = appOwner(bundleId) {
        return visibleWorkspaceIDs.contains(owner) ? [owner] : []
      }
      let orderedVisible = (config.activeProfile?.workspaces.map(\.id) ?? [])
        .filter(visibleWorkspaceIDs.contains)
      let treeOwners = orderedVisible.filter {
        tilingTrees[$0]?.windows.contains(where: { $0.bundleId == bundleId }) == true
      }
      if config.sharedApps.contains(where: { $0.bundleIdentifier == bundleId }) {
        // Existing membership cannot enumerate future windows: a shared app
        // can create its next window on any visible host display.
        let hosts = Set(activeWorkspacesByDisplay.values).union(compositionsByDisplay.values.map(\.host))
        return orderedVisible.filter { hosts.contains($0) || treeOwners.contains($0) }
      }
      if !treeOwners.isEmpty {
        return treeOwners
      }

      let registeredOwners = orderedVisible.filter { workspaceId in
        config.activeProfile?.workspaces[id: workspaceId]?
          .apps.contains(where: { $0.bundleIdentifier == bundleId }) == true
      }
      if !registeredOwners.isEmpty {
        return registeredOwners
      }
      return composedOwner(bundleId: bundleId, key: nil).map { [$0] } ?? []
    }

    func workspaceForSync(bundleId: String) -> Workspace.ID? {
      workspacesForSync(bundleId: bundleId).first
    }

    /// Exact current BSP membership, with no registration fallback. Use this
    /// when deciding whether an observed WindowKey has already entered Tatami;
    /// a bundle can be registered to a visible workspace while this particular
    /// newly-unhidden surface is still absent from its tree.
    func workspaceContaining(_ key: WindowKey) -> Workspace.ID? {
      visibleWorkspaceIDs.first {
        tilingTrees[$0]?.windows.contains(key) == true
      }
    }

    /// Whether a focus edge can repair missing tiled membership. Floating and
    /// unmanaged registrations intentionally never enter a BSP tree, while a
    /// second window from an already-tiled or transient app still must trigger
    /// discovery when its exact key is new.
    func shouldSyncFocusedWindow(
      bundleId: String,
      key: WindowKey?,
    ) -> Bool {
      guard let key else { return true }
      if workspaceContaining(key) != nil {
        return false
      }

      if
        visibleWorkspaceIDs.contains(where: { workspaceId in
          tilingTrees[workspaceId]?.windows.contains(where: {
            $0.bundleId == bundleId
          }) == true
        })
      {
        return true
      }

      let visibleAssignments = visibleWorkspaceIDs.flatMap { workspaceId in
        config.activeProfile?.workspaces[id: workspaceId]?.apps.filter {
          $0.bundleIdentifier == bundleId
        } ?? []
      }
      if visibleAssignments.contains(where: { $0.layout == .tiled }) {
        return true
      }

      let sharedAssignments = config.sharedApps.filter {
        $0.bundleIdentifier == bundleId
      }
      if sharedAssignments.contains(where: { $0.layout == .tiled }) {
        return true
      }

      if !visibleAssignments.isEmpty || !sharedAssignments.isEmpty {
        return false
      }
      return !managedBundleIds.contains(bundleId)
    }

    /// The workspace that owns `key` — the one whose live tree contains it.
    /// Searched across EVERY active display, so a focused window on a secondary
    /// display resolves to *its* workspace instead of falling back to the
    /// primary display's active one (which made window cycling / directional
    /// focus operate on the wrong monitor's workspace). A borrowed block's tree
    /// isn't in `activeWorkspacesByDisplay`, so the composed fallback still
    /// resolves it; single-display behavior is unchanged.
    func workspaceOwning(_ key: WindowKey) -> Workspace.ID? {
      if let owner = appOwner(key.bundleId) {
        return owner
      }
      for wsId in visibleWorkspaceIDs
        where tilingTrees[wsId]?.windows.contains(key) == true
      {
        return wsId
      }
      return workspaceForSync(bundleId: key.bundleId)
    }

    /// Remove windows that are no longer valid from the session MRU without
    /// disturbing the relative order of survivors.
    mutating func removeFromWindowMRU(
      _ keys: Set<WindowKey>,
      workspaceId: Workspace.ID,
    ) {
      guard !keys.isEmpty else { return }
      let contexts = [workspaceId, composition(on: displayShowing(workspaceId))?.host].compactMap { $0 }
      for context in Set(contexts) {
        windowSwitcherMRU[context]?.removeAll(where: keys.contains)
      }
      guard var mru = mruWindows[workspaceId] else { return }
      mru.removeAll(where: keys.contains)
      mruWindows[workspaceId] = mru.isEmpty ? nil : mru
    }

    /// Carry same-physical-window recency across a WindowServer identity swap.
    /// Native tabs replace CGWindowIDs while the user's logical tile stays put.
    mutating func replaceInWindowMRU(
      _ replacements: [WindowKey: WindowKey],
      workspaceId: Workspace.ID,
    ) {
      guard !replacements.isEmpty else { return }
      for context in Array(windowSwitcherMRU.keys) {
        var seen = Set<WindowKey>()
        windowSwitcherMRU[context] = windowSwitcherMRU[context]?.map { replacements[$0] ?? $0 }
          .filter { seen.insert($0).inserted }
      }
      for (old, new) in replacements {
        if let owner = sharedWindowDisplayOwners.removeValue(forKey: old) {
          sharedWindowDisplayOwners[new] = owner
        }
      }
      guard var mru = mruWindows[workspaceId] else { return }
      mru = mru.map { replacements[$0] ?? $0 }
      var seen = Set<WindowKey>()
      mru.removeAll { !seen.insert($0).inserted }
      mruWindows[workspaceId] = mru.isEmpty ? nil : mru
    }

    /// Floating and unmanaged windows never pass through BSP removal.
    /// Retire their per-surface history as well as shared drag ownership, even
    /// when the app and its other windows remain alive. Keep saved tile/zoom
    /// slots intact for a possible replacement after system layout recovery.
    mutating func retireWindowServerIdentity(_ id: CGWindowID) {
      windowServerHiddenWindows = windowServerHiddenWindows.filter { $0.windowID != id }
      pendingWindowServerPresentationWindows = pendingWindowServerPresentationWindows.filter { $0.windowID != id }
      sharedWindowDisplayOwners = sharedWindowDisplayOwners.filter { $0.key.windowID != id }
      for context in windowSwitcherMRU.keys where windowSwitcherMRU[context]?.contains(where: { $0.windowID == id }) == true {
        windowSwitcherMRU[context]?.removeAll { $0.windowID == id }
      }
    }

    /// A terminated process invalidates every one of its window ids, including
    /// floating/unmanaged entries that never appeared in a BSP tree.
    mutating func removeBundleFromWindowMRU(_ bundleId: String) {
      for context in Array(windowSwitcherMRU.keys) {
        windowSwitcherMRU[context]?.removeAll { $0.bundleId == bundleId }
      }
      for workspaceId in Array(mruWindows.keys) {
        guard var mru = mruWindows[workspaceId] else { continue }
        mru.removeAll { $0.bundleId == bundleId }
        mruWindows[workspaceId] = mru.isEmpty ? nil : mru
      }
    }

    mutating func removeProcessFromWindowMRU(_ pid: pid_t) {
      for context in Array(windowSwitcherMRU.keys) {
        windowSwitcherMRU[context]?.removeAll { $0.pid == pid }
      }
      for workspaceId in Array(mruWindows.keys) {
        guard var mru = mruWindows[workspaceId] else { continue }
        mru.removeAll { $0.pid == pid }
        mruWindows[workspaceId] = mru.isEmpty ? nil : mru
      }
    }

    /// Consume exact evidence that an 816-hidden WindowServer surface is live
    /// again. SLS 815 is not guaranteed for hide-on-close Electron windows;
    /// their AX observer can instead report the same focused window id when the
    /// app recreates its presentation. Carry the repair intent until bundle
    /// reconciliation has restored BSP membership.
    mutating func markWindowServerSurfaceVisible(_ key: WindowKey) {
      guard windowServerHiddenWindows.remove(key) != nil else { return }
      pendingWindowServerPresentationWindows.insert(key)
    }

    mutating func removeFromPresentationMonitoring(_ keys: Set<WindowKey>) {
      guard !keys.isEmpty else { return }
      presentationConvergenceWindows.subtract(keys)
      dirtyPresentationSnapshotWindows.subtract(keys)
      presentationPreservesPointerWindows.subtract(keys)
      for key in keys { presentationRepairAttempts[key] = nil }
      WindowFrameWriteTracker.shared.setMonitoredKeys(
        presentationConvergenceWindows
      )
    }

    /// Arm exact visible windows before an authoritative layout writer can
    /// provoke an app-owned geometry restore. Post-focus actions may re-arm the
    /// same root to verify a second restore caused by activation itself.
    @discardableResult
    mutating func armPresentationMonitoring(
      _ keys: Set<WindowKey>,
      preservesPointer: Bool,
    ) -> Set<WindowKey> {
      let visibleWindows = visibleWorkspaceIDs.reduce(into: Set<WindowKey>()) {
        $0.formUnion(tilingTrees[$1]?.windows ?? [])
      }
      let monitored = keys.intersection(visibleWindows)
      // Switching away can retire a whole workspace without individual
      // close events. Its pending repairs must retire with the watch set.
      let retired = presentationConvergenceWindows.subtracting(visibleWindows)
      presentationConvergenceWindows.subtract(retired)
      dirtyPresentationSnapshotWindows.formIntersection(visibleWindows)
      presentationPreservesPointerWindows.subtract(retired)
      for key in retired { presentationRepairAttempts[key] = nil }
      presentationConvergenceWindows.formUnion(monitored)
      for key in monitored { presentationRepairAttempts[key] = nil }
      if preservesPointer {
        presentationPreservesPointerWindows.formUnion(monitored)
      } else {
        presentationPreservesPointerWindows.subtract(monitored)
      }
      WindowFrameWriteTracker.shared.setMonitoredKeys(
        presentationConvergenceWindows
      )
      return monitored
    }

    /// Borrow's host keeps the combined visible order, while the borrowed
    /// workspace also remembers its own order for when it is activated alone.
    mutating func recordWindowSwitcherFocus(_ key: WindowKey, workspaceId: Workspace.ID) {
      let contexts = [workspaceId, composition(on: displayShowing(workspaceId))?.host].compactMap { $0 }
      for context in Set(contexts) {
        var recent = windowSwitcherMRU[context] ?? []
        recent.removeAll { $0 == key }
        recent.insert(key, at: 0)
        windowSwitcherMRU[context] = recent
      }
    }

    /// Record exact focus in the owning workspace. Events permit registered
    /// unsynced windows; activation reconciliation requires a visible tree leaf.
    @discardableResult
    mutating func recordFocusedWindow(
      _ key: WindowKey,
      preferredWorkspaceId: Workspace.ID? = nil,
      requireVisibleTreeMembership: Bool = false,
      updateFocusedDisplay: Bool = true,
    ) -> Workspace.ID? {
      let workspaceId: Workspace.ID?
      // Activation focuses its target before `activeWorkspacesByDisplay` is
      // committed. A shared key can belong to both trees during that window,
      // so prefer the in-flight target when it can legitimately own the key.
      let preferredWorkspaceContainsKey = preferredWorkspaceId.map { workspaceId in
        let isInTree = ownsApp(key.bundleId, in: workspaceId)
          && tilingTrees[workspaceId]?.windows.contains(key) == true
        let isAssigned = presentedWorkspace(workspaceId)?.apps.contains {
          $0.bundleIdentifier == key.bundleId
        } ?? false
        return isInTree || isAssigned
      } ?? false
      if preferredWorkspaceContainsKey {
        workspaceId = preferredWorkspaceId
      } else if requireVisibleTreeMembership {
        let visible = visibleWorkspaceIDs
        workspaceId = config.activeProfile?.workspaces.lazy
          .map(\.id)
          .first {
            visible.contains($0)
              && ownsApp(key.bundleId, in: $0)
              && tilingTrees[$0]?.windows.contains(key) == true
          }
      } else {
        workspaceId = workspaceOwning(key)
      }
      guard let workspaceId else { return nil }

      if updateFocusedDisplay {
        // The target window can focus before the serial activation commits its
        // new display assignment. Preserve the command's captured destination
        // instead of resolving the workspace through its still-stale old slot.
        if
          preferredWorkspaceContainsKey,
          workspaceId == activatingWorkspaceID,
          let activatingDisplay
        {
          focusedDisplay = activatingDisplay
        } else if let display = displayShowing(workspaceId) {
          focusedDisplay = display
        }
      }
      let treeWindows = tilingTrees[workspaceId]?.windows ?? []
      let inTree = treeWindows.contains(key)
      if inTree {
        insertionPoint[workspaceId] = key
      }

      let workspaceApps = config.activeProfile?.workspaces[id: workspaceId]?.apps ?? []
      if
        updateFocusedDisplay,
        inTree
        || workspaceApps.contains(where: { $0.bundleIdentifier == key.bundleId })
        || config.sharedApps.contains(where: { $0.bundleIdentifier == key.bundleId })
      {
        recordWindowSwitcherFocus(key, workspaceId: workspaceId)
      }
      guard
        inTree
        || (!requireVisibleTreeMembership
          && workspaceApps.contains { $0.bundleIdentifier == key.bundleId })
      else { return workspaceId }

      var mru = mruWindows[workspaceId] ?? []
      mru.removeAll { $0 == key }
      mru.insert(key, at: 0)
      // Preserve a newly-focused registered window until its first sync, while
      // pruning every older entry that is no longer present in the live tree.
      mru.removeAll { $0 != key && !treeWindows.contains($0) }
      mruWindows[workspaceId] = mru
      return workspaceId
    }

    // MARK: Private

    private func workspace(
      on display: DisplayName?,
      in placements: [DisplayName: Workspace.ID],
    ) -> Workspace.ID? {
      guard let display else { return nil }
      if let exact = placements[display] {
        return exact
      }
      let connectedUUIDsWithSameName = Set(connectedDisplays.compactMap { candidate in
        candidate.name == display.name ? candidate.uuid : nil
      })
      guard connectedUUIDsWithSameName.count <= 1 else { return nil }
      return placements.first { key, _ in key.matches(display) }?.value
    }

  }

  public struct WindowServerEventSnapshot: Equatable, Sendable {
    var surfaces: [CGWindowID: WindowServerSurface]
    var activationGeneration: UInt64
    var profileID: UUID?
    var visibleWorkspaceIDs: Set<UUID>
    var wasActivating: Bool
    var wasPaused = false
    var desktopRevision: UInt64 = 0
    var wasSuspended = false
    var wasRecovering = false

    func matches(_ state: State) -> Bool {
      activationGeneration == state.activationGeneration
        && profileID == state.config.activeProfile?.id
        && visibleWorkspaceIDs == state.visibleWorkspaceIDs
        && wasActivating == state.isActivating
        && wasPaused == state.isTilingPaused
        && desktopRevision == state.desktops.revision
        && wasSuspended == state.isLayoutSuspended
        && wasRecovering == state.isRecoveringSystemLayout
    }
  }

  /// An app activation owns its frontmost process while a worker resolves the
  /// native keyboard-focus display. Shared Spaces retain the captured input
  /// display when WindowServer exposes only the shared Main graph.
  public struct AppFocusDesktopRequest: Equatable, Sendable {
    var id: UInt64
    var workspaceID: Workspace.ID
    var interactionDisplay: DisplayName?
    var frontmostApp: FrontmostApp?
    var activationGeneration: UInt64
    var profileID: Profile.ID?
    var desktopRevision: UInt64
    var followAppFocus: Bool
    var focusAtReadStart: WindowKey?
    var isReading = false
  }

  public struct FocusedWindowSpaces: Equatable, Sendable {
    var key: WindowKey
    var spaces: [UInt64]
  }

  public struct ManagedDesktopActivation: Equatable, Sendable {
    var id: UUID
    var workspace: Workspace
    var profileID: Profile.ID
    var display: DisplayName
    var setFocus: Bool
    var interactionDisplay: DisplayName?
    var followsCursor: Bool
    var continuesCLIActivation: Bool
    var cliRequestID: UUID?
    var requestedAtUptime: TimeInterval
    var additionalBundleIDs = Set<String>()
    var wasAway = false
    var isPreparing = false
  }

  public enum Action {
    case refreshWindowMarkers
    case startObservingWindowEvents(Send<Action>)
    case windowServerSnapshotRequested(SLSWindowEvent)
    case windowServerSnapshotFinished
    case windowServerWindowEvent(SLSWindowEvent, snapshot: WindowServerEventSnapshot? = nil)
    case windowServerPruneResolved(Set<CGWindowID>, activationGeneration: UInt64, desktopRevision: UInt64? = nil)
    /// Connected displays changed — drop active/recent state for displays
    /// that are gone so multi-monitor tracking doesn't hold stale entries.
    case displaysReconfigured([DisplayName])
    /// The display set is unchanged, but its work areas moved or resized.
    case displayGeometryChanged
    /// Global layout settings changed (gaps, minimum window sizes, or automatic
    /// minimum-size adaptation) — clear session minimums if adaptation was
    /// disabled and reflow visible workspaces.
    case layoutSettingsChanged
    /// Activate a sensible workspace on launch so tiling starts
    /// immediately instead of waiting for the first manual switch. The startup
    /// session must be restored first so this plans within the resolved profile.
    case activateInitial
    /// Resolve the last-used profile against the connected displays first, then
    /// adopt only valid workspace recency before `activateInitial`. Scratchpad
    /// ids are discarded and saved display identities are reconciled onto the
    /// currently connected UUID/name identities.
    case restoreStartupSession(
      lastUsedProfileId: Profile.ID?,
      displayWorkspaceHistory: [DisplayName: [Workspace.ID]],
      workspaceMRU: [Workspace.ID],
    )
    /// Re-activate the whole active profile across *every* connected display —
    /// a manual profile switch fires no `displaysReconfigured`, so this re-runs
    /// the same per-display restore plan to retile all monitors for the new
    /// profile (apps show/hide/tile per its workspaces).
    /// `focus`, when set, is a workspace forced to the end of the restore plan
    /// (on its display) and activated with focus — so a profile switch that
    /// targets a specific workspace lands on it after the per-display retile,
    /// with no race against the restore cascade. `interactionDisplay` is the
    /// pointer display captured when the profile-switch command began; carrying
    /// it across the parent reducer keeps an async app lookup from moving a
    /// dynamic target to whichever display the pointer reaches later.
    case reactivateActiveProfile(
      focus: Workspace.ID?,
      interactionDisplay: DisplayName? = nil,
    )
    case trackCLIActivation(CLIActivationRequest, joinCurrentActivation: Bool)
    case failCLIActivation(requestID: UUID, error: String)
    /// Startup permission gate: prompt for any missing permission, surfacing
    /// Accessibility + Screen Recording together when both are absent.
    case surfaceMissingPermissions
    case activate(
      workspaceId: Workspace.ID,
      setFocus: Bool,
      interactionDisplay: DisplayName? = nil,
    )
    case activateAndGatherManagedDesktop(
      workspaceId: Workspace.ID,
      setFocus: Bool,
      interactionDisplay: DisplayName? = nil,
      additionalBundleIDs: Set<String>,
    )
    case activateFromCLI(
      workspaceId: Workspace.ID,
      requestID: UUID,
      interactionDisplay: DisplayName? = nil,
    )
    case cliActivationEffectFinished(workspaceId: Workspace.ID, requestID: UUID)
    case reinvocationCheckResolved(id: UInt64, isSettled: Bool)
    case activateNext(interactionDisplay: DisplayName? = nil)
    case activatePrevious(interactionDisplay: DisplayName? = nil)
    case activateRecent(interactionDisplay: DisplayName? = nil)
    /// Restore a workspace onto a specific display (silent, no focus steal) —
    /// used when a monitor is reconnected. Dynamic workspaces are pinned to the
    /// display for this activation via `displayOverride`.
    case restoreDisplay(DisplayAssignment)
    /// Finalize visibility/state removal for one priority-skipped display.
    /// The reducer revalidates the exact source snapshot before committing,
    /// then acknowledges only after its layout/HUD effects have drained.
    case commitWorkspaceChainCleanup(
      WorkspaceChainCleanupTransaction,
      display: DisplayName,
      reply: WorkspaceChainCleanupReply,
    )
    /// Run a complete ordered cleanup transaction. Primarily an orchestration
    /// entry point for non-activation callers and reducer tests; activation and
    /// focus paths invoke the same awaited effect directly.
    case processWorkspaceChainCleanup(
      WorkspaceChainCleanupTransaction,
      cleanups: [WorkspaceChainVisibilityCleanup],
    )
    /// Validate the latest placement before starting one display's physical
    /// return. The one-shot reply keeps the parent activation/focus effect
    /// suspended until the matching commit has completed.
    case processWorkspaceChainCleanupStep(
      WorkspaceChainCleanupTransaction,
      cleanup: WorkspaceChainVisibilityCleanup,
      reply: WorkspaceChainCleanupReply,
    )
    /// Drain the reconnect-restore queue one activation at a time through the
    /// single (latest-wins) activation slot.
    case processDisplayRestores
    /// Borrow another workspace into the pointer display's host. Re-borrowing
    /// the same target re-docks it to the new edge.
    case borrow(workspaceId: Workspace.ID, edge: BorrowEdge, interactionDisplay: DisplayName? = nil)
    /// Drop the active borrow on a display (internal: composition collapse).
    case dismissBorrow(display: DisplayName?, claimsApps: Bool = true)
    case processDeferredBorrow
    case resumeBorrowPresentations
    case borrowLayoutSettled(display: DisplayName, workspaceId: Workspace.ID, generation: UInt64)
    /// Start borrowing `workspaceId`: with a default edge, borrow immediately;
    /// otherwise arm a one-key direction pick (h/j/k/l or arrows). Re-firing
    /// for the same pending target cancels.
    case beginBorrowDirection(
      workspaceId: Workspace.ID,
      interactionDisplay: DisplayName? = nil,
    )
    /// Assign the focused app to the recent / adjacent workspace + switch
    /// there — the recent/next/previous key with the assign modifier.
    case assignFocusedAppToRecentWorkspace(interactionDisplay: DisplayName? = nil)
    case assignFocusedAppToAdjacentWorkspace(
      direction: Int,
      interactionDisplay: DisplayName? = nil,
    )
    /// Borrow the recent / adjacent workspace — the recent/next/previous key
    /// with the borrow modifier.
    case borrowRecentWorkspace(interactionDisplay: DisplayName? = nil)
    case borrowAdjacentWorkspace(
      direction: Int,
      interactionDisplay: DisplayName? = nil,
    )
    /// Internal: a decoded direction keystroke from the borrow direction pick.
    case borrowChordKey(BorrowChordKey)
    /// Internal: re-flush a display's composition after its trees change.
    case flushComposition(display: DisplayName?)
    /// A fresh Borrow must finish its AX frame writes before focus/MFF moves
    /// into that block. Running both concurrently makes app activation,
    /// tiling, and floating-mirror hover fight over the same main-thread beat.
    case flushCompositionAndFocus(
      display: DisplayName,
      workspaceId: Workspace.ID,
      generation: UInt64,
    )
    /// The exact Borrow composition's frame writer completed without
    /// cancellation. Revalidate its transaction before starting focus: a
    /// dismiss, replacement Borrow, or re-dock can all supersede this phase.
    case borrowCompositionLayoutCompleted(
      display: DisplayName,
      workspaceId: Workspace.ID,
      generation: UInt64,
      composition: Composition,
    )
    /// The exact Borrow composition's focus/MFF phase completed. Revalidate
    /// once more before arming post-presentation geometry convergence.
    case borrowFocusCompleted(
      display: DisplayName,
      workspaceId: Workspace.ID,
      generation: UInt64,
      composition: Composition,
    )
    /// Internal: land focus + cursor on a freshly-borrowed block once its tree
    /// is in state — the deliberate-summon focus an unhide-only borrow can't
    /// provide on its own.
    case focusBorrowedBlock(workspaceId: Workspace.ID)
    /// Complete a layout-dependent focus/pointer transition only after the
    /// latest display-scoped frame writer has finished.
    case settleFocusAfterLayout(
      windowKey: WindowKey,
      workspaceId: Workspace.ID,
      shouldFocus: Bool,
      expectedFrame: CGRect? = nil,
    )
    /// Focus the workspace active on the next (`+1`) / previous (`-1`)
    /// connected display, looping around.
    case focusAdjacentDisplay(
      direction: Int,
      interactionDisplay: DisplayName? = nil,
    )
    /// Relocate the focused app to the next (`+1`) / previous (`-1`)
    /// workspace and switch to it — honors loop / skip-empty like cycling.
    case moveFocusedAppToAdjacent(
      direction: Int,
      interactionDisplay: DisplayName? = nil,
    )
    /// Hotkey entry point for every membership mutation of the focused
    /// window's app. The edits differ in which config collection they
    /// mutate and which HUD they show — that's data, not control flow, so
    /// one action pair carries all six instead of six near-identical pairs.
    case membershipEdit(
      MembershipEdit,
      interactionDisplay: DisplayName? = nil,
    )
    case membershipEditResolved(
      bundleId: String,
      name: String,
      edit: MembershipEdit,
      pid: pid_t = 0,
      interactionDisplay: DisplayName? = nil,
      requestID: UUID? = nil,
      profileID: Profile.ID? = nil,
      activationGeneration: UInt64? = nil,
    )
    case assignmentConfirmationResponse(id: UUID, confirmed: Bool, suppressFuture: Bool = false)
    case membershipResolutionFailed(UUID)
    case togglePaused
    case bspFocus(BSPDirection)
    case bspFocusResolved(windowKey: WindowKey, direction: BSPDirection)
    /// Cycle focus through every visible window in the active composition
    /// (host + borrowed block; otherwise the active workspace). Same-app
    /// windows cycle individually, and off-screen / other-space / minimized
    /// windows are excluded.
    case cycleWindow(
      CycleDirection,
      interactionDisplay: DisplayName? = nil,
    )
    case cycleWindowResolved(
      windowKey: WindowKey?,
      direction: CycleDirection,
      interactionDisplay: DisplayName? = nil,
      onScreenFrames: [CGWindowID: CGRect]? = nil,
      activationGeneration: UInt64? = nil,
    )
    /// Keyboard-only entry path with Cmd-Tab semantics. Gesture/menu actions
    /// continue through `cycleWindow` and commit immediately.
    case cycleWindowShortcut(
      CycleDirection,
      holdModifiers: HotKeyModifiers,
      interactionDisplay: DisplayName? = nil,
    )
    case cycleWindowShortcutResolved(
      windowKey: WindowKey?,
      direction: CycleDirection,
      holdModifiers: HotKeyModifiers,
      interactionDisplay: DisplayName? = nil,
      onScreenFrames: [CGWindowID: CGRect]? = nil,
      activationGeneration: UInt64? = nil,
    )
    case windowCycleHUDDelayElapsed
    case windowCycleModifierReleased
    case windowCycleHUDInteraction(WindowSwitcherInteraction)
    case bspSwap(BSPDirection)
    case reconcileDisplacedAppWorkspaces
    case displacedAppWorkspaceResolved(
      workspaceId: Workspace.ID,
      display: DisplayName,
      hasWindows: Bool,
      generation: UInt64,
      profileID: Profile.ID?,
      desktopRevision: UInt64? = nil,
    )
    case bspResize(direction: BSPDirection, delta: CGFloat)
    case bspResizeFocused(delta: CGFloat)
    case bspToggleOrientation
    /// Tatami's fullscreen-zoom: multi-window, takes the window out of
    /// the tree's layout and renders it at the work area.
    case bspToggleZoomFullscreen
    case bspBalance
    case bspResetLayout
    case bspOpResolved(windowKey: WindowKey, op: BSPOp)
    /// GUI layout-preview edit for the *active* workspace: apply a structural
    /// op to its live tree, re-tile on screen, and persist per memory setting.
    case windowGroupingChanged(bundleIds: Set<String>, workspaceId: Workspace.ID?)
    case layoutEdited(workspaceId: Workspace.ID, op: LayoutEditOp)
    /// The window writer completed. Only the current request can persist
    /// the committed reducer layout, which may include a newer local edit.
    case activationLayoutApplied(workspaceId: Workspace.ID, generation: UInt64)
    case persistedLayoutRestorationUpdated(
      workspaceId: Workspace.ID,
      snapshot: LayoutSnapshot?,
      bindings: [SlotID: WindowKey] = [:],
    )
    /// A GUI edit changed an *inactive* workspace's saved layout — drop its
    /// resident in-memory tree/zoom so the next activation rebuilds from the
    /// edited snapshot rather than the stale session state.
    case invalidateResidentLayout(workspaceId: Workspace.ID)
    case windowChanged(WindowChangeEvent)
    /// Incrementally reconcile a single app's windows into the active
    /// tree: add new windows, drop gone ones, touch nothing else.
    case syncAppWindows(bundleId: String)
    /// The timeout-prone AX discovery for `syncAppWindows` completed off the
    /// main actor. `resizableKeys` is nil when every visible membership was
    /// floating/unmanaged and no tiled result was needed.
    case syncAppWindowsResolved(
      bundleId: String,
      resizableKeys: [WindowKey]?,
      onScreenFrames: [CGWindowID: CGRect],
      placementFrames: [WindowKey: CGRect]? = nil,
      geometryAvailable: Bool = true,
      desktopObservation: DesktopObservation? = nil,
    )
    /// A worker-side live presence check completed for a tree that became
    /// empty. The reducer rechecks that it is still empty before switching or
    /// collapsing a Borrow composition.
    case emptyWorkspacePresenceResolved(
      workspaceId: Workspace.ID,
      hasOnScreenMembers: Bool,
      hasFloatingWindows: Bool,
      borrowDisplay: DisplayName?,
      borrowGeneration: UInt64?,
      borrowComposition: Composition?,
      desktopRevision: UInt64? = nil,
    )
    /// Drop active-workspace tree windows that are no longer on screen.
    /// Catches apps that *hide* their window on close (Electron apps like
    /// Discord) instead of destroying it — WindowServer destruction and
    /// lifecycle reconciliation provide the authoritative triggers.
    case pruneOffscreenWindows
    /// Native-Space-change / "something on the system shifted":
    /// re-reconcile every tree-resident + registered app.
    case reconcileAllTrackedApps
    /// Refresh per-display Desktop ownership without interpreting off-Space
    /// windows as closed or interrupting unaffected monitors.
    case activeSpaceChanged
    case managedDesktopPrepared(
      id: UUID,
      spaces: DesktopSpaces?,
      error: String?,
      cancelled: Bool,
      requiresReconciliation: Bool = true,
    )
    case desktopSpacesResolved(DesktopSpaces?, revision: UInt64)
    case desktopSpacesObserved(DesktopSpaces?, revision: UInt64)
    /// Freeze destructive membership updates before WindowServer tears down
    /// surfaces for sleep or shutdown, then reconcile fresh identities on wake.
    case systemWillSuspend
    case systemDidWake
    /// Screen lock and user-session switches can make AX return zero window ids
    /// even though every physical window remains alive.
    case screenWillLock
    case screenDidUnlock
    case sessionWillResign
    case sessionDidBecomeActive
    case systemLayoutBundleReconciled(bundleId: String)
    case startObservingAppLaunches(Send<Action>)
    case appLaunched(bundleId: String, name: String, pid: pid_t = 0)
    case appActivated(bundleId: String, pid: pid_t = 0)
    case activatedAppFocusResolved(bundleID: String, pid: pid_t, generation: UInt64, previousFocus: WindowKey?, key: WindowKey?)
    case foregroundWorkWindowResolved(WindowKey, activationGeneration: UInt64, profileID: UUID?)
    case appUnhidden(bundleId: String, pid: pid_t = 0)
    case appTerminated(bundleId: String, pid: pid_t = 0)
    /// A floating-window scan completed. The reducer commits the overlay from
    /// this exact result, then derives marker targets from current state so a
    /// marker-only refresh can never cancel the authoritative mirror update.
    case floatingPresentationResolved([WindowKey], desktopRevision: UInt64? = nil)
    /// Activation already resolved its floating windows. Rebuild only the
    /// marker targets from current reducer state, so a composition cleared
    /// during the switch cannot leave its old Borrow badge behind.
    case activationMarkerKeysResolved([WindowKey])
    /// The latest warp for this target completed (or found no frame), so an AX
    /// focus echo no longer needs to preserve the unconditional-center policy.
    case cursorWarpFinished(workspaceId: Workspace.ID, target: WindowKey)
    /// The pre-switch frontmost identity was captured synchronously, then its
    /// timeout-prone focused-window lookup completed on the AX worker.
    case activationFocusSnapshotResolved(workspaceId: Workspace.ID, key: WindowKey)
    case tilingTreeUpdated(workspaceId: Workspace.ID, tree: BSPNode<WindowKey>?)
    /// Borrow hydration began from `previousTree`. Commit only if no observer-
    /// driven sync has published a newer tree while reveal/discovery was in
    /// flight; either way, the following composition flush uses current state.
    case borrowedTilingTreeHydrated(
      display: DisplayName,
      workspaceId: Workspace.ID,
      generation: UInt64,
      previousTree: BSPNode<WindowKey>?,
      tree: BSPNode<WindowKey>?,
      restoredLayout: LayoutSnapshot? = nil,
      previousRestoration: LayoutSnapshot? = nil,
    )
    case borrowWindowVerificationUnavailable(
      display: DisplayName,
      workspaceId: Workspace.ID,
      generation: UInt64,
      restoredLayout: LayoutSnapshot?,
    )
    /// A frame application completed. Arm its exact windows for app-owned
    /// post-reveal geometry changes and immediately verify current
    /// WindowServer frames—no scheduler delay or polling window.
    case presentationLayoutApplied(keys: Set<WindowKey>, preservesPointer: Bool)
    /// A frame writer ended normally or through latest-wins cancellation.
    /// Its verification keys survive child cancellation; only the last active
    /// generation releasing the barrier may drain them.
    case layoutWriteFinished(
      generation: UInt64,
      verificationKeys: Set<WindowKey>,
    )
    /// Observer installation is now complete for these apps. This second
    /// event-driven verification closes the narrow interval between the first
    /// frame snapshot and AX moved/resized subscription readiness.
    case presentationObservationReady(bundleIds: Set<String>)
    /// A worker-side WindowServer snapshot completed. Keeping dictionary
    /// creation outside the reducer prevents a geometry callback from blocking
    /// hotkeys while the system is already CPU-saturated.
    case presentationFramesResolved(
      keys: Set<WindowKey>,
      currentFrames: [CGWindowID: CGRect],
      layoutGeneration: UInt64,
    )
    /// Activation loaded fullscreen zoom slots from disk. Live occurrences
    /// resolve immediately; transiently absent slots stay pending for the
    /// first valid observer-driven sync.
    case persistedFullscreenZoomRestored(
      workspaceId: Workspace.ID,
      keys: Set<WindowKey>,
      unresolvedSlots: Set<SlotID>,
    )
    /// A workspace switch caused by the user activating one of its apps from
    /// outside Tatami (Dock, Spotlight, cmd-tab). The app already owns focus so
    /// this must not re-pick a focus target, but the cursor still follows it:
    /// landing on a workspace with two windows of that app otherwise gives no
    /// clue which one was raised.
    case resumeFollowingAppFocus
    case appFocusDesktopResolved(AppFocusDesktopRequest, DesktopSpaces?, window: FocusedWindowSpaces?)
    case activateFollowingAppFocus(
      workspaceId: Workspace.ID,
      interactionDisplay: DisplayName? = nil,
    )
    case activationCompleted(
      workspaceId: Workspace.ID,
      display: DisplayName?,
      generation: UInt64,
      desktopObservation: DesktopObservation? = nil,
    )
    /// The whole activation effect ran out, post-layout tail included.
    /// `activationCompleted` fires early — as soon as the *visible* switch is
    /// published — so anything that starts another activation must wait for
    /// this instead, or it cancels the tail (floating mirrors, markers, the
    /// pointer warp) of the activation that just completed.
    case activationTailFinished(generation: UInt64)
    /// `performActivate` did not report completion within the watchdog
    /// window — release the `isActivating` gate so one wedged activation
    /// (an app stuck past every AX timeout) can't refuse all future
    /// activations and syncs for the rest of the session.
    case activationTimedOut(generation: UInt64)
    /// Bubbled to AppFeature, which owns the profile-switch side effects
    /// (hotkey rebind, session-store save, HUD) the activation feature can't do.
    case delegate(Delegate)

    // MARK: Public

    public enum Delegate: Equatable {
      /// A gesture assigned an app into a workspace owned by another
      /// profile. AppFeature owns the actual profile switch transaction.
      case profileSwitchRequested(
        Profile.ID,
        focus: Workspace.ID?,
        interactionDisplay: DisplayName? = nil,
      )
      /// A display rule matched and this feature already retiled for it —
      /// AppFeature runs the remaining switch side effects.
      case profileAutoActivated(previous: Profile.ID?, current: Profile.ID)
      /// Startup rejected a missing or condition-mismatched last profile and
      /// resolved another one. AppFeature persists the corrected session id.
      case startupProfileResolved(Profile.ID)
    }
  }

  /// What to do with the focused window's app once it's resolved.
  /// Mutations live on `AppConfig` (see `AppConfig+Membership.swift`);
  /// the reducer only adds HUD + re-activation on top.
  public enum MembershipEdit: Sendable, Hashable {
    /// Add/remove in the active workspace (single-membership — adding
    /// takes the app away from any other workspace).
    case toggleInActiveWorkspace
    /// Flip floating in the active workspace (adds as floating member
    /// when not assigned there yet).
    case toggleFloating
    /// Flip shared floating (joins Shared Apps as floating when absent).
    case toggleSharedFloating
    /// Add/remove in Shared Apps (added tiled).
    case toggleShared
    /// Relocate to a single workspace and switch to it.
    case move(to: Workspace.ID, direction: Int = 1)
    /// Duplicate-assign to a workspace (keeps other memberships) and
    /// switch to it.
    case assign(to: Workspace.ID)
  }

  /// Tag used to dispatch a BSP mutation once we've resolved the
  /// focused window's `WindowKey`.
  public enum BSPOp: Sendable, Hashable {
    case swap(BSPDirection)
    case resize(BSPDirection, delta: CGFloat)
    case resizeFocused(delta: CGFloat)
    case toggleOrientation
    case toggleZoomFullscreen
    /// These operate on the focused window's block, including during Borrow.
    case balance
    case resetLayout
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      // Focused-window operations belong to the window's physical workspace.
      // Seed that owner from the cursor only until it is known (startup / empty
      // desktop). Pointer-scoped workspace navigation resolves
      // `interactionDisplay` explicitly without mutating keyboard-focus state.
      if Self.refreshesFocusedDisplay(action), state.focusedDisplay == nil {
        state.focusedDisplay = displays.current()
      }

      switch action {
      case .refreshWindowMarkers:
        return refreshMarkers(state: state)

      case .startObservingWindowEvents(let events):
        return .merge(
          .run { [client = windowObserver, marker] _ in
            for await event in client.events() {
              switch event {
              case .windowFrameChanged(let key, _),
                   .windowMoved(let key, _),
                   .windowResized(let key, _):
                await marker.windowPresentationChanged(key.windowID)
              default:
                break
              }
              await events(.windowChanged(event))
            }
          },
          .run { [displays] _ in
            for await names in displays.changes() {
              await events(.displaysReconfigured(names))
            }
          },
          .run { [sls, marker] _ in
            // WindowServer visibility edges catch hide-on-close windows that
            // emit no AX notification; termination remains the authoritative
            // cache tombstone.
            for await event in sls.windowEvents() {
              // A cover can expose or occlude another window's badge without
              // changing either window's workspace membership.
              await marker.windowPresentationChanged(event.windowID)
              await events(.windowServerSnapshotRequested(event))
            }
          },
          .run { [borrowChord] _ in
            // Borrow-mode key capture; the tap only emits while armed.
            for await key in borrowChord.events() {
              await events(.borrowChordKey(key))
            }
          },
        )
        .cancellable(id: CancelID.windowEvents, cancelInFlight: true)

      case .displaysReconfigured(let names):
        // A headless transition can precede willSleep. Preserve the last
        // desktop before any topology reconciliation can erase its ownership.
        if names.isEmpty {
          state.pendingDisplayTopologyReconcile = true
          return beginLayoutSuspension(.displaysUnavailable, state: &state)
        }
        if state.layoutSuspensionReasons.contains(.displaysUnavailable) {
          return endLayoutSuspension(.displaysUnavailable, state: &state)
        }
        // Behind the lock/sleep shield the window server reports whatever it
        // likes: displays drop out and come back on their own, often more than
        // once, and AX answers empty. Reconciling there tears down the
        // display→workspace assignment, can flip the profile on a display-count
        // rule, and re-activates workspaces against a desk that isn't the
        // user's. Nothing on the unfreeze path re-plans placement, so that
        // becomes the final answer. Record the change and replay it once the
        // topology has settled instead.
        //
        // `connectedDisplays` deliberately keeps its pre-suspension value: the
        // replay diffs against it, so a monitor that merely blinked out and
        // back produces no topology change at all, and a real unplug produces
        // exactly one.
        guard !state.isLayoutSuspended else {
          state.pendingDisplayTopologyReconcile = true
          debugLog.log(
            "Display",
            "reconfigured while suspended — deferred: \(names.map(\.name))",
          )
          return .none
        }
        let reconciliation = state.reconcileDisplayTopology(liveDisplays: names)
        let connected = state.connectedDisplays
        // DisplayClient emits only when either identity or geometry changed.
        // With an unchanged set this is a resolution/arrangement/work-area
        // update: runtime keys have already been promoted to the latest live
        // UUID identities, so preserve assignment state and only reflow.
        guard reconciliation.changed else {
          return .send(.displayGeometryChanged)
        }
        // Displays present now but not at the last reconfigure = freshly plugged
        // in. (Empty `connectedDisplays` is the pre-startup state; seed it in
        // `activateInitial` so a first *unplug* isn't mistaken for a plug-in.)
        let newlyConnected = reconciliation.newlyConnected
        let desktopObservation = observeDesktopSpaces(state: &state)
        for workspaceId in reconciliation.disconnectedBorrowedWorkspaceIDs {
          state.pendingCenterWarps[workspaceId] = nil
        }
        // `displayWorkspaceHistory` is deliberately NOT filtered — it must
        // survive a disconnect so a reconnect can restore the monitor's last
        // workspace.
        if debugLog.isEnabled() {
          debugLog.log(
            "Display",
            // UUIDs, not just names: identity here is `uuid ?? name`, so a
            // display whose UUID fails to resolve silently becomes a different
            // display to every lookup on this path. Names alone cannot tell
            // that apart from an ordinary reconfigure.
            "reconfigured suspended=\(state.isLayoutSuspended) "
              + "connected=\(names.map { "\($0.uuid ?? "no-uuid")/\($0.name)" }) "
              + "new=\(newlyConnected.map(\.name)) "
              + "activeByDisplay=\(state.activeWorkspacesByDisplay.map { "\($0.key.name)→\($0.value)" }) "
              + "focused=\(state.focusedDisplay?.name ?? "nil")",
          )
        }
        // Auto-activation: if a profile's display rule now matches the connected
        // set (and isn't already active), switch to it and retile every display
        // for the new profile. Its workspace ids differ from the current
        // profile's, so start fresh — clear the per-display map and fill all.
        var autoSwitch = Effect<Action>.none
        var restoreNewlyConnected = newlyConnected
        var restoreActive = state.activeWorkspacesByDisplay
        var didAutoSwitch = false
        let currentActiveProfile = state.config.activeProfileId ?? state.config.profiles.first?.id
        if
          let matched = state.config.autoActiveProfile(connected: connected),
          matched != currentActiveProfile
        {
          state.$config.withLock { $0.activeProfileId = matched }
          state.activeWorkspacesByDisplay = [:]
          restoreActive = [:]
          restoreNewlyConnected = connected
          didAutoSwitch = true
          autoSwitch = .send(.delegate(.profileAutoActivated(
            previous: currentActiveProfile,
            current: matched,
          )))
          debugLog.log(
            "Profile",
            "auto-activate \(state.config.activeProfile?.name ?? "?") for \(names.map(\.name))",
          )
        }
        let disconnectedPresentationCleanup = Effect<Action>.merge(
          refreshFloatingPresentation(state: state),
          refreshMarkers(state: state),
        )
        guard let profile = state.config.activeProfile else {
          return .merge(autoSwitch, disconnectedPresentationCleanup, desktopObservation)
        }
        let plan = Self.planDisplayRestore(
          connected: names,
          newlyConnected: restoreNewlyConnected,
          workspaces: profile.workspaces.elements,
          active: restoreActive,
          history: state.displayWorkspaceHistory,
          workspaceMRU: state.workspaceMRU,
        )
        guard !plan.isEmpty else {
          return .merge(autoSwitch, disconnectedPresentationCleanup, desktopObservation)
        }
        debugLog.log(
          "Display",
          "restore plan=\(plan.map { "\($0.display.name)→\($0.workspace)" })",
        )
        state.pendingDisplayRestores = plan
        state.focusWorkspaceOnRestore = nil
        state.finalRestoreTakesFocus = true
        state.finalRestoreFollowsCursor = false
        state.suppressFocusedRestoreHUD = false
        // An auto-switch is a profile change — announce it per display too.
        let autoHUD = didAutoSwitch
          ? profileSwitchHUDs(
            profile: profile,
            plan: plan,
            show: state.config.settings.hud.shows(\.profileSwitch),
            durationMs: state.config.settings.hud.durationMs,
            position: state.config.settings.hud.position,
            size: state.config.settings.hud.size,
          )
          : .none
        return .merge(autoSwitch, autoHUD, desktopObservation, .send(.processDisplayRestores))

      case .displayGeometryChanged:
        // Don't race an activation's authoritative show/hide + frame pass.
        // Remember one pending transaction; activation completion drains it.
        if state.isActivating {
          state.pendingDisplayGeometryReflow = true
          return .none
        }
        state.pendingDisplayGeometryReflow = false
        guard !state.isTilingPaused, !state.layoutWorkspaceIDs.isEmpty else { return .none }
        let workspaceIds = Array(Set(state.activeWorkspacesByDisplay.values))
        debugLog.log(
          "Display",
          "geometry changed → reflow workspaces=\(workspaceIds)",
        )
        var reflows = [Effect<Action>]()
        for workspaceId in workspaceIds {
          reflows.append(
            flushLayout(workspaceId: workspaceId, state: &state)
          )
        }
        return .merge(reflows)

      case .layoutSettingsChanged:
        if !state.config.settings.layout.adaptToAppMinimumSizes {
          state.observedMinimumSizes.clear()
          state.autoAdaptedLayoutGenerations.removeAll()
        }
        if state.isActivating {
          state.pendingDisplayGeometryReflow = true
          return .none
        }
        guard !state.isTilingPaused, !state.layoutWorkspaceIDs.isEmpty else { return .none }
        let workspaceIds = Array(Set(state.activeWorkspacesByDisplay.values))
        debugLog.log(
          "Tiler",
          "layout settings changed → reflow workspaces=\(workspaceIds)",
        )
        var reflows = [Effect<Action>]()
        for workspaceId in workspaceIds {
          reflows.append(
            flushLayout(workspaceId: workspaceId, state: &state)
          )
        }
        return .merge(reflows)

      case .windowChanged(let event):
        switch event {
        case .windowFrameChanged(let key, let frame):
          guard state.canManageWindow(key) else { return .none }
          guard !overlayAwareness.isBackgroundedProcess(key.pid) else { return .none }
          guard state.presentationConvergenceWindows.contains(key) else { return .none }
          guard
            !state.isActivating,
            !state.isTilingPaused,
            case .idle = state.drag
          else { return .none }
          if
            state.presentationWrites.values.contains(where: { $0.contains(key) })
            || (state.isPresentationSnapshotInFlight && state.presentationRepairAttempts[key] != nil)
          {
            // One native zoom can emit many moved/resized notifications
            // before the first AX setter runs. Only fresh post-write geometry
            // can reject that attempt and spend another repair.
            state.dirtyPresentationSnapshotWindows.insert(key)
            return .none
          }
          debugLog.log(
            "Tiler",
            "geometry event \(key.bundleId)#\(key.windowID) frame=\(frame)",
          )
          return repairPresentationDrift(
            [key],
            currentFrames: [key.windowID: frame],
            state: &state,
            evidence: .notification,
          )

        case .windowPointerDown(let id):
          guard
            let key = state.visibleWorkspaceIDs.flatMap({ state.tilingTrees[$0]?.windows ?? [] })
              .first(where: { $0.windowID == id }),
            state.config.sharedApps.contains(where: { $0.bundleIdentifier == key.bundleId && $0.layout == .tiled })
          else { return .none }
          state.drag = .moving(key)
          return .none

        case .windowResized(let key, let frame):
          guard state.canManageWindow(key) else { return .none }
          guard !overlayAwareness.isBackgroundedProcess(key.pid) else { return .none }
          // Defer to drag-end: AX fires continuously during the drag, and
          // committing mid-drag re-tiles the siblings under the cursor.
          // Record the latest geometry; `.windowDragEnded` (mouse-up) flushes
          // it once, so the commit lands at the true end of the drag.
          state.drag = .resizing(State.PendingDrag(key: key, frame: frame))
          return .none

        case .windowMoved(let key, _):
          guard state.canManageWindow(key) else { return .none }
          guard !overlayAwareness.isBackgroundedProcess(key.pid) else { return .none }
          if case .resizing = state.drag {
            // Top/left resizes also emit moves. Only a cross-display shared
            // transfer can supersede the resize. Skip local drop hit-testing.
            guard let transfer = sharedWindowDropDecision(dragged: key, state: state) else { return .none }
            state.drag = .transferring(transfer.drop)
            return dragPreviewEffect(rect: transfer.rect, zone: transfer.drop.zone)
          }
          let decision = windowDragDecision(dragged: key, state: state)
          guard decision.drag != state.drag else { return .none }
          state.drag = decision.drag
          return dragPreviewEffect(rect: decision.rect, zone: decision.zone)

        case .windowDragEnded(
          let trackedWindowID,
          let completedKey,
          let completedFrame,
          let pointerMoved,
          let pointerLocation,
        ):
          // AX geometry callbacks can be delayed past a short drag while the
          // target app is CPU-starved. Recover from the authoritative
          // mouse-up frame by comparing it with the BSP's rendered frame.
          // Existing AX evidence still wins because it distinguishes a
          // top-left resize from a move without inference.
          let currentKey: WindowKey? =
            switch state.drag {
            case .idle:
              nil
            case .resizing(let resize):
              resize.key
            case .dropping(let drop):
              drop.dragged
            case .moving(let key):
              key
            case .transferring(let drop):
              drop.dragged
            }
          if
            let interactionKey = completedKey ?? currentKey,
            overlayAwareness.isBackgroundedProcess(interactionKey.pid)
          {
            state.drag = .idle
            let preview = dragPreview
            return .run { _ in await preview.hide() }
              .cancellable(id: CancelID.dragPreview, cancelInFlight: true)
          }
          let authoritativeWindowID =
            completedKey?.windowID ?? trackedWindowID
          if
            !pointerMoved
            || authoritativeWindowID == nil
            || currentKey.map(\.windowID) != authoritativeWindowID
          {
            // A click/net-zero drag must discard intermediate geometry. A
            // newer pointer generation also supersedes any delayed event left
            // by the previous window before this mouse-up arrived.
            state.drag = .idle
          }

          if
            pointerMoved,
            completedFrame == nil,
            let key = currentKey,
            key.windowID == authoritativeWindowID,
            let pointerLocation
          {
            if case .resizing = state.drag {
              if let transfer = sharedWindowDropDecision(dragged: key, state: state, pointer: pointerLocation) {
                state.drag = .transferring(transfer.drop)
              }
            } else {
              state.drag = windowDragDecision(dragged: key, state: state, pointer: pointerLocation).drag
            }
          }

          if
            pointerMoved,
            let completedKey,
            let completedFrame
          {
            if let transfer = sharedWindowDropDecision(dragged: completedKey, state: state, pointer: pointerLocation) {
              state.drag = .transferring(transfer.drop)
            } else if currentKey == completedKey, state.drag != .idle {
              switch state.drag {
              case .resizing:
                state.drag = .resizing(
                  State.PendingDrag(
                    key: completedKey,
                    frame: completedFrame,
                  )
                )

              case .transferring:
                state.drag = windowDragDecision(dragged: completedKey, state: state, pointer: pointerLocation).drag

              case .dropping,
                   .moving:
                state.drag = dropDecision(
                  dragged: completedKey,
                  state: state,
                  pointer: pointerLocation,
                ).map {
                  .dropping(
                    State.PendingDrop(
                      dragged: completedKey,
                      target: $0.target,
                      zone: $0.zone,
                    )
                  )
                } ?? .moving(completedKey)

              case .idle:
                break
              }
            } else {
              // A newer pointer generation supersedes any delayed geometry
              // from the previous drag. Start from the mouse-up window only.
              state.drag = .idle
              if
                let expected = expectedPresentationFrames(
                  for: [completedKey],
                  state: state,
                )[completedKey]
              {
                let tolerance: CGFloat = 1.5
                let sizeChanged =
                  abs(expected.width - completedFrame.width) > tolerance
                    || abs(expected.height - completedFrame.height) > tolerance
                let originChanged =
                  abs(expected.minX - completedFrame.minX) > tolerance
                    || abs(expected.minY - completedFrame.minY) > tolerance
                if sizeChanged {
                  state.drag = .resizing(
                    State.PendingDrag(
                      key: completedKey,
                      frame: completedFrame,
                    )
                  )
                } else if originChanged {
                  state.drag = dropDecision(
                    dragged: completedKey,
                    state: state,
                    pointer: pointerLocation,
                  ).map {
                    .dropping(
                      State.PendingDrop(
                        dragged: completedKey,
                        target: $0.target,
                        zone: $0.zone,
                      )
                    )
                  } ?? .moving(completedKey)
                }
              }
            }
          }
          let preview = dragPreview
          let markerClient = marker
          let drag = state.drag
          if
            let key = drag.windowKey,
            state.config.sharedApps.contains(where: { $0.bundleIdentifier == key.bundleId && $0.layout == .tiled }),
            let owner = state.workspaceOwning(key).flatMap({ state.displayShowing($0) })
          {
            state.sharedWindowDisplayOwners[key] = owner
          }
          state.drag = .idle
          var effects: [Effect<Action>] = [
            .run { _ in await preview.hide() }
              .cancellable(id: CancelID.dragPreview, cancelInFlight: true),
            .run { _ in await markerClient.windowPresentationChanged(authoritativeWindowID) },
          ]
          switch drag {
          case .idle:
            break

          case .resizing(let resize):
            debugLog.log(
              "Drag",
              "end resize \(resize.key.bundleId)#\(resize.key.windowID) frame=\(resize.frame)",
            )
            effects.append(syncTreeRatio(for: resize.key, frame: resize.frame, state: &state))

          case .transferring(let drop):
            effects.append(applySharedWindowDrop(drop, state: &state))

          case .dropping(let drop):
            debugLog.log(
              "Drag",
              "end drop \(drop.dragged.bundleId)#\(drop.dragged.windowID) "
                + "→ \(drop.target.bundleId)#\(drop.target.windowID) zone=\(drop.zone)",
            )
            effects.append(applyDrop(drop, state: &state))

          case .moving(let key):
            // Dragged but nothing committed (dropped on empty space / back on
            // itself) → snap the window back to its tile.
            debugLog.log("Drag", "end without drop target — snap back")
            effects.append(retile(windowKey: key, state: &state))
          }
          let trailing = (completedKey ?? currentKey ?? drag.windowKey).flatMap { key in
            state.pendingWindowSyncBundleIds.remove(key.bundleId) != nil ? key.bundleId : nil
          }
          return .concatenate(.merge(effects), trailing.map(requestWindowSync) ?? .none)

        case .observationReady(let bundleId, let pid):
          let isBackgrounded = pid == 0
            ? overlayAwareness.isBackgroundedBundle(bundleId)
            : overlayAwareness.isBackgroundedProcess(pid)
          guard !isBackgrounded else {
            return validateForegroundWorkWindow(bundleId: bundleId, pid: pid, state: &state)
          }
          let snapshot = windowSnapshot
          let log = debugLog
          return .merge(
            requestWindowSync(bundleId),
            .run { send in
              guard
                let key = await snapshot.focusedWindowKeyOffMain(),
                key.bundleId == bundleId
              else { return }
              log.log(
                "FocusDiag",
                "observer ready recovered focus \(key.bundleId)#\(key.windowID)",
              )
              await send(
                .windowChanged(
                  .windowFocused(bundleId: bundleId, pid: key.pid, key: key)
                )
              )
            },
          )

        case .windowCreated(let bundleId, let pid):
          let isBackgrounded = pid == 0
            ? overlayAwareness.isBackgroundedBundle(bundleId)
            : overlayAwareness.isBackgroundedProcess(pid)
          guard !isBackgrounded else {
            return validateForegroundWorkWindow(bundleId: bundleId, pid: pid, state: &state)
          }
          return requestWindowSync(bundleId)

        case .windowDestroyed(let bundleId, let pid):
          let isBackgrounded = pid == 0
            ? overlayAwareness.isBackgroundedBundle(bundleId)
            : overlayAwareness.isBackgroundedProcess(pid)
          guard !isBackgrounded else { return .none }
          return requestWindowSync(bundleId)

        case .windowFocused(let bundleId, let pid, let key):
          let isPointerDriven = focusEventOrigin.consumePointerDrivenFocus(key?.windowID)
          let isBackgrounded = key.map {
            overlayAwareness.isBackgroundedProcess($0.pid)
          } ?? (pid == 0
            ? overlayAwareness.isBackgroundedBundle(bundleId)
            : overlayAwareness.isBackgroundedProcess(pid))
          if isBackgrounded {
            guard !isPointerDriven else { return .none }
            return validateForegroundWorkWindow(bundleId: bundleId, pid: key?.pid ?? pid, state: &state)
          }
          if isPointerDriven, let key {
            debugLog.log(
              "FocusDiag",
              "windowFocused origin=FFM \(key.bundleId)#\(key.windowID) — preserve pointer",
            )
          }
          let isFocusTransition = state.lastObservedFocusedWindow != key
          if isPointerDriven, isFocusTransition, key != nil {
            state.pointerDrivenFocusRevision &+= 1
          }
          if let key {
            state.markWindowServerSurfaceVisible(key)
          }
          state.lastObservedFocusedWindow = key
          // Keep the per-workspace insertion point current — even for
          // same-app window switches (which don't fire
          // didActivateApplication).
          let focusOwner = key.flatMap {
            state.recordFocusedWindow(
              $0,
              preferredWorkspaceId: state.activatingWorkspaceID,
            )
          }
          // Mouse-follows-focus on a focus change we only *observed* (cmd+`,
          // the app menu's window list, a click): warp to the newly focused
          // tile. `skipIfCursorInside` leaves clicks alone (cursor already
          // there) while still following a keyboard switch. Tatami's own focus
          // ops warp themselves, and their post-warp cursor lands on the tile,
          // so this observed pass then no-ops.
          var followWarp = Effect<Action>.none
          if
            !isPointerDriven,
            isFocusTransition,
            let key,
            let owner = focusOwner
          {
            if let tree = state.tilingTrees[owner], tree.windows.contains(key) {
              // A different AX notification can be the delayed echo of the
              // focus we just left. It must not cancel the newer requested
              // target's warp or erase its obligation. The requested target
              // effect is the only operation that may settle it. Even the
              // matching AX echo must not replace that ordered effect before
              // it reads the post-layout live frame.
              if state.pendingCenterWarps[owner] == nil {
                followWarp = warpToWindow(
                  key,
                  in: tree,
                  workspaceId: owner,
                  state: state,
                  skipIfCursorInside: true,
                )
              }
            }
          }
          // A focus change may raise a cover over another window's badge.
          let markerClient = marker
          // A known key already has authoritative membership. Re-scanning its
          // whole app on every cmd-`/click focus was a synchronous AX pass that
          // could block for the full messaging timeout without changing the
          // tree. Unknown/nil focus still reconciles to discover a new or
          // temporarily AX-hidden window.
          let focusSync = state.shouldSyncFocusedWindow(
            bundleId: bundleId,
            key: key,
          )
            ? requestWindowSync(bundleId)
            : .none
          return .merge(
            followWarp,
            focusSync,
            isFocusTransition
              ? monitorBorrowedPresentationAfterFocus(
                bundleId: bundleId,
                preservesPointer: isPointerDriven,
                state: state,
              )
              : .none,
            .run { _ in await markerClient.focusChanged() },
          )
        }

      case .syncAppWindows(let bundleId):
        return syncAppWindows([bundleId], state: &state)

      case .syncAppWindowsResolved(
        let bundleId,
        let resizableKeys,
        let onScreenFrames,
        let placementFrames,
        let geometryAvailable,
        let desktopObservation,
      ):
        state.windowSyncBundleIdsInFlight.remove(bundleId)
        let needsTrailingRefresh = state.dirtyWindowSyncBundleIds.remove(bundleId) != nil
        if let desktopObservation, desktopObservation.revision != state.desktops.revision {
          return requestWindowSync(bundleId)
        }
        let desktopUpdate = desktopObservation.map { updateDesktopSpaces($0.spaces, state: &state) } ?? .none
        if desktopObservation?.isCoherent == false {
          return .merge(desktopUpdate, requestWindowSync(bundleId))
        }
        guard geometryAvailable else {
          if needsTrailingRefresh {
            return .merge(desktopUpdate, requestWindowSync(bundleId))
          }
          debugLog.log("Scope", "preserve \(bundleId): WindowServer placement census unavailable")
          if state.isRecoveringSystemLayout, state.pendingSystemLayoutBundleIds.contains(bundleId) {
            return .merge(desktopUpdate, .send(.systemLayoutBundleReconciled(bundleId: bundleId)))
          }
          return desktopUpdate
        }
        if state.isLayoutSuspended {
          return .none
        }
        if state.isActivating {
          state.pendingWindowSyncBundleIds.insert(bundleId)
          return .none
        }
        // An event arrived after this snapshot began. Publishing it would
        // briefly restore stale membership/layout before the trailing scan;
        // skip straight to the one dirty-bit refresh instead.
        if needsTrailingRefresh {
          return .merge(desktopUpdate, requestWindowSync(bundleId))
        }
        let sync = applySyncedAppWindows(
          bundleId: bundleId,
          resizableKeys: resizableKeys,
          onScreenFrames: onScreenFrames,
          placementFrames: placementFrames,
          state: &state,
        )
        guard
          state.isRecoveringSystemLayout,
          state.pendingSystemLayoutBundleIds.contains(bundleId)
        else { return .merge(desktopUpdate, sync) }
        // Recovery suppresses every incremental snapshot save. The resolved
        // tree is already in reducer state, so complete this bundle without
        // waiting for presentation verification; the last completion performs
        // the one authoritative save.
        return .merge(
          desktopUpdate,
          sync,
          .send(.systemLayoutBundleReconciled(bundleId: bundleId)),
        )

      case .systemLayoutBundleReconciled(let bundleId):
        return completeSystemLayoutRecovery(
          bundleId: bundleId,
          state: &state,
        )

      case .emptyWorkspacePresenceResolved(
        let workspaceId,
        let hasOnScreenMembers,
        let hasFloatingWindows,
        let borrowDisplay,
        let borrowGeneration,
        let borrowComposition,
        let desktopRevision,
      ):
        if let desktopRevision, desktopRevision != state.desktops.revision {
          return .none
        }
        guard state.canManageWorkspace(workspaceId) else { return .none }
        return handleEmptyWorkspacePresenceResolution(
          workspaceId: workspaceId,
          hasOnScreenMembers: hasOnScreenMembers,
          hasFloatingWindows: hasFloatingWindows,
          borrowDisplay: borrowDisplay,
          borrowGeneration: borrowGeneration,
          borrowComposition: borrowComposition,
          state: state,
        )

      case .floatingPresentationResolved(let keys, let desktopRevision):
        if let desktopRevision, desktopRevision != state.desktops.revision {
          return .none
        }
        let overlay = floatingOverlay
        return .merge(
          .run { _ in await overlay.setFloating(Set(keys)) }
            .cancellable(id: CancelID.floatingPresentation, cancelInFlight: true),
          refreshMarkers(state: state, resolvedFloatingKeys: keys),
        )

      case .activationMarkerKeysResolved(let keys):
        return refreshMarkers(state: state, resolvedFloatingKeys: keys)

      case .cursorWarpFinished(let workspaceId, let target):
        if state.pendingCenterWarps[workspaceId] == target {
          state.pendingCenterWarps[workspaceId] = nil
        }
        return .none

      case .startObservingAppLaunches(let events):
        return .run { [client = appLaunch] _ in
          for await event in client.events() {
            switch event {
            case .launched(let bundleId, let name, let pid):
              await events(.appLaunched(bundleId: bundleId, name: name, pid: pid))

            case .activated(let bundleId, let pid):
              await events(.appActivated(bundleId: bundleId, pid: pid))

            case .unhidden(let bundleId, let pid):
              await events(.appUnhidden(bundleId: bundleId, pid: pid))

            case .terminated(let bundleId, let pid):
              await events(.appTerminated(bundleId: bundleId, pid: pid))

            case .activeSpaceChanged:
              await events(.activeSpaceChanged)

            case .willSleep,
                 .willPowerOff:
              await events(.systemWillSuspend)

            case .didWake:
              await events(.systemDidWake)

            case .sessionWillResign:
              await events(.sessionWillResign)

            case .sessionDidBecomeActive:
              await events(.sessionDidBecomeActive)

            case .screenWillLock:
              await events(.screenWillLock)

            case .screenDidUnlock:
              await events(.screenDidUnlock)
            }
          }
        }
        .cancellable(id: CancelID.appLaunchEvents, cancelInFlight: true)

      case .systemWillSuspend:
        return beginLayoutSuspension(.systemSleep, state: &state)

      case .systemDidWake:
        return endLayoutSuspension(.systemSleep, state: &state)

      case .screenWillLock:
        return beginLayoutSuspension(.screenLock, state: &state)

      case .screenDidUnlock:
        return endLayoutSuspension(.screenLock, state: &state)

      case .sessionWillResign:
        return beginLayoutSuspension(.sessionInactive, state: &state)

      case .sessionDidBecomeActive:
        return endLayoutSuspension(.sessionInactive, state: &state)

      case .activeSpaceChanged:
        return observeDesktopSpaces(state: &state)

      case .managedDesktopPrepared(let id, let spaces, let error, let cancelled, let requiresReconciliation):
        return completeManagedDesktopPreparation(
          id: id,
          spaces: spaces,
          error: error,
          cancelled: cancelled,
          requiresReconciliation: requiresReconciliation,
          state: &state,
        )

      case .desktopSpacesResolved(let snapshot, let revision):
        guard revision == state.desktops.revision else { return .none }
        let preparationOnly = state.pendingManagedDesktopActivation?.isPreparing == false
          && !state.isWaitingForInitialDesktopObservation && !state.isRecoveringSystemLayout
          && snapshot != nil && state.desktops.snapshot?.displays == snapshot?.displays
        let update = updateDesktopSpaces(snapshot, state: &state)
        let resumesInitialActivation = state.isWaitingForInitialDesktopObservation
        state.isWaitingForInitialDesktopObservation = false
        if resumesInitialActivation, snapshot == nil {
          debugLog.log("Space", "initial Desktop observation unavailable; startup restoration deferred")
        }
        if snapshot == nil {
          state.pendingAppFocusDesktopRequest = nil
        }
        return .merge(
          update,
          // An unchanged Space census used to start a second sweep of every
          // application immediately before the explicit activation.
          preparationOnly ? .none : .send(.reconcileAllTrackedApps),
          state.pendingAppFocusDesktopRequest == nil ? .none : .send(.resumeFollowingAppFocus),
          resumesInitialActivation ? .send(.activateInitial) : .none,
        )

      case .desktopSpacesObserved(let snapshot, let revision):
        guard revision == state.desktops.revision, !state.desktops.isRefreshing else { return .none }
        return updateDesktopSpaces(snapshot, state: &state)

      case .reconcileAllTrackedApps:
        // Union of tree members + registered apps in every visible workspace:
        // wake/Space changes are global, not scoped to the cursor monitor.
        var bundleIds = Set<String>()
        for workspaceId in state.layoutWorkspaceIDs {
          for window in state.tilingTrees[workspaceId]?.windows ?? [] {
            bundleIds.insert(window.bundleId)
          }
          if let workspace = state.config.activeProfile?.workspaces[id: workspaceId] {
            for app in workspace.apps { bundleIds.insert(app.bundleIdentifier) }
          }
        }
        bundleIds.formUnion(state.config.sharedApps.map(\.bundleIdentifier))
        bundleIds = bundleIds.filter { !MacApp.isTatami($0) }
        guard !bundleIds.isEmpty else {
          state.isRecoveringSystemLayout = false
          state.suspendedLayoutWindows = [:]
          state.pendingSystemLayoutBundleIds = []
          return .merge(.send(.resumeBorrowPresentations), .send(.processDeferredBorrow))
        }
        if state.isRecoveringSystemLayout {
          // A duplicate Space/wake notification while the batch is live must
          // not re-add bundles that already completed.
          guard state.pendingSystemLayoutBundleIds.isEmpty else { return .none }
          state.pendingSystemLayoutBundleIds = bundleIds
        }
        return .merge(
          syncAppWindows(bundleIds, state: &state),
          .send(.reconcileDisplacedAppWorkspaces),
          .send(.resumeBorrowPresentations),
          .send(.processDeferredBorrow),
        )

      case .appLaunched(let bundleId, _, let pid):
        if pid != 0 {
          overlayAwareness.clearBackgroundedProcess(pid)
        }
        // Observe the new app immediately — even before it's in any tree.
        // A transient (unregistered) app's first window can appear seconds after
        // launch with AX not yet ready; the initial sync then discovers nothing,
        // and because the app isn't in any tree it's also not in the observe set
        // — so nothing re-triggers discovery and the late window never tiles
        // (until the next workspace switch). Arming the observer now breaks that
        // chicken-and-egg: its AX-retry installs kAXWindowCreated as soon as the
        // app is reachable, which re-runs the sync when the window shows up.
        return .merge(
          requestWindowSync(bundleId),
          .run { [observer = windowObserver] _ in await observer.observe([bundleId]) },
        )

      case .appUnhidden(let bundleId, let pid):
        guard !MacApp.isTatami(bundleId) else { return .none }
        let isBackgrounded = pid == 0
          ? overlayAwareness.isBackgroundedBundle(bundleId)
          : overlayAwareness.isBackgroundedProcess(pid)
        guard !isBackgrounded else {
          return validateForegroundWorkWindow(bundleId: bundleId, pid: pid, state: &state)
        }
        // Borrow deliberately keeps the host frontmost, so this visibility
        // edge must never pass through `appActivated`'s stale-frontmost gate.
        // Advance the discovery generation but preserve last-known identities:
        // if an older scan is running, the reducer's dirty bit schedules one
        // fresh trailing scan; if AX times out, the cache remains usable.
        windowSnapshot.markBundleDirty(bundleId)
        debugLog.log("Sync", "unhidden \(bundleId) → reconcile membership")
        return .merge(
          requestWindowSync(bundleId),
          .run { [observer = windowObserver] _ in
            await observer.observe([bundleId])
          },
        )

      case .foregroundWorkWindowResolved(let key, let generation, let profileID):
        guard
          generation == state.activationGeneration,
          profileID == state.config.activeProfile?.id,
          !state.isActivating,
          state.activeActivationGeneration == nil,
          !state.isLayoutSuspended,
          !state.isRecoveringSystemLayout,
          let frontmost = windowSnapshot.frontmostApp(),
          frontmost.bundleId == key.bundleId,
          frontmost.pid == key.pid,
          overlayAwareness.isBackgroundedProcess(key.pid)
        else { return .none }
        overlayAwareness.clearBackgroundedProcess(key.pid)
        debugLog.log("OverlayAware", "adopt foreground work window \(key.bundleId)#\(key.windowID)")
        return .send(.appActivated(bundleId: key.bundleId, pid: key.pid))

      case .appActivated(let bundleId, let pid):
        if MacApp.isTatami(bundleId) {
          return .none
        }
        let currentFrontmost = windowSnapshot.frontmostApp()
        let activationPID = pid == 0 ? currentFrontmost?.pid : pid
        let activationIsBackgrounded = activationPID.map {
          $0 > 0
            ? overlayAwareness.isBackgroundedProcess($0)
            : overlayAwareness.isBackgroundedBundle(bundleId)
        } ?? overlayAwareness.isBackgroundedBundle(bundleId)
        if activationIsBackgrounded {
          return validateForegroundWorkWindow(bundleId: bundleId, pid: activationPID ?? pid, state: &state)
        }
        // A newly activated app can cover existing badge corners, even
        // when its windows aren't watched by the workspace observer.
        let markerClient = marker
        let markerEffect = Effect<Action>.run { _ in await markerClient.focusChanged() }
        // NSWorkspace activation notifications can be delivered after a
        // subsequent host activation has already won (observed with KakaoTalk
        // auto-open during a fast Borrow → dismiss). Never switch workspaces
        // from that stale historical event; AppKit frontmost identity is a
        // cheap synchronous proof and requires no AX round trip or timer.
        if
          currentFrontmost?.bundleId != bundleId
          || (pid != 0 && currentFrontmost?.pid != pid)
        {
          debugLog.log(
            "Activate",
            "ignore unverified didActivate \(bundleId); "
              + "frontmost=\(currentFrontmost?.bundleId ?? "nil")",
          )
          return markerEffect
        }
        // Workspaces (on any display) already on screen — a focus within one of
        // them shouldn't switch away.
        let activeWorkspaceIds = Set(state.activeWorkspacesByDisplay.values)
        let hostsApp: (Workspace) -> Bool = { $0.apps.contains { $0.bundleIdentifier == bundleId } }
        let selectedOwner = state.appOwner(bundleId).flatMap { ownerID in
          state.config.activeProfile?.workspaces[id: ownerID]
        }
        if
          !state.isActivating,
          // A borrow direction-pick is armed — a repeat app-activation must
          // not re-fire the jump (re-entering beginBorrowDirection cancels the
          // pending pick). Opening a scratchpad app fires appActivated more
          // than once, and a borrow never makes it the active workspace, so
          // without this the second event kills the direction prompt.
          state.borrowCapture == nil,
          state.config.settings.switching.followAppFocus,
          !state.config.sharedApps.contains(where: { $0.bundleIdentifier == bundleId }),
          // An app can belong to several workspaces. Prefer the one already on
          // screen so focusing it there stays put; only fall back to another
          // (and jump) when no active workspace hosts it. Without the first
          // clause, a multi-membership app always jumped to its first-listed
          // workspace (e.g. focus Ghostty in Notion bounced to Terminal).
          let owner = selectedOwner ?? state.config.activeProfile?.workspaces
            .first(where: { activeWorkspaceIds.contains($0.id) && hostsApp($0) })
            ?? state.config.activeProfile?.workspaces.first(where: hostsApp),
          // Suppress only when the owner is already on screen as part of a
          // composition (its host or a borrowed block) — focusing within a
          // borrow shouldn't switch away. An app from any *other* workspace
          // still jumps: it drops the live composition (or summons a
          // scratchpad as a borrow, replacing the current one), so a borrow
          // never traps focus on a third app.
          !state.compositionsByDisplay.values.contains(where: {
            $0.host == owner.id || $0.borrowed.contains { $0.workspace == owner.id }
          }),
          // An app activating as its window enters native fullscreen would
          // otherwise jump to its workspace and raise Desktop windows, bouncing
          // the user back out of the fullscreen Space (symptom: enter fullscreen
          // of a workspace-B app from A → lands on Desktop + switches to B).
          // Jump only when the owner isn't already on screen anywhere.
          !activeWorkspaceIds.contains(owner.id)
        {
          let capturedInteractionDisplay = interactionDisplay(state: state)
          return .merge(
            markerEffect,
            .send(.activateFollowingAppFocus(
              workspaceId: owner.id,
              interactionDisplay: capturedInteractionDisplay,
            )),
          )
        }
        // One focused-window resolution serves marker focus, insertion-
        // point tracking, and the sync — the `windowFocused` handler does
        // all three. Resolving here *and* eagerly inside the sync cost two
        // AX round trips to the just-activated app (the slowest possible
        // target — Electron apps answer AX late right after activation).
        let previousFocus = state.lastObservedFocusedWindow
        let generation = state.activationGeneration
        let expectedPID = activationPID ?? pid
        return .run { [snapshot = windowSnapshot] send in
          let key = await snapshot.focusedWindowKeyOffMain()
          guard !Task.isCancelled else { return }
          await send(.activatedAppFocusResolved(
            bundleID: bundleId,
            pid: expectedPID,
            generation: generation,
            previousFocus: previousFocus,
            key: key,
          ))
        }
        .cancellable(id: CancelID.activatedAppFocus, cancelInFlight: true)

      case .activatedAppFocusResolved(let bundleID, let pid, let generation, let previousFocus, let key):
        // Another NSWorkspace activation can take a branch that starts no AX
        // read. Cancellation alone therefore does not prove focus ownership.
        guard
          generation == state.activationGeneration,
          state.lastObservedFocusedWindow == previousFocus,
          let front = windowSnapshot.frontmostApp(),
          front.bundleId == bundleID,
          pid <= 0 || front.pid == pid
        else { return .none }
        if let key, key.bundleId != bundleID || (front.pid > 0 && key.pid != front.pid) {
          return .none
        }
        return .send(.windowChanged(.windowFocused(bundleId: bundleID, pid: key?.pid ?? front.pid, key: key)))

      case .windowServerSnapshotRequested(let event):
        return queueWindowServerEvent(event, state: &state)

      case .windowServerSnapshotFinished:
        state.windowServerReadInFlight = false
        return drainWindowServerEvents(state: &state)

      case .windowServerWindowEvent(.terminated(let wid), let snapshot):
        if let snapshot, !snapshot.matches(state) {
          return .send(.reconcileAllTrackedApps)
        }
        // A WindowServer destruction is the authoritative membership edge.
        // Remove that exact id immediately instead of sleeping for a guessed
        // frame boundary and asking CGWindowList whether it has caught up.
        // Presentation convergence handles any later app-owned survivor reset.
        debugLog.log("SLS", "window terminated wid=\(wid)")
        let terminatedKey = state.tilingTrees.values.lazy.compactMap { tree in
          tree.windows.first(where: { $0.windowID == wid })
        }.first ?? windowSnapshot.cachedWindowKey(wid)
        if
          let terminatedKey,
          overlayAwareness.isBackgroundedProcess(terminatedKey.pid)
        {
          debugLog.log(
            "OverlayAware",
            "ignore background terminated surface \(terminatedKey.bundleId)#\(wid)",
          )
          return .none
        }
        // NOTE: we deliberately do NOT strip `wid` from `fullscreenZoomed` here.
        // 804 also fires when the WindowServer merely recycles a surface (deep
        // sleep / clamshell / display wake) for a window that isn't really
        // closed — clearing zoom then, and letting the prune below persist the
        // emptied set, was the deep-sleep zoom-loss. The sync path owns zoom
        // lifecycle: it migrates a zoom key onto the app's replacement window by
        // slot (718ec31), and a stale key never in the tree is harmless
        // (`computeFrames` ignores it). Prune reclaims the lingering tile.
        state.retireWindowServerIdentity(wid)
        windowSnapshot.invalidateWindowIDs([wid])
        if state.isLayoutSuspended || state.isRecoveringSystemLayout {
          debugLog.log("Suspend", "preserve terminated surface wid=\(wid)")
          return .none
        }
        if state.isActivating {
          state.pendingWindowServerPrune = true
          return .none
        }
        return pruneOffscreenWindows(
          knownDestroyedWindowIDs: [wid],
          onScreenWindowIDs: snapshot.map { Set($0.surfaces.keys) },
          state: &state,
        )

      case .windowServerWindowEvent(.becameInvisible(let wid), let snapshot):
        if let snapshot, !snapshot.matches(state) {
          return .send(.reconcileAllTrackedApps)
        }
        debugLog.log("SLS", "window invisible wid=\(wid)")
        if state.isLayoutSuspended || state.isRecoveringSystemLayout {
          debugLog.log("Suspend", "preserve invisible surface wid=\(wid)")
          return .none
        }
        let residentKey = state.tilingTrees.values.lazy.compactMap { tree in
          tree.windows.first(where: { $0.windowID == wid })
        }.first
        let eventKey = residentKey
          ?? windowSnapshot.cachedWindowKey(wid)
          ?? state.lastObservedFocusedWindow.flatMap {
            $0.windowID == wid ? $0 : nil
          }
        if let eventKey, !state.canManageWindow(eventKey) {
          return .none
        }
        if let eventKey {
          state.pendingWindowServerPresentationWindows.remove(eventKey)
        }
        if
          let eventKey,
          overlayAwareness.isBackgroundedProcess(eventKey.pid)
        {
          debugLog.log(
            "OverlayAware",
            "ignore background invisible surface \(eventKey.bundleId)#\(wid)",
          )
          return .none
        }
        if
          !state.isTilingPaused,
          !state.layoutWorkspaceIDs.isEmpty,
          let residentKey
        {
          state.windowServerHiddenWindows.insert(residentKey)
        }
        if state.isActivating {
          // Activation deliberately hides the outgoing workspace before its
          // display mapping changes. Preserve that surface identity now; the
          // deferred prune runs after `activationCompleted`, when the outgoing
          // tree is no longer visible and can no longer establish ownership.
          state.pendingWindowServerPrune = true
          return .none
        }
        guard !state.isTilingPaused, !state.layoutWorkspaceIDs.isEmpty else {
          return .none
        }
        // A native macOS tab switch orders a new layer-0 surface in for the
        // same process as it orders the old tab out. Commit that identity swap
        // as one BSP transaction. Without this edge pairing, the old 816 path
        // first expanded every sibling and a later AX sync split them again.
        if
          let replacement = replaceInvisibleWindowServerSurface(
            windowID: wid,
            surfaces: snapshot?.surfaces,
            state: &state,
          )
        {
          return replacement
        }
        guard let eventKey else {
          debugLog.log("SLS", "window invisible wid=\(wid) — no cached owner")
          return .none
        }
        // An invisibility edge for a surface that is neither in any tree nor
        // belonging to any app tracked on a visible workspace (for example, an
        // unregistered transient window just hidden and evicted by activation)
        // must never trigger a bundle sync that could re-admit the hidden app.
        if residentKey == nil {
          let isTrackedOnVisibleWorkspace = state.layoutWorkspaceIDs.contains { workspaceId in
            if state.tilingTrees[workspaceId]?.windows.contains(where: { $0.bundleId == eventKey.bundleId }) == true {
              return true
            }
            return state.presentedWorkspace(workspaceId)?.apps.contains {
              $0.bundleIdentifier == eventKey.bundleId
            } == true
          } || state.config.sharedApps.contains { $0.bundleIdentifier == eventKey.bundleId }
          guard isTrackedOnVisibleWorkspace else {
            windowSnapshot.markBundleDirty(eventKey.bundleId)
            debugLog.log(
              "SLS",
              "window invisible wid=\(wid) bundle=\(eventKey.bundleId) — untracked",
            )
            return .none
          }
        }
        // During a rapid native-tab sequence the WindowServer identity can
        // advance through several intermediate ids before the BSP tree's
        // previous reconciliation completes. An 816 for such an intermediate
        // id must not prune every tree surface missing from the same global
        // snapshot: that briefly expands an unrelated sibling (for example,
        // Alacritty) to the full work area. Keep the logical slot until this
        // bundle's authoritative AX set arrives. The reducer's single-flight
        // dirty bit guarantees a trailing latest-state scan without a timer.
        windowSnapshot.markBundleDirty(eventKey.bundleId)
        debugLog.log(
          "SLS",
          "window invisible wid=\(wid) bundle=\(eventKey.bundleId) → reconcile",
        )
        return requestWindowSync(eventKey.bundleId)

      case .windowServerWindowEvent(.becameVisible(let wid), let snapshot):
        if let snapshot, !snapshot.matches(state) {
          return .send(.reconcileAllTrackedApps)
        }
        guard let key = windowSnapshot.cachedWindowKey(wid) else {
          debugLog.log("SLS", "window visible wid=\(wid) — no cached owner")
          return .none
        }
        guard !overlayAwareness.isBackgroundedProcess(key.pid) else {
          debugLog.log(
            "OverlayAware",
            "ignore background visible surface \(key.bundleId)#\(wid)",
          )
          return .none
        }
        state.markWindowServerSurfaceVisible(key)
        windowSnapshot.markBundleDirty(key.bundleId)
        debugLog.log(
          "SLS",
          "window visible wid=\(wid) bundle=\(key.bundleId) → reconcile",
        )
        return requestWindowSync(key.bundleId)

      case .pruneOffscreenWindows:
        guard
          !state.isActivating,
          !state.isLayoutSuspended,
          !state.isRecoveringSystemLayout,
          !state.layoutWorkspaceIDs.isEmpty,
          !state.isTilingPaused
        else { return .none }
        let generation = state.activationGeneration
        let revision = state.desktops.revision
        return .run { [windowSnapshot, sls] send in
          let initialSpaces = await sls.desktopSpaces()
          let onScreen = await windowSnapshot.onScreenWindowIDsOffMain()
          let spaces = await sls.desktopSpaces()
          guard !Task.isCancelled else { return }
          await send(.desktopSpacesObserved(spaces, revision: revision))
          guard initialSpaces?.displays == spaces?.displays else {
            await send(.reconcileAllTrackedApps)
            return
          }
          guard let onScreen else { return }
          await send(.windowServerPruneResolved(onScreen, activationGeneration: generation, desktopRevision: revision))
        }

      case .windowServerPruneResolved(let onScreen, let generation, let desktopRevision):
        guard generation == state.activationGeneration else { return .none }
        if let desktopRevision, desktopRevision != state.desktops.revision {
          return .none
        }
        return pruneOffscreenWindows(onScreenWindowIDs: onScreen, state: &state)

      case .appTerminated(let bundleId, let pid):
        state.sharedWindowDisplayOwners = state.sharedWindowDisplayOwners.filter { key, _ in
          pid == 0 ? key.bundleId != bundleId : key.pid != pid
        }
        if pid != 0 {
          overlayAwareness.clearBackgroundedProcess(pid)
          state.removeProcessFromWindowMRU(pid)
        } else {
          state.removeBundleFromWindowMRU(bundleId)
        }
        for key in Array(state.windowServerHiddenWindows)
          where pid == 0 ? key.bundleId == bundleId : key.pid == pid
        {
          state.windowServerHiddenWindows.remove(key)
        }
        for key in Array(state.pendingWindowServerPresentationWindows)
          where pid == 0 ? key.bundleId == bundleId : key.pid == pid
        {
          state.pendingWindowServerPresentationWindows.remove(key)
        }
        if pid == 0 {
          windowSnapshot.invalidateBundle(bundleId)
        } else {
          windowSnapshot.invalidateProcess(pid, bundleId)
        }
        if state.isLayoutSuspended || state.isRecoveringSystemLayout {
          return .none
        }
        let prune = Effect<Action>.send(.pruneOffscreenWindows)
        return .merge(prune, requestWindowSync(bundleId))

      case .restoreStartupSession(
        let lastUsedProfileId,
        let displayWorkspaceHistory,
        let workspaceMRU,
      ):
        // Profile selection is the first half of this transaction: workspace
        // history below derives `previousWorkspacesByDisplay` from the active
        // profile, so resolving it in a later action can retain the wrong ids.
        let liveDisplays = displays.all()
        let connectedDisplays = Set(liveDisplays)
        let startupProfileId = state.config.startupActiveProfile(
          lastUsedProfileId: lastUsedProfileId,
          connected: connectedDisplays,
        )
        if let startupProfileId {
          state.$config.withLock { $0.activeProfileId = startupProfileId }
        }

        let validWorkspaceIds = Set(
          state.config.profiles.flatMap {
            $0.workspaces
              .filter { $0.kind != .scratchpad }
              .map(\.id)
          }
        )
        var restoredHistory = [DisplayName: [Workspace.ID]]()
        for (savedDisplay, workspaceIds) in displayWorkspaceHistory {
          let display = liveDisplays.first { savedDisplay.matches($0) }
            ?? savedDisplay
          for workspaceId in workspaceIds
            where validWorkspaceIds.contains(workspaceId)
            && !restoredHistory[display, default: []].contains(workspaceId)
          {
            restoredHistory[display, default: []].append(workspaceId)
          }
        }
        state.displayWorkspaceHistory = restoredHistory
        state.workspaceMRU = workspaceMRU.reduce(into: []) { restored, workspaceId in
          if
            validWorkspaceIds.contains(workspaceId),
            !restored.contains(workspaceId)
          {
            restored.append(workspaceId)
          }
        }
        let activeWorkspaceIds = Set(
          state.config.activeProfile?.workspaces
            .filter { $0.kind != .scratchpad }
            .map(\.id) ?? []
        )
        state.previousWorkspacesByDisplay = restoredHistory.reduce(into: [:]) {
          previous, entry in
          let activeHistory = entry.value.filter(activeWorkspaceIds.contains)
          if let workspaceId = activeHistory.dropFirst().first {
            previous[entry.key] = workspaceId
          }
        }
        if startupProfileId != nil {
          debugLog.log(
            "Profile",
            "startup resolved profile=\(state.config.activeProfile?.name ?? "?") "
              + "last=\(lastUsedProfileId?.uuidString ?? "nil") "
              + "displays=\(connectedDisplays.map(\.name))",
          )
        }
        guard
          let startupProfileId,
          startupProfileId != lastUsedProfileId
        else { return .none }
        return .send(.delegate(.startupProfileResolved(startupProfileId)))

      case .trackCLIActivation(let request, let joinCurrentActivation):
        let managedCancellation = state.pendingManagedDesktopActivation?.cliRequestID != request.id
          ? cancelManagedDesktopPreparation(state: &state)
          : .none
        let previous = state.pendingCLIActivation
        state.pendingCLIActivation = request
        state.pendingCLIActivationBinding =
          if
            joinCurrentActivation,
            let generation = state.activeActivationGeneration
          {
            CLIActivationBinding(
              requestID: request.id,
              activationGeneration: generation,
            )
          } else {
            nil
          }
        guard let previous else { return managedCancellation }
        return .merge(managedCancellation, .run { _ in
          previous.complete("Activation was superseded by a newer CLI command")
        })

      case .failCLIActivation(let requestID, let error):
        guard state.pendingCLIActivation?.id == requestID else { return .none }
        let cancellation = state.pendingManagedDesktopActivation?.cliRequestID == requestID
          ? cancelManagedDesktopPreparation(state: &state)
          : .none
        return .merge(cancellation, completeCLIActivation(error: error, state: &state))

      case .reactivateActiveProfile(let focus, let capturedInteractionDisplay):
        let managedCancellation = Effect<Action>.merge(
          cancelManagedDesktopPreparation(
            error: "Activation was superseded by a profile selection",
            state: &state,
          ),
          cancelPendingReinvocationCheck(state: &state),
        )
        state.isWaitingForInitialDesktopObservation = false
        state.deferredDesktopRestores = [:]
        state.deferredBorrow = nil
        // A profile switch is authoritative over every workspace activation
        // from the outgoing profile, even when the new profile has no normal
        // workspace to start a replacement generation. Invalidate reducer
        // state synchronously so an already-enqueued completion is stale, and
        // cancel both effects before starting the new restore cascade.
        state.isActivating = false
        state.activatingWorkspaceID = nil
        state.activatingDisplay = nil
        state.activeActivationGeneration = nil
        state.pendingDisplayRestores = []
        state.focusWorkspaceOnRestore = nil
        state.finalRestoreTakesFocus = true
        state.finalRestoreFollowsCursor = false
        state.suppressFocusedRestoreHUD = false
        let cancelOutgoingActivation = Effect<Action>.merge(
          managedCancellation,
          .cancel(id: CancelID.activation),
          .cancel(id: CancelID.activationHUD),
          .cancel(id: CancelID.activationWatchdog),
          .cancel(id: CancelID.workspaceChainCleanup),
        )
        guard let profile = state.config.activeProfile else {
          return .concatenate(
            cancelOutgoingActivation,
            completeCLIActivation(
              error: "The requested profile no longer exists",
              state: &state,
            ),
          )
        }
        let connected = displays.all()
        guard !connected.isEmpty else {
          return .concatenate(
            cancelOutgoingActivation,
            .merge(
              .send(.activateInitial),
              completeCLIActivationIfSettled(state: &state),
            ),
          )
        }
        // The prior per-display assignments point at the *old* profile's
        // workspace ids (independent per profile), so start fresh and re-fill
        // every display from the new profile — its pinned workspaces land on
        // their monitors, dynamics fill the rest (reuses the reconnect planner).
        var plan = Self.planDisplayRestore(
          connected: connected,
          newlyConnected: Set(connected),
          workspaces: profile.workspaces.elements,
          active: [:],
          history: state.displayWorkspaceHistory,
          workspaceMRU: state.workspaceMRU,
        )
        var focusedChainSkippedWorkspaceIDs = Set<Workspace.ID>()
        var hasFocusedChainPresentation = false
        // A focused switch (detail Activate on a non-active profile) forces its
        // workspace to the *end* of the plan — the cascade processes in order,
        // so it lands last, and its restore sets focus. This makes the clicked
        // workspace the final active one deterministically, without racing the
        // per-display retile.
        let focusInteractionDisplay = capturedInteractionDisplay ?? interactionDisplay(state: state)
        if let focus, let focusWorkspace = profile.workspaces[id: focus] {
          claimWorkspaceApps(focus, state: &state)
          let pointerOrFocusedDisplay = focusInteractionDisplay
          let targetDisplay = (
            focusWorkspace.isDynamic
              ? pointerOrFocusedDisplay
              : deliberateActivationDisplay(for: focusWorkspace, state: state)
          ) ?? plan.first(where: { $0.workspace == focus })?.display
            ?? plan.last?.display ?? connected[0]

          if let chain = profile.validWorkspaceChain(containing: focus) {
            let chainResult = Self.planWorkspaceChain(
              chain,
              triggeredBy: DisplayAssignment(display: targetDisplay, workspace: focus),
              dynamicPreferredDisplay: pointerOrFocusedDisplay,
              connected: connected,
              primaryDisplay: displays.primary(),
              workspaces: profile.workspaces.elements,
              active: [:],
              history: state.displayWorkspaceHistory,
              workspaceMRU: state.workspaceMRU,
            )
            switch chainResult {
            case .success(let chainPlan):
              focusedChainSkippedWorkspaceIDs = Set(chain.workspaceIDs)
                .subtracting(chainPlan.selectedWorkspaceIDs)
              var outgoingWorkspaceIDs = Set(state.activeWorkspacesByDisplay.values)
              for composition in state.compositionsByDisplay.values {
                outgoingWorkspaceIDs.insert(composition.host)
                outgoingWorkspaceIDs.formUnion(composition.borrowed.map(\.workspace))
              }
              outgoingWorkspaceIDs.subtract(Set(profile.workspaces.ids))
              plan = workspaceChainHUDAssignments(
                chain: chain,
                assignments: chainPlan.assignments,
                selectedWorkspaceIDs: chainPlan.selectedWorkspaceIDs,
                skippedWorkspaceIDs: focusedChainSkippedWorkspaceIDs,
                cleanupWorkspaceIDs: focusedChainSkippedWorkspaceIDs
                  .union(outgoingWorkspaceIDs),
                profileSwitch: WorkspaceChainProfileSwitchHUD(
                  name: profile.name,
                  symbolIconName: profile.symbolIconName ?? "rectangle.stack.fill",
                ),
                focusSourceDisplay: focusInteractionDisplay,
                connected: connected,
                state: state,
              )
              hasFocusedChainPresentation = true

            case .failure(let failure):
              debugLog.log(
                "WorkspaceChain",
                "reject chain=\(chain.id) trigger=\(focusWorkspace.name): \(failure.description)",
              )
              plan = Self.focusedProfileRestorePlan(
                plan,
                workspaceID: focus,
                targetDisplay: targetDisplay,
              )
            }
          } else {
            plan = Self.focusedProfileRestorePlan(
              plan,
              workspaceID: focus,
              targetDisplay: targetDisplay,
            )
          }
          state.focusWorkspaceOnRestore = focus
          state.finalRestoreTakesFocus = true
          state.finalRestoreFollowsCursor = false
          state.suppressFocusedRestoreHUD = !hasFocusedChainPresentation
        }
        debugLog.log(
          "Profile",
          "reactivate \(profile.name) plan=\(plan.map { "\($0.display.name)→\($0.workspace)" })",
        )
        // Empty profile (nothing pinnable) → nothing to tile. Still honor an
        // explicit focus target so the Activate button isn't a no-op.
        guard !plan.isEmpty else {
          state.activeWorkspacesByDisplay = [:]
          for (display, composition) in state.compositionsByDisplay {
            state.borrowGenerationByDisplay[display, default: 0] &+= 1
            state.pendingBorrowCompletionByDisplay[display] = nil
            for slot in composition.borrowed {
              state.pendingCenterWarps[slot.workspace] = nil
            }
          }
          state.compositionsByDisplay = [:]
          let completion =
            if let focus {
              Effect<Action>.send(.activate(
                workspaceId: focus,
                setFocus: true,
                interactionDisplay: focusInteractionDisplay,
              ))
            } else {
              completeCLIActivationIfSettled(state: &state)
            }
          return .concatenate(cancelOutgoingActivation, completion)
        }
        let incomingPlanWorkspaceIDs = Set(plan.map(\.workspace))
        let cleanupHUDRequests: [ActionHUDRequest] =
          if
            let finalIndex = plan.indices.last,
            case .workspaceChain(let context)? = plan[finalIndex].presentation
          {
            workspaceChainDeferredCleanupHUDRequests(context: context, state: state)
          } else {
            []
          }
        if
          let transaction = makeWorkspaceCleanupTransaction(
            prioritySkippedWorkspaceIDs: focusedChainSkippedWorkspaceIDs,
            retainedWorkspaceIDs: incomingPlanWorkspaceIDs,
            assignments: plan,
            cleanupHUDRequests: cleanupHUDRequests,
            state: state,
          ),
          let finalIndex = plan.indices.last
        {
          if case .workspaceChain(var context)? = plan[finalIndex].presentation {
            context.cleanupTransaction = transaction
            plan[finalIndex].presentation = .workspaceChain(context)
          } else {
            plan[finalIndex].presentation = .workspaceCleanup(transaction)
          }
        }
        state.pendingDisplayRestores = plan
        let hudEffect = hasFocusedChainPresentation
          ? Effect<Action>.none
          : profileSwitchHUDs(
            profile: profile,
            plan: plan,
            show: state.config.settings.hud.shows(\.profileSwitch),
            durationMs: state.config.settings.hud.durationMs,
            position: state.config.settings.hud.position,
            size: state.config.settings.hud.size,
          )
        return .concatenate(
          cancelOutgoingActivation,
          .merge(hudEffect, .send(.processDisplayRestores)),
        )

      case .delegate:
        return .none

      case .activateInitial:
        // `restoreStartupSession` has already resolved the profile against the
        // connected displays and filtered recency for that profile. This action
        // only plans its workspace restore, so it cannot switch profiles after
        // workspace state has been derived.
        let connectedDisplays = displays.all()
        state.connectedDisplays = Set(connectedDisplays)
        // (connectedDisplays already seeded above so the first real reconfigure
        // diffs against reality — an unplug must not read as everything
        // plugging in.)
        guard let profile = state.config.activeProfile else { return .none }
        // Scratchpads are borrow-only — never auto-activate one on launch.
        let candidates = profile.workspaces.filter { $0.kind != .scratchpad }
        guard !candidates.isEmpty else { return .none }
        if state.desktops.isRefreshing || (state.desktops.snapshot == nil && !state.desktops.observationFailed) {
          state.isWaitingForInitialDesktopObservation = true
          return state.desktops.isRefreshing ? .none : observeDesktopSpaces(state: &state)
        }
        let frontmost = windowSnapshot.frontmostApp()
        let frontBundle = frontmost.flatMap {
          overlayAwareness.isBackgroundedProcess($0.pid) ? nil : $0.bundleId
        }
        let frontmostCandidate = candidates.first { ws in
          guard let frontBundle else { return false }
          return ws.apps.contains { $0.bundleIdentifier == frontBundle }
        }
        if !connectedDisplays.isEmpty {
          var restoreDisplays = connectedDisplays
          if
            let currentDisplay = displays.current(),
            let index = restoreDisplays.firstIndex(where: { $0.matches(currentDisplay) })
          {
            restoreDisplays.insert(restoreDisplays.remove(at: index), at: 0)
          }
          // An existing active-profile-only session has no workspace history.
          // Preserve the established frontmost-app startup behavior as the
          // one-time seed; once any activation completes, persisted display
          // history becomes authoritative on following launches.
          let startupWorkspaceMRU = state.workspaceMRU.isEmpty
            ? frontmostCandidate.map { [$0.id] } ?? []
            : state.workspaceMRU
          let plan = Self.planDisplayRestore(
            connected: restoreDisplays,
            newlyConnected: Set(restoreDisplays),
            workspaces: candidates.elements,
            active: [:],
            history: state.displayWorkspaceHistory,
            workspaceMRU: startupWorkspaceMRU,
          )
          if !plan.isEmpty {
            state.activeWorkspacesByDisplay = [:]
            state.pendingDisplayRestores = plan
            state.focusWorkspaceOnRestore = nil
            state.finalRestoreTakesFocus = true
            state.finalRestoreFollowsCursor = false
            state.suppressFocusedRestoreHUD = false
            debugLog.log(
              "Activate",
              "initial restore plan="
                + "\(plan.map { "\($0.display.name)→\($0.workspace)" })",
            )
            return .send(.processDisplayRestores)
          }
        }
        // No usable display assignment (headless startup or a config whose
        // every normal workspace is temporarily unavailable): preserve the
        // established frontmost-app/first-workspace fallback.
        let target = frontmostCandidate ?? candidates[0]
        debugLog.log(
          "Activate",
          "initial → ws=\(target.name) (frontmost=\(frontBundle ?? "nil"))",
        )
        return .send(.activate(workspaceId: target.id, setFocus: false))

      case .surfaceMissingPermissions:
        // Startup permission gate, kept beside the floating Screen-Recording
        // warning (performActivate) so all permission prompting funnels through
        // one feature. AX is the master gate — tiling does nothing without it —
        // so prompt it first; when Screen Recording is *also* missing, surface
        // both in the same beat (each system prompt + one HUD naming both)
        // instead of meeting the Screen-Recording prompt later, on the first
        // floating window. (When AX is missing the app can't tile, so the lazy
        // floating warning never fires before relaunch — no double prompt.)
        let permsHudMs = max(state.config.settings.hud.durationMs * 2, 4000)
        let hudPosition = state.config.settings.hud.position
        let hudSize = state.config.settings.hud.size
        return .run { [screenRecording, workspaceHUD] _ in
          let axTrusted = await MainActor.run { isAccessibilityTrusted() }
          guard !axTrusted else { return }
          // AX is missing — always surface a HUD (AX is the master gate). Prompt
          // AX, and when Screen Recording is *also* missing prompt it in the same
          // beat and name both; otherwise name AX alone.
          _ = await MainActor.run { ensureAccessibilityTrust() }
          let subtitle: String
          if screenRecording.isGranted() {
            subtitle = String(
              localized:
              "Grant Accessibility in System Settings → Privacy & Security, then relaunch Tatami"
            )
          } else {
            await screenRecording.requestAccess()
            subtitle = String(
              localized:
              "Grant Accessibility and Screen Recording in System Settings → Privacy & Security, then relaunch Tatami"
            )
          }
          await workspaceHUD.showAction(
            ActionHUDRequest(
              name: String(localized: "Permissions Needed"),
              symbolIconName: "exclamationmark.triangle.fill",
              subtitle: subtitle,
              durationMs: permsHudMs,
              position: hudPosition,
              size: hudSize,
              priority: .warning,
            )
          )
        }

      case .activate(let workspaceId, let setFocus, let capturedInteractionDisplay):
        // The cancellation must be ordered before the next deliberate
        // activation is allowed to start. Keeping it only as one branch of
        // `deliberateActivation`'s merge let a physical return on another
        // display race ahead and commit after the user had switched again.
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          deliberateActivation(
            workspaceId: workspaceId,
            setFocus: setFocus,
            interactionDisplayOverride: capturedInteractionDisplay,
            state: &state,
          ),
        )

      case .activateAndGatherManagedDesktop(
        let workspaceId,
        let setFocus,
        let capturedInteractionDisplay,
        let additionalBundleIDs,
      ):
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          deliberateActivation(
            workspaceId: workspaceId,
            setFocus: setFocus,
            interactionDisplayOverride: capturedInteractionDisplay,
            additionalBundleIDs: additionalBundleIDs,
            state: &state,
          ),
        )

      case .activateFromCLI(
        let workspaceId,
        let requestID,
        let capturedInteractionDisplay,
      ):
        guard
          state.pendingCLIActivation?.id == requestID,
          state.pendingCLIActivation?.target == .workspace(workspaceId)
        else { return .none }
        let activation = deliberateActivation(
          workspaceId: workspaceId,
          setFocus: true,
          interactionDisplayOverride: capturedInteractionDisplay,
          continuesCLIActivation: true,
          state: &state,
        )
        // Native preparation resumes through a separate action. Its completion
        // must follow that action's actual focus transfer, not the initial read.
        let completion: Effect<Action> = state.pendingManagedDesktopActivation?.cliRequestID == requestID
          ? .none
          : .send(.cliActivationEffectFinished(workspaceId: workspaceId, requestID: requestID))
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          activation,
          completion,
        )

      case .cliActivationEffectFinished(let workspaceId, let requestID):
        guard
          state.pendingCLIActivation?.id == requestID,
          state.pendingCLIActivation?.target == .workspace(workspaceId)
        else { return .none }
        return completeCLIActivationIfSettled(state: &state)

      case .reinvocationCheckResolved(let id, let isSettled):
        guard let request = state.pendingReinvocationCheck, request.id == id else {
          return .none
        }
        state.pendingReinvocationCheck = nil
        let stillCurrent = state.activationGeneration == request.activationGeneration
          && state.activeActivationGeneration == nil
          && state.config.activeProfile?.id == request.profileID
          && state.desktops.revision == request.desktopRevision
          && !state.isLayoutSuspended
          && state.activeWorkspace(on: request.display) == request.workspaceId
          && state.focusedDisplay?.matches(request.display) == true
          && (!request.continuesCLIActivation || state.pendingCLIActivation?.id == request.cliRequestID)
        guard stillCurrent else {
          if request.continuesCLIActivation, state.pendingCLIActivation?.id == request.cliRequestID {
            return completeCLIActivation(error: "Activation was superseded by a newer user action", state: &state)
          }
          return .none
        }
        if isSettled {
          let name = state.config.activeProfile?.workspaces[id: request.workspaceId]?.name ?? request.workspaceId.uuidString
          debugLog.log("Activate", "skip already-settled workspace=\(name) on \(request.display.name)")
          let completion = request.continuesCLIActivation
            ? completeCLIActivationIfSettled(state: &state)
            : Effect<Action>.none
          return .concatenate(completion, .send(.processDeferredBorrow))
        }
        return performActivate(
          workspaceId: request.workspaceId,
          setFocus: true,
          displayOverride: request.display,
          workspaceChainHUD: request.workspaceChainHUD,
          workspaceChainCleanup: request.workspaceChainCleanup,
          continuesCLIActivation: request.continuesCLIActivation,
          state: &state,
        )

      case .activateFollowingAppFocus(let workspaceId, let interactionDisplay):
        state.appFocusDesktopRequestID &+= 1
        state.pendingAppFocusDesktopRequest = AppFocusDesktopRequest(
          id: state.appFocusDesktopRequestID,
          workspaceID: workspaceId,
          interactionDisplay: interactionDisplay ?? self.interactionDisplay(state: state),
          frontmostApp: windowSnapshot.frontmostApp(),
          activationGeneration: state.activationGeneration,
          profileID: state.config.activeProfile?.id,
          desktopRevision: state.desktops.revision,
          followAppFocus: state.config.settings.switching.followAppFocus,
        )
        return resumeFollowingAppFocus(state: &state)

      case .resumeFollowingAppFocus:
        return resumeFollowingAppFocus(state: &state)

      case .appFocusDesktopResolved(let request, let spaces, let window):
        return completeFollowingAppFocus(request, spaces: spaces, window: window, state: &state)

      case .restoreDisplay(let assignment):
        let workspaceId = assignment.workspace
        let display = assignment.display
        // The user's selected member (forced last in a profile/chain plan)
        // activates with focus after every silent display restore settles.
        let workspaceChainHUD: WorkspaceChainHUDContext? =
          switch assignment.presentation {
          case .workspaceChain(let context)?: context
          case .workspaceCleanup?: nil
          case nil: nil
          }
        let workspaceChainCleanup: WorkspaceChainCleanupTransaction? =
          switch assignment.presentation {
          case .workspaceChain(let context)?: context.cleanupTransaction
          case .workspaceCleanup(let transaction)?: transaction
          case nil: nil
          }
        let isFinalRestore = state.focusWorkspaceOnRestore == workspaceId
        let ownsProfileCleanup =
          if case .workspaceCleanup? = assignment.presentation {
            true
          } else {
            false
          }
        let takesFocus = (isFinalRestore && state.finalRestoreTakesFocus)
          || (ownsProfileCleanup
            && !isFinalRestore
            && workspaceChainCleanup?.requiresFocusSuccessor == true)
        let followsCursor = isFinalRestore && state.finalRestoreFollowsCursor
        let suppressFocusedHUD = takesFocus
          && (state.suppressFocusedRestoreHUD || ownsProfileCleanup)
        if isFinalRestore {
          state.focusWorkspaceOnRestore = nil
          state.finalRestoreTakesFocus = true
          state.finalRestoreFollowsCursor = false
          state.suppressFocusedRestoreHUD = false
        }
        guard state.config.activeProfile?.workspaces[id: workspaceId] != nil else {
          let completion: Effect<Action>
          if let request = state.pendingCLIActivation {
            let error =
              switch request.target {
              case .profile(let id) where !state.config.profiles.contains(where: { $0.id == id }):
                "The requested profile no longer exists"

              case .workspace(let id) where state.config.profileId(owning: id) == nil:
                "The requested workspace no longer exists"

              default:
                "Configuration changed while activation was in progress"
              }
            completion = completeCLIActivation(error: error, state: &state)
          } else {
            completion = .none
          }
          let drain = state.pendingDisplayRestores.isEmpty
            ? Effect<Action>.none
            : .send(.processDisplayRestores)
          return .concatenate(completion, drain)
        }
        if
          !state.desktops.isAvailable(on: display)
          || state.pendingManagedDesktopActivation?.display.matches(display) == true
        {
          state.deferredDesktopRestores[display] = assignment
          return .send(.processDisplayRestores)
        }
        // A chain can leave the selected active host on an *unfocused* display
        // exactly where it already is, or finish a chain transition that
        // promoted/cleaned up a borrowed member on this display. Preserve that
        // host's live Borrow/layout and transfer focus (plus chain cleanup/HUD)
        // instead of reactivating solely to make it the queue's final entry.
        // Re-invoking an already-settled chain member on the currently focused
        // display runs full activation on that display while unchanged
        // companion displays remain untouched. Merely visible borrowed members
        // must not take this path: selecting one promotes it and dismisses the
        // composition through `performActivate`.
        let hasPendingChainAction = workspaceChainCleanup != nil
          || !(workspaceChainHUD?.destinationReturnedBorrowNames.isEmpty ?? true)
        if
          takesFocus,
          !assignment.requiresRediscovery,
          state.activeActivationGeneration == nil,
          !state.pendingAppClaims.contains(workspaceId),
          state.focusedDisplay?.matches(display) != true || hasPendingChainAction,
          state.activeWorkspacesByDisplay.contains(where: {
            $0.value == workspaceId && $0.key.matches(display)
          }),
          visibleFocusTarget(workspaceId, state: state) != nil
        {
          let focus = focusVisibleWorkspace(
            workspaceId: workspaceId,
            display: display,
            workspaceChainHUD: workspaceChainHUD,
            workspaceChainCleanup: workspaceChainCleanup,
            state: &state,
          )
          let completion = completeCLIActivationIfSettled(state: &state)
          return .concatenate(focus, completion)
        }
        if
          takesFocus,
          !assignment.requiresRediscovery,
          state.activeActivationGeneration == nil,
          !state.pendingAppClaims.contains(workspaceId),
          state.focusedDisplay?.matches(display) == true,
          !hasPendingChainAction,
          state.activeWorkspacesByDisplay.contains(where: {
            $0.value == workspaceId && $0.key.matches(display)
          }),
          let checkEffect = beginReinvocationCheckIfCandidate(
            workspaceId: workspaceId,
            display: display,
            workspaceChainHUD: workspaceChainHUD,
            workspaceChainCleanup: workspaceChainCleanup,
            continuesCLIActivation: true,
            state: &state,
          )
        {
          return checkEffect
        }
        return performActivate(
          workspaceId: workspaceId,
          setFocus: takesFocus,
          displayOverride: display,
          // The profile-switch HUD already announces this workspace as its
          // subtitle; don't let the focused restore raise a second HUD over it.
          suppressSwitchHUD: suppressFocusedHUD,
          workspaceChainHUD: workspaceChainHUD,
          workspaceChainCleanup: workspaceChainCleanup,
          continuesCLIActivation: true,
          followsCursor: followsCursor,
          requiresRediscovery: assignment.requiresRediscovery,
          state: &state,
        )

      case .commitWorkspaceChainCleanup(let transaction, let display, let reply):
        guard
          isWorkspaceChainCleanupCurrent(
            transaction,
            displays: [display],
            state: state,
          )
        else {
          debugLog.log("WorkspaceChain", "skip stale priority cleanup commit")
          return .run { _ in reply.complete(false) }
        }
        reply.acceptCommit()
        let commit = commitWorkspaceChainCleanup(
          transaction,
          displays: [display],
          state: &state,
        )
        // Once the physical hide reports success, state + feedback for this
        // display form an uninterruptible reducer commit. Acknowledge only
        // after the inout state mutation above has completed; this lets the
        // serial runner start the next display from the committed snapshot.
        // The returned effects retain layout/HUD delivery on this transaction's
        // cancellation domain without exposing a pre-commit state window.
        reply.complete(true)
        return commit

      case .processWorkspaceChainCleanup(let transaction, let cleanups):
        return workspaceChainCleanupEffect(
          transaction: transaction,
          cleanups: cleanups,
        )

      case .processWorkspaceChainCleanupStep(let transaction, let cleanup, let reply):
        guard
          isWorkspaceChainCleanupCurrent(
            transaction,
            displays: [cleanup.display],
            state: state,
          )
        else {
          debugLog.log("WorkspaceChain", "skip stale priority cleanup before return")
          return .run { _ in reply.complete(false) }
        }
        guard !cleanup.bundleIDs.isEmpty else {
          return .send(.commitWorkspaceChainCleanup(
            transaction,
            display: cleanup.display,
            reply: reply,
          ))
        }
        return .run { [workspaceManager] send in
          guard !Task.isCancelled else {
            reply.complete(false)
            return
          }
          let didHide = await workspaceManager.returnBorrowed(
            cleanup.bundleIDs,
            cleanup.display,
          )
          guard didHide else {
            reply.complete(false)
            return
          }
          // `true` means the manager's synchronous hide phase completed. Do
          // not consult cancellation again: even if a newer action arrived at
          // this boundary, the corresponding reducer state must be committed
          // (or rejected by its second snapshot validation) before returning.
          await send(.commitWorkspaceChainCleanup(
            transaction,
            display: cleanup.display,
            reply: reply,
          ))
          // A canceled TCA effect may drop this final send. Unblock the parent
          // runner in that case; the reply is one-shot, so a delivered commit
          // and its later `true` acknowledgement still win exactly once.
          if Task.isCancelled, !reply.wasCommitAccepted {
            reply.complete(false)
          }
        }
        // Join the transaction cancellation domain without replacing the
        // runner or an earlier display step. A later cleanup display must not
        // cancel an already-committed sibling, while a new user action must
        // still interrupt the physical return currently in flight.
        .cancellable(id: CancelID.workspaceChainCleanup, cancelInFlight: false)

      case .processDisplayRestores:
        guard !state.pendingDisplayRestores.isEmpty else { return .none }
        let next = state.pendingDisplayRestores.removeFirst()
        return .send(.restoreDisplay(next))

      case .borrow(let workspaceId, let edge, let capturedDisplay):
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          performBorrow(
            targetId: workspaceId,
            edge: edge,
            displayOverride: capturedDisplay ?? interactionDisplay(state: state),
            state: &state,
          ),
        )

      case .dismissBorrow(let display, let claimsApps):
        if claimsApps {
          state.deferredBorrow = nil
        }
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          dismissBorrow(display: display, claimsApps: claimsApps, state: &state),
        )

      case .processDeferredBorrow:
        guard
          !state.isActivating,
          state.activeActivationGeneration == nil,
          state.pendingDisplayRestores.isEmpty,
          !state.isLayoutSuspended,
          let request = state.deferredBorrow,
          state.desktops.isAvailable(on: request.display)
        else { return .none }
        state.deferredBorrow = nil
        guard state.config.activeProfile?.id == request.profileId else { return .none }
        return performBorrow(targetId: request.workspaceId, edge: request.edge, displayOverride: request.display, state: &state)

      case .resumeBorrowPresentations:
        return .merge(state.compositionsByDisplay.flatMap { display, composition in
          composition.borrowed.compactMap { slot -> Effect<Action>? in
            guard state.pendingAppClaims.contains(slot.workspace) else { return nil }
            return .send(.flushCompositionAndFocus(
              display: display,
              workspaceId: slot.workspace,
              generation: state.borrowGenerationByDisplay[display, default: 0],
            ))
          }
        })

      case .borrowLayoutSettled(let display, let workspaceId, let generation):
        guard
          !state.isLayoutSuspended,
          state.desktops.isAvailable(on: display),
          state.borrowGenerationByDisplay[display] == generation,
          state.compositionsByDisplay[display]?.borrowed.contains(where: { $0.workspace == workspaceId }) == true
        else { return .none }
        if
          state.pendingBorrowCompletionByDisplay[display] == .init(workspaceId: workspaceId, generation: generation),
          state.tilingTrees[workspaceId]?.windows.isEmpty == false
        {
          return .none
        }
        state.pendingAppClaims.remove(workspaceId)
        return .send(.reconcileDisplacedAppWorkspaces)

      case .beginBorrowDirection(let workspaceId, let capturedInteractionDisplay):
        let cancelCleanup = Effect<Action>.cancel(id: CancelID.workspaceChainCleanup)
        // Re-firing for the same pending target cancels.
        if state.borrowCapture?.workspaceId == workspaceId {
          return .concatenate(cancelCleanup, endBorrowCapture(state: &state))
        }
        guard let ws = state.config.activeProfile?.workspaces[id: workspaceId]
        else { return cancelCleanup }
        guard
          let display = capturedInteractionDisplay
          ?? interactionDisplay(state: state)
          ?? state.activeWorkspacesByDisplay.keys.first
        else { return cancelCleanup }
        // A repeated summon is a toggle by default. Resolve it before the
        // direction picker so an "Ask" configuration can dismiss immediately
        // instead of requiring a meaningless re-dock direction first.
        if
          state.config.settings.switching.toggleBorrowOnRepeat,
          let compositionDisplay = state.compositionsByDisplay.keys.first(where: {
            $0.matches(display)
          }),
          state.compositionsByDisplay[compositionDisplay]?.borrowed.contains(where: {
            $0.workspace == workspaceId
          }) == true
        {
          return .concatenate(
            cancelCleanup,
            dismissBorrow(display: compositionDisplay, state: &state),
          )
        }
        // Can't borrow the workspace that's already active on this display.
        if state.activeWorkspace(on: display) == workspaceId {
          debugLog.log("Borrow", "skip borrow of current workspace \(ws.name)")
          return .concatenate(
            cancelCleanup,
            hudEffect(
              state,
              \.borrow,
              "Already here",
              "rectangle",
              subtitle: "Can't borrow the current workspace",
            ),
          )
        }
        // A configured default edge (per-workspace override, else global)
        // borrows immediately; otherwise arm the direction pick.
        if let edge = ws.borrowEdge ?? state.config.settings.switching.borrowDefaultEdge {
          return .concatenate(
            cancelCleanup,
            performBorrow(
              targetId: workspaceId,
              edge: edge,
              displayOverride: display,
              state: &state,
            ),
          )
        }
        state.borrowCapture = State.BorrowCapture(display: display, workspaceId: workspaceId)
        debugLog.log("BorrowChord", "begin borrow direction for \(ws.name) on \(display.name)")
        return .concatenate(
          cancelCleanup,
          .merge(
            .run { [borrowChord] _ in await borrowChord.setArmed(true) },
            borrowChordTimeout(),
            borrowChordHint(state: state),
          ),
        )

      case .borrowChordKey(let key):
        guard let capture = state.borrowCapture else { return .none }
        switch key {
        case .edge(let edge):
          let end = endBorrowCapture(state: &state)
          return .concatenate(
            .cancel(id: CancelID.workspaceChainCleanup),
            .merge(
              end,
              performBorrow(
                targetId: capture.workspaceId,
                edge: edge,
                displayOverride: capture.display,
                state: &state,
              ),
            ),
          )

        case .cancel:
          // Esc / timeout: end capture and clear the borrow-mode hint HUD.
          return .merge(
            endBorrowCapture(state: &state),
            .run { [workspaceHUD] _ in await workspaceHUD.dismiss() },
          )
        }

      case .assignFocusedAppToRecentWorkspace(let capturedInteractionDisplay):
        let display = capturedInteractionDisplay ?? interactionDisplay(state: state)
        guard let id = recentWorkspaceId(state: state, display: display) else { return .none }
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          .send(.membershipEdit(.assign(to: id), interactionDisplay: display)),
        )

      case .assignFocusedAppToAdjacentWorkspace(
        let direction,
        let capturedInteractionDisplay,
      ):
        let display = capturedInteractionDisplay ?? interactionDisplay(state: state)
        guard
          let id = adjacentWorkspaceId(by: direction, state: state, display: display)
        else { return .none }
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          .send(.membershipEdit(.assign(to: id), interactionDisplay: display)),
        )

      case .borrowRecentWorkspace(let capturedInteractionDisplay):
        let display = capturedInteractionDisplay ?? interactionDisplay(state: state)
        guard let id = recentWorkspaceId(state: state, display: display) else { return .none }
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          .send(.beginBorrowDirection(
            workspaceId: id,
            interactionDisplay: display,
          )),
        )

      case .borrowAdjacentWorkspace(let direction, let capturedInteractionDisplay):
        let display = capturedInteractionDisplay ?? interactionDisplay(state: state)
        guard
          let id = adjacentWorkspaceId(by: direction, state: state, display: display)
        else { return .none }
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          .send(.beginBorrowDirection(
            workspaceId: id,
            interactionDisplay: display,
          )),
        )

      case .flushComposition(let display):
        // Re-tile the composition and (re)push markers — the borrowed block's
        // windows now exist, so they can be badged with the source's icon.
        return .merge(
          applyComposition(
            display: display,
            monitorsPresentationChanges: true,
            state: &state,
          ),
          refreshMarkers(state: state),
        )

      case .flushCompositionAndFocus(let display, let workspaceId, let generation):
        guard
          !state.isLayoutSuspended,
          state.desktops.isAvailable(on: display),
          !state.isActivating,
          state.activeActivationGeneration == nil,
          state.borrowHydrationsByDisplay[display] == nil,
          state.borrowGenerationByDisplay[display] == generation,
          let composition = state.compositionsByDisplay[display],
          composition.borrowed.contains(where: {
            $0.workspace == workspaceId
          })
        else {
          debugLog.log("Borrow", "skip stale layout/focus \(workspaceId) on \(display.name)")
          return .none
        }
        let shouldFocus = state.pendingBorrowCompletionByDisplay[display]
          == State.PendingBorrowCompletion(workspaceId: workspaceId, generation: generation)
          && state.tilingTrees[workspaceId]?.windows.isEmpty == false
        guard shouldFocus else {
          return .concatenate(
            applyComposition(display: display, monitorsPresentationChanges: true, state: &state),
            .send(.borrowLayoutSettled(display: display, workspaceId: workspaceId, generation: generation)),
          )
        }
        let layout = applyComposition(
          display: display,
          monitorsPresentationChanges: true,
          borrowPhaseCompletion: BorrowPhase(
            display: display,
            workspaceId: workspaceId,
            generation: generation,
            composition: composition,
          ),
          state: &state,
        )
        return .merge(
          .concatenate(
            .cancel(id: CancelID.borrowFocus(display)),
            layout,
          ),
          refreshMarkers(state: state),
        )

      case .borrowCompositionLayoutCompleted(
        let display,
        let workspaceId,
        let generation,
        let expectedComposition,
      ):
        guard
          !state.isLayoutSuspended,
          state.desktops.isAvailable(on: display),
          state.borrowGenerationByDisplay[display] == generation,
          state.pendingBorrowCompletionByDisplay[display]
          == State.PendingBorrowCompletion(
            workspaceId: workspaceId,
            generation: generation,
          ),
          state.compositionsByDisplay[display] == expectedComposition,
          expectedComposition.borrowed.contains(where: {
            $0.workspace == workspaceId
          })
        else {
          debugLog.log(
            "Borrow",
            "skip stale post-layout focus \(workspaceId) on \(display.name)",
          )
          return .none
        }
        return focusBorrowedBlock(
          workspaceId: workspaceId,
          completion: BorrowPhase(
            display: display,
            workspaceId: workspaceId,
            generation: generation,
            composition: expectedComposition,
          ),
          state: &state,
        )
        .cancellable(
          id: CancelID.borrowFocus(display),
          cancelInFlight: true,
        )

      case .borrowFocusCompleted(
        let display,
        let workspaceId,
        let generation,
        let expectedComposition,
      ):
        guard
          state.borrowGenerationByDisplay[display] == generation,
          state.pendingBorrowCompletionByDisplay[display]
          == State.PendingBorrowCompletion(
            workspaceId: workspaceId,
            generation: generation,
          ),
          state.compositionsByDisplay[display] == expectedComposition,
          expectedComposition.borrowed.contains(where: {
            $0.workspace == workspaceId
          })
        else {
          debugLog.log(
            "Borrow",
            "skip stale post-focus arm \(workspaceId) on \(display.name)",
          )
          return .none
        }
        state.pendingBorrowCompletionByDisplay[display] = nil
        state.pendingAppClaims.remove(workspaceId)
        let presentationKeys = Set(
          (state.tilingTrees[expectedComposition.host]?.windows ?? [])
            + expectedComposition.borrowed.flatMap {
              state.tilingTrees[$0.workspace]?.windows ?? []
            }
        )
        return .merge(
          .send(.reconcileDisplacedAppWorkspaces),
          .send(.presentationLayoutApplied(
            keys: presentationKeys,
            preservesPointer: false,
          )),
        )

      case .focusBorrowedBlock(let workspaceId):
        return focusBorrowedBlock(workspaceId: workspaceId, state: &state)

      case .settleFocusAfterLayout(let key, let workspaceId, let shouldFocus, let expectedFrame):
        return settleFocusAfterLayout(
          key,
          workspaceId: workspaceId,
          shouldFocus: shouldFocus,
          expectedFrame: expectedFrame,
          state: &state,
        )

      case .activateNext(let capturedInteractionDisplay):
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          cycle(
            by: 1,
            display: capturedInteractionDisplay ?? interactionDisplay(state: state),
            state: &state,
          ),
        )

      case .activatePrevious(let capturedInteractionDisplay):
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          cycle(
            by: -1,
            display: capturedInteractionDisplay ?? interactionDisplay(state: state),
            state: &state,
          ),
        )

      case .activateRecent(let capturedInteractionDisplay):
        let switching = state.config.settings.switching
        let interactionDisplay = capturedInteractionDisplay ?? interactionDisplay(state: state)
        let recent = recentWorkspaceId(
          state: state,
          display: interactionDisplay,
        )
        guard let recent else {
          debugLog.log("Activate", "recent: no previous workspace recorded")
          return .none
        }
        let cancelCleanup = Effect<Action>.cancel(id: CancelID.workspaceChainCleanup)
        guard switching.recentAcrossDisplays else {
          return .concatenate(
            cancelCleanup,
            .send(.activate(
              workspaceId: recent,
              setFocus: true,
              interactionDisplay: interactionDisplay,
            )),
          )
        }
        // A chain switch is authoritative over the global-recent visible
        // shortcut: even when this member is already on another display, its
        // peers may be stale and must be restored through deliberateActivation.
        if
          let profile = state.config.activeProfile,
          let recentWorkspace = profile.workspaces[id: recent],
          profile.validWorkspaceChain(containing: recent) != nil
        {
          return .concatenate(
            cancelCleanup,
            deliberateActivation(
              workspaceId: recent,
              setFocus: true,
              // Global recent promises that a visible dynamic workspace stays on
              // its current display. Fix both the trigger and the chain's dynamic
              // preference to that live owner; an invisible dynamic target and
              // every pinned target keep ordinary pointer/pin resolution.
              targetDisplayOverride: recentWorkspace.isDynamic
                ? state.displayShowing(recent)
                : nil,
              interactionDisplayOverride: interactionDisplay,
              state: &state,
            ),
          )
        }
        // If the global recent workspace is already on another display, this
        // is a focus transfer — keep it there and preserve any Borrow
        // composition on that display. A plain activation would both pull a
        // dynamic workspace through the cursor and return its borrowed block.
        state.pendingDisplayRestores = []
        state.focusWorkspaceOnRestore = nil
        state.finalRestoreTakesFocus = true
        state.finalRestoreFollowsCursor = false
        state.suppressFocusedRestoreHUD = false
        if let display = state.displayShowing(recent) {
          return .concatenate(
            cancelCleanup,
            .merge(
              supersedePendingCLIActivation(state: &state),
              focusVisibleWorkspace(
                workspaceId: recent,
                display: display,
                state: &state,
              ),
            ),
          )
        }
        return .concatenate(
          cancelCleanup,
          performActivate(
            workspaceId: recent,
            setFocus: true,
            displayOverride: state.config.activeProfile?.workspaces[id: recent]?.isDynamic == true
              ? interactionDisplay
              : nil,
            state: &state,
          ),
        )

      case .focusAdjacentDisplay(let direction, let capturedInteractionDisplay):
        state.deferredBorrow = nil
        let ordered = displays.all()
        guard ordered.count > 1 else { return .none }
        let originDisplay = capturedInteractionDisplay ?? interactionDisplay(state: state)
        let startIndex = originDisplay
          .flatMap { f in ordered.firstIndex { $0.matches(f) } } ?? 0
        let nextDisplay = ordered[(startIndex + direction + ordered.count) % ordered.count]
        // The workspace currently active on that display, if any.
        guard
          let wsId = state.activeWorkspacesByDisplay
            .first(where: { $0.key.matches(nextDisplay) })?.value
        else {
          debugLog.log(
            "Display",
            "focusAdjacent → \(nextDisplay.name): no active workspace recorded",
          )
          return .none
        }
        debugLog.log("Display", "focusAdjacent → \(nextDisplay.name)")
        // This is a focus transfer, not a workspace activation. Re-running
        // activation here returned any workspace borrowed into the target
        // monitor because host activation deliberately clears its composition.
        state.pendingDisplayRestores = []
        state.focusWorkspaceOnRestore = nil
        state.finalRestoreTakesFocus = true
        state.finalRestoreFollowsCursor = false
        state.suppressFocusedRestoreHUD = false
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          focusVisibleWorkspace(
            workspaceId: wsId,
            display: nextDisplay,
            state: &state,
          ),
        )

      case .moveFocusedAppToAdjacent(let direction, let capturedInteractionDisplay):
        let display = capturedInteractionDisplay ?? interactionDisplay(state: state)
        guard
          let id = adjacentWorkspaceId(by: direction, state: state, display: display)
        else { return .none }
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          .send(.membershipEdit(.move(to: id, direction: direction), interactionDisplay: display)),
        )

      case .membershipEdit(let edit, let capturedInteractionDisplay):
        if case .toggleInActiveWorkspace = edit, state.primaryActiveWorkspaceID == nil {
          return .none
        }
        let commandDisplay = capturedInteractionDisplay ?? interactionDisplay(state: state)
        let requestID = uuid()
        let profileID = state.config.activeProfile?.id
        let generation = state.activationGeneration
        state.membershipRequestID = requestID
        return .concatenate(
          .cancel(id: CancelID.workspaceChainCleanup),
          resolveFrontmostApp(onFailure: { .membershipResolutionFailed(requestID) }) { bundleId, name, pid in
            .membershipEditResolved(
              bundleId: bundleId,
              name: name,
              edit: edit,
              pid: pid,
              interactionDisplay: commandDisplay,
              requestID: requestID,
              profileID: profileID,
              activationGeneration: generation,
            )
          }
          .cancellable(id: CancelID.membershipResolution, cancelInFlight: true),
        )

      case .membershipEditResolved(
        let bundleId,
        let name,
        let edit,
        let pid,
        let capturedInteractionDisplay,
        let requestID,
        let profileID,
        let generation,
      ):
        guard requestID == nil || requestID == state.membershipRequestID else { return .none }
        guard profileID == nil || profileID == state.config.activeProfile?.id else { return rejectMembershipRequest(
          requestID,
          state: &state,
        ) }
        guard generation == nil || generation == state.activationGeneration else { return rejectMembershipRequest(
          requestID,
          state: &state,
        ) }
        // Tatami must never enter its own membership sets.
        if MacApp.isTatami(bundleId) {
          return rejectMembershipRequest(requestID, state: &state)
        }
        if pid != 0, overlayAwareness.isBackgroundedProcess(pid) {
          return rejectMembershipRequest(requestID, state: &state)
        }
        debugLog.log("App", "membership \(String(describing: edit)) bundle=\(bundleId)")
        let targetID: Workspace.ID?
        let operation: AssignmentOperation
        let moveDirection: Int
        switch edit {
        case .assign(let id): targetID = id
          operation = .assign
          moveDirection = 1

        case .move(let id, let direction): targetID = id
          operation = .move
          moveDirection = direction

        case .toggleInActiveWorkspace:
          guard let id = state.primaryActiveWorkspaceID else { return rejectMembershipRequest(requestID, state: &state) }
          targetID = id
          moveDirection = 1
          operation = state.config.workspace(id: id)?.apps.contains { $0.bundleIdentifier == bundleId } == true
            ? .removeWorkspace
            : .addWorkspace

        case .toggleFloating:
          guard let id = state.primaryActiveWorkspaceID else { return rejectMembershipRequest(requestID, state: &state) }
          targetID = id
          moveDirection = 1
          let existing = state.config.workspace(id: id)?.apps.first { $0.bundleIdentifier == bundleId }
          operation = existing == nil ? .addFloating : existing?.layout == .floating ? .tiled : .floating

        case .toggleShared:
          targetID = nil
          moveDirection = 1
          operation = state.config.sharedApps.contains { $0.bundleIdentifier == bundleId } ? .removeShared : .addShared

        case .toggleSharedFloating:
          targetID = nil
          moveDirection = 1
          let existing = state.config.sharedApps.first { $0.bundleIdentifier == bundleId }
          operation = existing == nil ? .addSharedFloating : existing?.layout == .floating ? .tiled : .floating
        }
        let owner = targetID.flatMap { state.config.profileId(owning: $0) }
        let profile = state.config.profiles.first { $0.id == owner }
        let workspace = targetID.flatMap { state.config.workspace(id: $0) }
        guard targetID == nil || workspace != nil else { return rejectMembershipRequest(requestID, state: &state) }
        guard operation != .move || owner == state.config.activeProfile?.id else { return rejectMembershipRequest(
          requestID,
          state: &state,
        ) }
        guard state.config.settings.confirmations[operation.confirmationKind(shared: targetID == nil)] else {
          state.pendingAssignment = nil
          return .concatenate(
            .cancel(id: CancelID.assignmentConfirmation),
            commitMembershipEdit(
              bundleId: bundleId,
              name: name,
              edit: edit,
              display: capturedInteractionDisplay,
              state: &state,
            ),
          )
        }
        guard pid > 0 else { return rejectMembershipRequest(requestID, state: &state) }
        let request = AssignmentConfirmationRequest(
          id: requestID ?? uuid(),
          appName: name.isEmpty ? bundleId : name,
          workspaceName: workspace?.name ?? String(localized: "Shared Apps"),
          profileName: profile?.name,
          sourcePID: pid,
          operation: operation,
          moveDirection: moveDirection,
          position: state.config.settings.hud.position,
          display: capturedInteractionDisplay,
          size: state.config.settings.hud.size,
        )
        state.pendingAssignment = State.PendingAssignment(
          request: request,
          bundleID: bundleId,
          appName: name,
          edit: edit,
          baseline: state.config,
          primaryWorkspaceID: state.primaryActiveWorkspaceID,
          originProfileID: state.config.activeProfile?.id,
          activationGeneration: state.activationGeneration,
        )
        var cleanup = [Effect<Action>]()
        if state.borrowCapture != nil {
          cleanup.append(endBorrowCapture(state: &state))
        }
        if let cycle = state.windowCycleSession {
          cleanup.append(finishWindowCycle(cycle, commit: false, state: &state))
        }
        return .concatenate(.merge(cleanup), .run { [workspaceHUD] send in
          let result = await workspaceHUD.confirmAssignment(request)
          guard !Task.isCancelled else {
            await workspaceHUD.dismissConfirmation(request.id)
            return
          }
          await send(.assignmentConfirmationResponse(
            id: request.id,
            confirmed: result.confirmed,
            suppressFuture: result.suppressFuture,
          ))
          if Task.isCancelled {
            await workspaceHUD.dismissConfirmation(request.id)
          }
        }.cancellable(id: CancelID.assignmentConfirmation))

      case .membershipResolutionFailed(let id):
        return rejectMembershipRequest(id, state: &state)

      case .assignmentConfirmationResponse(let id, let confirmed, let suppressFuture):
        guard let pending = state.pendingAssignment, pending.request.id == id else { return dismissAssignmentResult(id) }
        state.pendingAssignment = nil
        guard confirmed else {
          // Escape can arrive while a replacement command is still resolving
          // its source. That lookup must not reopen a card after cancellation.
          state.membershipRequestID = nil
          return .merge(
            .cancel(id: CancelID.membershipResolution),
            .cancel(id: CancelID.assignmentConfirmation),
          )
        }
        guard state.membershipRequestID == nil || state.membershipRequestID == id else { return dismissAssignmentResult(id) }
        state.membershipRequestID = nil
        guard
          pending.originProfileID == state.config.activeProfile?.id,
          pending.activationGeneration == state.activationGeneration,
          pending.primaryWorkspaceID == state.primaryActiveWorkspaceID,
          pending.baseline.hasSamePersistedContent(as: state.config),
          let frontmost = windowSnapshot.frontmostApp(),
          frontmost.pid == pending.request.sourcePID,
          frontmost.bundleId == pending.bundleID,
          !overlayAwareness.isBackgroundedProcess(frontmost.pid)
        else { return dismissAssignmentResult(id) }
        if suppressFuture {
          state.$config.withLock { $0.settings.confirmations[pending.request.confirmationKind] = false }
        }
        return commitMembershipEdit(
          bundleId: pending.bundleID,
          name: pending.appName,
          edit: pending.edit,
          display: pending.request.display,
          confirmationID: id,
          state: &state,
        )

      case .togglePaused:
        let wasPaused = state.isTilingPaused
        state.isTilingPaused.toggle()
        let hud = hudEffect(
          state,
          \.tilingPaused,
          state.isTilingPaused ? "Tiling Paused" : "Tiling Resumed",
          state.isTilingPaused ? "pause.circle.fill" : "play.circle.fill",
        )
        if wasPaused {
          return .merge(
            .send(.displayGeometryChanged),
            .send(.reconcileAllTrackedApps),
            hud,
          )
        }
        return hud

      case .cycleWindow(let direction, let interactionDisplay):
        let generation = state.activationGeneration
        return resolveWindowCycleAnchor { key, frames in
          .cycleWindowResolved(
            windowKey: key,
            direction: direction,
            interactionDisplay: interactionDisplay,
            onScreenFrames: frames,
            activationGeneration: generation,
          )
        }

      case .cycleWindowResolved(let key, let direction, let interactionDisplay, let frames, let generation):
        guard generation == nil || generation == state.activationGeneration else { return .none }
        guard
          let cycle = windowCycle(
            from: key,
            direction: direction,
            holdModifiers: [],
            interactionDisplay: interactionDisplay,
            onScreenFrames: frames,
            state: state,
          )
        else { return .none }
        return .merge(
          commitWindowCycle(cycle, state: state),
          state.config.settings.hud.shows(\.windowCycle)
            ? showWindowCycleHUD(
              cycle,
              autoDismissAfterMs: state.config.settings.hud.durationMs,
              state: state,
            )
            : .none,
        )

      case .cycleWindowShortcut(
        let direction,
        let holdModifiers,
        let interactionDisplay,
      ):
        guard !holdModifiers.isEmpty else {
          return .send(.cycleWindow(
            direction,
            interactionDisplay: interactionDisplay,
          ))
        }
        if let current = state.windowCycleSession {
          guard
            var next = windowCycle(
              from: current.selected,
              direction: direction,
              holdModifiers: current.holdModifiers,
              focusedWindow: current.focusedWindow,
              sessionOrder: current.windows,
              interactionDisplay: current.display,
              onScreenFrames: current.onScreenFrames,
              state: state,
            )
          else { return .none }
          next.isHUDVisible = current.isHUDVisible
          state.windowCycleSession = next
          return next.isHUDVisible
            ? showWindowCycleHUD(next, autoDismissAfterMs: nil, state: state)
            : .none
        }
        let capturedDisplay = state.pendingWindowCycleDisplay ?? interactionDisplay
        state.pendingWindowCycleDisplay = capturedDisplay
        let generation = state.activationGeneration
        return resolveWindowCycleAnchor { key, frames in
          .cycleWindowShortcutResolved(
            windowKey: key,
            direction: direction,
            holdModifiers: holdModifiers,
            interactionDisplay: capturedDisplay,
            onScreenFrames: frames,
            activationGeneration: generation,
          )
        }

      case .cycleWindowShortcutResolved(
        let key,
        let direction,
        let holdModifiers,
        let interactionDisplay,
        let frames,
        let generation,
      ):
        guard generation == nil || generation == state.activationGeneration else { return .none }
        // Two key presses can resolve their focused window concurrently. Once
        // the first created the session, replay the later press against its
        // logical selection instead of the still-physically-focused window.
        if let current = state.windowCycleSession {
          return .send(.cycleWindowShortcut(
            direction,
            holdModifiers: holdModifiers,
            interactionDisplay: current.display,
          ))
        }
        let capturedDisplay = state.pendingWindowCycleDisplay ?? interactionDisplay
        state.pendingWindowCycleDisplay = nil
        guard
          let cycle = windowCycle(
            from: key,
            direction: direction,
            holdModifiers: holdModifiers,
            interactionDisplay: capturedDisplay,
            onScreenFrames: frames,
            state: state,
          )
        else { return .none }
        state.windowCycleSession = cycle
        // The resolved anchor is actual focus, even if its AX notification is
        // still queued. Remember it before committing a quick tap so the next
        // invocation can return to it without waiting for observer delivery.
        if let key, cycle.windows.contains(where: { cycle.byWindow ? $0 == key : $0.bundleId == key.bundleId }) {
          state.recordWindowSwitcherFocus(
            key,
            workspaceId: state.workspaceOwning(key) ?? cycle.workspaceId,
          )
        }

        var effects: [Effect<Action>] = [
          .run { [clock, modifierKeys, holdModifiers] send in
            while modifierKeys.current().intersection(holdModifiers) == holdModifiers {
              try await clock.sleep(for: .milliseconds(10))
            }
            await send(.windowCycleModifierReleased)
          }
          .cancellable(id: CancelID.windowCycleModifier, cancelInFlight: true)
        ]
        if state.config.settings.hud.shows(\.windowCycle) {
          effects.append(
            .run { [clock] send in
              try await clock.sleep(for: .milliseconds(150))
              await send(.windowCycleHUDDelayElapsed)
            }
            .cancellable(id: CancelID.windowCycleHUDDelay, cancelInFlight: true)
          )
        }
        return .merge(effects)

      case .windowCycleHUDDelayElapsed:
        guard
          var cycle = state.windowCycleSession,
          state.config.settings.hud.shows(\.windowCycle)
        else { return .none }
        cycle.isHUDVisible = true
        state.windowCycleSession = cycle
        return showWindowCycleHUD(cycle, autoDismissAfterMs: nil, state: state)

      case .windowCycleModifierReleased:
        guard let cycle = state.windowCycleSession else { return .none }
        debugLog.log(
          "BSP",
          "cycle commit source=modifier selected="
            + "\(cycle.selected.bundleId)#\(cycle.selected.windowID)",
        )
        return finishWindowCycle(cycle, commit: true, state: &state)

      case .windowCycleHUDInteraction(.move(let direction)):
        guard
          let current = state.windowCycleSession,
          var next = windowCycle(
            from: current.selected,
            direction: direction,
            holdModifiers: current.holdModifiers,
            focusedWindow: current.focusedWindow,
            sessionOrder: current.windows,
            interactionDisplay: current.display,
            onScreenFrames: current.onScreenFrames,
            state: state,
          )
        else { return .none }
        next.isHUDVisible = true
        state.windowCycleSession = next
        return showWindowCycleHUD(next, autoDismissAfterMs: nil, state: state)

      case .windowCycleHUDInteraction(.select(let selected)):
        guard
          var cycle = state.windowCycleSession,
          cycle.windows.contains(selected),
          cycle.selected != selected
        else { return .none }
        cycle.selected = selected
        cycle.workspaceId = state.workspaceOwning(selected) ?? cycle.workspaceId
        cycle.isHUDVisible = true
        state.windowCycleSession = cycle
        debugLog.log(
          "BSP",
          "cycle select source=pointer selected=\(selected.bundleId)#\(selected.windowID)",
        )
        return showWindowCycleHUD(cycle, autoDismissAfterMs: nil, state: state)

      case .windowCycleHUDInteraction(.commitSelected):
        guard let cycle = state.windowCycleSession else { return .none }
        debugLog.log(
          "BSP",
          "cycle commit source=keyboard selected="
            + "\(cycle.selected.bundleId)#\(cycle.selected.windowID)",
        )
        return finishWindowCycle(cycle, commit: true, state: &state)

      case .windowCycleHUDInteraction(.commit(let selected)):
        guard
          var cycle = state.windowCycleSession,
          cycle.windows.contains(selected)
        else { return .none }
        cycle.selected = selected
        // A pointer click can jump directly across a host/Borrow boundary.
        // Commit/warp must then use the clicked window's tree, not whichever
        // block owned the keyboard selection before the click.
        cycle.workspaceId = state.workspaceOwning(selected) ?? cycle.workspaceId
        debugLog.log(
          "BSP",
          "cycle commit source=pointer selected=\(selected.bundleId)#\(selected.windowID)",
        )
        return finishWindowCycle(cycle, commit: true, state: &state)

      case .windowCycleHUDInteraction(.cancel):
        guard let cycle = state.windowCycleSession else { return .none }
        return finishWindowCycle(cycle, commit: false, state: &state)

      case .bspFocus(let direction):
        return resolveFocusedWindowKey { key in
          .bspFocusResolved(windowKey: key, direction: direction)
        }

      case .reconcileDisplacedAppWorkspaces:
        return reconcileDisplacedAppWorkspaces(state: &state)

      case .displacedAppWorkspaceResolved(
        let id,
        let display,
        let hasWindows,
        let generation,
        let profileID,
        let desktopRevision,
      ):
        if let desktopRevision, desktopRevision != state.desktops.revision {
          return .none
        }
        guard
          !state.isLayoutSuspended,
          !state.isRecoveringSystemLayout,
          state.desktops.isAvailable(on: display),
          generation == state.appOwnershipGeneration,
          profileID == state.config.activeProfile?.id,
          state.displayShowing(id)?.matches(display) == true
        else { return .none }
        state.displacedAppWorkspaces.remove(id)
        let refill = !hasWindows && (state.tilingTrees[id]?.windows.isEmpty ?? true)
          ? refillDisplacedAppWorkspace(id, display: display, state: &state)
          : Effect<Action>.none
        return .merge(refill, completeCLIActivationIfSettled(state: &state))

      case .bspFocusResolved(let key, let direction):
        guard state.canManageWindow(key) else { return .none }
        guard !overlayAwareness.isBackgroundedProcess(key.pid) else { return .none }
        guard
          let workspaceId = state.workspaceOwning(key) ?? state.primaryActiveWorkspaceID,
          let tree = state.tilingTrees[workspaceId]
        else {
          debugLog.log("BSP", "focus \(direction): no active workspace/tree")
          return .none
        }
        let settings = state.config.settings
        let observedMinimums = state.observedMinimumSizes
        let minimumSize = state.minimumSizeLookup()
        let windowActionOrder = state.windowActionOrder
        let overflowPriority = state.overflowPriorityLookup()
        let (_, workArea) = tilingContext(for: workspaceId, state: state)
        let gap = CGFloat(settings.layout.gapInner)
        // Directional focus moves within the block; at the block edge it can
        // cross into the sibling composition block (host ↔ borrowed).
        guard
          let target = tree.directionalNeighbor(
            of: key,
            direction: direction,
            in: workArea,
            gap: gap,
            focusOrder: tree.windows,
            minimumSize: minimumSize,
            overflowPriority: overflowPriority,
          )
        else {
          if
            let cross = crossBlockFocus(
              from: key,
              currentId: workspaceId,
              currentTree: tree,
              currentRect: workArea,
              direction: direction,
              state: state,
            )
          {
            debugLog.log("BSP", "focus \(direction) → cross into \(cross.target.bundleId)")
            let warp = settings.focus.mouseFollowsFocus
            return .run {
              [mouse = mouse, focus = focusManager, overlayAwareness, debugLog = debugLog] _ in
              guard !overlayAwareness.isBackgroundedProcess(cross.target.pid) else { return }
              await focus.focusWindow(cross.target)
              if warp, !Task.isCancelled {
                let frames = Self.computeFrames(
                  tree: cross.tree,
                  settings: settings,
                  targetRect: cross.rect,
                  fullscreenZoomed: cross.zoomed,
                  observedMinimumSizes: observedMinimums,
                  windowActionOrder: windowActionOrder,
                )
                debugLog.log(
                  "Warp",
                  "bspFocus \(direction) cross target="
                    + "\(cross.target.bundleId)#\(cross.target.windowID) "
                    + "rect=\(frames[cross.target].map { "\(Int($0.midX)),\(Int($0.midY))" } ?? "nil")",
                )
                if let rect = frames[cross.target], !Task.isCancelled {
                  mouse.warp(CGPoint(x: rect.midX, y: rect.midY))
                }
              }
            }
          }
          debugLog.log(
            "BSP",
            "focus \(direction) from \(key.bundleId)#\(key.windowID): no neighbor",
          )
          return .none
        }
        debugLog.log(
          "BSP",
          "focus \(direction) \(key.bundleId)#\(key.windowID) "
            + "→ \(target.bundleId)#\(target.windowID)",
        )
        let warpMouse = settings.focus.mouseFollowsFocus
        let zoomed = state.fullscreenZoomed[workspaceId] ?? []
        return .run {
          [mouse = mouse, focus = focusManager, overlayAwareness, debugLog = debugLog] _ in
          guard !overlayAwareness.isBackgroundedProcess(target.pid) else { return }
          await focus.focusWindow(target)
          if warpMouse, !Task.isCancelled {
            let frames = Self.computeFrames(
              tree: tree,
              settings: settings,
              targetRect: workArea,
              fullscreenZoomed: zoomed,
              observedMinimumSizes: observedMinimums,
              windowActionOrder: windowActionOrder,
            )
            // The only warp site with no trace of its own, which left "MFF
            // doesn't follow directional focus" undiagnosable: a missing frame
            // and a warp that lands but gets overridden look identical.
            debugLog.log(
              "Warp",
              "bspFocus \(direction) target=\(target.bundleId)#\(target.windowID) "
                + "rect=\(frames[target].map { "\(Int($0.midX)),\(Int($0.midY))" } ?? "nil")",
            )
            if let rect = frames[target], !Task.isCancelled {
              mouse.warp(CGPoint(x: rect.midX, y: rect.midY))
            }
          }
        }

      case .bspSwap(let direction):
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .swap(direction))
        }

      case .bspResize(let direction, let delta):
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .resize(direction, delta: delta))
        }

      case .bspResizeFocused(let delta):
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .resizeFocused(delta: delta))
        }

      case .bspToggleOrientation:
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .toggleOrientation)
        }

      case .bspToggleZoomFullscreen:
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .toggleZoomFullscreen)
        }

      case .bspBalance:
        // Resolve the focused window first so balance targets the owning block
        // when a composition is active (and the HUD/flush stay in one place).
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .balance)
        }

      case .bspResetLayout:
        return resolveFocusedWindowKey { key in
          .bspOpResolved(windowKey: key, op: .resetLayout)
        }

      case .bspOpResolved(let key, let op):
        guard state.canManageWindow(key) else { return .none }
        return applyBSPOp(windowKey: key, op: op, state: &state)

      case .windowGroupingChanged(let bundleIds, let workspaceId):
        return applyWindowGrouping(bundleIds: bundleIds, workspaceId: workspaceId, state: &state)

      case .layoutEdited(let workspaceId, let op):
        // Only the active workspace has a live tree here; the inactive path
        // edits the on-disk snapshot in WorkspaceDetailFeature instead.
        guard
          state.displayShowing(workspaceId) != nil,
          state.canManageWorkspace(workspaceId),
          let workspace = state.config.activeProfile?.workspaces[id: workspaceId],
          let tree = state.tilingTrees[workspaceId]
        else { return .none }
        let zoomed = state.fullscreenZoomed[workspaceId] ?? []
        let newTree: BSPNode<WindowKey>
        if op == .resetLayout || op == .balance {
          let layout = state.config.settings.layout
          newTree = tree.applying(
            op,
            in: tilingContext(for: workspaceId, state: state).rect,
            gap: CGFloat(layout.gapInner),
            splitAxis: layout.splitType.bspSplitAxis(),
            excluding: zoomed,
          )
        } else {
          newTree = tree.applying(op)
        }
        guard newTree != tree else { return .none }
        switch op {
        case .swap(let a, _):
          if case .leaf(let leaf) = tree.subtree(at: a) {
            state.recordWindowActions(leaf.windowList)
          }

        case .relocate(let source, _, _):
          if case .leaf(let leaf) = tree.subtree(at: source) {
            state.recordWindowActions(leaf.windowList)
          }

        case .setRatio,
             .toggleOrientation,
             .rotate,
             .mirror,
             .balance,
             .resetLayout:
          break
        }
        state.pendingLayoutRestorations[workspaceId] = nil
        state.layoutRestorationBindings[workspaceId] = nil
        state.unresolvedFullscreenZoomSlots[workspaceId] = nil
        state.tilingTrees[workspaceId] = newTree
        return .merge(
          flushLayout(workspaceId: workspaceId, state: &state),
          persist(
            newTree,
            fullscreenZoomed: zoomed,
            unresolvedFullscreenZoomSlots:
            state.unresolvedFullscreenZoomSlots[workspaceId] ?? [],
            for: workspace,
          ),
        )

      case .invalidateResidentLayout(let workspaceId):
        // The inactive workspace's saved snapshot was edited in the GUI. Its
        // resident session tree/zoom would otherwise win at the next activation
        // (activation only loads the snapshot when there's no session tree), so
        // drop them — activation then rebuilds from the edited snapshot.
        // A borrowed workspace is visible even though it is not a value in the
        // display→host map. Invalidating its resident tree would erase a live
        // composition block until the next activation.
        guard !state.visibleWorkspaceIDs.contains(workspaceId) else { return .none }
        let removed = Set(state.tilingTrees[workspaceId]?.windows ?? [])
        state.tilingTrees[workspaceId] = nil
        state.pruneWindowActionOrder(removing: removed)
        state.pendingPrioritizedBundleByWorkspace[workspaceId] = nil
        state.fullscreenZoomed[workspaceId] = nil
        state.unresolvedFullscreenZoomSlots[workspaceId] = nil
        state.pendingLayoutRestorations[workspaceId] = nil
        state.layoutRestorationBindings[workspaceId] = nil
        state.insertionPoint[workspaceId] = nil
        return .none

      case .activationLayoutApplied(let id, let generation):
        guard
          state.activeActivationGeneration == generation,
          state.activatingWorkspaceID == id,
          !state.isLayoutSuspended,
          state.pendingLayoutRestorations[id] == nil,
          let workspace = state.config.activeProfile?.workspaces[id: id]
        else { return .none }
        return persist(
          state.tilingTrees[id],
          fullscreenZoomed: state.fullscreenZoomed[id] ?? [],
          unresolvedFullscreenZoomSlots: state.unresolvedFullscreenZoomSlots[id] ?? [],
          for: workspace,
        )

      case .persistedLayoutRestorationUpdated(let workspaceId, let snapshot, let bindings):
        state.pendingLayoutRestorations[workspaceId] = snapshot
        state.layoutRestorationBindings[workspaceId] = snapshot == nil ? nil : bindings
        return .none

      case .persistedFullscreenZoomRestored(
        let workspaceId,
        let keys,
        let unresolvedSlots,
      ):
        state.fullscreenZoomed[workspaceId] = keys.isEmpty ? nil : keys
        state.unresolvedFullscreenZoomSlots[workspaceId] =
          unresolvedSlots.isEmpty ? nil : unresolvedSlots
        return .none

      case .activationFocusSnapshotResolved(let workspaceId, let key):
        _ = state.recordFocusedWindow(
          key,
          preferredWorkspaceId: workspaceId,
          requireVisibleTreeMembership: true,
          // This is the outgoing window captured before activation. Its AX
          // result can arrive after `performActivate` has already moved focus
          // to another monitor, so repair only MRU/insertion state here.
          updateFocusedDisplay: false,
        )
        return .none

      case .tilingTreeUpdated(let workspaceId, let tree):
        let existingKeys = Set(state.tilingTrees[workspaceId]?.windows ?? [])
        let prioritizedBundle = state.pendingPrioritizedBundleByWorkspace.removeValue(forKey: workspaceId)
        let removed = existingKeys.subtracting(tree.map { Set($0.windows) } ?? [])
        state.removeFromWindowMRU(removed, workspaceId: workspaceId)
        state.removeFromPresentationMonitoring(removed)
        state.tilingTrees[workspaceId] = tree
        state.pruneWindowActionOrder(removing: removed)
        let prioritizedKeys = Self.newlyPrioritizedWindows(
          existingKeys: existingKeys,
          treeWindows: tree?.windows ?? [],
          prioritizedBundleId: prioritizedBundle,
        )
        state.recordWindowActions(prioritizedKeys)
        // Seed the insertion point with the focused leaf's top window
        // (or first leaf's top if focus isn't in the tree), so the
        // very next insert has somewhere to anchor.
        if let tree {
          let firstLeafWindow = tree.windows.first
          state.insertionPoint[workspaceId] = firstLeafWindow
        } else {
          state.insertionPoint[workspaceId] = nil
        }
        return .none

      case .borrowWindowVerificationUnavailable(let display, let workspaceId, let generation, let restoredLayout):
        guard
          state.borrowGenerationByDisplay[display] == generation,
          state.borrowHydrationsByDisplay[display] == .init(workspaceId: workspaceId, generation: generation),
          state.compositionsByDisplay[display]?.borrowed.contains(where: { $0.workspace == workspaceId }) == true
        else { return .none }
        // A failed census cannot retire the previous tree or authorize a
        // focus operation against its cached IDs. Let a fresh app sync decide
        // membership, retaining a cold layout until its windows arrive.
        state.borrowHydrationsByDisplay[display] = nil
        if let tree = state.tilingTrees[workspaceId] {
          state.pendingBorrowCompletionByDisplay[display] = nil
          // A sync can confirm the same keys without rewriting the tree.
          // Verify their composition geometry when that sync completes.
          state.armPresentationMonitoring(Set(tree.windows), preservesPointer: true)
        } else if state.pendingLayoutRestorations[workspaceId] == nil {
          state.pendingLayoutRestorations[workspaceId] = restoredLayout
        }
        let bundles = state.presentedWorkspace(workspaceId)?.apps.filter { $0.layout == .tiled }.map(\.bundleIdentifier) ?? []
        let deferred = state.pendingWindowSyncBundleIds.union(bundles)
        state.pendingWindowSyncBundleIds = []
        debugLog.log("Borrow", "WindowServer identity unavailable for \(workspaceId), preserving layout")
        return .merge(
          .send(.borrowLayoutSettled(display: display, workspaceId: workspaceId, generation: generation)),
          .merge(deferred.map(requestWindowSync)),
        )

      case .borrowedTilingTreeHydrated(
        let display,
        let workspaceId,
        let generation,
        let previousTree,
        let tree,
        let restoredLayout,
        let previousRestoration,
      ):
        guard
          state.borrowGenerationByDisplay[display] == generation,
          state.compositionsByDisplay[display]?.borrowed.contains(where: {
            $0.workspace == workspaceId
          }) == true
        else {
          debugLog.log(
            "Borrow",
            "skip stale hydration \(workspaceId): composition or tree advanced",
          )
          return .none
        }
        state.borrowHydrationsByDisplay[display] = nil
        let deferred = state.pendingWindowSyncBundleIds
        state.pendingWindowSyncBundleIds = []
        let resumeSync = Effect<Action>.merge(deferred.map { requestWindowSync($0) })
        guard
          state.tilingTrees[workspaceId] == previousTree,
          state.pendingLayoutRestorations[workspaceId] == previousRestoration
        else {
          return .merge(
            resumeSync,
            .send(.flushCompositionAndFocus(display: display, workspaceId: workspaceId, generation: generation)),
          )
        }
        let lostKeys = Set((tree?.windows ?? []).filter { !state.ownsApp($0.bundleId, in: workspaceId) })
        let acceptedTree = tree?.removingAll(lostKeys)
        let existingKeys = Set(previousTree?.windows ?? [])
        let prioritizedBundle = state.pendingPrioritizedBundleByWorkspace.removeValue(forKey: workspaceId)
        let removed = existingKeys.subtracting(acceptedTree.map { Set($0.windows) } ?? [])
        state.removeFromWindowMRU(removed, workspaceId: workspaceId)
        state.removeFromPresentationMonitoring(removed)
        state.tilingTrees[workspaceId] = acceptedTree
        state.pruneWindowActionOrder(removing: removed)
        let prioritizedKeys = Self.newlyPrioritizedWindows(
          existingKeys: existingKeys,
          treeWindows: acceptedTree?.windows ?? [],
          prioritizedBundleId: prioritizedBundle,
        )
        state.recordWindowActions(prioritizedKeys)
        state.insertionPoint[workspaceId] = acceptedTree?.windows.first
        if let restoredLayout {
          let keys = acceptedTree?.windows ?? []
          let bindings = restoredLayout.restorationBindings(
            keys: keys,
            retaining: state.layoutRestorationBindings[workspaceId] ?? slotToKey(previousTree?.windows ?? []),
          )
          let liveKeys = Set(keys)
          let live = bindings.filter { liveKeys.contains($0.value) }
          let missing = Set(restoredLayout.tree.windows).subtracting(live.keys)
          state.pendingLayoutRestorations[workspaceId] = missing.isEmpty ? nil : restoredLayout
          state.layoutRestorationBindings[workspaceId] = missing.isEmpty ? nil : bindings
          let zoomed = Self.resolveFullscreenZoom(
            slots: restoredLayout.fullscreenZoomedSlots,
            keyForSlot: live,
            among: keys,
          )
          state.fullscreenZoomed[workspaceId] = zoomed.isEmpty ? nil : zoomed
          let unresolved = Set(restoredLayout.fullscreenZoomedSlots).subtracting(live.keys)
          state.unresolvedFullscreenZoomSlots[workspaceId] = unresolved.isEmpty ? nil : unresolved
        }
        return .merge(
          resumeSync,
          .send(.flushCompositionAndFocus(display: display, workspaceId: workspaceId, generation: generation)),
        )

      case .presentationLayoutApplied(let keys, let preservesPointer):
        let monitored = state.armPresentationMonitoring(
          keys,
          preservesPointer: preservesPointer,
        )
        // During activation the target display mapping is not committed yet.
        // Keep the arm and verify immediately once `activationCompleted`
        // publishes that mapping.
        guard !state.isActivating else { return .none }
        return requestPresentationVerification(monitored, state: &state)

      case .layoutWriteFinished(let generation, let verificationKeys):
        let finished = state.activeLayoutWriteGenerations.remove(generation) != nil
        state.presentationWrites[generation] = nil
        state.dirtyPresentationSnapshotWindows.formUnion(verificationKeys)
        guard state.activeLayoutWriteGenerations.isEmpty else { return .none }
        let exposure = finished ? refreshMarkerExposure() : .none
        guard !state.dirtyPresentationSnapshotWindows.isEmpty else { return exposure }
        let pending = state.dirtyPresentationSnapshotWindows
        state.dirtyPresentationSnapshotWindows.removeAll()
        return .merge(exposure, requestPresentationVerification(pending, state: &state))

      case .presentationObservationReady(let bundleIds):
        let keys = state.presentationConvergenceWindows.filter {
          bundleIds.contains($0.bundleId)
        }
        return requestPresentationVerification(Set(keys), state: &state)

      case .presentationFramesResolved(
        let keys,
        let currentFrames,
        let capturedLayoutGeneration,
      ):
        state.isPresentationSnapshotInFlight = false
        guard
          !state.isActivating,
          !state.isTilingPaused,
          case .idle = state.drag
        else {
          state.dirtyPresentationSnapshotWindows.formUnion(keys)
          return .none
        }
        guard
          capturedLayoutGeneration == state.layoutWriteGeneration,
          state.activeLayoutWriteGenerations.isEmpty
        else {
          // A newer frame writer started after this WindowServer read. Its
          // completion owns the next verification; this stale snapshot must
          // never launch a writer that cancels it.
          state.dirtyPresentationSnapshotWindows.formUnion(keys)
          guard state.activeLayoutWriteGenerations.isEmpty else { return .none }
          let pending = state.dirtyPresentationSnapshotWindows
          state.dirtyPresentationSnapshotWindows.removeAll()
          return requestPresentationVerification(pending, state: &state)
        }
        let trailingKeys = state.dirtyPresentationSnapshotWindows
        state.dirtyPresentationSnapshotWindows.removeAll()
        let alreadyAdapted = state.autoAdaptedLayoutGenerations.contains(capturedLayoutGeneration)
        let repair = repairPresentationDrift(
          keys,
          currentFrames: currentFrames,
          state: &state,
          evidence: alreadyAdapted ? .verifiedAfterAdaptation : .verified,
        )
        let trailing = requestPresentationVerification(
          trailingKeys,
          state: &state,
        )
        return .merge(
          repair,
          trailing,
        )

      case .activationCompleted(let id, let display, let generation, let desktopObservation):
        guard state.activeActivationGeneration == generation else { return .none }
        var desktopUpdate = Effect<Action>.none
        if let desktopObservation {
          state.desktops.revision &+= 1
          desktopUpdate = updateDesktopSpaces(
            desktopObservation.spaces,
            state: &state,
          )
        }
        state.pendingAppClaims.remove(id)
        state.isActivating = false
        state.activatingWorkspaceID = nil
        state.activatingDisplay = nil
        let reflowDisplayGeometry = state.pendingDisplayGeometryReflow
        state.pendingDisplayGeometryReflow = false
        let pendingWindowSyncBundleIds = state.pendingWindowSyncBundleIds
        state.pendingWindowSyncBundleIds.removeAll()
        let pendingWindowServerPrune = state.pendingWindowServerPrune
        state.pendingWindowServerPrune = false
        var persistWorkspaceSession = Effect<Action>.none
        var emptiedByMove = [DisplayName]()
        if let display {
          emptiedByMove = state.recordCompletedActivation(
            workspaceId: id,
            display: display,
          )
          // Never write session state derived from a suspended layout. Behind
          // the lock/sleep shield the window server reports whatever it likes —
          // displays drop out, AX comes back empty — and an activation running
          // there produces a placement the user never made. Persisting it
          // overwrites the real one on disk, so the next launch restores the
          // shield's view of the desk instead of theirs.
          if !state.isLayoutSuspended {
            let history = state.displayWorkspaceHistory
            let workspaceMRU = state.workspaceMRU
            persistWorkspaceSession = .run { [profileSessionStore] _ in
              await profileSessionStore.saveWorkspaceState(history, workspaceMRU)
            }
          }
        }
        // A display a dynamic workspace just vacated gets refilled with what the
        // user last had on it — same rules as a reconnect. Skipped mid-cascade
        // (a reconnect plan already schedules its own refills).
        if
          state.pendingDisplayRestores.isEmpty,
          !emptiedByMove.isEmpty,
          let profile = state.config.activeProfile
        {
          var byId = [Workspace.ID: Workspace]()
          for w in profile.workspaces.elements where w.kind != .scratchpad { byId[w.id] = w }
          let fills = emptiedByMove
            .filter { vacated in
              state.connectedDisplays.contains { $0.matches(vacated) }
            }
            .compactMap { vacated -> DisplayAssignment? in
              Self.chooseWorkspaceForDisplay(
                vacated,
                reconnect: false,
                byId: byId,
                workspaces: profile.workspaces.elements,
                assigned: state.activeWorkspacesByDisplay,
                history: state.displayWorkspaceHistory,
                connected: state.connectedDisplays,
              ).map { DisplayAssignment(display: vacated, workspace: $0) }
            }
          // The refill is otherwise invisible in the log, which made an empty
          // vacated display indistinguishable from one that was never vacated.
          for vacated in emptiedByMove {
            let fill = fills.first { $0.display.matches(vacated) }?.workspace
            debugLog.log(
              "Display",
              "vacated \(vacated.name) → "
                + (fill.flatMap { profile.workspaces[id: $0]?.name } ?? "nothing eligible"),
            )
          }
          state.pendingDisplayRestores = fills
        }
        let treeIds = state.tilingTrees[id]?.windows.map(\.bundleId)
        let registeredIds = state.config.activeProfile?
          .workspaces[id: id]?
          .apps.map(\.bundleIdentifier) ?? []
        // Floating apps never enter the tree, and shared ones aren't in the
        // workspace's registered set either — without observing them their
        // windowCreated/Destroyed events never fire, so a newly opened
        // floating window got no mirror until its app was focused once.
        let floatingIds = state.config.sharedApps.map(\.bundleIdentifier)
          + (state.config.activeProfile?.workspaces[id: id]?
            .apps.filter { $0.layout == .floating }.map(\.bundleIdentifier) ?? [])
        // Unmanaged apps are members too — observe them so their window
        // events keep the cache fresh (FFM + cycling read it).
        let unmanagedIds = state.config.activeProfile?.workspaces[id: id]?
          .apps.filter { $0.layout == .unmanaged }.map(\.bundleIdentifier) ?? []
        var observedBundleIds = OrderedSet(treeIds ?? registeredIds)
        observedBundleIds.append(contentsOf: floatingIds)
        observedBundleIds.append(contentsOf: unmanagedIds)
        let observeIds = Array(observedBundleIds)
        debugLog.log(
          "Activate",
          "completed workspaceId=\(id) "
            + "treeWindows=\(state.tilingTrees[id]?.windows.map { $0.windowID } ?? []) "
            + "observe=\(observeIds)",
        )
        let activatedKeys = Set(state.tilingTrees[id]?.windows ?? [])
        state.windowServerHiddenWindows.subtract(activatedKeys)
        return .merge(
          .cancel(id: CancelID.activationWatchdog),
          desktopUpdate,
          persistWorkspaceSession,
          .run { [observer = windowObserver] _ in await observer.observe(observeIds) },
          // Focus can arrive before the incoming window expands over a
          // stationary shared app. Its marker targets can remain identical.
          refreshMarkerExposure(),
          state.isTilingPaused ? refreshMarkers(state: state) : .none,
          // Reconcile only notifications that actually arrived while the
          // activation gate was closed. The observer is armed at activation
          // start, so a blanket delayed AX sweep is no longer needed.
          state.isTilingPaused
            ? .none
            : .merge(pendingWindowSyncBundleIds.map { requestWindowSync($0) }),
          pendingWindowServerPrune ? .send(.pruneOffscreenWindows) : .none,
          reflowDisplayGeometry ? .send(.displayGeometryChanged) : .none,
          activatedKeys.isEmpty
            ? .none
            : .send(
              .presentationLayoutApplied(
                keys: activatedKeys,
                preservesPointer: false,
              )
            ),
        )

      case .activationTailFinished(let generation):
        guard state.activeActivationGeneration == generation else { return .none }
        state.activeActivationGeneration = nil
        let ownership = reconcileDisplacedAppWorkspaces(state: &state)
        // Drain the display-restore queue: the activation effect is fully
        // done, so the next display's restore can take the slot without
        // cancelling anyone's post-layout work.
        guard !state.pendingDisplayRestores.isEmpty else {
          let adoption = validateDeferredForeground(state: &state)
          guard
            let request = state.pendingCLIActivation,
            state.pendingCLIActivationBinding == CLIActivationBinding(
              requestID: request.id,
              activationGeneration: generation,
            )
          else { return .merge(adoption, ownership, .send(.processDeferredBorrow), .send(.resumeBorrowPresentations)) }
          return .merge(
            completeCLIActivationIfSettled(state: &state),
            adoption,
            ownership,
            .send(.processDeferredBorrow),
            .send(.resumeBorrowPresentations),
          )
        }
        return .merge(ownership, .send(.processDisplayRestores))

      case .activationTimedOut(let generation):
        guard
          state.isActivating,
          state.activeActivationGeneration == generation
        else { return .none }
        state.isActivating = false
        state.activatingWorkspaceID = nil
        state.activatingDisplay = nil
        state.activeActivationGeneration = nil
        let reflowDisplayGeometry = state.pendingDisplayGeometryReflow
        state.pendingDisplayGeometryReflow = false
        let pendingWindowSyncBundleIds = state.pendingWindowSyncBundleIds
        state.pendingWindowSyncBundleIds.removeAll()
        let pendingWindowServerPrune = state.pendingWindowServerPrune
        state.pendingWindowServerPrune = false
        debugLog.log(
          "Activate",
          "watchdog: activation did not complete in 10 s — releasing the gate",
        )
        return .merge(
          .cancel(id: CancelID.activation),
          validateDeferredForeground(state: &state),
          reflowDisplayGeometry ? .send(.displayGeometryChanged) : .none,
          .merge(pendingWindowSyncBundleIds.map { requestWindowSync($0) }),
          pendingWindowServerPrune ? .send(.pruneOffscreenWindows) : .none,
          // The cancelled effect will never report its tail, so drain the
          // restore queue here or a wedged activation strands it for good.
          state.pendingDisplayRestores.isEmpty ? .none : .send(.processDisplayRestores),
          state.deferredBorrow == nil ? .none : .send(.processDeferredBorrow),
          state.pendingAppClaims.isEmpty ? .none : .send(.resumeBorrowPresentations),
          completeCLIActivation(error: "Workspace activation timed out", state: &state),
        )
      }
    }
  }

  // MARK: Internal

  struct PendingReinvocationCheck: Equatable, Sendable {
    var id: UInt64
    var workspaceId: Workspace.ID
    var display: DisplayName
    var profileID: Profile.ID?
    var activationGeneration: UInt64
    var desktopRevision: UInt64
    var workspaceChainHUD: WorkspaceChainHUDContext?
    var workspaceChainCleanup: WorkspaceChainCleanupTransaction?
    var continuesCLIActivation: Bool
    var cliRequestID: UUID?
  }

  struct PostLayoutFocus: Sendable {
    var windowKey: WindowKey
    var workspaceId: Workspace.ID
    var shouldFocus: Bool
  }

  struct BorrowPhase: Sendable {
    var display: DisplayName
    var workspaceId: Workspace.ID
    var generation: UInt64
    var composition: Composition
  }

  /// Cancellation identifiers for latest-wins effects and bounded safety work.
  enum CancelID: Hashable {
    case managedDesktopActivation
    case reinvocationCheck
    case foregroundAdoption
    case appFocusDesktop
    /// One visual surface has one frame writer. Normal workspace and borrow
    /// composition layouts on the same display share this id, so crossing the
    /// composition boundary also cancels the stale writer.
    case layout(DisplayName?)
    /// Focus/MFF for a freshly borrowed block is part of the same generation-
    /// validated transaction, but has its own cancellation slot after layout.
    case borrowFocus(DisplayName?)
    /// Reveal/discovery for one display's borrowed block. A dismiss or a
    /// replacement Borrow must stop its old show/hide transaction as well as
    /// rejecting its eventual reducer actions.
    case borrowRender(DisplayName?)
    /// Window-move notifications arrive continuously during a drag. Only the
    /// latest preview matters; older panel updates must not queue behind it.
    case dragPreview
    /// Floating discovery/overlay replacement is authoritative and must not be
    /// cancelled by marker-only work.
    case floatingPresentation
    /// Latest floating-window AX discovery. Kept separate from the overlay
    /// commit so sending its resolved action cannot cancel its own parent task.
    case floatingDiscovery
    /// Marker targets are independently latest-wins.
    case markerRefresh
    /// Single-consumer stream subscriptions: `cancelInFlight` makes a
    /// repeated subscribe replace the old consumer instead of trapping
    /// AsyncStream with a second one.
    case windowEvents
    case appLaunchEvents
    case activatedAppFocus
    /// Auto-cancels borrow-mode key capture if the user never finishes the
    /// chord, so the tap can't keep swallowing keystrokes.
    case borrowChordTimeout
    case membershipResolution
    case assignmentConfirmation
    /// Releases the `isActivating` gate if an activation never completes
    /// (see `activationTimedOut`); cancelled by `activationCompleted`.
    case activationWatchdog
    /// Latest-wins workspace switching: a new activation cancels the
    /// in-flight one instead of being dropped, so a hotkey pressed while
    /// a slow activation runs (an app being slow to launch, AX waits
    /// under load) is never swallowed.
    case activation
    /// Priority-skipped chain members may require an explicit display-scoped
    /// hide before the restore queue starts. A newer deliberate switch owns the
    /// screen and must cancel that stale cleanup before it can hide newly shown
    /// apps.
    case workspaceChainCleanup
    /// A visible-workspace focus transfer has no activation task to own its
    /// HUD publication. Keep that feedback latest-wins with the next transfer
    /// or full activation.
    case activationHUD
    /// The delayed HUD reveal and modifier polling have distinct lifetimes:
    /// a quick tap cancels the reveal, while the polling task owns the session.
    case windowCycleHUDDelay
    case windowCycleModifier
    /// Focus can move again while a cursor warp is waiting for the main actor.
    /// Only the newest focused window in a workspace may move the cursor.
    case warp(Workspace.ID)
    /// Repeated close/sync signals for one empty tree share one live AX
    /// presence check.
    case emptyWorkspacePresence(Workspace.ID)
  }

  @Dependency(\.workspaceManager) var workspaceManager
  @Dependency(\.windowTiler) var windowTiler
  @Dependency(\.windowObserver) var windowObserver
  @Dependency(\.appLaunch) var appLaunch
  @Dependency(\.displays) var displays
  @Dependency(\.layoutStore) var layoutStore
  @Dependency(\.profileSessionStore) var profileSessionStore
  @Dependency(\.workspaceHUD) var workspaceHUD
  @Dependency(\.mouse) var mouse
  @Dependency(\.marker) var marker
  @Dependency(\.dragPreview) var dragPreview
  @Dependency(\.floatingOverlay) var floatingOverlay
  @Dependency(\.screenRecording) var screenRecording
  @Dependency(\.debugLog) var debugLog
  @Dependency(\.windowSnapshot) var windowSnapshot
  @Dependency(\.focusManager) var focusManager
  @Dependency(\.focusEventOrigin) var focusEventOrigin
  @Dependency(\.overlayAwareness) var overlayAwareness
  @Dependency(\.continuousClock) var clock
  @Dependency(\.modifierKeys) var modifierKeys
  @Dependency(\.borrowChord) var borrowChord
  @Dependency(\.uuid) var uuid
  @Dependency(\.sls) var sls
  @Dependency(\.managedDesktop) var managedDesktop

  /// The named display's work area inset by the outer gap — the rect
  /// every tiling computation runs in.
  func tilingWorkArea(for display: DisplayName?, settings: AppSettings) -> CGRect {
    displays.workArea(display).insetBy(
      dx: CGFloat(settings.layout.gapOuter),
      dy: CGFloat(settings.layout.gapOuter),
    )
  }

  /// Capture the work area on the main actor and resolve frames off-main.
  /// Every layout flush funnels through here so the coalescing
  /// policy can't drift per call site. Every writer for a display uses the
  /// same cancellation domain, so a stale single-tree apply cannot outlive a
  /// newer composition apply (or the reverse) and overwrite its frames.
  func applyLayout(
    tree: BSPNode<WindowKey>,
    workspaceId _: Workspace.ID,
    settings: AppSettings,
    display: DisplayName?,
    fullscreenZoomed: Set<WindowKey>,
    forceAllFrames: Bool = false,
    isFirstTile: Bool = false,
    followUp: PostLayoutFocus? = nil,
    monitorsPresentationChanges: Bool = false,
    presentationRepairKeys: Set<WindowKey> = [],
    preservesPointer: Bool = false,
    writeKind: LayoutWriteKind = .authoritative,
    state: inout State,
  ) -> Effect<Action> {
    guard state.desktops.isAvailable(on: display) else { return .none }
    let (layoutGeneration, verificationKeys) = state.beginLayoutWrite(
      windows: tree.windows,
      kind: writeKind,
      monitorsPresentationChanges: monitorsPresentationChanges,
      preservesPointer: preservesPointer,
      repairKeys: presentationRepairKeys,
    )
    let observedMinimums = state.observedMinimumSizes
    let windowActionOrder = state.windowActionOrder
    let newTileMarkerApps = isFirstTile ? state.unmanagedMarkerApps : []
    let writer = Effect<Action>.run { [tiler = windowTiler, displays, marker] send in
      let workArea = await MainActor.run {
        displays.workArea(display).insetBy(
          dx: CGFloat(settings.layout.gapOuter),
          dy: CGFloat(settings.layout.gapOuter),
        )
      }
      guard !Task.isCancelled else { return }
      let frames = Self.computeFrames(
        tree: tree,
        settings: settings,
        targetRect: workArea,
        fullscreenZoomed: fullscreenZoomed,
        observedMinimumSizes: observedMinimums,
        windowActionOrder: windowActionOrder,
      )
      guard !Task.isCancelled, !frames.isEmpty else { return }
      // Auto-open can deliver its first window through a later sync after
      // activation has already completed with an empty layout.
      let finishSwitch = newTileMarkerApps.isEmpty ? nil : await marker.beginWorkspaceSwitch(display, newTileMarkerApps)
      defer { finishSwitch?(Task.isCancelled ? [:] : frames) }
      guard !Task.isCancelled else { return }
      await tiler.apply(
        FrameApplication(windowFrames: frames, forceAllFrames: forceAllFrames)
      )
      guard !Task.isCancelled else { return }
      if let followUp {
        await send(
          .settleFocusAfterLayout(
            windowKey: followUp.windowKey,
            workspaceId: followUp.workspaceId,
            shouldFocus: followUp.shouldFocus,
            expectedFrame: frames[followUp.windowKey],
          )
        )
      }
    }
    return .concatenate(
      writer.cancellable(
        id: CancelID.layout(display),
        cancelInFlight: true,
      ),
      .send(
        .layoutWriteFinished(
          generation: layoutGeneration,
          verificationKeys: verificationKeys,
        )
      ),
    )
  }

  /// Composition-aware flush for a workspace whose tree was just mutated.
  /// When the workspace is a block in an active composition, the whole
  /// composition is re-laid (both blocks into their sub-rects) so a
  /// single-tree apply can't clobber the sibling block; otherwise it tiles
  /// into its own work area. The mutated tree must already be written to
  /// `state.tilingTrees[workspaceId]`.
  func flushLayout(
    workspaceId: Workspace.ID,
    state: inout State,
    forceAllFrames: Bool = false,
    isFirstTile: Bool = false,
    followUp: PostLayoutFocus? = nil,
    monitorsPresentationChanges: Bool = false,
    presentationRepairKeys: Set<WindowKey> = [],
    preservesPointer: Bool = false,
    writeKind: LayoutWriteKind = .authoritative,
  ) -> Effect<Action> {
    guard state.canManageWorkspace(workspaceId) else { return .none }
    for (display, comp) in state.compositionsByDisplay
      where comp.host == workspaceId
      || comp.borrowed.contains(where: { $0.workspace == workspaceId })
    {
      return applyComposition(
        display: display,
        forceAllFrames: forceAllFrames,
        followUp: followUp,
        monitorsPresentationChanges: monitorsPresentationChanges,
        presentationRepairKeys: presentationRepairKeys,
        // A drag inside a Borrow is still a drag: without this the pointer
        // exemption stopped at the composition boundary.
        preservesPointer: preservesPointer,
        writeKind: writeKind,
        state: &state,
      )
    }
    guard
      state.config.activeProfile?.workspaces[id: workspaceId] != nil,
      let tree = state.tilingTrees[workspaceId]
    else { return .none }
    let settings = state.config.settings
    // Resolve the display the workspace is actually *shown* on — via
    // `activeWorkspacesByDisplay` first (the placement source of truth), not the
    // cursor. A keyboard op / drag on a workspace shown on a non-cursor display
    // must compute frames for THAT monitor. `tilingContext` falls through to the
    // same `displayHint ?? current()` chain when the workspace isn't active.
    let display = tilingContext(for: workspaceId, state: state).display
    let zoomed = state.fullscreenZoomed[workspaceId] ?? []
    return applyLayout(
      tree: tree,
      workspaceId: workspaceId,
      settings: settings,
      display: display,
      fullscreenZoomed: zoomed,
      forceAllFrames: forceAllFrames,
      isFirstTile: isFirstTile,
      followUp: followUp,
      monitorsPresentationChanges: monitorsPresentationChanges,
      presentationRepairKeys: presentationRepairKeys,
      preservesPointer: preservesPointer,
      writeKind: writeKind,
      state: &state,
    )
  }

  /// Compute each involved tree once, then select the requested keys. The old
  /// per-key helper recalculated the whole BSP frame map for every window,
  /// turning one verification into O(windowCount²) work on the reducer.
  func expectedPresentationFrames(
    for keys: Set<WindowKey>,
    state: State,
  ) -> [WindowKey: CGRect] {
    guard !keys.isEmpty else { return [:] }
    let gap = CGFloat(state.config.settings.layout.gapInner)
    let minimumSize = state.minimumSizeLookup()
    let overflowPriority = state.overflowPriorityLookup()
    var expected = [WindowKey: CGRect]()
    for workspaceId in state.layoutWorkspaceIDs {
      guard
        let tree = state.tilingTrees[workspaceId],
        !keys.isDisjoint(with: tree.windows)
      else { continue }
      let context = tilingContext(for: workspaceId, state: state)
      let frames = tree.presentationFrames(
        in: context.rect,
        gap: gap,
        fullscreenZoomed: state.fullscreenZoomed[workspaceId] ?? [],
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )
      for key in keys {
        if let frame = frames[key] {
          expected[key] = frame
        }
      }
    }
    return expected
  }

  /// Verify only armed windows. Unknown or mismatched ownership cannot
  /// authorize a repair, and unrelated surfaces need no geometry read.
  func requestPresentationVerification(
    _ keys: Set<WindowKey>,
    state: inout State,
  ) -> Effect<Action> {
    let candidates = keys.intersection(state.presentationConvergenceWindows).filter { state.canManageWindow($0) }
    guard !candidates.isEmpty else { return .none }
    guard
      !state.isActivating,
      !state.isTilingPaused,
      case .idle = state.drag
    else {
      state.dirtyPresentationSnapshotWindows.formUnion(candidates)
      return .none
    }
    if
      state.isPresentationSnapshotInFlight
      || !state.activeLayoutWriteGenerations.isEmpty
    {
      state.dirtyPresentationSnapshotWindows.formUnion(candidates)
      return .none
    }
    state.dirtyPresentationSnapshotWindows.subtract(candidates)
    state.isPresentationSnapshotInFlight = true
    let layoutGeneration = state.layoutWriteGeneration
    // Only size learning and verification of a running repair need AX
    // confirmation. Keep the regular, non-adaptive layout fast path.
    let confirmsDrift = state.config.settings.layout.adaptToAppMinimumSizes
      || candidates.contains { state.presentationRepairAttempts[$0] != nil }
    let targets = confirmsDrift
      ? expectedPresentationFrames(for: candidates, state: state)
      : [:]
    return .run(priority: .high) { [windowSnapshot] send in
      let currentFrames = await windowSnapshot.verifiedPresentationFrames(candidates, checkingAgainst: targets)
      guard !Task.isCancelled else { return }
      await send(
        .presentationFramesResolved(
          keys: candidates,
          currentFrames: currentFrames,
          layoutGeneration: layoutGeneration,
        )
      )
    }
  }

  /// Verify armed windows from one local WindowServer snapshot and repair each
  /// affected display. A display-scoped repair is verified immediately after
  /// its writer finishes, so multi-stage app restores converge without a
  /// scheduler delay. Three consecutive rejected writes disarm that window,
  /// bounding hard minimum-size constraints without hiding the initial drift.
  func repairPresentationDrift(
    _ keys: Set<WindowKey>,
    currentFrames: [CGWindowID: CGRect],
    state: inout State,
    evidence: PresentationEvidence,
  ) -> Effect<Action> {
    guard
      !keys.isEmpty,
      !state.isActivating,
      !state.isTilingPaused,
      case .idle = state.drag
    else { return .none }

    let visibleWindows = state.layoutWorkspaceIDs.reduce(into: Set<WindowKey>()) {
      $0.formUnion(state.tilingTrees[$1]?.windows ?? [])
    }
    let noLongerVisible = state.presentationConvergenceWindows
      .subtracting(visibleWindows)
    state.removeFromPresentationMonitoring(noLongerVisible)
    let candidates = keys
      .intersection(state.presentationConvergenceWindows)
    guard !candidates.isEmpty else { return .none }

    let expectedFrames = expectedPresentationFrames(for: candidates, state: state)

    var rootByWorkspace = Dictionary(
      uniqueKeysWithValues: state.visibleWorkspaceIDs.map { ($0, $0) }
    )
    for composition in state.compositionsByDisplay.values {
      rootByWorkspace[composition.host] = composition.host
      for slot in composition.borrowed {
        rootByWorkspace[slot.workspace] = composition.host
      }
    }
    var ownershipByKey = [
      WindowKey: (owner: Workspace.ID, root: Workspace.ID)
    ]()
    for owner in state.visibleWorkspaceIDs {
      guard let root = rootByWorkspace[owner] else { continue }
      for key in state.tilingTrees[owner]?.windows ?? []
        where state.presentationConvergenceWindows.contains(key)
      {
        ownershipByKey[key] = (owner, root)
      }
    }

    // A native zoom or app-owned restore reports its chosen size. It cannot
    // establish a minimum until the app has rejected a requested tile.
    if state.config.settings.layout.adaptToAppMinimumSizes, evidence == .verified {
      let previousObserved = state.observedMinimumSizes.byBundleId
      var observations = [ObservedMinimumSizes.FrameObservation]()
      observations.reserveCapacity(candidates.count)
      var workAreas = [DisplayName?: CGRect]()
      for key in candidates {
        guard
          let current = currentFrames[key.windowID],
          let expected = expectedFrames[key],
          let ownership = ownershipByKey[key],
          state.fullscreenZoomed[ownership.owner]?.contains(key) != true
        else { continue }
        let display = state.displayShowing(ownership.owner)
        let fullWorkArea = workAreas[display] ?? tilingWorkArea(for: display, settings: state.config.settings)
        workAreas[display] = fullWorkArea
        observations.append(
          ObservedMinimumSizes.FrameObservation(
            bundleId: key.bundleId,
            target: expected,
            actual: current,
            workArea: fullWorkArea,
          )
        )
      }
      if state.observedMinimumSizes.record(observations) {
        let updatedObserved = state.observedMinimumSizes.byBundleId
        let changedBundles = Set(previousObserved.keys).union(updatedObserved.keys).filter {
          previousObserved[$0] != updatedObserved[$0]
        }
        var affectedRoots = Set<Workspace.ID>()
        for (key, ownership) in ownershipByKey where changedBundles.contains(key.bundleId) {
          affectedRoots.insert(ownership.root)
        }
        if !affectedRoots.isEmpty {
          var effects = [Effect<Action>]()
          // A single verification can cover more than one display. Preserve
          // the other roots' observations for the post-adaptation read, even
          // if their last AX notification arrived during the previous write.
          var remaining = candidates
          for root in affectedRoots {
            let repairKeys = Set(state.presentationConvergenceWindows.filter {
              ownershipByKey[$0]?.root == root
            })
            remaining.subtract(repairKeys)
            for key in repairKeys {
              state.presentationRepairAttempts[key] = nil
            }
            debugLog.log(
              "Tiler",
              "auto-adapt minimum sizes → single reflow root=\(root) bundles=\(changedBundles)",
            )
            effects.append(
              flushLayout(
                workspaceId: root,
                state: &state,
                monitorsPresentationChanges: false,
                presentationRepairKeys: repairKeys,
                preservesPointer: true,
                writeKind: .adaptedRepair,
              )
            )
          }
          state.dirtyPresentationSnapshotWindows.formUnion(remaining)
          return .merge(effects)
        }
      }
    }

    var drifted = Set<WindowKey>()
    var exhausted = Set<WindowKey>()
    var converged = Set<WindowKey>()
    for key in candidates {
      guard
        let current = currentFrames[key.windowID],
        let expected = expectedFrames[key]
      else { continue }
      if
        WindowTilerClient.frameWritePlan(
          current: current,
          target: expected,
          tolerance: 1.5,
        ) == .none
      {
        converged.insert(key)
        state.presentationRepairAttempts[key] = nil
      } else if
        state.presentationRepairAttempts[key, default: 0]
        >= Self.maximumPresentationRepairAttempts
      {
        exhausted.insert(key)
      } else {
        drifted.insert(key)
      }
    }

    // Keep watching a converged window — apps restore old frames well after
    // they first look settled — but drop its pointer exemption. That flag means
    // "the pointer caused this layout", which stops being true once the layout
    // has landed; leaving it set let one drag silently suppress every later
    // mouse-follows-focus repair for that window.
    state.presentationPreservesPointerWindows.subtract(converged)
    if !exhausted.isEmpty {
      for key in exhausted {
        debugLog.log(
          "Tiler",
          "stop geometry convergence \(key.bundleId)#\(key.windowID) "
            + "after \(Self.maximumPresentationRepairAttempts) rejected writes",
        )
        state.presentationRepairAttempts[key] = nil
      }
      state.removeFromPresentationMonitoring(exhausted)
    }
    guard !drifted.isEmpty else { return .none }

    var driftedByRoot = [Workspace.ID: Set<WindowKey>]()
    for key in drifted {
      guard let ownership = ownershipByKey[key] else { continue }
      driftedByRoot[ownership.root, default: []].insert(key)
      state.presentationRepairAttempts[key, default: 0] += 1
    }

    var effects = [Effect<Action>]()
    for (root, rootDrifted) in driftedByRoot {
      let repairKeys = Set(state.presentationConvergenceWindows.filter {
        ownershipByKey[$0]?.root == root
      })
      let focusedRepair: PostLayoutFocus? = state.lastObservedFocusedWindow.flatMap { focused in
        guard
          rootDrifted.contains(focused),
          !state.presentationPreservesPointerWindows.contains(focused),
          let ownership = ownershipByKey[focused]
        else { return nil }
        return
          PostLayoutFocus(
            windowKey: focused,
            workspaceId: ownership.owner,
            shouldFocus: false,
          )
      }
      effects.append(
        flushLayout(
          workspaceId: root,
          state: &state,
          followUp: focusedRepair,
          monitorsPresentationChanges: false,
          presentationRepairKeys: repairKeys,
          writeKind: evidence == .verifiedAfterAdaptation ? .adaptedRepair : .repair,
        )
      )
    }
    return .merge(effects)
  }

  /// Snapshot the tree to disk so the workspace's BSP layout survives a
  /// restart. The tree is bundle-id keyed (`WindowKey`s die at process exit);
  /// fullscreen-zoom is recorded so it survives too. Per-leaf parent-zoom is
  /// carried inside the tree itself. No-op only when the tree is empty.
  func persist(
    _ tree: BSPNode<WindowKey>?,
    fullscreenZoomed: Set<WindowKey>,
    unresolvedFullscreenZoomSlots: Set<SlotID> = [],
    for workspace: Workspace,
  ) -> Effect<Action> {
    guard let tree else { return .none }
    let id = workspace.id
    return .run { [writer = layoutStore.writer(for: [id])] _ in
      guard !Task.isCancelled else { return }
      let snapshot = LayoutSnapshot(
        liveTree: tree,
        fullscreenZoomed: fullscreenZoomed,
        unresolvedSlots: unresolvedFullscreenZoomSlots,
      )
      await writer.save(id, snapshot)
    }
  }

  func persistSnapshot(_ snapshot: LayoutSnapshot, for id: Workspace.ID) -> Effect<Action> {
    .run { [writer = layoutStore.writer(for: [id])] _ in await writer.save(id, snapshot) }
  }

  /// Resolve the screen a pointer-scoped user command belongs to at the
  /// command's entry beat. `focusedDisplay` tracks keyboard/window focus and
  /// can legitimately point at another monitor, so it is only a fallback when
  /// macOS cannot currently resolve the pointer screen.
  func interactionDisplay(state: State) -> DisplayName? {
    displays.current() ?? state.focusedDisplay
  }

  func completeCLIActivation(
    error: String?,
    state: inout State,
  ) -> Effect<Action> {
    guard let request = state.pendingCLIActivation else { return .none }
    state.pendingCLIActivation = nil
    state.pendingCLIActivationBinding = nil
    return .run { _ in request.complete(error) }
  }

  // MARK: Private

  private static let maximumPresentationRepairAttempts = 3

  /// Put an explicitly focused workspace on the display chosen at command
  /// entry while preserving the profile restore's other display assignment.
  /// When both displays already have planned workspaces this is a swap: simply
  /// deleting the target display's occupant would leave the focus workspace's
  /// former display blank and make profile switching depend on workspace order.
  private static func focusedProfileRestorePlan(
    _ plan: [DisplayAssignment],
    workspaceID: Workspace.ID,
    targetDisplay: DisplayName,
  ) -> [DisplayAssignment] {
    var adjusted = plan

    func displayIndex(
      matching display: DisplayName,
      in assignments: [DisplayAssignment],
    ) -> Int? {
      if let exact = assignments.firstIndex(where: { $0.display == display }) {
        return exact
      }
      let matches = assignments.indices.filter {
        assignments[$0].display.matches(display)
      }
      return matches.count == 1 ? matches[0] : nil
    }

    guard let focusIndex = adjusted.firstIndex(where: { $0.workspace == workspaceID }) else {
      if let targetIndex = displayIndex(matching: targetDisplay, in: adjusted) {
        adjusted.remove(at: targetIndex)
      }
      adjusted.append(DisplayAssignment(display: targetDisplay, workspace: workspaceID))
      return adjusted
    }

    var focusAssignment = adjusted.remove(at: focusIndex)
    let sourceDisplay = focusAssignment.display
    guard let targetIndex = displayIndex(matching: targetDisplay, in: adjusted) else {
      // Either this is already the focused workspace's display, or the target
      // was not part of the base plan. In both cases it can be appended last.
      focusAssignment.display = targetDisplay
      adjusted.append(focusAssignment)
      return adjusted
    }

    adjusted[targetIndex].display = sourceDisplay
    focusAssignment.display = targetDisplay
    adjusted.append(focusAssignment)
    return adjusted
  }

  /// User-intent entry actions that may need a cursor-screen fallback before
  /// the first focused-window owner is known. The `*Resolved` continuations
  /// are deliberately absent: the display was resolved at their entry action,
  /// and re-resolving mid-flow could move the target between the two beats.
  private static func refreshesFocusedDisplay(_ action: Action) -> Bool {
    switch action {
    case .activateInitial,
         .activate,
         .focusAdjacentDisplay,
         .membershipEdit,
         .togglePaused,
         .bspFocus,
         .bspSwap,
         .bspResize,
         .bspResizeFocused,
         .bspToggleOrientation,
         .bspToggleZoomFullscreen,
         .bspBalance,
         .bspResetLayout,
         .appActivated:
      true
    default:
      false
    }
  }

  /// Resolve one logical step without moving focus. Immediate directional
  /// gestures keep layout order; keyboard sessions use workspace recency and
  /// freeze that order until the modifier is released.
  private func windowCycle(
    from key: WindowKey?,
    direction: CycleDirection,
    holdModifiers: HotKeyModifiers,
    focusedWindow: WindowKey? = nil,
    sessionOrder: [WindowKey]? = nil,
    interactionDisplay: DisplayName? = nil,
    onScreenFrames: [CGWindowID: CGRect]? = nil,
    state: State,
  ) -> State.WindowCycleSession? {
    guard key.map({ !overlayAwareness.isBackgroundedProcess($0.pid) }) ?? true else {
      return nil
    }
    let treeWorkspaceId = key.flatMap { state.workspaceContaining($0) }
    var cachedOnScreenFrames = onScreenFrames
    let keyDisplay: DisplayName?
    if
      let key,
      treeWorkspaceId == nil,
      state.config.sharedApps.contains(where: {
        $0.bundleIdentifier == key.bundleId
      })
    {
      let frames = cachedOnScreenFrames ?? windowSnapshot.onScreenWindowFrames()
      cachedOnScreenFrames = frames
      keyDisplay = interactionDisplay == nil
        ? frames[key.windowID].flatMap { frame in
          let center = CGPoint(x: frame.midX, y: frame.midY)
          return displays.all().first {
            displays.workArea($0).contains(center)
          }
        }
        : nil
    } else {
      keyDisplay = nil
    }
    let keyDisplayWorkspaceId = keyDisplay.flatMap { display in
      state.composition(on: display)?.host
        ?? state.activeWorkspace(on: display)
    }
    let interactionWorkspaceId: Workspace.ID?
    if let interactionDisplay {
      guard let workspaceId = state.activeWorkspace(on: interactionDisplay) else {
        debugLog.log(
          "BSP",
          "cycle \(direction) on \(interactionDisplay.name): no active workspace",
        )
        return nil
      }
      interactionWorkspaceId = workspaceId
    } else {
      interactionWorkspaceId = nil
    }
    let owningWorkspaceId = key.flatMap { state.workspaceOwning($0) }
    guard
      let workspaceId = interactionWorkspaceId
      ?? treeWorkspaceId
      ?? keyDisplayWorkspaceId
      ?? owningWorkspaceId
      ?? state.primaryActiveWorkspaceID
    else { return nil }

    // Borrow is one visible task surface, so cycling spans every tiled tree in
    // that display's composition. Layout order seeds windows with no focus
    // history; keyboard sessions put recently focused candidates ahead of them.
    let display = interactionDisplay ?? keyDisplay ?? state.displayShowing(workspaceId)
    let composition = state.composition(on: display)
    let workspaceIds = composition.map {
      [$0.host] + $0.borrowed.map(\.workspace)
    } ?? [workspaceId]
    var allWindows = workspaceIds.flatMap { state.tilingTrees[$0]?.windows ?? [] }
    let sharedBundleIds = Set(state.config.sharedApps.map(\.bundleIdentifier))
    let includesSharedApps = state.config.settings.switching
      .includeSharedAppsInWindowSwitcher

    // Workspace-local Floating/Leave As Is assignments join only when
    // uncomposed: a borrowed workspace's non-tiled assignments are not part of
    // its borrowed block. Shared Apps are already visible across the whole
    // composition, so the default policy adds their non-tiled windows
    // back to the switcher; shared tiled windows are already in the BSP trees.
    let isComposed = composition != nil
    func keysOnDisplay(_ keys: [WindowKey]) -> [WindowKey] {
      // AX lists commonly move the newly focused window to the front. Keep
      // each app's cycle order stable so repeated presses can leave that app.
      var bundleOrder = [String: Int]()
      for key in keys where bundleOrder[key.bundleId] == nil {
        bundleOrder[key.bundleId] = bundleOrder.count
      }
      let orderedKeys = keys.sorted {
        (bundleOrder[$0.bundleId]!, $0.pid, $0.windowID)
          < (bundleOrder[$1.bundleId]!, $1.pid, $1.windowID)
      }
      guard let display else { return orderedKeys }
      let onScreenFrames = cachedOnScreenFrames
        ?? windowSnapshot.onScreenWindowFrames()
      cachedOnScreenFrames = onScreenFrames
      let workArea = displays.workArea(display)
      return orderedKeys.filter { key in
        guard let frame = onScreenFrames[key.windowID] else { return false }
        return workArea.contains(CGPoint(x: frame.midX, y: frame.midY))
      }
    }

    if !isComposed {
      let floatingBundles = Self.floatingBundleIds(
        state: state,
        workspaceIDs: [workspaceId],
      )
      if !floatingBundles.isEmpty {
        allWindows += keysOnDisplay(
          windowSnapshot.cachedKeys(floatingBundles, false)
        )
      }
      let unmanagedBundles = Self.unmanagedBundleIds(
        state: state,
        workspaceIDs: [workspaceId],
      )
      if !unmanagedBundles.isEmpty {
        allWindows += keysOnDisplay(
          windowSnapshot.cachedKeys(unmanagedBundles, false)
        )
      }
    } else if includesSharedApps {
      // Match the uncomposed ordering: floating first, then unmanaged.
      let sharedNonTiledBundles = Self.floatingBundleIds(
        state: state,
        workspaceIDs: [],
      ) + Self.unmanagedBundleIds(
        state: state,
        workspaceIDs: [],
      )
      if !sharedNonTiledBundles.isEmpty, display != nil {
        let sharedWindows = windowSnapshot.cachedKeys(
          sharedNonTiledBundles,
          false,
        )
        if !sharedWindows.isEmpty {
          allWindows += keysOnDisplay(sharedWindows)
        }
      }
    }
    if !includesSharedApps {
      allWindows.removeAll { sharedBundleIds.contains($0.bundleId) }
    }
    var seenWindows = Set<WindowKey>()
    allWindows.removeAll {
      overlayAwareness.isBackgroundedProcess($0.pid)
        || !seenWindows.insert($0).inserted
    }
    guard !allWindows.isEmpty else { return nil }

    if !holdModifiers.isEmpty {
      let live = Set(allWindows)
      let context = composition?.host ?? workspaceId
      let recent = (state.windowSwitcherMRU[context] ?? [])
        + workspaceIds.filter { $0 != context }.flatMap { state.windowSwitcherMRU[$0] ?? [] }
      let candidates = sessionOrder
        ?? ((key.map { [$0] } ?? []) + recent + allWindows)
      var seen = Set<WindowKey>()
      allWindows = candidates.filter { live.contains($0) && seen.insert($0).inserted }
      guard !allWindows.isEmpty else { return nil }
    }

    let byWindow = state.config.settings.switching.cycleSameAppWindows
    var ordered = allWindows
    if !byWindow {
      var seenApps = Set<String>()
      ordered = allWindows.filter { seenApps.insert($0.bundleId).inserted }
    }
    let focusedWindowIsInScope = key.map(allWindows.contains) ?? false
    let currentIndex: Int? =
      if focusedWindowIsInScope, let key {
        byWindow
          ? ordered.firstIndex(of: key)
          : ordered.firstIndex { $0.bundleId == key.bundleId }
      } else {
        nil
      }
    guard ordered.count > 1 || currentIndex == nil else { return nil }

    let count = ordered.count
    let step = direction == .next ? 1 : -1
    // The focused key can be a Shared App deliberately excluded by the option.
    // Enter the remaining order from its directional edge instead of
    // treating both directions as though they started before index zero.
    let index = currentIndex ?? (direction == .next ? -1 : 0)
    var target = ordered[((index + step) % count + count) % count]

    // App-level cycle lands on that app's most-recently-focused window rather
    // than whichever representative happened to appear first in the tree.
    if !byWindow, holdModifiers.isEmpty {
      let targetOwner = state.workspaceOwning(target) ?? workspaceId
      let mru = state.mruWindows[targetOwner] ?? []
      let live = Set(allWindows)
      if
        let recent = mru.first(where: {
          $0.bundleId == target.bundleId && live.contains($0)
        })
      {
        target = recent
      }
    }
    guard key.map({ target != $0 }) ?? true else { return nil }

    let sourceDescription = key.map {
      "\($0.bundleId)#\($0.windowID)"
    } ?? "none"
    debugLog.log(
      "BSP",
      "cycle \(direction) \(sourceDescription) "
        + "→ \(target.bundleId)#\(target.windowID) "
        + "display=\(display?.name ?? "nil") workspace=\(workspaceId) "
        + "candidates=\(ordered.map { "\($0.bundleId)#\($0.windowID)" })",
    )
    let targetWorkspaceId = state.workspaceOwning(target) ?? workspaceId
    return State.WindowCycleSession(
      workspaceId: targetWorkspaceId,
      windows: ordered,
      selected: target,
      focusedWindow: focusedWindow ?? key,
      byWindow: byWindow,
      display: display ?? tilingContext(for: targetWorkspaceId, state: state).display,
      holdModifiers: holdModifiers,
      isHUDVisible: false,
      onScreenFrames: onScreenFrames,
    )
  }

  private func commitWindowCycle(
    _ cycle: State.WindowCycleSession,
    state: State,
  ) -> Effect<Action> {
    let settings = state.config.settings
    let observedMinimums = state.observedMinimumSizes
    let windowActionOrder = state.windowActionOrder
    let target = cycle.selected
    let shouldWarp = settings.focus.mouseFollowsFocus
    let tree = state.tilingTrees[cycle.workspaceId]
    let zoomed = state.fullscreenZoomed[cycle.workspaceId] ?? []
    let targetRect = tilingContext(for: cycle.workspaceId, state: state).rect
    return .run { [mouse, focusManager, windowSnapshot, overlayAwareness] _ in
      guard !overlayAwareness.isBackgroundedProcess(target.pid) else { return }
      await focusManager.focusWindow(target)
      if shouldWarp, !Task.isCancelled {
        let tiledFrame = Self.computeFrames(
          tree: tree,
          settings: settings,
          targetRect: targetRect,
          fullscreenZoomed: zoomed,
          observedMinimumSizes: observedMinimums,
          windowActionOrder: windowActionOrder,
        )[target]
        // Floating, Shared floating, and Ignore-mode windows intentionally
        // live outside the BSP tree. Once focus has handed back the real
        // window, read its visible frame so MFF follows cycling there too.
        let targetFrame: CGRect? =
          if let tiledFrame {
            tiledFrame
          } else {
            await windowSnapshot.visibleWindowFrameOffMain(target)
          }
        if let rect = targetFrame, !Task.isCancelled {
          mouse.warp(CGPoint(x: rect.midX, y: rect.midY))
        }
      }
    }
  }

  private func finishWindowCycle(
    _ cycle: State.WindowCycleSession,
    commit: Bool,
    state: inout State,
  ) -> Effect<Action> {
    state.windowCycleSession = nil
    state.pendingWindowCycleDisplay = nil
    var effects: [Effect<Action>] = [
      .cancel(id: CancelID.windowCycleHUDDelay),
      .cancel(id: CancelID.windowCycleModifier),
    ]
    if commit {
      effects.append(commitWindowCycle(cycle, state: state))
    }
    if cycle.isHUDVisible {
      effects.append(
        .run { [workspaceHUD, display = cycle.display] _ in
          await workspaceHUD.dismissWindowSwitcher(display)
        }
      )
    }
    return .merge(effects)
  }

  private func showWindowCycleHUD(
    _ cycle: State.WindowCycleSession,
    autoDismissAfterMs: Int?,
    state: State,
  ) -> Effect<Action> {
    let indicators = windowSwitcherIndicators(cycle, state: state)
    return .run { [workspaceHUD] _ in
      await workspaceHUD.showWindowSwitcher(
        cycle.windows,
        cycle.selected,
        cycle.byWindow,
        indicators,
        autoDismissAfterMs,
        cycle.display,
      )
    }
  }

  private func completeCLIActivationIfSettled(state: inout State) -> Effect<Action> {
    if let request = state.pendingCLIActivation {
      debugLog.log(
        "CLIActivation",
        "check target=\(String(describing: request.target)) "
          + "activating=\(state.isActivating) queued=\(state.pendingDisplayRestores.count) "
          + "final=\(state.focusWorkspaceOnRestore?.uuidString ?? "nil") "
          + "managed=\(state.pendingManagedDesktopActivation != nil) "
          + "reinvoke=\(state.pendingReinvocationCheck != nil) "
          + "displaced=\(state.displacedAppWorkspaces.count) "
          + "active=\(state.activeWorkspacesByDisplay.values.map(\.uuidString))",
      )
    }
    guard
      let request = state.pendingCLIActivation,
      state.pendingManagedDesktopActivation == nil,
      state.pendingReinvocationCheck == nil,
      !state.isActivating,
      state.pendingDisplayRestores.isEmpty,
      // A source-presence check can still enqueue a background display refill.
      state.displacedAppWorkspaces.isEmpty,
      // A queued chain removes its final assignment before `restoreDisplay`
      // starts the activation. Keep this marker as the ownership hand-off so
      // the outer CLI effect cannot mistake that brief gap for completion.
      state.focusWorkspaceOnRestore == nil
    else { return .none }

    let error: String? =
      switch request.target {
      case .profile(let id):
        if !state.config.profiles.contains(where: { $0.id == id }) {
          "The requested profile no longer exists"
        } else if state.config.activeProfile?.id == id {
          nil
        } else {
          "Profile activation completed on a different profile"
        }

      case .workspace(let id):
        if state.config.profileId(owning: id) == nil {
          "The requested workspace no longer exists"
        } else if state.activeWorkspacesByDisplay.values.contains(id) {
          nil
        } else {
          "Workspace activation finished without making the workspace active"
        }
      }
    debugLog.log(
      "CLIActivation",
      "complete target=\(String(describing: request.target)) error=\(error ?? "nil")",
    )
    return completeCLIActivation(error: error, state: &state)
  }

  private func windowSwitcherIndicators(
    _ cycle: State.WindowCycleSession,
    state: State,
  ) -> [WindowKey: WindowSwitcherIndicators] {
    let composition = state.composition(on: cycle.display)
    let workspaceIds = Set(
      composition.map { [$0.host] + $0.borrowed.map(\.workspace) }
        ?? [cycle.workspaceId]
    )
    let floatingBundleIds = Set(Self.floatingBundleIds(
      state: state,
      workspaceIDs: workspaceIds,
    ))
    let sharedBundleIds = Set(state.config.sharedApps.map(\.bundleIdentifier))
    let borrowedWorkspaceIds = Set(composition?.borrowed.map(\.workspace) ?? [])
    let fullscreenKeys = workspaceIds.reduce(into: Set<WindowKey>()) {
      $0.formUnion(state.fullscreenZoomed[$1] ?? [])
    }
    let stackedColors = Self.stackedWindowColors(in: workspaceIds, state: state)
    let stackedColorsByApp = Dictionary(
      stackedColors.sorted { $0.key.windowID < $1.key.windowID }.map { ($0.key.bundleId, $0.value) },
      uniquingKeysWith: { first, _ in first },
    )
    let fullscreenBundleIds = Set(fullscreenKeys.map(\.bundleId))
    let borrowedBundleIds = borrowedWorkspaceIds.reduce(into: Set<String>()) {
      $0.formUnion(state.tilingTrees[$1]?.windows.map(\.bundleId) ?? [])
    }
    var ownerByWindow = [WindowKey: Workspace.ID]()
    for workspaceId in workspaceIds {
      for key in state.tilingTrees[workspaceId]?.windows ?? [] {
        ownerByWindow[key] = workspaceId
      }
    }

    return Dictionary(uniqueKeysWithValues: cycle.windows.map { key in
      let isBorrowed = cycle.byWindow
        ? ownerByWindow[key].map(borrowedWorkspaceIds.contains) == true
        : borrowedBundleIds.contains(key.bundleId)
      let isFullscreen = cycle.byWindow
        ? fullscreenKeys.contains(key)
        : fullscreenBundleIds.contains(key.bundleId)
      return (
        key,
        WindowSwitcherIndicators(
          isFloating: floatingBundleIds.contains(key.bundleId),
          isShared: sharedBundleIds.contains(key.bundleId),
          isBorrowed: isBorrowed,
          isFocused: cycle.focusedWindow.map { focused in
            cycle.windows.contains(focused)
              && (cycle.byWindow
                ? key == focused
                : key.bundleId == focused.bundleId)
          } ?? false,
          isFullscreen: isFullscreen,
          stackColorHex: cycle.byWindow ? stackedColors[key] : stackedColors[key] ?? stackedColorsByApp[key.bundleId],
        ),
      )
    })
  }

  private func resolveFocusedWindowKey(
    _ continuation: @escaping @Sendable (WindowKey) -> Action
  ) -> Effect<Action> {
    .run { [snapshot = windowSnapshot, overlayAwareness, debugLog] send in
      let key = await snapshot.focusedWindowKeyOffMain()
      guard let key else {
        // Silent-drop tell for "the BSP hotkey did nothing".
        debugLog.log("BSP", "no focused window — op dropped")
        return
      }
      guard !overlayAwareness.isBackgroundedProcess(key.pid) else {
        debugLog.log(
          "OverlayAware",
          "ignore focused-key command \(key.bundleId)#\(key.windowID)",
        )
        return
      }
      await send(continuation(key))
    }
  }

  /// Window cycling is scoped by the pointer display, not by global keyboard
  /// focus. A missing or Tatami-owned focused window is therefore an empty
  /// anchor rather than a reason to drop an otherwise valid display surface.
  private func resolveWindowCycleAnchor(
    _ continuation: @escaping @Sendable (WindowKey?, [CGWindowID: CGRect]) -> Action
  ) -> Effect<Action> {
    .run { [snapshot = windowSnapshot, overlayAwareness, debugLog] send in
      let focused = await snapshot.focusedWindowKeyOffMain()
      let anchor: WindowKey? = focused.flatMap { key in
        guard !overlayAwareness.isBackgroundedProcess(key.pid) else {
          debugLog.log(
            "OverlayAware",
            "ignore window-cycle anchor \(key.bundleId)#\(key.windowID)",
          )
          return nil
        }
        return key
      }
      guard !Task.isCancelled else { return }
      // An unavailable census cannot authorize an off-display focus. Resolve
      // the input with no eligible surfaces so a held chord releases its anchor.
      let frames = await snapshot.onScreenWindowFramesOffMain() ?? [:]
      guard !Task.isCancelled else { return }
      await send(continuation(anchor, frames))
    }
  }

  private func validateForegroundWorkWindow(
    bundleId: String,
    pid: pid_t,
    state: inout State,
  ) -> Effect<Action> {
    guard
      let frontmost = windowSnapshot.frontmostApp(),
      frontmost.bundleId == bundleId,
      pid <= 0 || frontmost.pid == pid
    else { return .none }
    if state.isActivating || state.activeActivationGeneration != nil {
      state.pendingForegroundAdoption = true
      return .none
    }
    guard !state.isLayoutSuspended, !state.isRecoveringSystemLayout else { return .none }
    let generation = state.activationGeneration
    let profileID = state.config.activeProfile?.id
    return .run { [windowSnapshot] send in
      guard
        let key = await windowSnapshot.frontmostWorkWindowAsync(bundleId, pid),
        !Task.isCancelled
      else { return }
      await send(.foregroundWorkWindowResolved(key, activationGeneration: generation, profileID: profileID))
    }
    .cancellable(id: CancelID.foregroundAdoption, cancelInFlight: true)
  }

  private func validateDeferredForeground(state: inout State) -> Effect<Action> {
    guard state.pendingForegroundAdoption else { return .none }
    state.pendingForegroundAdoption = false
    guard
      let frontmost = windowSnapshot.frontmostApp(),
      overlayAwareness.isBackgroundedBundle(frontmost.bundleId)
    else { return .none }
    return validateForegroundWorkWindow(bundleId: frontmost.bundleId, pid: frontmost.pid, state: &state)
  }

  private func dismissAssignmentResult(_ id: UUID) -> Effect<Action> {
    .run { [workspaceHUD] _ in await workspaceHUD.dismissConfirmation(id) }
  }

  private func rejectMembershipRequest(_ id: UUID?, state: inout State) -> Effect<Action> {
    guard let id, state.membershipRequestID == id else { return .none }
    state.membershipRequestID = nil
    state.pendingAssignment = nil
    return .cancel(id: CancelID.assignmentConfirmation)
  }

  private func commitMembershipEdit(
    bundleId: String,
    name: String,
    edit: MembershipEdit,
    display: DisplayName?,
    confirmationID: UUID? = nil,
    state: inout State,
  ) -> Effect<Action> {
    let displayName = name.isEmpty ? bundleId : name
    switch edit {
    case .toggleInActiveWorkspace:
      guard let workspaceId = state.primaryActiveWorkspaceID else { return .none }
      var didAdd = false
      state.$config.withLock {
        didAdd = $0.toggleMembership(bundleId: bundleId, name: name, in: workspaceId)
      }
      // Re-activate so the hide/show pass + tree rebuild reflect the
      // new membership. setFocus stays false — the user just used a
      // hotkey, no need to steal focus from whatever they had.
      if didAdd {
        state.tilingTrees[workspaceId] = nil
        state.pendingPrioritizedBundleByWorkspace[workspaceId] = bundleId
      }
      let workspaceName = state.config.activeProfile?
        .workspaces[id: workspaceId]?.name ?? ""
      let hudTitle: LocalizedStringResource = didAdd
        ? "Added \(displayName) → \(workspaceName)"
        : "Removed \(displayName) ← \(workspaceName)"
      let hudIcon = didAdd ? "plus.circle.fill" : "minus.circle.fill"
      return .concatenate(
        hudEffect(
          state,
          \.appMembership,
          hudTitle,
          hudIcon,
          display: display,
          contextID: state.primaryActiveWorkspaceID,
          confirmationID: confirmationID,
        ),
        .send(.activate(workspaceId: workspaceId, setFocus: false)),
      )

    case .toggleFloating:
      guard let workspaceId = state.primaryActiveWorkspaceID else { return .none }
      var nowFloating = false
      state.$config.withLock {
        nowFloating = $0.toggleFloating(bundleId: bundleId, name: name, in: workspaceId)
      }
      // Rebuild the tree so the window drops out of / back into the layout.
      state.tilingTrees[workspaceId] = nil
      if !nowFloating {
        state.pendingPrioritizedBundleByWorkspace[workspaceId] = bundleId
      }
      let hudTitle: LocalizedStringResource = nowFloating
        ? "Floating: \(displayName)"
        : "Tiled: \(displayName)"
      // Different glyphs for the two states so the HUD reads at a
      // glance — open frame for floating, filled stack for tiled.
      let hudIcon = nowFloating ? "rectangle.dashed" : "square.stack.3d.up.fill"
      // Un-floating keeps the workspace assignment — hint at the
      // membership shortcut for users who meant "take it out entirely".
      let hudHint: LocalizedStringResource? = nowFloating
        ? nil
        : state.config.settings.shortcuts.toggleFocusedAppInActiveWorkspace.map { key in
          "Still in this workspace — \(key.symbols) removes it"
        }
      return .concatenate(
        hudEffect(
          state,
          \.floating,
          hudTitle,
          hudIcon,
          subtitle: hudHint,
          display: display,
          contextID: state.primaryActiveWorkspaceID,
          confirmationID: confirmationID,
        ),
        .send(.activate(workspaceId: workspaceId, setFocus: false)),
      )

    case .toggleSharedFloating:
      var nowFloating = false
      state.$config.withLock {
        nowFloating = $0.toggleSharedFloating(bundleId: bundleId, name: name)
      }
      let hudTitle: LocalizedStringResource = nowFloating
        ? "Shared Floating: \(displayName)"
        : "Shared Tiled: \(displayName)"
      let hudIcon = nowFloating ? "rectangle.dashed" : "square.stack.3d.up.fill"
      // Un-floating keeps the app shared (tiled everywhere) — hint at
      // the membership shortcut for users who meant "take it out of Shared".
      let hudHint: LocalizedStringResource? = nowFloating
        ? nil
        : state.config.settings.shortcuts.toggleAppInSharedApps.map { key in
          "Still in Shared Apps — \(key.symbols) removes it"
        }
      let hud = hudEffect(
        state,
        \.floating,
        hudTitle,
        hudIcon,
        subtitle: hudHint,
        display: display,
        contextID: state.primaryActiveWorkspaceID,
        confirmationID: confirmationID,
      )
      guard let workspaceId = state.primaryActiveWorkspaceID else { return hud }
      state.tilingTrees[workspaceId] = nil
      if !nowFloating {
        state.pendingPrioritizedBundleByWorkspace[workspaceId] = bundleId
      }
      return .concatenate(
        hud,
        .send(.activate(workspaceId: workspaceId, setFocus: false)),
      )

    case .toggleShared:
      var didAdd = false
      state.$config.withLock {
        didAdd = $0.toggleSharedMembership(bundleId: bundleId, name: name)
      }
      let hudTitle: LocalizedStringResource = didAdd
        ? "Added \(displayName) → Shared Apps"
        : "Removed \(displayName) ← Shared Apps"
      let hudIcon = didAdd ? "plus.circle.fill" : "minus.circle.fill"
      let hud = hudEffect(
        state,
        \.appMembership,
        hudTitle,
        hudIcon,
        display: display,
        contextID: state.primaryActiveWorkspaceID,
        confirmationID: confirmationID,
      )
      guard let workspaceId = state.primaryActiveWorkspaceID else { return hud }
      state.tilingTrees[workspaceId] = nil
      if didAdd {
        state.pendingPrioritizedBundleByWorkspace[workspaceId] = bundleId
      }
      return .concatenate(
        hud,
        .send(.activate(workspaceId: workspaceId, setFocus: false)),
      )

    case .move(let workspaceId, _),
         .assign(let workspaceId):
      return commitAssignment(
        bundleID: bundleId,
        name: name,
        workspaceID: workspaceId,
        display: display,
        confirmationID: confirmationID,
        moving: {
          if case .move = edit {
            return true
          }
          return false
        }(),
        state: &state,
      )
    }
  }

  private func commitAssignment(
    bundleID: String,
    name: String,
    workspaceID: Workspace.ID,
    display: DisplayName?,
    confirmationID: UUID?,
    moving: Bool,
    state: inout State,
  ) -> Effect<Action> {
    guard let owner = state.config.profileId(owning: workspaceID) else { return .none }
    guard !moving || owner == state.config.activeProfile?.id else { return .none }
    state.$config.withLock {
      if moving {
        $0.moveApp(bundleId: bundleID, name: name, to: workspaceID)
      } else {
        $0.assignApp(bundleId: bundleID, name: name, to: workspaceID)
      }
    }
    state.tilingTrees[workspaceID] = nil
    state.pendingPrioritizedBundleByWorkspace[workspaceID] = bundleID
    let appName = name.isEmpty ? bundleID : name
    let workspaceName = state.config.workspace(id: workspaceID)?.name ?? ""
    let title: LocalizedStringResource = moving
      ? "Moved \(appName) → \(workspaceName)"
      : "Added \(appName) → \(workspaceName)"
    let completion = hudEffect(
      state,
      \.appMembership,
      title,
      moving ? "checkmark.rectangle.stack" : "checkmark.circle.fill",
      display: display,
      contextID: workspaceID,
      confirmationID: confirmationID,
    )
    let activation: Effect<Action> = owner != state.config.activeProfile?.id
      ? .send(.delegate(.profileSwitchRequested(owner, focus: workspaceID, interactionDisplay: display)))
      : .send(.activate(workspaceId: workspaceID, setFocus: true, interactionDisplay: display))
    return .concatenate(completion, activation)
  }

  private func resolveFrontmostApp(
    onFailure: @escaping @Sendable () -> Action,
    _ continuation: @escaping @Sendable (
      _ bundleId: String,
      _ name: String,
      _ pid: pid_t,
    ) -> Action,
  ) -> Effect<Action> {
    .run { [snapshot = windowSnapshot, overlayAwareness, debugLog] send in
      let resolved = await snapshot.frontmostAppOffMain()
      guard let resolved else {
        debugLog.log("App", "no frontmost app — membership edit dropped")
        await send(onFailure())
        return
      }
      guard !overlayAwareness.isBackgroundedProcess(resolved.pid) else {
        await send(onFailure())
        debugLog.log(
          "OverlayAware",
          "ignore frontmost membership command \(resolved.bundleId) pid=\(resolved.pid)",
        )
        return
      }
      await send(continuation(resolved.bundleId, resolved.name, resolved.pid))
    }
  }

  private func applyBSPOp(
    windowKey: WindowKey,
    op: BSPOp,
    state: inout State,
  ) -> Effect<Action> {
    guard !overlayAwareness.isBackgroundedProcess(windowKey.pid) else { return .none }
    // A delayed focus reply must never rebuild another workspace's tree.
    // Balance and Reset require a live tile, including in a borrowed block.
    let owner = op == .balance || op == .resetLayout
      ? state.workspaceContaining(windowKey)
      : state.workspaceOwning(windowKey) ?? state.primaryActiveWorkspaceID
    // Resolve to the block that owns the focused window — the borrowed
    // workspace when composed, else the single active one. Every mutation
    // runs on this one tree, so directional ops can't cross the boundary.
    guard
      let workspaceId = owner,
      let workspace = state.config.activeProfile?
        .workspaces[id: workspaceId],
      var tree = state.tilingTrees[workspaceId]
    else {
      debugLog.log(
        "BSP",
        "\(String(describing: op)) \(windowKey.bundleId)#\(windowKey.windowID): "
          + "no active workspace/tree",
      )
      return .none
    }
    debugLog.log(
      "BSP",
      "\(String(describing: op)) \(windowKey.bundleId)#\(windowKey.windowID)",
    )

    let settings = state.config.settings
    let minimumSize = state.minimumSizeLookup()
    let overflowPriority = state.overflowPriorityLookup()
    // The block's geometry: a composition sub-rect when composed, else the
    // workspace's full work area. (Display is re-derived in `flushLayout`.)
    let (_, workArea) = tilingContext(for: workspaceId, state: state)
    let gap = CGFloat(settings.layout.gapInner)
    // Ops with no obvious visual cue of their own attach a HUD here.
    var hud = Effect<Action>.none
    // Ops that move the focused window, or resize it to a whole new region,
    // should carry the cursor with them under mouse-follows-focus — the
    // directional *focus* paths already warp, but these change the focused
    // window's own frame and used to leave the cursor behind on the tile the
    // window no longer occupies. `resize` and `balance` deliberately stay out:
    // re-centering on every keystroke of a held-down resize fights the user
    // more than it helps.
    var warpFocused = false

    switch op {
    case .swap(let direction):
      let updated = tree.applyingDirectionalSwap(
        window: windowKey,
        direction: direction,
        in: workArea,
        gap: gap,
        focusOrder: tree.windows,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )
      guard updated != tree else { return .none }
      tree = updated
      state.recordWindowAction(windowKey)
      warpFocused = true

    case .resize(let direction, let delta):
      // Grow/shrink the focused window along the axis implied by the
      // direction. `resizing` walks to the nearest ancestor whose split
      // matches that axis and flips the sign by side, so a positive delta
      // always grows the focused window — including when it sits on the
      // east/south edge. (The previous fence-based path returned nil at the
      // edge, which made grow/shrink a no-op for edge windows.)
      tree = tree.resizing(
        window: windowKey,
        direction: direction,
        delta: delta,
        in: workArea,
        gap: gap,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )

    case .resizeFocused(let delta):
      tree = tree.resizing(
        window: windowKey,
        delta: delta,
        in: workArea,
        gap: gap,
        minimumSize: minimumSize,
        overflowPriority: overflowPriority,
      )

    case .toggleOrientation:
      let updated = tree.togglingSplit(
        at: windowKey,
        excluding: state.fullscreenZoomed[workspaceId] ?? [],
      )
      guard updated != tree else {
        debugLog.log("BSP", "toggleOrientation: no visible split for \(windowKey.bundleId)#\(windowKey.windowID)")
        return .none
      }
      tree = updated
      // Flipping the split axis rebuilds the focused window's frame from a
      // different geometry, not a nudge of the current one.
      warpFocused = true

    case .toggleZoomFullscreen:
      // Tatami-specific multi-window fullscreen. Track in workspace
      // state; the tree itself is untouched. computeFrames trims
      // these windows out and overlays them on the work area.
      var set = state.fullscreenZoomed[workspaceId] ?? []
      let zoomingIn = !set.contains(windowKey)
      if zoomingIn {
        set.insert(windowKey)
      } else {
        set.remove(windowKey)
      }
      state.fullscreenZoomed[workspaceId] = set.isEmpty ? nil : set
      // Explicit user intent supersedes any cold-start restore still waiting
      // for an absent window occurrence.
      state.unresolvedFullscreenZoomSlots[workspaceId] = nil
      // Zooming in or out replaces the focused window's frame wholesale, so
      // the cursor has to follow in both directions.
      warpFocused = true
      hud = hudEffect(
        state,
        \.fullscreen,
        zoomingIn ? "Fullscreen" : "Exit Fullscreen",
        zoomingIn
          ? "arrow.up.left.and.arrow.down.right"
          : "arrow.down.right.and.arrow.up.left",
      )

    case .balance:
      tree = tree.balanced(excluding: state.fullscreenZoomed[workspaceId] ?? [], in: workArea, gap: gap)
      hud = hudEffect(state, \.layout, "Layout Balanced", "equal.circle")

    case .resetLayout:
      tree = tree.bspBalanced(
        in: workArea,
        gap: gap,
        splitAxis: settings.layout.splitType.bspSplitAxis(),
      )
      hud = hudEffect(state, \.layout, "Layout Reset", "arrow.counterclockwise")
    }

    if op == .balance || op == .resetLayout, tree == state.tilingTrees[workspaceId] {
      // A no-op may still need to correct a native frame. It must not
      // replace a partially restored snapshot with only the present tiles.
      return .merge(flushLayout(workspaceId: workspaceId, state: &state), hud)
    }

    // Only an accepted edit supersedes restoration. A fullscreen window or a
    // lone visible tile has no split to flip and must keep its saved intent.
    state.pendingLayoutRestorations[workspaceId] = nil
    state.layoutRestorationBindings[workspaceId] = nil
    state.unresolvedFullscreenZoomSlots[workspaceId] = nil
    state.pendingCenterWarps[workspaceId] = nil
    state.tilingTrees[workspaceId] = tree
    let zoomed = state.fullscreenZoomed[workspaceId] ?? []
    let followUp = warpFocused
      ? PostLayoutFocus(
        windowKey: windowKey,
        workspaceId: workspaceId,
        shouldFocus: false,
      )
      : nil

    return .concatenate(.cancel(id: CancelID.warp(workspaceId)), .merge(
      // A rapid sequence of tree edits can cancel an older same-app AX batch
      // only after that batch has already written one or more windows. Force
      // the newest complete frame set so it cannot inherit a mixed geometry,
      // and trigger MFF only after those writes finish.
      .concatenate(
        flushLayout(
          workspaceId: workspaceId,
          state: &state,
          forceAllFrames: true,
          followUp: followUp,
        ),
        // AX applies position and size separately. Read marker geometry only
        // after the writer finishes, so a marker never keeps a half-written frame.
        .send(.refreshWindowMarkers),
      ),
      persist(
        tree,
        fullscreenZoomed: zoomed,
        unresolvedFullscreenZoomSlots:
        state.unresolvedFullscreenZoomSlots[workspaceId] ?? [],
        for: workspace,
      ),
      hud,
    ))
  }

}
