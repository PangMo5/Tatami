// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import OrderedCollections

extension WorkspaceActivationFeature {
  /// An activation or system transition already owns presentation. Preserve
  /// those edges immediately. Ordinary edges need a fresh native snapshot.
  func queueWindowServerEvent(_ event: SLSWindowEvent, state: inout State) -> Effect<Action> {
    let context = WindowServerEventSnapshot(
      surfaces: [:],
      activationGeneration: state.activationGeneration,
      profileID: state.config.activeProfile?.id,
      visibleWorkspaceIDs: state.visibleWorkspaceIDs,
      wasActivating: state.isActivating,
      wasPaused: state.isTilingPaused,
      desktopRevision: state.desktops.revision,
      wasSuspended: state.isLayoutSuspended,
      wasRecovering: state.isRecoveringSystemLayout,
    )
    if
      state.isActivating || state.isTilingPaused || state.layoutWorkspaceIDs.isEmpty
      || state.isLayoutSuspended || state.isRecoveringSystemLayout
    {
      return .send(.windowServerWindowEvent(event, snapshot: context))
    }

    // An unknown visibility edge cannot introduce a tile. Creation and
    // membership come from the app observer. A termination still invalidates
    // pending discoveries even when no cache entry has been published yet.
    switch event {
    case .becameVisible(let id):
      guard windowSnapshot.cachedWindowKey(id) != nil else { return .none }

    case .becameInvisible(let id):
      guard
        state.lastObservedFocusedWindow?.windowID == id || windowSnapshot.cachedWindowKey(id) != nil
        || state.tilingTrees.values.contains(where: { $0.windows.contains { $0.windowID == id } })
      else { return .none }

    case .terminated: break
    }

    let stale = state.queuedWindowContext.map { !$0.matches(state) } ?? false
    if stale {
      state.queuedWindowEvents.removeAll()
    }
    state.queuedWindowContext = context
    // Keep the last occurrence of each edge in arrival order. Both sides
    // of a hide/show pair matter for geometry repair and native tab swaps.
    state.queuedWindowEvents.remove(event)
    state.queuedWindowEvents.append(event)
    return .merge(
      stale ? .send(.reconcileAllTrackedApps) : .none,
      drainWindowServerEvents(state: &state),
    )
  }

  func drainWindowServerEvents(state: inout State) -> Effect<Action> {
    guard !state.windowServerReadInFlight, let context = state.queuedWindowContext else { return .none }
    let events = state.queuedWindowEvents
    state.queuedWindowEvents = []
    state.queuedWindowContext = nil
    guard context.matches(state) else { return .send(.reconcileAllTrackedApps) }
    state.windowServerReadInFlight = true
    return .run(priority: .high) { [windowSnapshot, sls] send in
      var snapshot = context
      let initial = await sls.desktopSpaces()
      // A show only dirties the cache and requests a scoped AX scan. No
      // pruning or surface replacement consumes the window list in that case.
      let visibilityOnly = events.allSatisfy {
        if case .becameVisible = $0 {
          true
        } else {
          false
        }
      }
      let surfaces = visibilityOnly ? [:] : await windowSnapshot.onScreenWindowSurfacesOffMain()
      let spaces = visibilityOnly ? initial : await sls.desktopSpaces()
      await send(.desktopSpacesObserved(spaces, revision: context.desktopRevision))
      if initial?.displays != spaces?.displays {
        await send(.reconcileAllTrackedApps)
      } else if let surfaces {
        snapshot.surfaces = surfaces
        for event in events { await send(.windowServerWindowEvent(event, snapshot: snapshot)) }
      } else {
        // A failed census cannot certify that every other window vanished.
        // Reconcile from independent app discovery instead.
        await send(.reconcileAllTrackedApps)
      }
      await send(.windowServerSnapshotFinished)
    }
  }
}
