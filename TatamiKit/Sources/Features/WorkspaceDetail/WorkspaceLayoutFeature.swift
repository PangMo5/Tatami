// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import CoreGraphics
import Foundation
import Sharing

// MARK: - SelectedTile

/// The tapped tile — target for the toolbar's split-orientation + fullscreen
/// actions. Captured from the leaf so it doesn't depend on tree structure.
public struct SelectedTile: Equatable {
  public init(path: [BSPSide], bundleId: String, liveKey: WindowKey?, occurrence: Int?) {
    self.path = path
    self.bundleId = bundleId
    self.liveKey = liveKey
    self.occurrence = occurrence
  }

  public var path: [BSPSide]
  public var bundleId: String
  public var liveKey: WindowKey?
  /// Slot occurrence of the tile's window (nil when live) — lets the toolbar
  /// fullscreen a specific same-app window in an inactive preview.
  public var occurrence: Int?
}

// MARK: - NonTiledApp

/// A workspace member that isn't tiled — floating (mirrored above the tiles) or
/// ignored (left alone). Shown in a band, not the BSP canvas.
public struct NonTiledApp: Identifiable, Equatable, Sendable {
  public var bundleId: String
  public var name: String
  public var iconPath: String?
  public var mode: LayoutMode
  public var isShared: Bool

  public var id: String {
    bundleId
  }
}

// MARK: - WorkspaceLayoutFeature

/// Owns the layout-preview business logic for one workspace: resolving the
/// render tree, mapping trimmed→full edit paths, and applying edits — to the
/// live tree of the *active* workspace (routed to `WorkspaceActivationFeature`
/// via `delegate`) or to the saved snapshot otherwise. A child of
/// `WorkspaceDetailFeature`; the view is a pure renderer over this store.
@Reducer
public struct WorkspaceLayoutFeature {

  // MARK: Lifecycle

  public init() { }

  // MARK: Public

  /// One immutable render input per state update. Divider and chip drags
  /// reuse the same resolved tree, slot bindings and app metadata.
  public struct Preview: Equatable, Sendable {

    // MARK: Public

    public struct Label: Equatable, Sendable {
      public func text(in titles: [WindowKey: String]) -> String {
        guard let key, let title = titles[key], !title.isEmpty else { return fallback }
        return title
      }

      let key: WindowKey?
      let fallback: String
    }

    public let layout: ResolvedLayout
    public let hidden: Set<String>
    public let nonTiled: [NonTiledApp]
    public let shared: Set<String>
    public let apps: [String: MacApp]
    public let scratchpadEdge: BorrowEdge?
    public let fraction: CGFloat

    /// The geometry owns identity, while the individual text view observes
    /// changing titles. Labels cannot invalidate the encompassing Form.
    public func label(for bundleID: String, liveKey: WindowKey?, slot: SlotID?) -> Label {
      Label(key: liveKey ?? slot.flatMap { bindings[$0] }, fallback: apps[bundleID]?.name ?? bundleID)
    }

    // MARK: Internal

    let bindings: [SlotID: WindowKey]

  }

  @ObservableState
  public struct State: Equatable {

    // MARK: Lifecycle

    public init(workspaceId: Workspace.ID) {
      self.workspaceId = workspaceId
    }

    // MARK: Public

    @Shared(.tatamiConfig) public var config
    public var workspaceId: Workspace.ID

    /// Persisted layout template, loaded on appear; drives the preview when the
    /// workspace isn't active, and edits write back through here.
    public var layoutSnapshot: LayoutSnapshot?
    /// AX titles for the workspace's apps' live windows (disambiguates several
    /// windows of one app), even when the workspace isn't active.
    public var windowTitles = [WindowKey: String]()
    /// Discovery membership is independent of titles: a live untitled window
    /// must still count when projecting saved occurrences into the preview.
    public var windowKeys = Set<WindowKey>()
    /// Bundle ids with a currently-discoverable window. A shared app absent here
    /// is hidden and wouldn't tile on switch, so the preview omits it.
    public var presentBundleIds = Set<String>()
    /// Windowless bundles proved by the current accepted discovery. Unknown
    /// results keep saved slots available rather than retaining stale absence.
    public var emptyBundleIds = Set<String>()
    public var snapshotLoadedFor: Workspace.ID?
    public var windowInfoLoadedFor: Workspace.ID?
    public var windowInfoRequestGeneration: UInt64 = 0

    /// AppFeature synchronizes the selected workspace with the activation subtree.
    public var liveTree: BSPNode<WindowKey>?
    public var liveZoomed = Set<WindowKey>()
    public var liveRestorationBindings = [SlotID: WindowKey]()
    public var isActive = false
    /// A borrowed block is live but can still be activated as its own workspace.
    public var isBorrowed = false

    /// Tapped tile (drives toolbar orientation/fullscreen). Transient drag is
    /// view-local; this survives renders and is cleared by structural edits.
    public var selectedTile: SelectedTile?

    public var workspace: Workspace? {
      config.workspace(id: workspaceId)
    }

    /// Both async preview loads (snapshot + window info) done for this
    /// workspace → render once, settled, instead of flickering through the
    /// load burst. No timer.
    public var previewReady: Bool {
      snapshotLoadedFor == workspaceId && windowInfoLoadedFor == workspaceId
    }

    public var tiledBundleIds: [String] {
      guard let workspace else { return [] }
      return tiledLayoutBundleIds(workspace: workspace, sharedApps: config.sharedApps)
    }

    /// Tiled shared apps with no live window — omitted from the rendered tiles
    /// (kept in the template so edit paths still resolve).
    public var hiddenSharedBundleIds: Set<String> {
      Set(config.sharedApps.filter { $0.layout == .tiled }.map(\.bundleIdentifier))
        .subtracting(presentBundleIds)
    }

    /// Non-tiled members (floating / ignored) shown in the band. Scratchpads
    /// exclude shared apps (they borrow only their own apps into a host).
    public var nonTiledApps: [NonTiledApp] {
      guard let workspace else { return [] }
      var out = [NonTiledApp]()
      for app in workspace.apps where app.layout != .tiled {
        out.append(NonTiledApp(
          bundleId: app.bundleIdentifier,
          name: app.name,
          iconPath: app.iconPath,
          mode: app.layout,
          isShared: false,
        ))
      }
      if workspace.kind != .scratchpad {
        for app in config.sharedApps where app.layout != .tiled {
          out.append(NonTiledApp(
            bundleId: app.bundleIdentifier,
            name: app.name,
            iconPath: app.iconPath,
            mode: app.layout,
            isShared: true,
          ))
        }
      }
      return out
    }

    /// Use activation's retained slot identities, including a surviving second
    /// window after the first closes. Titles and zoom must use this same map.
    public var previewWindowBindings: [SlotID: WindowKey] {
      let retained = liveRestorationBindings.isEmpty
        ? slotToKey(liveTree?.windows ?? [])
        : liveRestorationBindings
      let bindings = layoutSnapshot?.restorationBindings(keys: Array(windowKeys), retaining: retained)
        ?? slotToKey(Array(windowKeys))
      return bindings.filter { windowKeys.contains($0.value) }
    }

    /// The single render + edit source of truth: the live tree when active,
    /// else the saved/synthesized template. The view renders it; the reducer
    /// maps edit paths against it.
    public var resolved: ResolvedLayout? {
      resolution?.layout
    }

    public var preview: Preview? {
      guard let workspace, let (layout, bindings) = resolution else { return nil }
      let sharedApps = config.sharedApps
      let switching = config.settings.switching
      var apps = Dictionary(sharedApps.map { ($0.bundleIdentifier, $0.app) }, uniquingKeysWith: { first, _ in first })
      let shared = Set(apps.keys)
      for assignment in workspace.apps.reversed() {
        var app = assignment.app
        app.iconPath = app.iconPath ?? apps[app.bundleIdentifier]?.iconPath
        apps[app.bundleIdentifier] = app
      }
      return Preview(
        layout: layout,
        hidden: layout.isLive ? [] : hiddenSharedBundleIds,
        nonTiled: nonTiledApps,
        shared: shared,
        apps: apps,
        scratchpadEdge: workspace.kind == .scratchpad ? workspace.borrowEdge ?? switching.borrowDefaultEdge ?? .right : nil,
        fraction: min(0.9, max(0.1, CGFloat(workspace.borrowFraction ?? switching.borrowFraction))),
        bindings: bindings,
      )
    }

    // MARK: Private

    /// Only an active tree is authoritative. It already contains precise
    /// window identities and must not observe template membership, discovery
    /// or restoration state. The inactive path shares its slot map with labels.
    private var resolution: (layout: ResolvedLayout, bindings: [SlotID: WindowKey])? {
      guard let workspace else { return nil }
      if isActive || isBorrowed, let liveTree, !liveTree.windows.isEmpty {
        return (.live(liveTree, zoomed: liveZoomed), [:])
      }
      let bindings = previewWindowBindings
      guard let template = ResolvedLayout.resolveTemplate(
        workspace: workspace,
        sharedApps: config.sharedApps,
        presentBundleIds: presentBundleIds,
        snapshot: layoutSnapshot,
        autoBalance: config.settings.layout.autoBalance,
        availableSlots: Set(bindings.keys),
        emptyBundleIds: emptyBundleIds,
      ) else { return nil }
      return (template, bindings)
    }

  }

  public enum Action {
    case onAppear
    case editorClosed
    // Selection
    case tileTapped(path: [BSPSide], bundleId: String, liveKey: WindowKey?, occurrence: Int?)
    case backgroundTapped

    /// A non-tiled chip's "configure" action — bubble up so the parent reveals
    /// the app's settings (Shared Apps section for shared, else this workspace's
    /// Apps section).
    case revealApp(bundleId: String, isShared: Bool)

    // Structural-edit intents (carry TRIMMED paths; the reducer maps → full)
    case dividerResized(trimmedBranchPath: [BSPSide], ratio: CGFloat)
    case tileMoved(sourceTrimmedPath: [BSPSide], targetTrimmedPath: [BSPSide], zone: DropZone)
    case rotate
    case mirror(axis: BSPSplitAxis)
    case balance
    case resetLayout
    case toggleOrientation
    /// `occurrence` targets a specific same-app window when inactive (the slot's
    /// windowID rank); nil/ignored when live (the exact `liveKey` is used).
    case toggleFullscreen(bundleId: String, liveKey: WindowKey?, occurrence: Int?, zoomIn: Bool)

    // Effect results
    case layoutSnapshotLoaded(workspaceID: Workspace.ID, previous: LayoutSnapshot?, snapshot: LayoutSnapshot?)
    case loadWindowTitles(bundleIds: [String])
    case windowInfoLoaded(
      workspaceId: Workspace.ID,
      generation: UInt64,
      titles: [WindowKey: String],
      present: Set<String>,
      keys: Set<WindowKey> = [],
      empty: Set<String> = [],
    )

    case delegate(Delegate)

    // MARK: Public

    public enum Delegate: Equatable {
      /// Apply a structural op to the *active* workspace's live tree.
      case activeLayoutEdited(workspaceId: Workspace.ID, op: LayoutEditOp)
      /// Toggle fullscreen-zoom on a specific live window of the active workspace.
      case activeFullscreenToggled(windowKey: WindowKey)
      /// Drop the resident in-memory tree so the next activation rebuilds from
      /// the edited snapshot.
      case residentLayoutInvalidated(workspaceId: Workspace.ID)
      /// Reveal an app's settings: `isShared` → the Shared Apps section, else
      /// this workspace's Apps section.
      case revealAppSettings(bundleId: String, isShared: Bool)
    }
  }

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .editorClosed:
        state.windowInfoRequestGeneration &+= 1
        state.windowInfoLoadedFor = nil
        state.snapshotLoadedFor = nil
        return .merge(.cancel(id: CancelID.layoutLoad), .cancel(id: CancelID.windowInfoLoad))

      case .onAppear:
        let id = state.workspaceId
        let previous = state.layoutSnapshot
        return .run { [layoutStore] send in
          let snapshot = await layoutStore.load(id)
          guard !Task.isCancelled else { return }
          await send(.layoutSnapshotLoaded(workspaceID: id, previous: previous, snapshot: snapshot))
        }
        .cancellable(id: CancelID.layoutLoad, cancelInFlight: true)

      case .layoutSnapshotLoaded(let id, let previous, let snapshot):
        guard state.workspaceId == id else { return .none }
        // A local edit made while the read was suspended is newer.
        if state.layoutSnapshot == previous {
          state.layoutSnapshot = snapshot
        }
        state.snapshotLoadedFor = id
        return .none

      case .loadWindowTitles(let bundleIds):
        state.windowInfoRequestGeneration &+= 1
        let generation = state.windowInfoRequestGeneration
        let workspaceId = state.workspaceId
        guard !bundleIds.isEmpty else {
          state.windowTitles = [:]
          state.windowKeys = []
          state.presentBundleIds = []
          state.emptyBundleIds = []
          state.windowInfoLoadedFor = workspaceId
          return .cancel(id: CancelID.windowInfoLoad)
        }
        // Subscribe before the first read. A single effect owns initial and
        // incremental results, so a late snapshot cannot overwrite a newer
        // title, or outlive this particular preview. Results only mutate state.
        return .run { [windowObserver, windowSnapshot] send in
          let requested = Set(bundleIds)
          let updates = windowObserver.previewUpdates(requested)
          var info = PreviewWindowInfo()
          var changes = WindowPreviewUpdates.Changes(membership: requested)
          while !Task.isCancelled {
            let previous = info
            await info.refresh(changes, orderedBundles: bundleIds, snapshot: windowSnapshot)
            guard !Task.isCancelled else { return }
            if !previous.loaded || previous != info {
              await send(.windowInfoLoaded(
                workspaceId: workspaceId,
                generation: generation,
                titles: info.titles,
                present: Set(info.keys.map(\.bundleId)),
                keys: info.keys,
                empty: info.empty,
              ))
            }
            guard let next = await updates?.next() else { return }
            changes = next
          }
        }
        .cancellable(id: CancelID.windowInfoLoad, cancelInFlight: true)

      case .windowInfoLoaded(let workspaceId, let generation, let titles, let present, let keys, let empty):
        guard
          workspaceId == state.workspaceId,
          generation == state.windowInfoRequestGeneration
        else { return .none }
        let known = keys.union(titles.keys)
        let absent = empty.subtracting(known.map(\.bundleId))
        if state.windowTitles != titles {
          state.windowTitles = titles
        }
        if state.windowKeys != known {
          state.windowKeys = known
        }
        if state.emptyBundleIds != absent {
          state.emptyBundleIds = absent
        }
        if state.presentBundleIds != present {
          state.presentBundleIds = present
        }
        if state.windowInfoLoadedFor != workspaceId {
          state.windowInfoLoadedFor = workspaceId
        }
        return .none

      case .tileTapped(let path, let bundleId, let liveKey, let occurrence):
        state.selectedTile = state.selectedTile?.path == path
          ? nil
          : SelectedTile(path: path, bundleId: bundleId, liveKey: liveKey, occurrence: occurrence)
        return .none

      case .backgroundTapped:
        state.selectedTile = nil
        return .none

      case .revealApp(let bundleId, let isShared):
        return .send(.delegate(.revealAppSettings(bundleId: bundleId, isShared: isShared)))

      case .dividerResized(let trimmedBranchPath, let ratio):
        guard
          let full = state.resolved?.fullBranchPath(
            trimmedBranchPath: trimmedBranchPath,
            hidden: state.hiddenSharedBundleIds,
          )
        else { return .none }
        return route(.setRatio(path: full, ratio: ratio), state: &state)

      case .tileMoved(let source, let target, let zone):
        let hidden = state.hiddenSharedBundleIds
        guard
          let sourceFull = state.resolved?.fullLeafPath(trimmedLeafPath: source, hidden: hidden),
          let targetFull = state.resolved?.fullLeafPath(trimmedLeafPath: target, hidden: hidden)
        else { return .none }
        state.selectedTile = nil
        return route(.relocate(source: sourceFull, target: targetFull, zone: zone), state: &state)

      case .rotate:
        state.selectedTile = nil
        return route(.rotate(degrees: 90), state: &state)

      case .mirror(let axis):
        state.selectedTile = nil
        return route(.mirror(axis: axis), state: &state)

      case .balance:
        state.selectedTile = nil
        return route(.balance, state: &state)

      case .resetLayout:
        state.selectedTile = nil
        return route(.resetLayout, state: &state)

      case .toggleOrientation:
        guard
          let sel = state.selectedTile,
          !sel.path.isEmpty,
          let full = state.resolved?.fullBranchPath(
            trimmedBranchPath: Array(sel.path.dropLast()),
            hidden: state.hiddenSharedBundleIds,
          )
        else { return .none }
        state.selectedTile = nil
        return route(.toggleOrientation(branchPath: full), state: &state)

      case .toggleFullscreen(let bundleId, let liveKey, let occurrence, let zoomIn):
        state.selectedTile = nil
        // Active: per-window toggle against the live tree (state decides in/out).
        if state.resolved?.isLive == true, let key = liveKey {
          return .send(.delegate(.activeFullscreenToggled(windowKey: key)))
        }
        let slot = SlotID(bundleId: bundleId, occurrence: occurrence ?? 0)
        return toggleInactiveFullscreen(slot: slot, zoomIn: zoomIn, state: &state)

      case .delegate:
        return .none
      }
    }
  }

  // MARK: Internal

  @Dependency(\.layoutStore) var layoutStore
  @Dependency(\.displays) var displays
  @Dependency(\.windowSnapshot) var windowSnapshot
  @Dependency(\.windowObserver) var windowObserver

  // MARK: Private

  private enum CancelID { case layoutLoad, windowInfoLoad }

  /// Apply a structural op: active → delegate to activation; inactive → edit the
  /// snapshot, persist, and invalidate the stale resident tree.
  private func route(_ op: LayoutEditOp, state: inout State) -> Effect<Action> {
    let id = state.workspaceId
    if state.resolved?.isLive == true {
      return .send(.delegate(.activeLayoutEdited(workspaceId: id, op: op)))
    }
    guard
      let workspace = state.workspace,
      let template = previewLayoutTemplate(
        snapshot: state.layoutSnapshot?.tree,
        workspace: workspace,
        sharedApps: state.config.sharedApps,
        presentBundleIds: state.presentBundleIds,
        availableSlots: Set(state.previewWindowBindings.keys),
        emptyBundleIds: state.emptyBundleIds,
      )
    else { return .none }
    // `SlotID` leaves are unique, so the op applies directly — a same-app swap
    // now produces a distinct tree (and persists) instead of collapsing to a
    // no-op the way a bundle-id template did.
    let newTemplate: BSPNode<SlotID>
    switch op {
    case .balance,
         .resetLayout:
      let hidden = state.hiddenSharedBundleIds
      let excluded = Set(state.layoutSnapshot?.fullscreenZoomedSlots ?? [])
        .union(template.windows.filter { hidden.contains($0.bundleId) })
      let settings = state.config.settings
      let display = workspace.displayHint ?? displays.current()
      let outer = CGFloat(settings.layout.gapOuter)
      let gap = CGFloat(settings.layout.gapInner)
      var area = displays.workArea(display).insetBy(dx: outer, dy: outer)
      if workspace.kind == .scratchpad {
        let edge = workspace.borrowEdge ?? settings.switching.borrowDefaultEdge ?? .right
        let fraction = CGFloat(workspace.borrowFraction ?? settings.switching.borrowFraction)
        area = edge.regions(in: area, fraction: fraction, gap: gap).borrower
      }
      newTemplate = template.applying(
        op,
        in: area,
        gap: gap,
        splitAxis: settings.layout.splitType.bspSplitAxis(),
        excluding: excluded,
      )

    default:
      newTemplate = template.applying(op)
    }
    guard newTemplate != template else { return .none }
    let snapshot = LayoutSnapshot(
      tree: newTemplate,
      fullscreenZoomedSlots: state.layoutSnapshot?.fullscreenZoomedSlots ?? [],
    )
    state.layoutSnapshot = snapshot
    return .merge(
      .run { [writer = layoutStore.writer(for: [id])] _ in await writer.save(id, snapshot) },
      .send(.delegate(.residentLayoutInvalidated(workspaceId: id))),
    )
  }

  private func toggleInactiveFullscreen(
    slot: SlotID,
    zoomIn: Bool,
    state: inout State,
  ) -> Effect<Action> {
    let id = state.workspaceId
    guard
      let workspace = state.workspace,
      let template = previewLayoutTemplate(
        snapshot: state.layoutSnapshot?.tree,
        workspace: workspace,
        sharedApps: state.config.sharedApps,
        presentBundleIds: state.presentBundleIds,
        availableSlots: Set(state.previewWindowBindings.keys),
        emptyBundleIds: state.emptyBundleIds,
      )
    else { return .none }
    var zoomed = Set(state.layoutSnapshot?.fullscreenZoomedSlots ?? [])
    if zoomIn {
      // Only zoom a slot the layout actually holds.
      guard template.windows.contains(slot) else { return .none }
      zoomed.insert(slot)
    } else {
      guard zoomed.remove(slot) != nil else { return .none }
    }
    let sortedZoom = zoomed.sorted { ($0.bundleId, $0.occurrence) < ($1.bundleId, $1.occurrence) }
    let snapshot = LayoutSnapshot(tree: template, fullscreenZoomedSlots: sortedZoom)
    state.layoutSnapshot = snapshot
    return .merge(
      .run { [writer = layoutStore.writer(for: [id])] _ in await writer.save(id, snapshot) },
      .send(.delegate(.residentLayoutInvalidated(workspaceId: id))),
    )
  }

}

// MARK: - PreviewWindowInfo

/// Preview-local AX evidence, never shared across workspaces or sessions.
private struct PreviewWindowInfo: Equatable {
  var loaded = false
  var keys = Set<WindowKey>()
  var titles = [WindowKey: String]()
  var empty = Set<String>()

  mutating func refresh(
    _ changes: WindowPreviewUpdates.Changes,
    orderedBundles: [String],
    snapshot: WindowSnapshotClient,
  ) async {
    var discover = changes.membership
    for (bundleID, key) in changes.identities where !keys.contains(key) {
      discover.insert(bundleID)
    }
    // Focus on a known window is not a title invalidation. Unknown AX
    // identity (including a replaced tab) must re-establish membership first.
    var affected = changes.titles.subtracting(discover)
    if !discover.isEmpty {
      let result = await snapshot.discoverCapabilitiesOffMain(orderedBundles.filter(discover.contains))
      guard !Task.isCancelled else { return }
      let classified = Set(result.resizableKeys.map(\.bundleId))
      let observed = classified
        .union(result.movableKeys.map(\.bundleId))
        .union(result.unclassifiedKeys.map(\.bundleId))
        .union(result.emptyBundleIds)
      // A failed scan with no evidence cannot retire the previous keys or
      // their titles. Explicit emptiness remains authoritative.
      let confirmed = discover.intersection(observed)
      affected.formUnion(confirmed)
      keys = keys.filter { !confirmed.contains($0.bundleId) }
      keys.formUnion(result.resizableKeys.filter { confirmed.contains($0.bundleId) })
      // A temporarily unclassified surface bounds saved occurrences without
      // entering the runtime's tiling or focus cache.
      keys.formUnion(result.unclassifiedKeys.filter { confirmed.contains($0.bundleId) && !classified.contains($0.bundleId) })
      empty.subtract(discover)
      empty.formUnion(result.emptyBundleIds.intersection(discover))
    }
    loaded = true
    guard !affected.isEmpty else { return }
    let targets = keys.filter { affected.contains($0.bundleId) }.sorted { $0.windowID < $1.windowID }
    let refreshed = targets.isEmpty ? [:] : await snapshot.windowTitlesOffMain(targets)
    titles = titles.filter { !affected.contains($0.key.bundleId) }
    titles.merge(refreshed, uniquingKeysWith: { _, new in new })
  }
}
