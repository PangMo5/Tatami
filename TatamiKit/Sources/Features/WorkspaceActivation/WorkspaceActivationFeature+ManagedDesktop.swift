// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import Foundation

extension WorkspaceActivationFeature {

  // MARK: Internal

  func deliberateActivation(
    workspaceId: Workspace.ID,
    setFocus: Bool,
    targetDisplayOverride: DisplayName? = nil,
    interactionDisplayOverride: DisplayName? = nil,
    followsCursor: Bool = false,
    continuesCLIActivation: Bool = false,
    returnsToManagedDesktop: Bool = true,
    additionalBundleIDs: Set<String> = [],
    state: inout State,
  ) -> Effect<Action> {
    guard returnsToManagedDesktop else {
      guard state.pendingManagedDesktopActivation == nil else { return .none }
      return activateOnManagedDesktop(
        workspaceId: workspaceId,
        setFocus: setFocus,
        targetDisplayOverride: targetDisplayOverride,
        interactionDisplayOverride: interactionDisplayOverride,
        followsCursor: followsCursor,
        continuesCLIActivation: continuesCLIActivation,
        state: &state,
      )
    }
    guard let profile = state.config.activeProfile, let workspace = profile.workspaces[id: workspaceId] else {
      return continuesCLIActivation
        ? completeCLIActivation(error: "The requested workspace no longer exists", state: &state)
        : .none
    }
    let target = targetDisplayOverride ?? deliberateActivationDisplay(
      for: workspace,
      interactionDisplay: interactionDisplayOverride,
      state: state,
    )
    let cancellation = Effect<Action>.merge(
      cancelManagedDesktopPreparation(state: &state),
      cancelPendingReinvocationCheck(state: &state),
    )
    guard !state.isLayoutSuspended else { return cancellation }
    let row = target.flatMap { state.desktops.snapshot?.space(on: $0) }
    let hasOtherSpaces = row.map { !$0.fullscreenWindows.isEmpty || $0.userDesktops.count > 1 } ?? false
    guard
      let target,
      !state.desktops.isAvailable(on: target) || hasOtherSpaces
    else {
      return .concatenate(cancellation, activateOnManagedDesktop(
        workspaceId: workspaceId,
        setFocus: setFocus,
        targetDisplayOverride: targetDisplayOverride,
        interactionDisplayOverride: interactionDisplayOverride,
        followsCursor: followsCursor,
        continuesCLIActivation: continuesCLIActivation,
        state: &state,
      ))
    }
    // Native preparation is the new explicit request, even before ordinary
    // activation can begin. Invalidate old completions and stop their writers.
    state.isActivating = false
    state.activatingWorkspaceID = nil
    state.activatingDisplay = nil
    state.activeActivationGeneration = nil
    state.pendingCLIActivationBinding = nil
    let outgoing = Effect<Action>.merge(
      supersedePendingFocus(state: &state),
      .cancel(id: CancelID.activation),
      .cancel(id: CancelID.activationWatchdog),
      .cancel(id: CancelID.activationHUD),
      .cancel(id: CancelID.layout(target)),
      .cancel(id: CancelID.borrowRender(target)),
    )
    let superseded = continuesCLIActivation ? Effect<Action>.none : supersedePendingCLIActivation(state: &state)
    state.pendingManagedDesktopActivation = ManagedDesktopActivation(
      id: UUID(),
      workspace: workspace,
      profileID: profile.id,
      display: target,
      setFocus: setFocus,
      interactionDisplay: interactionDisplayOverride ?? interactionDisplay(state: state),
      followsCursor: followsCursor,
      continuesCLIActivation: continuesCLIActivation,
      cliRequestID: continuesCLIActivation ? state.pendingCLIActivation?.id : nil,
      requestedAtUptime: ProcessInfo.processInfo.systemUptime,
      additionalBundleIDs: additionalBundleIDs,
      wasAway: !state.desktops.isAvailable(on: target),
    )
    // The navigator reads fresh Spaces before any mutation. An established
    // home needs no duplicate observation (or all-app sync) just to start it.
    // Never use this path to choose a home or bypass a pending observation.
    let observation: Effect<Action>
    if state.desktops.isRefreshing {
      observation = .none
    } else if
      state.desktops.isAvailable(on: target),
      let row,
      state.desktops.home(on: target) == row.currentSpace
    {
      // Retire pending background observations just as observeDesktopSpaces
      // would. They cannot publish pre-preparation Spaces after this command.
      state.desktops.revision &+= 1
      observation = resumeManagedDesktopPreparation(state: &state)
    } else {
      observation = observeDesktopSpaces(state: &state)
    }
    return .concatenate(cancellation, outgoing, superseded, observation)
  }

  func resumeManagedDesktopPreparation(state: inout State) -> Effect<Action> {
    guard var request = state.pendingManagedDesktopActivation, !request.isPreparing else { return .none }
    guard
      managedDesktopRequestIsCurrent(request, state: state),
      let home = state.desktops.resolveHomeForExplicitActivation(on: request.display)
    else {
      return completeManagedDesktopPreparation(
        id: request.id,
        spaces: nil,
        error: "The managed macOS Desktop is unavailable",
        cancelled: false,
        state: &state,
      )
    }
    debugLog.log(
      "Space",
      "prepare workspace=\(request.workspace.name) display=\(request.display.name) home=\(home) request=\(request.id)",
    )
    request.isPreparing = true
    state.pendingManagedDesktopActivation = request
    let capturedRequest = request
    let bundles = Set(
      request.workspace.apps.map(\.bundleIdentifier)
        + state.config.sharedApps.map(\.bundleIdentifier)
    )
    .union(request.additionalBundleIDs)
    let preparation = ManagedDesktopPreparation(
      id: request.id,
      display: request.display,
      home: home,
      bundleIDs: bundles,
      requestedAtUptime: request.requestedAtUptime,
    )
    return .run { [managedDesktop] send in
      let result = await managedDesktop.prepare(preparation)
      switch result {
      case .prepared(let spaces, let requiresReconciliation):
        await send(.managedDesktopPrepared(
          id: capturedRequest.id,
          spaces: spaces,
          error: nil,
          cancelled: false,
          requiresReconciliation: requiresReconciliation,
        ))

      case .failed(let error):
        await send(.managedDesktopPrepared(id: capturedRequest.id, spaces: nil, error: error, cancelled: false))

      case .cancelled:
        await send(.managedDesktopPrepared(id: capturedRequest.id, spaces: nil, error: nil, cancelled: true))
      }
    }
    .cancellable(id: CancelID.managedDesktopActivation, cancelInFlight: true)
  }

  func completeManagedDesktopPreparation(
    id: UUID,
    spaces: DesktopSpaces?,
    error: String?,
    cancelled: Bool,
    requiresReconciliation: Bool = true,
    state: inout State,
  ) -> Effect<Action> {
    guard let request = state.pendingManagedDesktopActivation, request.id == id else { return .none }
    let isCurrent = managedDesktopRequestIsCurrent(request, state: state)
    var previous = state.desktops
    previous.isRefreshing = false
    let fullscreenChanged = state.desktops.snapshot?.space(on: request.display)?.fullscreenWindows
      != spaces?.space(on: request.display)?.fullscreenWindows
    // Apply the verified snapshot while this display is still gated, so an
    // old automatic restore cannot run ahead of the explicit selection.
    let update = spaces.map { updateDesktopSpaces($0, state: &state) } ?? .none
    state.pendingManagedDesktopActivation = nil
    let available = spaces != nil && state.desktops.isAvailable(on: request.display)
    if cancelled || error != nil || !isCurrent || !available {
      let message = error ?? (cancelled
        ? "Workspace activation was superseded by user input"
        : "Workspace activation context changed")
      debugLog.log("Space", "managed Desktop preparation stopped: \(message)")
      let completion = request.cliRequestID == state.pendingCLIActivation?.id
        ? completeCLIActivation(error: message, state: &state)
        : .none
      let warning: Effect<Action> = cancelled
        ? .none
        : hudEffect(
          state,
          \.workspaceSwitch,
          "Couldn't Switch Workspace",
          "exclamationmark.triangle.fill",
          subtitle: "Return to this display's Tatami Desktop and try again. Check the log for details.",
          display: request.display,
          priority: .warning,
        )
      return .merge(update, completion, warning, observeDesktopSpaces(state: &state))
    }
    debugLog.log("Space", "prepared workspace=\(request.workspace.name) display=\(request.display.name) request=\(request.id)")
    state.pendingAppFocusDesktopRequest = nil
    let needsDiscovery = request.wasAway || requiresReconciliation || fullscreenChanged
    if needsDiscovery {
      // Retire empty answers and pre-transition scans, but keep last-known
      // nonempty identities for siblings and other displays during AX timeouts.
      let affected = Set(request.workspace.apps.map(\.bundleIdentifier))
        .union(state.config.sharedApps.map(\.bundleIdentifier))
        .union(request.additionalBundleIDs)
      for bundle in affected { windowSnapshot.markBundleDirty(bundle) }
    }
    // The navigator may be the first observer of a different display's
    // return. Reconcile its resident and assigned apps, including Borrow
    // and shared members, without waiting for a second Space notification.
    let returned = state.visibleWorkspaceIDs.filter { id in
      guard let display = state.displayShowing(id), !display.matches(request.display) else { return false }
      return !previous.isAvailable(on: display) && state.desktops.isAvailable(on: display)
    }
    var bundles = Set<String>()
    if !returned.isEmpty {
      bundles.formUnion(state.config.sharedApps.map(\.bundleIdentifier))
      for id in returned {
        bundles.formUnion(state.tilingTrees[id]?.windows.map(\.bundleId) ?? [])
        bundles.formUnion(state.presentedWorkspace(id)?.apps.map(\.bundleIdentifier) ?? [])
      }
    }
    let activation = activateOnManagedDesktop(
      workspaceId: request.workspace.id,
      setFocus: request.setFocus,
      targetDisplayOverride: request.display,
      interactionDisplayOverride: request.interactionDisplay,
      followsCursor: request.followsCursor,
      continuesCLIActivation: request.continuesCLIActivation,
      requiresReconciliation: needsDiscovery,
      state: &state,
    )
    let cliCompletion: Effect<Action> =
      if request.continuesCLIActivation, let cliRequestID = request.cliRequestID {
        .send(.cliActivationEffectFinished(
          workspaceId: request.workspace.id,
          requestID: cliRequestID,
        ))
      } else {
        .none
      }
    // Plan the explicit activation first. Its normal sync gate then defers
    // this work until the new display ownership has been published.
    return .merge(
      .concatenate(update, activation, cliCompletion),
      syncAppWindows(bundles, state: &state),
    )
  }

  func cancelManagedDesktopPreparation(error: String? = nil, state: inout State) -> Effect<Action> {
    guard let request = state.pendingManagedDesktopActivation else { return .none }
    state.pendingManagedDesktopActivation = nil
    let completion = error != nil && request.cliRequestID == state.pendingCLIActivation?.id
      ? completeCLIActivation(error: error, state: &state)
      : .none
    let restore: Effect<Action> = state.desktops.snapshot.map {
      .send(.desktopSpacesObserved($0, revision: state.desktops.revision))
    } ?? .none
    return .merge(.cancel(id: CancelID.managedDesktopActivation), completion, restore)
  }

  // MARK: Private

  private func managedDesktopRequestIsCurrent(_ request: ManagedDesktopActivation, state: State) -> Bool {
    state.config.activeProfile?.id == request.profileID
      && state.config.activeProfile?.workspaces[id: request.workspace.id] == request.workspace
      && state.connectedDisplays.contains(where: { $0.matches(request.display) })
      && !state.isLayoutSuspended
      && (!request.continuesCLIActivation || state.pendingCLIActivation?.id == request.cliRequestID)
  }

}
