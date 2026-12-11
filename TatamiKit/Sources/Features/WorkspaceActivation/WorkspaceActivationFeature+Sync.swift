// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import ComposableArchitecture
import Foundation
import OrderedCollections

extension WorkspaceActivationFeature {

  // MARK: Internal

  /// Assign each shared tile to exactly one physical display. Usable layout
  /// areas cannot classify ownership: a window may straddle screens, cover a
  /// Dock, or retain coordinates from a disconnected/rotated monitor.
  static func scopedWindowKeys(
    _ keys: [WindowKey],
    sharedTiledBundleIds: Set<String>,
    existingTargetKeys: Set<WindowKey>,
    protectedKeys: Set<WindowKey>,
    partitionSharedWindows: Bool,
    targetDisplay: DisplayName?,
    displayBounds: [DisplayName: CGRect],
    existingOwners: [WindowKey: DisplayName] = [:],
    explicitOwners: [WindowKey: DisplayName] = [:],
    onScreenWindowIDs: Set<CGWindowID>? = nil,
    windowFrame: (WindowKey) -> CGRect?,
  ) -> [WindowKey] {
    keys.filter { key in
      if partitionSharedWindows, sharedTiledBundleIds.contains(key.bundleId) {
        guard let frame = windowFrame(key), let targetDisplay else {
          return existingTargetKeys.contains(key)
        }
        if let onScreenWindowIDs, !onScreenWindowIDs.contains(key.windowID), !existingTargetKeys.contains(key) {
          // Offscreen geometry inside an attached screen may belong to a
          // hidden window or another native Desktop. It is not a new tile.
          // Only a spatially stranded window needs nearest-screen recovery.
          let intersectsScreen = displayBounds.values.contains { screen in
            let overlap = frame.intersection(screen)
            return !overlap.isNull && overlap.width > 0 && overlap.height > 0
          }
          if intersectsScreen {
            return false
          }
        }
        if
          let explicit = explicitOwners[key],
          displayBounds.keys.contains(where: { $0.matches(explicit) })
        {
          return explicit.matches(targetDisplay)
        }
        let preferred = existingOwners[key] ?? (existingTargetKeys.contains(key) ? targetDisplay : nil)
        guard let owner = WindowDisplayOwnership.owner(of: frame, displays: displayBounds, preferred: preferred)
        else { return existingTargetKeys.contains(key) }
        return owner.matches(targetDisplay)
      }
      return !protectedKeys.contains(key)
    }
  }

  static func windowDisplayOwners(state: State) -> [WindowKey: DisplayName] {
    var owners = [WindowKey: DisplayName]()
    for id in state.visibleWorkspaceIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
      guard let display = state.displayShowing(id) else { continue }
      for key in state.tilingTrees[id]?.windows ?? [] where owners[key] == nil { owners[key] = display }
    }
    return owners
  }

  static func windowScopeDescription(
    keys: [WindowKey],
    accepted: [WindowKey],
    target: DisplayName?,
    bounds: [DisplayName: CGRect],
    owners: [WindowKey: DisplayName],
    explicitOwners: [WindowKey: DisplayName] = [:],
    existingTargetKeys: Set<WindowKey>,
    geometry: WindowPlacementSnapshot?,
  ) -> String {
    let screens = bounds.sorted { ($0.key.uuid ?? $0.key.name) < ($1.key.uuid ?? $1.key.name) }
      .map { "\($0.key.uuid ?? "no-uuid")/\($0.key.name)=\($0.value)" }
    let windows = keys.map { key in
      let frame = geometry?.frames[key]
      let preferred = owners[key] ?? (existingTargetKeys.contains(key) ? target : nil)
      let explicit = explicitOwners[key]
      let owner = explicit ?? frame.flatMap { WindowDisplayOwnership.owner(of: $0, displays: bounds, preferred: preferred) }
      return "\(key.bundleId)#\(key.windowID) frame=\(frame.map(String.init(describing:)) ?? "unavailable") "
        + "onScreen=\(geometry?.onScreenFrames[key.windowID] != nil) owner=\(owner?.name ?? "unknown") "
        + "explicitOwner=\(explicit != nil) scopeAccepted=\(accepted.contains(key)) priorMember=\(existingTargetKeys.contains(key))"
    }
    return "target=\(target?.uuid ?? "no-uuid")/\(target?.name ?? "nil") "
      + "censusAvailable=\(geometry != nil) screens=\(screens) windows=\(windows)"
  }

  /// Pair old/new WindowServer identities from one app while preserving the
  /// logical BSP slot. macOS native tabs are separate CGWindow surfaces: a tab
  /// switch removes one id and exposes another, but it is not a close followed
  /// by an unrelated window insertion.
  static func surfaceReplacements(
    outgoing: [WindowKey],
    incoming: [WindowKey],
    expectedFrames: [WindowKey: CGRect],
    liveFrames: [CGWindowID: CGRect],
  ) -> [WindowKey: WindowKey] {
    guard !outgoing.isEmpty, !incoming.isEmpty else { return [:] }
    var available = incoming
    var replacements = [WindowKey: WindowKey]()
    for old in outgoing {
      let sameProcess = available.indices.filter { available[$0].pid == old.pid }
      guard !sameProcess.isEmpty else { continue }
      let oldFrame = expectedFrames[old]
      let best = sameProcess.min { lhs, rhs in
        let lhsKey = available[lhs]
        let rhsKey = available[rhs]
        func distance(_ key: WindowKey) -> CGFloat {
          guard let oldFrame, let frame = liveFrames[key.windowID] else {
            return .greatestFiniteMagnitude
          }
          let dx = frame.midX - oldFrame.midX
          let dy = frame.midY - oldFrame.midY
          return dx * dx + dy * dy
        }
        let lhsDistance = distance(lhsKey)
        let rhsDistance = distance(rhsKey)
        return lhsDistance == rhsDistance
          ? lhsKey.windowID < rhsKey.windowID
          : lhsDistance < rhsDistance
      }
      guard let best else { continue }
      replacements[old] = available.remove(at: best)
    }
    return replacements
  }

  /// Pure target-rect variant of `computeFrames`. Visibility reconciliation
  /// already owns an exact display/composition rect, so it must not cross the
  /// MainActor-only NSScreen boundary merely to compare surface geometry.
  static func replacementExpectedFrames(
    tree: BSPNode<WindowKey>,
    settings: AppSettings,
    targetRect: CGRect,
    fullscreenZoomed: Set<WindowKey>,
    observedMinimumSizes: ObservedMinimumSizes = ObservedMinimumSizes(),
    windowActionOrder: [WindowKey: UInt64] = [:],
  ) -> [WindowKey: CGRect] {
    tree.presentationFrames(
      in: targetRect,
      gap: CGFloat(settings.layout.gapInner),
      fullscreenZoomed: fullscreenZoomed,
      minimumSize: observedMinimumSizes.minimumSizeLookup(layout: settings.layout),
      overflowPriority: { windowActionOrder[$0] ?? 0 },
    )
  }

  /// Incremental merge. Removes vanished windows (sibling promotes),
  /// inserts new windows at the insertion point. Fresh trees (no
  /// existing) build via `BSPNode.build` (which uses the shallowest-
  /// leaf rule for each new window).
  ///
  /// `focused` is a closure because resolving it costs a live AX round
  /// trip to the frontmost app — which can block for hundreds of ms on a
  /// busy Electron app right after it was raised. It's only consulted
  /// when there are new windows to anchor, so the common steady-state
  /// merge never pays for it.
  static func mergeTree(
    existing: BSPNode<WindowKey>?,
    target: [WindowKey],
    focused: () -> WindowKey?,
    insertionPoint: WindowKey?,
    workArea: CGRect,
    settings: AppSettings,
    grouping: AppWindowGrouping = .init(),
  ) -> BSPNode<WindowKey>? {
    guard !target.isEmpty else { return nil }
    let targetSet = Set(target)
    var tree = existing

    if var current = tree {
      let stale = current.windows.filter { !targetSet.contains($0) }
      for id in stale {
        if let next = current.removing(id) {
          current = next
        } else {
          tree = nil
          break
        }
      }
      if tree != nil {
        tree = current
      }
    }

    let viewSplit = settings.layout.splitType.bspSplitAxis()
    let placement = settings.layout.windowPlacement.bspChild
    tree = grouping.reconcile(tree, in: workArea, settings: settings)

    // Window discovery can arrive in batches. Capture current membership once
    // before inserting each distinct new window.
    var seen = Set(tree?.windows ?? [])
    let newOnes = target.filter { seen.insert($0).inserted }
    guard !newOnes.isEmpty else { return tree }
    let focusedKey = tree == nil ? nil : focused()
    let preferred = tree == nil ? [] : [insertionPoint, focusedKey].compactMap { $0 }
    for id in newOnes {
      guard let current = tree else {
        tree = .leaf(id)
        continue
      }
      let anchor = preferred.first { current.pathTo(window: $0) != nil }
      tree = current.insertingManagedWindow(
        id,
        near: anchor,
        in: workArea,
        splitAxis: viewSplit,
        placement: placement,
        groupForWindow: grouping.group(for:),
      ).tree
    }
    return tree
  }

  /// Keep the desired layout independently of live membership. This never
  /// opens windows; slots apply only when the app or macOS supplies them.
  /// Explicit layout commands end restoration.
  func rememberLayoutForRestoration(
    workspaceId: Workspace.ID,
    tree: BSPNode<WindowKey>,
    state: inout State,
  ) {
    guard state.pendingLayoutRestorations[workspaceId] == nil else { return }
    state.pendingLayoutRestorations[workspaceId] = LayoutSnapshot(
      liveTree: tree,
      fullscreenZoomed: state.fullscreenZoomed[workspaceId] ?? [],
      unresolvedSlots: state.unresolvedFullscreenZoomSlots[workspaceId] ?? [],
    )
    state.layoutRestorationBindings[workspaceId] = slotToKey(tree.windows)
  }

  /// Enter the reducer-owned single-flight/dirty reconciliation path.
  /// No timer or cooperative scheduling guess is involved.
  func requestWindowSync(_ bundleId: String) -> Effect<Action> {
    .send(.syncAppWindows(bundleId: bundleId))
  }

  /// Capture one app's AX window set off the main actor. The reducer guarantees
  /// one in-flight request per bundle and schedules a trailing pass when any
  /// notification arrives during this scan.
  func syncAppWindows(bundleId: String, state: inout State) -> Effect<Action> {
    guard !state.isLayoutSuspended else {
      debugLog.log("Sync", "skip \(bundleId): layout suspended")
      return .none
    }
    guard !state.isTilingPaused else {
      debugLog.log("Sync", "skip \(bundleId): tiling paused")
      return .none
    }
    if MacApp.isTatami(bundleId) {
      return .none
    }
    // performActivate owns the tree during its async build — let it
    // finish, otherwise an incremental sync races it.
    guard !state.isActivating else {
      debugLog.log("Sync", "skip \(bundleId): activation in flight")
      return .none
    }
    if state.windowSyncBundleIdsInFlight.contains(bundleId) {
      state.dirtyWindowSyncBundleIds.insert(bundleId)
      debugLog.log("Sync", "dirty \(bundleId): discovery already in flight")
      return .none
    }
    // Bundle-only AX create/destroy notifications do not identify a window or
    // display. Reconcile every visible owner so a shared/multi-member app split
    // across monitors cannot leave a stale window in the background tree.
    if
      state.drag.windowKey?.bundleId == bundleId,
      state.config.sharedApps.contains(where: { $0.bundleIdentifier == bundleId && $0.layout == .tiled })
    {
      state.pendingWindowSyncBundleIds.insert(bundleId)
      return .none
    }
    let workspaceIds = state.workspacesForSync(bundleId: bundleId).filter { state.canManageWorkspace($0) }
    guard !workspaceIds.isEmpty else {
      debugLog.log("Sync", "skip \(bundleId): no active workspace")
      return .none
    }

    var needsResizableDiscovery = false
    var needsMovableCache = false
    for workspaceId in workspaceIds {
      guard let workspace = state.config.activeProfile?.workspaces[id: workspaceId]
      else { continue }
      let floating = workspace.apps.contains {
        $0.bundleIdentifier == bundleId && $0.layout == .floating
      } || state.config.sharedApps.contains {
        $0.bundleIdentifier == bundleId && $0.layout == .floating
      }
      let unmanaged = workspace.apps.contains {
        $0.bundleIdentifier == bundleId && $0.layout == .unmanaged
      } || state.config.sharedApps.contains {
        $0.bundleIdentifier == bundleId && $0.layout == .unmanaged
      }
      if unmanaged {
        needsMovableCache = true
      } else if !floating {
        needsResizableDiscovery = true
      }
    }

    let needsPlacement = (state.connectedDisplays.count > 1 || state.activeWorkspacesByDisplay.count > 1)
      && state.config.sharedApps.contains { $0.bundleIdentifier == bundleId && $0.layout == .tiled }
    let snapshot = windowSnapshot
    let discoverResizable = needsResizableDiscovery
    let populateMovableCache = needsMovableCache
    state.windowSyncBundleIdsInFlight.insert(bundleId)
    let desktopRevision = state.desktops.revision
    return .run(priority: .high) { [sls] send in
      let initialSpaces = await sls.desktopSpaces()
      let resizableKeys: [WindowKey]?
      switch (discoverResizable, populateMovableCache) {
      case (true, true):
        let capabilities = await snapshot.discoverCapabilitiesOffMain([bundleId])
        resizableKeys = capabilities.resizableKeys

      case (true, false):
        resizableKeys = await snapshot.discoverKeysOffMain([bundleId], true)

      case (false, true):
        _ = await snapshot.discoverKeysOffMain([bundleId], false)
        resizableKeys = nil

      case (false, false):
        // Floating presentation owns its own all-visible-floats discovery.
        resizableKeys = nil
      }
      let geometry: WindowPlacementSnapshot? =
        if needsPlacement {
          await snapshot.placementSnapshotOffMain(resizableKeys ?? [])
        } else {
          WindowPlacementSnapshot(frames: [:], onScreenFrames: await snapshot.onScreenWindowFramesOffMain())
        }
      let desktopSpaces = await sls.desktopSpaces()
      await send(.syncAppWindowsResolved(
        bundleId: bundleId,
        resizableKeys: resizableKeys,
        onScreenFrames: geometry?.onScreenFrames ?? [:],
        placementFrames: geometry?.frames,
        geometryAvailable: geometry != nil,
        desktopObservation: DesktopObservation(
          spaces: desktopSpaces,
          revision: desktopRevision,
          isCoherent: initialSpaces?.displays == desktopSpaces?.displays,
        ),
      ))
    }
  }

  /// Incrementally reconcile one completed worker snapshot into every visible
  /// owner. Insert new windows next to the insertion point, remove vanished
  /// ones, and leave the rest untouched.
  func applySyncedAppWindows(
    bundleId: String,
    resizableKeys: [WindowKey]?,
    onScreenFrames: [CGWindowID: CGRect],
    placementFrames: [WindowKey: CGRect]? = nil,
    state: inout State,
  ) -> Effect<Action> {
    guard
      !state.isLayoutSuspended,
      !state.isTilingPaused,
      !state.isActivating,
      !MacApp.isTatami(bundleId)
    else { return .none }
    if
      state.drag.windowKey?.bundleId == bundleId,
      state.config.sharedApps.contains(where: { $0.bundleIdentifier == bundleId && $0.layout == .tiled })
    {
      state.pendingWindowSyncBundleIds.insert(bundleId)
      return .none
    }
    let workspaceIds = state.workspacesForSync(bundleId: bundleId).filter { state.canManageWorkspace($0) }
    guard !workspaceIds.isEmpty else { return .none }
    var effects = [Effect<Action>]()
    // Shared unmanaged windows have no tree changes to publish. Their fresh
    // movable-window discovery is the membership change for the marker set.
    if
      state.config.settings.marker.sharedEnabled,
      state.config.sharedApps.contains(where: { $0.bundleIdentifier == bundleId && $0.layout == .unmanaged })
    {
      effects.append(refreshMarkers(state: state))
    }
    for workspaceId in workspaceIds {
      // Do not construct or persist a default tree before Borrow has loaded
      // its saved intent. Observer installation can publish a window first.
      let isHydrating = state.borrowHydrationsByDisplay.contains { display, request in
        request.workspaceId == workspaceId
          && state.borrowGenerationByDisplay[display] == request.generation
          && state.compositionsByDisplay[display]?.borrowed.contains(where: { $0.workspace == workspaceId }) == true
      }
      if isHydrating {
        state.pendingWindowSyncBundleIds.insert(bundleId)
        continue
      }
      effects.append(syncAppWindows(
        bundleId: bundleId,
        workspaceId: workspaceId,
        discovered: resizableKeys,
        onScreenFrames: onScreenFrames,
        placementFrames: placementFrames,
        state: &state,
      ))
    }
    // Observer installation emits a synthetic create event after its AX
    // notifications are armed. Even when that reconciliation is a tree no-op,
    // verify presentation once more: the app may have restored its own frame
    // between the initial layout snapshot and observer readiness.
    if
      state.presentationConvergenceWindows.contains(where: {
        $0.bundleId == bundleId
      })
    {
      effects.append(
        .send(.presentationObservationReady(bundleIds: [bundleId]))
      )
    }
    return .merge(effects)
  }

  /// Consume a WindowServer 816 edge as an atomic surface replacement when a
  /// new layer-0 surface from the same process is already occupying the tile's
  /// display. The fast local snapshot keeps native-tab switching immediate;
  /// the normal AX sync still follows as an eligibility/cache verification.
  func replaceInvisibleWindowServerSurface(
    windowID: CGWindowID,
    surfaces suppliedSurfaces: [CGWindowID: WindowServerSurface]? = nil,
    state: inout State,
  ) -> Effect<Action>? {
    guard
      let workspaceId = state.layoutWorkspaceIDs.first(where: { workspaceId in
        state.tilingTrees[workspaceId]?.windows.contains(where: {
          $0.windowID == windowID
        }) == true
      }),
      let tree = state.tilingTrees[workspaceId],
      let outgoing = tree.windows.first(where: { $0.windowID == windowID })
    else { return nil }

    let surfaces = suppliedSurfaces ?? windowSnapshot.onScreenWindowSurfaces()
    let knownWindowIDs = Set(
      state.visibleWorkspaceIDs.flatMap {
        state.tilingTrees[$0]?.windows.map(\.windowID) ?? []
      }
    )
    let (_, targetRect) = tilingContext(for: workspaceId, state: state)
    let expectedFrames = Self.replacementExpectedFrames(
      tree: tree,
      settings: state.config.settings,
      targetRect: targetRect,
      fullscreenZoomed: state.fullscreenZoomed[workspaceId] ?? [],
      observedMinimumSizes: state.observedMinimumSizes,
      windowActionOrder: state.windowActionOrder,
    )
    let expectedFrame = expectedFrames[outgoing]
    let candidates = surfaces.compactMap { windowID, surface -> WindowKey? in
      guard
        surface.ownerPID == outgoing.pid,
        surface.layer == 0,
        !knownWindowIDs.contains(windowID),
        surface.frame.width > 0,
        surface.frame.height > 0,
        targetRect.contains(CGPoint(x: surface.frame.midX, y: surface.frame.midY))
      else { return nil }
      return WindowKey(
        pid: outgoing.pid,
        windowID: windowID,
        bundleId: outgoing.bundleId,
      )
    }
    let replacement = candidates.min { lhs, rhs in
      func distance(_ key: WindowKey) -> CGFloat {
        guard let expectedFrame, let frame = surfaces[key.windowID]?.frame else {
          return .greatestFiniteMagnitude
        }
        let dx = frame.midX - expectedFrame.midX
        let dy = frame.midY - expectedFrame.midY
        return dx * dx + dy * dy
      }
      let lhsDistance = distance(lhs)
      let rhsDistance = distance(rhs)
      return lhsDistance == rhsDistance
        ? lhs.windowID < rhs.windowID
        : lhsDistance < rhsDistance
    }
    guard let replacement else { return nil }

    state.windowServerHiddenWindows.insert(outgoing)
    windowSnapshot.markBundleDirty(outgoing.bundleId)
    let orderedVisible = state.config.activeProfile?.workspaces.map(\.id) ?? []
    let existingBundleKeys = orderedVisible
      .filter(state.visibleWorkspaceIDs.contains)
      .flatMap { state.tilingTrees[$0]?.windows ?? [] }
      .filter { $0.bundleId == outgoing.bundleId && $0 != outgoing }
    let discovered = Array(OrderedSet(existingBundleKeys + [replacement]))
    let frames = surfaces.mapValues(\.frame)
    debugLog.log(
      "SLS",
      "surface replacement \(outgoing.bundleId) "
        + "\(outgoing.windowID)→\(replacement.windowID)",
    )
    return .merge(
      applySyncedAppWindows(
        bundleId: outgoing.bundleId,
        resizableKeys: discovered,
        onScreenFrames: frames,
        state: &state,
      ),
      requestWindowSync(outgoing.bundleId),
    )
  }

  /// Drop active-workspace tree windows that have left the screen without an
  /// AX destroy event. Electron apps like Discord `hide()` their window on
  /// close instead of destroying it, so no `kAXUIElementDestroyedNotification`
  /// fires and the slot lingers; the on-screen window list is the only signal.
  /// Re-tiles the survivors and, when focus was stranded, pulls it to one.
  func pruneOffscreenWindows(
    knownDestroyedWindowIDs: Set<CGWindowID> = [],
    knownInvisibleWindowIDs: Set<CGWindowID> = [],
    onScreenWindowIDs: Set<CGWindowID>? = nil,
    state: inout State,
  ) -> Effect<Action> {
    guard !state.isTilingPaused, !state.isActivating else { return .none }
    if state.isLayoutSuspended || state.isRecoveringSystemLayout {
      debugLog.log("Prune", "skip: system layout suspended/recovering")
      return .none
    }
    // WindowServer destruction is global. Pruning only the cursor display left
    // dead slots resident on background monitors until the user switched back.
    let targetIds = Array(state.layoutWorkspaceIDs)
    guard !targetIds.isEmpty else { return .none }

    let onScreen = onScreenWindowIDs ?? windowSnapshot.onScreenWindowIDs()
    let settings = state.config.settings
    let axis = settings.layout.autoBalance
    // Focus notifications maintain this state continuously. A prune must not
    // synchronously ask the frontmost app for focus: that is precisely the AX
    // round trip that used to block the hotkey/main event loop under load.
    let focused = state.lastObservedFocusedWindow

    var prunedAny = false
    var effects = [Effect<Action>]()
    var postLayoutFocusEffects = [Effect<Action>]()
    var layoutRootsByDisplay = [DisplayName: Workspace.ID]()
    var displaylessLayoutRoots = Set<Workspace.ID>()
    for workspaceId in targetIds {
      guard
        let workspace = state.config.activeProfile?.workspaces[id: workspaceId],
        let tree = state.tilingTrees[workspaceId]
      else { continue }
      let gone = tree.windows.filter {
        knownDestroyedWindowIDs.contains($0.windowID)
          || ($0 != state.drag.windowKey && (knownInvisibleWindowIDs.contains($0.windowID)
              || !onScreen.contains($0.windowID)))
      }
      guard !gone.isEmpty else { continue }
      // A visibility edge removes the tile but not the WindowServer identity:
      // hide-on-close, minimize, and Space transitions can all bring the same
      // surface back through 815. Every other off-screen id is a real cache
      // invalidation, including explicit 804 termination.
      let invalidatedWindowIDs = Set(gone.map(\.windowID))
        .subtracting(knownInvisibleWindowIDs)
      windowSnapshot.invalidateWindowIDs(invalidatedWindowIDs)
      var pruned: BSPNode<WindowKey>? = tree
      for key in gone { pruned = pruned?.removing(key) }
      rememberLayoutForRestoration(workspaceId: workspaceId, tree: tree, state: &state)
      let balanced = axis == .none || pruned?.hasSameTileSubdivisions(as: tree) == true
        ? pruned
        : pruned?.balanced(axis: axis)
      state.tilingTrees[workspaceId] = balanced
      let newWindows = Set(balanced?.windows ?? [])
      state.removeFromWindowMRU(Set(gone), workspaceId: workspaceId)
      state.removeFromPresentationMonitoring(Set(gone))
      state.pruneWindowActionOrder(removing: Set(gone))
      prunedAny = true
      if let display = state.displayShowing(workspaceId) {
        layoutRootsByDisplay[display] = state.activeWorkspacesByDisplay[display] ?? workspaceId
      } else {
        displaylessLayoutRoots.insert(workspaceId)
      }

      debugLog.log(
        "Prune",
        "ws=\(workspace.name) removed=\(gone.map { $0.windowID }) "
          + "treeAfter=\(balanced?.windows.map { $0.windowID } ?? [])",
      )

      var postLayoutFocusEffect = Effect<Action>.none
      var willRefocus = false
      if
        settings.focus.refocusOnClose,
        !newWindows.isEmpty,
        focused == nil || !newWindows.contains(focused!)
      {
        // A background monitor losing a window must never steal keyboard focus.
        // Refocus when that exact focused window disappeared, or when AX has no
        // focus during a close on the reducer's currently focused display.
        let mayRefocus = focused.map(gone.contains) == true
          || (focused == nil && state.displayShowing(workspaceId) == state.focusedDisplay)
        if mayRefocus {
          let target = state.mruWindows[workspaceId]?.first { newWindows.contains($0) }
            ?? balanced?.windows.first
          if let target {
            willRefocus = true
            postLayoutFocusEffect = settleFocusAfterLayout(
              target,
              workspaceId: workspaceId,
              shouldFocus: true,
              expectedFrame: expectedPresentationFrames(for: [target], state: state)[target],
              state: &state,
            )
          }
        }
      }
      if !willRefocus, let focused, newWindows.contains(focused) {
        postLayoutFocusEffect = settleFocusAfterLayout(
          focused,
          workspaceId: workspaceId,
          shouldFocus: false,
          expectedFrame: expectedPresentationFrames(for: [focused], state: state)[focused],
          state: &state,
        )
      }

      if let snapshot = state.pendingLayoutRestorations[workspaceId] {
        effects.append(.run { [store = layoutStore] _ in
          await store.save(workspaceId, snapshot)
        })
      }
      postLayoutFocusEffects.append(postLayoutFocusEffect)
      // Pruning only runs when windows actually left the screen.
      effects.append(handleEmptied(workspaceId: workspaceId, state: state))
    }

    guard prunedAny else { return .none }
    // One writer per affected display. Composition roots flush every block in
    // one frame application. Focus/cursor settlement observes all applied
    // layouts, including when several monitors lost windows in the same event.
    var layoutEffects = [Effect<Action>]()
    for workspaceId in layoutRootsByDisplay.values {
      layoutEffects.append(
        flushLayout(
          workspaceId: workspaceId,
          state: &state,
          monitorsPresentationChanges: true,
        )
      )
    }
    for workspaceId in displaylessLayoutRoots {
      layoutEffects.append(
        flushLayout(
          workspaceId: workspaceId,
          state: &state,
          monitorsPresentationChanges: true,
        )
      )
    }
    effects.append(.concatenate(.merge(layoutEffects), .merge(postLayoutFocusEffects)))
    effects.append(refreshMarkers(state: state))
    return .merge(effects)
  }

  /// Freeze destructive membership changes while a lifecycle transition makes
  /// AX/WindowServer snapshots temporarily non-authoritative. Only the first
  /// overlapping reason captures the tree; later reasons must not overwrite
  /// that pre-transition identity set with an intermediate snapshot.
  func beginLayoutSuspension(
    _ reason: State.LayoutSuspensionReason,
    state: inout State,
  ) -> Effect<Action> {
    let wasSuspended = state.isLayoutSuspended
    let inserted = state.layoutSuspensionReasons.insert(reason).inserted
    guard inserted else { return .none }

    if wasSuspended {
      debugLog.log(
        "Suspend",
        "begin \(reason): waiting on \(state.layoutSuspensionReasons)",
      )
      return .none
    }

    state.isRecoveringSystemLayout = false
    state.pendingSystemLayoutBundleIds = []
    state.suspendedLayoutWindows = state.visibleWorkspaceIDs.reduce(into: [:]) {
      if let tree = state.tilingTrees[$1], !tree.windows.isEmpty {
        $0[$1] = Set(tree.windows)
      }
    }
    debugLog.log(
      "Suspend",
      "begin \(reason): preserve layouts for \(state.suspendedLayoutWindows.count) workspace(s)",
    )
    return .merge(
      cancelManagedDesktopPreparation(error: "Activation was interrupted by system suspension", state: &state),
      supersedePendingFocus(state: &state),
    )
  }

  /// Clear one lifecycle reason and reconcile only after every overlapping
  /// transition has completed. In particular, `didWake` must not query AX while
  /// loginwindow's lock shield is still covering the user session.
  func endLayoutSuspension(
    _ reason: State.LayoutSuspensionReason,
    state: inout State,
  ) -> Effect<Action> {
    guard state.layoutSuspensionReasons.remove(reason) != nil else {
      debugLog.log("Suspend", "end \(reason): no matching begin")
      return .none
    }
    guard !state.isLayoutSuspended else {
      debugLog.log(
        "Suspend",
        "end \(reason): still waiting on \(state.layoutSuspensionReasons)",
      )
      return .none
    }

    state.isRecoveringSystemLayout =
      !state.isTilingPaused && !state.suspendedLayoutWindows.isEmpty
    if !state.isRecoveringSystemLayout {
      state.suspendedLayoutWindows = [:]
      state.pendingSystemLayoutBundleIds = []
    }
    // Replay a deferred topology change against the settled display list, and
    // do it before the window reconcile: placement decides which display each
    // workspace belongs to, and the reconcile that follows assumes that answer.
    var topologyReplay = Effect<Action>.none
    if state.pendingDisplayTopologyReconcile {
      state.pendingDisplayTopologyReconcile = false
      let live = displays.all()
      debugLog.log(
        "Suspend",
        "end \(reason): replay deferred topology \(live.map(\.name))",
      )
      topologyReplay = .send(.displaysReconfigured(live))
    }
    debugLog.log(
      "Suspend",
      "end \(reason): reconcile=\(state.isRecoveringSystemLayout)",
    )
    return .concatenate(topologyReplay, .send(.activeSpaceChanged))
  }

  /// Finish recovery without treating recycled process/window IDs as a
  /// request to balance. Activation and sync restore their logical slots.
  func completeSystemLayoutRecovery(
    bundleId: String,
    state: inout State,
  ) -> Effect<Action> {
    guard state.isRecoveringSystemLayout else { return .none }
    state.pendingSystemLayoutBundleIds.remove(bundleId)
    guard state.pendingSystemLayoutBundleIds.isEmpty else { return .none }

    let suspendedLayouts = state.suspendedLayoutWindows
    state.isRecoveringSystemLayout = false
    state.suspendedLayoutWindows = [:]
    var effects: [Effect<Action>] = [.send(.reconcileDisplacedAppWorkspaces)]
    for workspaceId in suspendedLayouts.keys {
      guard
        state.visibleWorkspaceIDs.contains(workspaceId),
        let workspace = state.config.activeProfile?.workspaces[id: workspaceId]
      else { continue }
      if let snapshot = state.pendingLayoutRestorations[workspaceId] {
        effects.append(.run { [store = layoutStore] _ in
          await store.save(workspaceId, snapshot)
        })
      } else {
        effects.append(persist(
          state.tilingTrees[workspaceId],
          fullscreenZoomed: state.fullscreenZoomed[workspaceId] ?? [],
          unresolvedFullscreenZoomSlots: state.unresolvedFullscreenZoomSlots[workspaceId] ?? [],
          for: workspace,
        ))
      }
    }
    return .merge(effects)
  }

  /// Re-apply the dragged window's owning tree frames (no tree change), snapping
  /// it back to its slot when the drag committed nothing. Ownership, rather
  /// than focused/cursor display, keeps a background-monitor drag local.
  func retile(windowKey: WindowKey, state: inout State) -> Effect<Action> {
    guard
      let workspaceId = state.workspaceOwning(windowKey),
      state.tilingTrees[workspaceId] != nil
    else { return .none }
    return flushPointerDrivenLayout(workspaceId: workspaceId, state: &state)
  }

  /// `switchToRecentWhenEmpty`: a close left the active workspace with
  /// nothing of its own on screen — nothing tiled (registered, shared
  /// tiled, or transient) and no *per-workspace* floating window — so jump
  /// back to the recent workspace. Shared apps don't anchor: they join
  /// every workspace, and a shared float follows you to the recent one
  /// anyway. The tile-sync and prune callers gate on an actual removal;
  /// the floating-branch caller relies on the live floating re-discovery
  /// below — either way, deliberately sitting on an empty workspace never
  /// bounces you out.
  func handleEmptyWorkspacePresenceResolution(
    workspaceId: Workspace.ID,
    hasOnScreenMembers: Bool,
    hasFloatingWindows: Bool,
    borrowDisplay: DisplayName?,
    borrowGeneration: UInt64?,
    borrowComposition: Composition?,
    state: State,
  ) -> Effect<Action> {
    guard
      !state.isActivating,
      state.tilingTrees[workspaceId]?.windows.isEmpty ?? true
    else { return .none }
    if let borrowDisplay, let borrowGeneration, let borrowComposition {
      // Presence discovery is AX IPC and may complete after a dismiss/reborrow.
      // Only the exact composition generation that started this scan may act
      // on its empty result.
      guard
        state.borrowGenerationByDisplay[borrowDisplay] == borrowGeneration,
        state.compositionsByDisplay[borrowDisplay] == borrowComposition,
        borrowComposition.borrowed.contains(where: {
          $0.workspace == workspaceId
        })
      else { return .none }
    } else if
      state.compositionsByDisplay.values.contains(where: {
        $0.borrowed.contains(where: { $0.workspace == workspaceId })
      })
    {
      // A non-Borrow presence scan cannot dismiss a composition that appeared
      // while its AX request was in flight.
      return .none
    }
    if state.primaryActiveWorkspaceID == workspaceId {
      guard
        state.config.settings.switching.switchToRecentWhenEmpty,
        let workspace = state.config.activeProfile?.workspaces[id: workspaceId]
      else { return .none }
      guard !hasOnScreenMembers, !hasFloatingWindows else {
        debugLog.log(
          "Sync",
          "ws=\(workspace.name) tree empty but member apps still on screen — not switching",
        )
        return .none
      }
      let display = tilingContext(for: workspaceId, state: state).display
      let recent = state.previousWorkspace(on: display)
        ?? state.previousWorkspacesByDisplay.values.first
      guard let recent, recent != workspaceId else { return .none }
      debugLog.log("Sync", "ws=\(workspace.name) empty → switch to recent")
      return .send(.activate(
        workspaceId: recent,
        setFocus: true,
        interactionDisplay: display,
      ))
    }

    guard !hasOnScreenMembers else { return .none }
    if let borrowDisplay {
      debugLog.log("Borrow", "borrowed \(workspaceId) empty → dismiss")
      return .send(.dismissBorrow(display: borrowDisplay, claimsApps: false))
    }
    return .none
  }

  // MARK: Private

  private func syncAppWindows(
    bundleId: String,
    workspaceId: Workspace.ID,
    discovered: [WindowKey]?,
    onScreenFrames: [CGWindowID: CGRect],
    placementFrames: [WindowKey: CGRect]?,
    state: inout State,
  ) -> Effect<Action> {
    guard
      let workspace = state.presentedWorkspace(workspaceId)
    else { return .none }

    let settings = state.config.settings
    let registeredSet = Set(workspace.apps.map(\.bundleIdentifier))
    // Floating = shown but never tiled (excluded from the tree): this
    // workspace's per-window floating apps + shared floating apps.
    let floatingSet = Set(workspace.apps.filter { $0.layout == .floating }.map(\.bundleIdentifier))
      .union(state.config.sharedApps.filter { $0.layout == .floating }.map(\.bundleIdentifier))
    // Unmanaged = member but never tiled and never mirrored — the real
    // window is left alone. Tracked so sync skips it like a floating app,
    // minus the overlay refresh.
    let unmanagedSet = Set(workspace.apps.filter { $0.layout == .unmanaged }.map(\.bundleIdentifier))
      .union(state.config.sharedApps.filter { $0.layout == .unmanaged }.map(\.bundleIdentifier))
    // Shared tiled apps tile into every workspace's layout.
    let sharedTiledSet = Set(
      state.config.sharedApps.filter { $0.layout == .tiled }.map(\.bundleIdentifier)
    )
    let managedInActiveProfile = state.managedBundleIds
    let existing = state.tilingTrees[workspaceId]
    let inTree = existing?.windows.contains { $0.bundleId == bundleId } ?? false

    // Floating apps never enter the tree. Instead, refresh their mirror
    // overlays so a window opening / closing on a floating app is reflected
    // on top live (not just on the next activation). Markers re-resolve in
    // the same beat — floating dots are discovered from live windows, so
    // skipping this left a quit app's dot up until the next focus change.
    if unmanagedSet.contains(bundleId) {
      // Unmanaged: never tiled, never mirrored — the window stays put. Still
      // a member, so a per-workspace unmanaged window closing can empty the
      // workspace; shared unmanaged apps aren't workspace content.
      // Still a managed member: discover it (populating the cache, which
      // feeds both the FFM hit-test and window cycling) but don't tile or
      // mirror.
      return workspace.apps
        .contains { $0.layout == .unmanaged && $0.bundleIdentifier == bundleId }
        ? handleEmptied(workspaceId: workspaceId, state: state)
        : .none
    }
    if floatingSet.contains(bundleId) {
      // A *per-workspace* floating window closing can empty the workspace;
      // shared floats aren't workspace content, so their events don't bounce.
      let emptySwitch = workspace.apps
        .contains { $0.layout == .floating && $0.bundleIdentifier == bundleId }
        ? handleEmptied(workspaceId: workspaceId, state: state)
        : Effect<Action>.none
      return .merge(
        refreshFloatingPresentation(state: state),
        emptySwitch,
      )
    }
    // Eligibility:
    //   * registered in this workspace → always tile.
    //   * a shared tiled app → tiles into every workspace.
    //   * already in the tree (transient member from an earlier sync)
    //     → keep tiling so the window doesn't suddenly fall out.
    //   * unregistered in the active profile / Shared Apps → transient:
    //     gets folded into the
    //     active workspace's tree because the user just opened/raised
    //     it after activation. The next activation rebuilds the tree
    //     from the registered set alone, so the transient drops out
    //     automatically.
    //   * registered in some *other active-profile* workspace → not tiled here;
    //     followAppFocus (if enabled) jumps to its owning workspace
    //     instead.
    // Inactive profiles are independent configurations. An assignment there
    // must not strand the app in the current profile with no eligible owner.
    let isUnregisteredInActiveProfile = !managedInActiveProfile.contains(bundleId)
    let eligibleToAdd = registeredSet.contains(bundleId)
      || sharedTiledSet.contains(bundleId)
      || inTree
      || isUnregisteredInActiveProfile

    guard let discovered else {
      debugLog.log("Sync", "skip \(bundleId): no resizable worker snapshot")
      return .none
    }
    let targetDisplay = state.displayShowing(workspaceId)
    var protectedKeys = Set<WindowKey>()
    if let targetDisplay {
      for otherId in state.visibleWorkspaceIDs where otherId != workspaceId {
        guard
          let otherDisplay = state.displayShowing(otherId),
          !otherDisplay.matches(targetDisplay)
        else { continue }
        protectedKeys.formUnion(state.tilingTrees[otherId]?.windows ?? [])
      }
    }
    let existingTargetKeys = Set(existing?.windows ?? [])
    let bounds = Dictionary(displays.all().map { ($0, displays.bounds($0)) }, uniquingKeysWith: { first, _ in first })
    let owners = Self.windowDisplayOwners(state: state)
    let ownershipFrames = placementFrames ?? Dictionary((discovered ?? []).compactMap { key in
      onScreenFrames[key.windowID].map { (key, $0) }
    }, uniquingKeysWith: { first, _ in first })
    let interactiveDiscovered = discovered.filter {
      !overlayAwareness.isBackgroundedProcess($0.pid)
    }
    let scoped = Self.scopedWindowKeys(
      interactiveDiscovered,
      sharedTiledBundleIds: sharedTiledSet,
      existingTargetKeys: existingTargetKeys,
      protectedKeys: protectedKeys,
      partitionSharedWindows: state.connectedDisplays.count > 1
        || state.activeWorkspacesByDisplay.count > 1,
      targetDisplay: targetDisplay,
      displayBounds: bounds,
      existingOwners: owners,
      explicitOwners: state.sharedWindowDisplayOwners,
      onScreenWindowIDs: Set(onScreenFrames.keys),
      windowFrame: { ownershipFrames[$0] },
    )
    if debugLog.isEnabled(), sharedTiledSet.contains(bundleId) {
      debugLog.log("Scope", Self.windowScopeDescription(
        keys: interactiveDiscovered,
        accepted: scoped,
        target: targetDisplay,
        bounds: bounds,
        owners: owners,
        explicitOwners: state.sharedWindowDisplayOwners,
        existingTargetKeys: existingTargetKeys,
        geometry: WindowPlacementSnapshot(frames: ownershipFrames, onScreenFrames: onScreenFrames),
      ))
    }
    // SLS 816 is the exact visibility edge for a surface. AX can continue to
    // return that now-hidden element for one scan (Electron hide-on-close), so
    // do not let it reassert membership. A matching 815 removes the key from
    // this set before requesting its reconciliation.
    // Likewise, an unregistered app that is not already in the tree can only
    // enter as a transient when its surface is actually on screen — AX still
    // lists windows of hidden apps, so a delayed sync after activation hid an
    // unregistered app must not fold its off-screen window back into the tree.
    let isNewUnregisteredTransient = isUnregisteredInActiveProfile
      && !registeredSet.contains(bundleId)
      && !sharedTiledSet.contains(bundleId)
      && !inTree
    let current = scoped.filter { key in
      guard !state.windowServerHiddenWindows.contains(key) else { return false }
      if isNewUnregisteredTransient, !onScreenFrames.isEmpty {
        return onScreenFrames[key.windowID] != nil
      }
      return true
    }
    if debugLog.isEnabled(), current.count != scoped.count {
      debugLog.log(
        "Scope",
        "ws=\(workspace.name) ordered-out surfaces excluded=\(scoped.filter { state.windowServerHiddenWindows.contains($0) }.map(\.windowID))",
      )
    }
    // The block's geometry — composition sub-rect when this is a borrowed/host
    // block, else the workspace's full work area. New windows insert into it.
    let (_, workArea) = tilingContext(for: workspaceId, state: state)
    let treeWindows = existing?.windows ?? []
    // A backgrounded overlay-aware process remains live and cached, but its
    // ordinary layer-zero windows must neither receive interaction nor be
    // mistaken for destroyed membership while another process with the same
    // bundle id reconciles. Preserve existing keys without admitting newly
    // discovered keys from the suppressed PID.
    let backgroundedExisting = existingTargetKeys.filter {
      $0.bundleId == bundleId && overlayAwareness.isBackgroundedProcess($0.pid)
    }
    let currentSet = Set(current).union(backgroundedExisting)
    let staleBundleKeys = treeWindows.filter {
      $0.bundleId == bundleId && !currentSet.contains($0)
    }
    let freshBundleKeys = current.filter { !treeWindows.contains($0) }
    let expectedFrames = existing.map {
      Self.replacementExpectedFrames(
        tree: $0,
        settings: settings,
        targetRect: workArea,
        fullscreenZoomed: state.fullscreenZoomed[workspaceId] ?? [],
        observedMinimumSizes: state.observedMinimumSizes,
        windowActionOrder: state.windowActionOrder,
      )
    } ?? [:]
    let replacements = Self.surfaceReplacements(
      outgoing: staleBundleKeys,
      incoming: freshBundleKeys,
      expectedFrames: expectedFrames,
      liveFrames: onScreenFrames,
    )
    let replacedOutgoing = Set(replacements.keys)
    let willRemove = treeWindows.contains { $0.bundleId == bundleId && !currentSet.contains($0) }
    let willInsert = eligibleToAdd && current.contains { !treeWindows.contains($0) }
    // The focused-window read is a live AX round trip to the frontmost
    // app — the slowest call in a no-op sync (an Electron app answers AX
    // late right after being raised). Only a sync that changes the tree
    // needs it (insertion anchor + refocus); pure focus bookkeeping is
    // event-driven (`windowFocused` / `appActivated`).
    let focused: WindowKey? = (willRemove || willInsert)
      ? state.lastObservedFocusedWindow
      : nil
    if let focused, existing?.windows.contains(focused) == true {
      state.insertionPoint[workspaceId] = focused
    }
    let insertionPointKey = state.insertionPoint[workspaceId]

    let treeBefore = existing?.windows.map { $0.windowID } ?? []
    debugLog.log(
      "Sync",
      "enter \(bundleId) ws=\(workspace.name) eligible=\(eligibleToAdd) "
        + "(registered=\(registeredSet.contains(bundleId)) "
        + "inTree=\(inTree) unregistered=\(isUnregisteredInActiveProfile)) "
        + "discovered=\(current.map { $0.windowID }) treeBefore=\(treeBefore)",
    )

    let grouping = state.windowGrouping(in: workspace)
    let replacementBaseline = existing?.mapWindows { replacements[$0] ?? $0 }
    var tree = replacementBaseline
    if
      let insertionPoint = state.insertionPoint[workspaceId],
      let replacement = replacements[insertionPoint]
    {
      state.insertionPoint[workspaceId] = replacement
    }
    state.replaceInWindowMRU(replacements, workspaceId: workspaceId)
    for key in (tree?.windows ?? [])
      where key.bundleId == bundleId
      && !currentSet.contains(key)
      && !replacedOutgoing.contains(key)
    {
      tree = tree?.removing(key)
    }

    tree = grouping.reconcile(tree, in: workArea, settings: settings)

    // Insert new windows next to the insertion point. After each
    // insert, the new window becomes the insertion anchor — that's
    // what makes the dwindle wind instead of all-windows piling onto
    // one node.
    if eligibleToAdd {
      let viewSplit = settings.layout.splitType.bspSplitAxis()
      let placement = settings.layout.windowPlacement.bspChild
      var anchor = insertionPointKey
      for key in current {
        guard let current = tree else {
          tree = .leaf(key)
          anchor = key
          state.insertionPoint[workspaceId] = key
          continue
        }
        if current.windows.contains(key) {
          continue
        }
        let present = Set(current.windows)
        let resolved = [anchor, focused]
          .compactMap { $0 }
          .first { present.contains($0) }
        let insertion = current.insertingManagedWindow(
          key,
          near: resolved,
          in: workArea,
          splitAxis: viewSplit,
          placement: placement,
          groupForWindow: grouping.group(for:),
        )
        tree = insertion.tree
        if !insertion.joinedStack {
          anchor = key
          state.insertionPoint[workspaceId] = key
        }
      }
    }

    if let zoom = state.fullscreenZoomed[workspaceId] {
      state.fullscreenZoomed[workspaceId] = Set(zoom.map { replacements[$0] ?? $0 })
    }
    if let bindings = state.layoutRestorationBindings[workspaceId] {
      state.layoutRestorationBindings[workspaceId] = bindings.mapValues { replacements[$0] ?? $0 }
    }
    let hadPendingRestoration = state.pendingLayoutRestorations[workspaceId] != nil

    // Membership is availability, not a request to forget the saved layout.
    // App shutdown delivers one destroy per window; capture before the first
    // removal and retain the template through staggered recreation.
    let currentKeys = tree?.windows ?? []
    let previousKeySet = Set(replacementBaseline?.windows ?? [])
    let currentKeySet = Set(currentKeys)
    let membershipChanged = previousKeySet != currentKeySet
    let removedDuringSync = previousKeySet.subtracting(currentKeySet)
    if !removedDuringSync.isEmpty, let replacementBaseline {
      rememberLayoutForRestoration(
        workspaceId: workspaceId,
        tree: replacementBaseline,
        state: &state,
      )
    }
    var restoredSavedMembership = false
    if let restoration = state.pendingLayoutRestorations[workspaceId] {
      let bindings = restoration.restorationBindings(
        keys: currentKeys,
        retaining: state.layoutRestorationBindings[workspaceId] ?? [:],
      )
      let liveBindings = bindings.filter { currentKeySet.contains($0.value) }
      // Rehydrate only for changed membership. A no-op discovery must retain
      // the current ratios, including Auto-balance applied to a partial tree.
      if membershipChanged {
        restoredSavedMembership = !currentKeySet.subtracting(previousKeySet).isEmpty
          && currentKeySet.isSubset(of: Set(liveBindings.values))
        let restored = BSPNode.hydrate(template: restoration.tree, keyForSlot: liveBindings)
        tree = Self.mergeTree(
          existing: restored,
          target: currentKeys,
          focused: { focused },
          insertionPoint: insertionPointKey,
          workArea: workArea,
          settings: settings,
          grouping: grouping,
        )
      }
      let zoomSlots = Set(restoration.fullscreenZoomedSlots)
      let zoomKeys = Self.resolveFullscreenZoom(
        slots: restoration.fullscreenZoomedSlots,
        keyForSlot: liveBindings,
        among: tree?.windows ?? [],
      )
      state.fullscreenZoomed[workspaceId] = zoomKeys.isEmpty ? nil : zoomKeys
      let unresolved = zoomSlots.subtracting(liveBindings.keys)
      state.unresolvedFullscreenZoomSlots[workspaceId] = unresolved.isEmpty ? nil : unresolved
      state.layoutRestorationBindings[workspaceId] = bindings
      if Set(restoration.tree.windows).isSubset(of: Set(liveBindings.keys)) {
        state.pendingLayoutRestorations[workspaceId] = nil
        state.layoutRestorationBindings[workspaceId] = nil
      }
    }

    // Auto-balance belongs to logical insert/remove transitions. A no-op sync
    // must preserve user-resized ratios, and a WindowServer identity swap is
    // still the same logical slot. Compare against the replacement-normalized
    // baseline so neither reconciliation path silently re-equalizes the tree.
    let axis = settings.layout.autoBalance
    // A returning saved slot restores the user's proportions. Auto-balance
    // still applies to genuinely new windows and ordinary removals.
    let preservesTiles = replacementBaseline.map { tree?.hasSameTileSubdivisions(as: $0) == true } ?? false
    let balanced = axis == .none || preservesTiles || restoredSavedMembership
      ? tree
      : tree?.balanced(axis: axis)
    let oldWindows = Set(existing?.windows ?? [])
    let newWindows = Set(balanced?.windows ?? [])
    let addedKeys = newWindows.subtracting(oldWindows)
    let removedKeys = oldWindows.subtracting(newWindows)
    state.tilingTrees[workspaceId] = balanced
    for (oldKey, newKey) in replacements {
      state.transferWindowActionOrder(from: oldKey, to: newKey)
    }
    if !oldWindows.isEmpty {
      let newlyAddedKeys = addedKeys
        .subtracting(replacements.values)
        .sorted { $0.windowID < $1.windowID }
      state.recordWindowActions(newlyAddedKeys)
    }
    state.pruneWindowActionOrder(removing: removedKeys)
    // A first focus event can precede the sync that makes an unregistered
    // transient an authoritative tree member. `windowFocused` remembers the
    // exact key but deliberately cannot put a non-member into MRU. Complete
    // that same focus transaction now that membership exists, so dismissing a
    // Scratchpad Borrow restores this window without requiring an extra
    // opt+tab focus event.
    if let focused, addedKeys.contains(focused) {
      state.recordFocusedWindow(focused)
    }
    state.removeFromWindowMRU(removedKeys, workspaceId: workspaceId)
    state.removeFromPresentationMonitoring(removedKeys)
    let reappearingKeys = addedKeys.intersection(state.windowServerHiddenWindows)
    let replacedHiddenKeys = replacedOutgoing.intersection(state.windowServerHiddenWindows)
    let replacementKeys = Set(replacedHiddenKeys.compactMap { replacements[$0] })
    let visibleRepairKeys = newWindows.intersection(
      state.pendingWindowServerPresentationWindows
    )
    let presentationRepairKeys = reappearingKeys
      .union(replacementKeys)
      .union(visibleRepairKeys)
    if !presentationRepairKeys.isEmpty {
      state.windowServerHiddenWindows.subtract(reappearingKeys)
      state.windowServerHiddenWindows.subtract(replacedHiddenKeys)
      state.pendingWindowServerPresentationWindows.subtract(visibleRepairKeys)
      state.armPresentationMonitoring(
        presentationRepairKeys,
        preservesPointer: false,
      )
      debugLog.log(
        "Sync",
        "reappeared \(bundleId): arm frame convergence "
          + "\(presentationRepairKeys.map { $0.windowID })",
      )
    }

    if
      state.pendingLayoutRestorations[workspaceId] == nil,
      let balanced,
      var unresolved = state.unresolvedFullscreenZoomSlots[workspaceId],
      !unresolved.isEmpty
    {
      let keyForSlot = slotToKey(balanced.windows)
      let resolvedPairs = unresolved.compactMap { slot in
        keyForSlot[slot].map { (slot, $0) }
      }
      let resolvedSlots = Set(resolvedPairs.map(\.0))
      let resolvedKeys = Set(resolvedPairs.map(\.1))
      if !resolvedKeys.isEmpty {
        state.fullscreenZoomed[workspaceId, default: []].formUnion(resolvedKeys)
        unresolved.subtract(resolvedSlots)
        state.unresolvedFullscreenZoomSlots[workspaceId] =
          unresolved.isEmpty ? nil : unresolved
        debugLog.log(
          "Sync",
          "restored persisted fullscreen \(bundleId): "
            + "\(resolvedKeys.map { $0.windowID })",
        )
      }
    }

    let added = newWindows.subtracting(oldWindows).map { $0.windowID }
    let removed = removedKeys.map { $0.windowID }
    let replacementLog = replacements.map {
      "\($0.key.windowID)→\($0.value.windowID)"
    }
    debugLog.log(
      "Sync",
      "result \(bundleId): added=\(added) removed=\(removed) "
        + "replaced=\(replacementLog) "
        + "treeAfter=\(balanced?.windows.map { $0.windowID } ?? [])",
    )

    // Only a sync that actually removed windows can have emptied the
    // workspace — launch/no-op syncs must never bounce the user off a
    // deliberately empty one.
    let emptySwitch = removed.isEmpty
      ? Effect<Action>.none
      : handleEmptied(workspaceId: workspaceId, state: state)

    let treeChanged = oldWindows != newWindows
    // Observers are process-lifetime and additive. Rewalking every running app
    // after a no-op focus sync only repeated AppKit/AX setup work. A changed
    // tree may contain a newly discovered transient, so only that path expands
    // the observed set.
    let observeIds = treeChanged
      ? Array(OrderedSet(
        (balanced?.windows.map(\.bundleId) ?? [])
          + Array(registeredSet)
          + state.config.sharedApps.map(\.bundleIdentifier)
      ))
      : []
    let observeEffect: Effect<Action> = treeChanged
      ? .run { [observer = windowObserver, observeIds] _ in
        await observer.observe(observeIds)
      }
      : .none
    let markerRefresh = treeChanged ? refreshMarkers(state: state) : .none
    guard treeChanged, let final = balanced else {
      return .merge(observeEffect, markerRefresh, emptySwitch)
    }

    // A fresh Borrow owns one deliberate focus/MFF completion. Cold Electron
    // apps can publish their first reusable surface only after the initial
    // reveal snapshot has already hydrated an empty tree. Resume that exact
    // generation here instead of treating the first window as an ordinary
    // sync; long-lived Borrows with no pending completion retain the generic
    // new/replacement-window behavior and cannot steal focus.
    var pendingBorrowResume: (display: DisplayName, generation: UInt64)?
    if oldWindows.isEmpty, !newWindows.isEmpty {
      for (display, composition) in state.compositionsByDisplay
        where composition.borrowed.contains(where: {
          $0.workspace == workspaceId
        })
      {
        let generation = state.borrowGenerationByDisplay[display, default: 0]
        guard
          state.pendingBorrowCompletionByDisplay[display]
          == State.PendingBorrowCompletion(
            workspaceId: workspaceId,
            generation: generation,
          )
        else { continue }
        pendingBorrowResume = (display, generation)
        break
      }
    }

    // When a window closed and focus would otherwise be stranded on a
    // now-windowless app (the frontmost window is no longer part of this
    // workspace), pull focus to a remaining window so typing has a home.
    // Gated on the removed key actually owning focus (or AX temporarily having
    // no focus on this display), so a background monitor never steals it.
    var postLayoutFocusEffect = Effect<Action>.none
    var willRefocus = false
    let mayRefocus = focused.map(removedKeys.contains) == true
      || (focused == nil && state.displayShowing(workspaceId) == state.focusedDisplay)
    if
      settings.focus.refocusOnClose,
      !removed.isEmpty,
      mayRefocus
    {
      let target = state.mruWindows[workspaceId]?.first { newWindows.contains($0) }
        ?? final.windows.first
      if let target {
        willRefocus = true
        postLayoutFocusEffect = settleFocusAfterLayout(
          target,
          workspaceId: workspaceId,
          shouldFocus: true,
          expectedFrame: expectedPresentationFrames(for: [target], state: state)[target],
          state: &state,
        )
      }
    }

    // Mouse-follows-focus when focus moved without the mouse: a *newly opened*
    // window the OS focused, or a *close* that shifted focus to a surviving tile
    // (Tatami's refocus above didn't fire because focus landed validly on its
    // own). Warp to the tile's new center either way — on a close the surviving
    // tile expands over where the cursor sat, so "cursor already inside" is not
    // a reason to skip. Ordinary click-focus doesn't reach here (no tree edit).
    if
      !willRefocus,
      let focused,
      newWindows.contains(focused),
      newWindows.subtracting(oldWindows).contains(focused) || !removed.isEmpty
    {
      postLayoutFocusEffect = settleFocusAfterLayout(
        focused,
        workspaceId: workspaceId,
        shouldFocus: false,
        expectedFrame: expectedPresentationFrames(for: [focused], state: state)[focused],
        state: &state,
      )
    }

    let zoomed = state.fullscreenZoomed[workspaceId] ?? []
    let isCompositionMember = state.compositionsByDisplay.values.contains {
      $0.host == workspaceId
        || $0.borrowed.contains(where: { $0.workspace == workspaceId })
    }
    let layoutThenFocus: Effect<Action> =
      if let pendingBorrowResume {
        .send(
          .flushCompositionAndFocus(
            display: pendingBorrowResume.display,
            workspaceId: workspaceId,
            generation: pendingBorrowResume.generation,
          )
        )
      } else {
        .concatenate(
          flushLayout(
            workspaceId: workspaceId,
            state: &state,
            // A newly visible app can briefly report the target geometry
            // before restoring its remembered frame. Window-created tiling is
            // an authoritative membership transition, so always perform the
            // first AX write instead of trusting that transient preflight.
            forceAllFrames: !addedKeys.isEmpty,
            // Closing one app reshapes other apps too. Setter success is not
            // presentation proof, so verify every surviving tile and keep
            // observing app-owned restores after the close has completed.
            monitorsPresentationChanges: isCompositionMember || !removedKeys.isEmpty,
            presentationRepairKeys: presentationRepairKeys,
          ),
          postLayoutFocusEffect,
        )
      }
    let persistence: Effect<Action> =
      if state.isRecoveringSystemLayout {
        .none
      } else if let snapshot = state.pendingLayoutRestorations[workspaceId] {
        hadPendingRestoration
          ? .none
          : .run { [store = layoutStore] _ in await store.save(workspaceId, snapshot) }
      } else {
        persist(
          final,
          fullscreenZoomed: zoomed,
          unresolvedFullscreenZoomSlots: state.unresolvedFullscreenZoomSlots[workspaceId] ?? [],
          for: workspace,
        )
      }
    return .merge(
      layoutThenFocus,
      observeEffect,
      persistence,
      markerRefresh,
      emptySwitch,
    )
  }

  /// Re-check an empty tree's app presence on the AX worker. Native-tab apps
  /// can replace their WindowServer id between prune and sync; the live check
  /// prevents a transient empty tree from switching/collapsing, without
  /// blocking the reducer/main event loop on AX IPC.
  private func handleEmptied(workspaceId: Workspace.ID, state: State) -> Effect<Action> {
    guard state.canManageWorkspace(workspaceId) else { return .none }
    guard
      !state.isActivating,
      state.tilingTrees[workspaceId]?.windows.isEmpty ?? true,
      let workspace = state.config.activeProfile?.workspaces[id: workspaceId]
    else { return .none }
    let onScreenIds = workspace.apps
      .filter { $0.layout != .floating }
      .map(\.bundleIdentifier)
    let floatingIds = state.primaryActiveWorkspaceID == workspaceId
      ? workspace.apps.filter { $0.layout == .floating }.map(\.bundleIdentifier)
      : []
    let borrowedContext = state.compositionsByDisplay.first(where: {
      $0.value.borrowed.contains(where: { $0.workspace == workspaceId })
    }).map { display, composition in
      (
        display: display,
        generation: state.borrowGenerationByDisplay[display, default: 0],
        composition: composition,
      )
    }
    let desktopRevision = state.desktops.revision
    return .run { [snapshot = windowSnapshot] send in
      let onScreenKeys = onScreenIds.isEmpty
        ? []
        : await snapshot.discoverKeysOffMain(onScreenIds, false)
      let hasOnScreenMembers = !onScreenKeys.isEmpty
      let floatingKeys = hasOnScreenMembers || floatingIds.isEmpty
        ? []
        : await snapshot.discoverKeysOffMain(floatingIds, false)
      let hasFloatingWindows = !floatingKeys.isEmpty
      await send(.emptyWorkspacePresenceResolved(
        workspaceId: workspaceId,
        hasOnScreenMembers: hasOnScreenMembers,
        hasFloatingWindows: hasFloatingWindows,
        borrowDisplay: borrowedContext?.display,
        borrowGeneration: borrowedContext?.generation,
        borrowComposition: borrowedContext?.composition,
        desktopRevision: desktopRevision,
      ))
    }
    .cancellable(
      id: CancelID.emptyWorkspacePresence(workspaceId),
      cancelInFlight: true,
    )
  }

}
