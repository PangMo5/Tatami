// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - OnboardingScrollAnchor

private enum OnboardingScrollAnchor: Hashable {
  case top
  case aiRecommendation
  case aiError
}

// MARK: - OnboardingView

struct OnboardingView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  let activation: StoreOf<WorkspaceActivationFeature>

  var body: some View {
    let isLivePractice = store.isLiveSetup && (store.step == .switching || store.liveTrial != nil)
    HStack(spacing: 0) {
      OnboardingSidebar(store: store)
      Divider()
      VStack(spacing: 0) {
        ScrollViewReader { proxy in
          ScrollView {
            Color.clear
              .frame(height: 0)
              .id(OnboardingScrollAnchor.top)
            VStack(alignment: .leading, spacing: 22) {
              if store.step != .welcome {
                OnboardingHeader(
                  step: store.step,
                  needsWindowAccess: store.liveSetupRequested && !store.hasAccessibility,
                )
              }
              if store.configurationConflict {
                OnboardingConfigurationConflict(store: store)
              }
              if
                store.step == .workspaces,
                store.isLiveSetup,
                let pausedIndex = store.pausedGuidedPracticeExerciseIndex,
                let pausedExercise = store.pausedGuidedPracticeExercise
              {
                HStack(spacing: 12) {
                  Image(systemName: "play.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                  VStack(alignment: .leading, spacing: 2) {
                    let currentNumber = 6 + pausedIndex + 1
                    let totalLessons = 6 + OnboardingLiveExercise.guidedSequence.count
                    HStack(spacing: 6) {
                      Text("\(currentNumber) / \(totalLessons)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                      Text(pausedExercise.title)
                        .font(.callout.weight(.semibold))
                    }
                    Text("Edit your workspaces freely, then return right where you left off.")
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  }
                  Spacer(minLength: 8)
                  Button("Return to Practice") {
                    store.send(.resumeGuidedPracticeButtonTapped)
                  }
                  .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
                .overlay {
                  RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.24))
                }
              }
              if !isLivePractice {
                if
                  OnboardingStep.optionalSteps.contains(store.step),
                  !(store.step == .environment && store.liveSetupRequested && !store.hasAccessibility)
                {
                  OnboardingLiveExercisePicker(store: store)
                  DisclosureGroup("Preview & Settings", isExpanded: $showsOptionalPreview) {
                    OnboardingStepContent(store: store)
                      .padding(.top, 12)
                  }
                  .onChange(of: store.step, initial: true) { _, _ in
                    showsOptionalPreview = !store.isLiveSetup
                  }
                  .onChange(of: store.isLiveSetup) { _, isLive in
                    showsOptionalPreview = !isLive
                  }
                } else {
                  OnboardingStepContent(store: store)
                }
              }
            }
            .frame(maxWidth: 920, alignment: .topLeading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .top)
          }
          .onChange(of: store.step) { _, _ in
            proxy.scrollTo(OnboardingScrollAnchor.top, anchor: .top)
          }
          .onChange(of: store.aiRecommendation != nil) { wasShowing, isShowing in
            guard !wasShowing, isShowing else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
              proxy.scrollTo(OnboardingScrollAnchor.aiRecommendation, anchor: .top)
            }
          }
          .onChange(of: store.aiRecommendationError) { _, error in
            guard error != nil else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
              proxy.scrollTo(OnboardingScrollAnchor.aiError, anchor: .bottom)
            }
          }
        }
        Divider()
        if store.step == .workspaces, !store.liveSetupRequested {
          OnboardingWindowAccessSummary()
        }
        OnboardingFooter(beginPractice: { afterSheet(.beginPractice) }, store: store)
      }
    }
    .frame(minWidth: 880, minHeight: 620)
    .background {
      OnboardingPracticePanel(
        isPresented: store.isPresented && isLivePractice && !store.configurationConflict && store.alert == nil,
        keepsGuideAboveWindows: store.isPresented ? store.isLiveSetup : nil,
        store: store,
        activation: activation,
      )
      .allowsHitTesting(false)
    }
    .persistentChangeAlert(
      $store.scope(state: \.alert, action: \.alert),
      suppressible: store.alert?.buttons.contains(where: { $0.role == .destructive }) == true,
      suppress: Binding(
        get: { store.suppressConfirmation },
        set: { store.send(.confirmationSuppressionChanged($0)) },
      ),
    )
    .task { store.send(.viewAppeared) }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
      store.send(.displayTopologyChanged)
    }
    .onDisappear {
      pendingSheetAction = nil
      store.send(.viewDisappeared)
    }
    .onChange(of: store.presentationRequest) { _, _ in pendingSheetAction = nil }
    .onChange(of: store.dismissalRequest) { previousRequest, request in
      guard request > previousRequest else { return }
      afterSheet(.dismiss)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEndSheetNotification)) { notification in
      guard
        let pending = pendingSheetAction,
        let window = notification.object as? NSWindow,
        pending.owner == ObjectIdentifier(window)
      else { return }
      pendingSheetAction = nil
      guard pending.presentation == store.presentationRequest else { return }
      perform(pending.action)
    }
  }

  // MARK: Private

  private enum SheetAction {
    case beginPractice
    case dismiss
  }

  private struct PendingSheetAction {
    let owner: ObjectIdentifier
    let presentation: Int
    let action: SheetAction
  }

  @Environment(\.dismissWindow) private var dismissWindow
  @State private var pendingSheetAction: PendingSheetAction?
  @State private var showsOptionalPreview = false

  /// SwiftUI invokes the alert button while AppKit still owns the sheet.
  /// Keep the reviewed page on screen until its window can yield to the HUD.
  private func afterSheet(_ action: SheetAction) {
    if
      let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "onboarding" }),
      window.attachedSheet != nil
    {
      pendingSheetAction = .init(owner: ObjectIdentifier(window), presentation: store.presentationRequest, action: action)
    } else {
      perform(action)
    }
  }

  private func perform(_ action: SheetAction) {
    switch action {
    case .beginPractice:
      guard
        store.isPresented,
        store.step == .workspaces,
        !store.isLiveSetup,
        store.canApply,
        store.normalWorkspaces.contains(where: { !$0.apps.isEmpty })
      else { return }
      store.send(.beginLiveSetupButtonTapped)

    case .dismiss:
      dismissWindow(id: "onboarding")
    }
  }

}

// MARK: - OnboardingSidebar

private struct OnboardingSidebar: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        Image(nsImage: NSApp.applicationIconImage)
          .resizable()
          .frame(width: 36, height: 36)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text("Tatami").font(.headline)
          Text("Guided Setup")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 17)

      ScrollView {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(OnboardingStep.setupSteps) { step in
            stepButton(step)
            if step == .workspaces, needsWindowAccess {
              stepButton(.environment, title: "Window Access")
            }
          }
        }
      }
      .scrollIndicators(.hidden)

      if !store.liveSetupRequested {
        Button {
          store.send(.resetButtonTapped)
        } label: {
          Label("Start Over", systemImage: "arrow.counterclockwise")
            .font(.callout)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
        .padding(.vertical, 14)
      }
    }
    .padding(.horizontal, 12)
    .frame(width: 196)
    .background(.thinMaterial)
  }

  // MARK: Private

  private var needsWindowAccess: Bool {
    store.liveSetupRequested && !store.hasAccessibility
  }

  private func stepButton(_ step: OnboardingStep, title: LocalizedStringResource? = nil) -> some View {
    let selected = step == store.step
    let allowed = store.state.canNavigate(to: step)
    return Button {
      store.send(.stepSelected(step))
    } label: {
      HStack(spacing: 6) {
        Label {
          Text(title ?? step.navigationTitle)
            .frame(maxWidth: .infinity, alignment: .leading)
        } icon: {
          Image(systemName: step.icon)
            .foregroundStyle(selected ? Color.accentColor : .secondary)
            .frame(width: 18)
        }
        if !allowed {
          Image(systemName: "lock.fill")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
        }
      }
      .font(.callout.weight(selected ? .semibold : .regular))
      .padding(.horizontal, 8)
      .padding(.vertical, 8)
      .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
      .opacity(allowed ? 1 : 0.5)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(!allowed)
    .help(allowed ? "" : String(localized: "Allow window control first to practice with your own apps."))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

}

// MARK: - OnboardingHeader

private struct OnboardingHeader: View {
  let step: OnboardingStep
  let needsWindowAccess: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let position = OnboardingStep.setupSteps.firstIndex(of: step) {
        Text("\(position + 1) of \(OnboardingStep.setupSteps.count)")
          .font(.caption.monospacedDigit().weight(.medium))
          .foregroundStyle(.secondary)
      } else if !(needsWindowAccess && step == .environment) {
        Text("Explore More")
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
      }
      Text(needsWindowAccess && step == .environment ? "Allow Tatami to arrange windows" : step.heading)
        .font(.system(size: 32, weight: .semibold))
        .accessibilityAddTraits(.isHeader)
      Text(needsWindowAccess && step == .environment
        ? "macOS asks for Accessibility access when an app moves or focuses other windows."
        : step.subtitle)
        .font(.title3)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

// MARK: - OnboardingFooter

private struct OnboardingFooter: View {

  // MARK: Internal

  let beginPractice: () -> Void

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    HStack(spacing: 12) {
      if store.step == .welcome {
        Button("Skip Setup") { store.send(.skipSetupButtonTapped) }
          .buttonStyle(.borderless)
      } else if let validationMessage = store.validationMessage {
        Label(validationMessage, systemImage: "exclamationmark.triangle")
          .font(.caption)
          .foregroundStyle(.orange)
      } else if store.isLiveSetup, store.step != .switching {
        Label("Changes are saved as you go.", systemImage: "checkmark.circle")
          .font(.caption)
          .foregroundStyle(.secondary)
      } else if !store.liveSetupRequested, store.step != .welcome {
        Label("Nothing changes until you apply the draft.", systemImage: "lock")
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 8)

      if store.step == .welcome {
        Button("Build Workspaces") { store.send(.nextButtonTapped) }
          .buttonStyle(.borderedProminent)
          .keyboardShortcut(.defaultAction)
      } else if store.liveSetupRequested, !store.hasAccessibility {
        Button("Back") { store.send(.stepSelected(.workspaces)) }
      } else if store.step == .workspaces, !store.isLiveSetup {
        Button("Back") { store.send(.backButtonTapped) }
        Button(store.hasAccessibility ? "Practice With My Apps" : "Allow Window Control") {
          showsLivePracticeConsent = true
        }
        .buttonStyle(.borderedProminent)
        .disabled(!store.canApply || !store.normalWorkspaces.contains { !$0.apps.isEmpty })
        .alert("Practice with your open windows?", isPresented: $showsLivePracticeConsent) {
          Button("Continue with My Windows", action: beginPractice)
          Button("Cancel", role: .cancel) { }
        } message: {
          Text(
            "During practice, Tatami brings your workspace apps onto one Desktop per display, then opens, hides, moves, and focuses them. Workspace and shortcut changes are saved as you go."
          )
        }
      } else if OnboardingStep.optionalSteps.contains(store.step) {
        Button("Review Setup") { store.send(.stepSelected(.finish)) }
          .buttonStyle(.borderedProminent)
          .keyboardShortcut(.defaultAction)
      } else {
        if store.step.previous != nil {
          Button("Back") { store.send(.backButtonTapped) }
        }

        if store.step == .finish {
          if store.isLiveSetup {
            Button("Finish Setup") { store.send(.finishLiveSetupButtonTapped) }
              .buttonStyle(.borderedProminent)
              .keyboardShortcut(.defaultAction)
              .disabled(!store.canApply)
          } else {
            Button {
              store.send(.applyButtonTapped)
            } label: {
              if store.isApplying {
                ProgressView().controlSize(.small)
              } else {
                Text("Save Setup")
              }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(store.isApplying || !store.canApply)
          }
        } else if let next = store.step.next {
          if store.isLiveSetup, next == .switching, store.pausedGuidedPracticeExercise != nil {
            Button("Return to Practice") {
              store.send(.resumeGuidedPracticeButtonTapped)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
          } else {
            Button(store.isLiveSetup && next == .switching ? "Practice With My Apps" : next.navigationTitle) {
              store.send(.nextButtonTapped)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
          }
        }
      }
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 13)
  }

  // MARK: Private

  @State private var showsLivePracticeConsent = false

}

// MARK: - OnboardingWindowAccessSummary

private struct OnboardingWindowAccessSummary: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Try it with your own apps")
        .font(.callout.weight(.semibold))
      HStack(alignment: .top, spacing: 16) {
        Label("Open and arrange apps", systemImage: "rectangle.split.2x1")
        Label("Hide apps from other workspaces", systemImage: "eye.slash")
        Label("Live practice saves changes automatically", systemImage: "checkmark.circle")
      }
      .font(.caption)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 24)
    .padding(.top, 13)
  }
}

// MARK: - OnboardingStepContent

private struct OnboardingStepContent: View {
  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    switch store.step {
    case .welcome:
      OnboardingWelcomeStep(store: store)

    case .environment:
      if store.liveSetupRequested, !store.hasAccessibility {
        OnboardingAccessStep(store: store)
      } else {
        OnboardingEnvironmentStep(store: store)
      }

    case .workspaces:
      OnboardingWorkspacesStep(store: store)

    case .switching:
      OnboardingSwitchingStep(store: store)

    case .tiling:
      OnboardingTilingStep(store: store)

    case .borrow:
      OnboardingBorrowStep(store: store)

    case .floating:
      OnboardingFloatingStep(store: store)

    case .focusAndCycling:
      OnboardingFocusCyclingStep(store: store)

    case .finish:
      OnboardingFinishStep(store: store)

    case .controlsAndAutomation:
      VStack(alignment: .leading, spacing: 20) {
        OnboardingAutomationScenario(store: store)
        OnboardingFeedbackScenario(store: store)
        OnboardingSwitchingStep(store: store)
      }
    }
  }
}

// MARK: - OnboardingWelcomeStep

private struct OnboardingWelcomeStep: View {
  let store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 6) {
        Text("Pick up where you left off.")
          .font(.system(size: 38, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        Text("Group apps into workspaces and tile them automatically, right alongside macOS Desktops and Mission Control.")
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      OnboardingWorkspaceTour(config: store.draft, shortcutFor: store.state.shortcut(for:))

      DisclosureGroup("About Window Access") {
        VStack(alignment: .leading, spacing: 4) {
          Text("Tatami uses open app names and display information to help plan your setup.")
          Text("Tatami works with your macOS desktops and Mission Control. System Integrity Protection stays on.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.top, 4)
      }
      .font(.callout)
      .fixedSize(horizontal: false, vertical: true)
    }
  }
}

// MARK: - OnboardingAccessStep

private struct OnboardingAccessStep: View {

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingSection(title: "Accessibility") {
      Text(store.didRequestAccessibility
        ? "Once Tatami is enabled, reopen it to continue here."
        : "Enable Tatami in System Settings to let it arrange your windows.")
        .font(.callout)
        .foregroundStyle(.secondary)

      if store.didRequestAccessibility {
        HStack {
          Button("Relaunch Tatami") { store.send(.relaunchButtonTapped) }
            .buttonStyle(.borderedProminent)
          Button("Open System Settings") { store.send(.grantAccessibilityButtonTapped) }
            .buttonStyle(.borderless)
        }
      } else {
        Button("Open System Settings") {
          store.send(.grantAccessibilityButtonTapped)
        }
        .buttonStyle(.borderedProminent)
      }
    }
  }

}

// MARK: - OnboardingEnvironmentStep

private struct OnboardingEnvironmentStep: View {
  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      OnboardingDisplayScenarios(store: store)

      OnboardingSection(title: "Permissions", subtitle: "Tatami asks only for capabilities used by the features you enable.") {
        VStack(spacing: 14) {
          OnboardingAccessibilityRow(store: store)
          Divider()
          OnboardingPermissionRow(
            title: "Screen Recording",
            detail: store.hasScreenRecording
              ? "Granted — local floating mirrors are available."
              : "Optional. Needed only for Floating mirrors.",
            granted: store.hasScreenRecording,
            buttonTitle: store.hasScreenRecording ? nil : "Grant…",
            action: { store.send(.grantScreenRecordingButtonTapped) },
          )
        }
      }

      if !store.hasAccessibility || !store.hasScreenRecording {
        OnboardingInlineNotice(
          icon: "arrow.clockwise.circle",
          title: "Relaunch after granting access",
          detail: "macOS applies a newly granted permission after Tatami relaunches. Your draft is saved first.",
          tint: .orange,
          buttonTitle: "Relaunch Tatami",
          action: { store.send(.relaunchButtonTapped) },
        )
      }

      HStack(alignment: .top, spacing: 18) {
        OnboardingSection(title: "Startup", subtitle: "Keep the menu-bar workspace manager ready.") {
          Toggle(isOn: $store.draft.settings.general.launchAtLogin) {
            VStack(alignment: .leading, spacing: 3) {
              Text("Launch at login")
              Text("Recommended for a workspace manager.")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
        }
        OnboardingSection(title: "Connected Displays", subtitle: "Workspaces can follow a named display or stay dynamic.") {
          if store.displays.isEmpty {
            Label("No displays found", systemImage: "display.trianglebadge.exclamationmark")
              .foregroundStyle(.secondary)
          } else {
            FlowLayout(spacing: 8) {
              ForEach(store.displays, id: \.self) { display in
                Label(display.name, systemImage: "display")
                  .font(.callout)
                  .padding(.horizontal, 11)
                  .padding(.vertical, 7)
                  .background(Color.secondary.opacity(0.09), in: .capsule)
              }
            }
          }
        }
      }
    }
  }
}

// MARK: - OnboardingWorkspacesStep

private struct OnboardingWorkspacesStep: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    let hasConfiguredWorkspaces = store.activeWorkspaces.contains { !$0.apps.isEmpty }
    VStack(alignment: .leading, spacing: 20) {
      if hasConfiguredWorkspaces {
        OnboardingConfiguredWorkspacesSummary(
          store: store,
          isEditing: $showsManualEditor,
        )

        if showsManualEditor {
          manualEditorContent
        }

        OnboardingWorkflowPlanner(store: store, hasConfiguredWorkspaces: true)
      } else {
        OnboardingWorkflowPlanner(store: store, hasConfiguredWorkspaces: false)

        DisclosureGroup(isExpanded: $showsManualEditor) {
          manualEditorContent
            .padding(.top, 12)
        } label: {
          Text("Set Up Manually Instead")
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
        }
      }
    }
    .onChange(of: hasConfiguredWorkspaces) { wasConfigured, isConfigured in
      if !wasConfigured, isConfigured {
        showsManualEditor = false
      }
    }
  }

  // MARK: Private

  @State private var showsManualEditor = false

  private var manualEditorContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      ForEach(store.workspaceAppGroups) { group in
        OnboardingWorkspaceDraftCard(
          group: group,
          store: store,
        )
      }

      Button {
        store.send(.addWorkspaceButtonTapped)
      } label: {
        Label("Add Workspace", systemImage: "plus")
      }

      DisclosureGroup("Manage All Apps") {
        VStack(alignment: .leading, spacing: 12) {
          OnboardingAppGroup(
            title: String(localized: "Not managed"),
            icon: "minus.circle",
            tint: .secondary,
            apps: store.unassignedApps,
            emptyMessage: "Every discovered app has a destination",
            workspaces: store.activeWorkspaces,
            destination: { _ in .unassigned },
            onDestinationChanged: assign,
          )

          if !store.sharedKnownApps.isEmpty {
            OnboardingAppGroup(
              title: String(localized: "Shared Apps"),
              icon: "square.on.square",
              tint: .purple,
              apps: store.sharedKnownApps,
              emptyMessage: "No shared apps",
              workspaces: store.activeWorkspaces,
              destination: { _ in .shared },
              onDestinationChanged: assign,
            )
          }

          Button {
            store.send(.chooseAppButtonTapped(workspaceID: nil))
          } label: {
            Label("Choose an App from Files…", systemImage: "folder")
          }
        }
        .padding(.top, 10)
      }

      DisclosureGroup("See Workspace Examples") {
        OnboardingRoleBlueprintGallery()
          .padding(.top, 10)
      }
    }
  }

  private func assign(_ app: MacApp, to destination: OnboardingAppDestination) {
    store.send(.appDestinationChanged(app.bundleIdentifier, destination))
  }

}

// MARK: - OnboardingConfiguredWorkspacesSummary

private struct OnboardingConfiguredWorkspacesSummary: View {
  let store: StoreOf<OnboardingFeature>

  @Binding var isEditing: Bool

  var body: some View {
    OnboardingSection(
      title: "Your Workspaces",
      subtitle: "Ready to use as-is, or customize names, apps, and keys anytime.",
    ) {
      VStack(spacing: 8) {
        ForEach(store.workspaceAppGroups) { group in
          let workspace = group.workspace
          let symbol = workspace.symbolIconName
            ?? (workspace.kind == .scratchpad ? "rectangle.righthalf.inset.filled" : "square.stack.3d.up")
          HStack(spacing: 11) {
            Image(systemName: symbol)
              .font(.callout.weight(.semibold))
              .foregroundStyle(Color.accentColor)
              .frame(width: 30, height: 30)
              .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
              HStack(spacing: 6) {
                Text(workspace.name)
                  .font(.callout.weight(.semibold))
                if workspace.kind == .scratchpad {
                  Text("Scratchpad")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12), in: .capsule)
                }
                if store.displays.count > 1, workspace.kind == .normal, let displayHint = workspace.displayHint {
                  Label(displayHint.name, systemImage: "display")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.12), in: .capsule)
                    .lineLimit(1)
                }
                ForEach(workspace.stackGroups) { stackGroup in
                  let isSingleApp = stackGroup.bundleIdentifiers.count == 1
                  Label(
                    isSingleApp
                      ? LocalizedStringResource("\(stackGroup.name) windows")
                      : LocalizedStringResource(stringLiteral: stackGroup.name),
                    systemImage: isSingleApp ? "square.stack.3d.down.right" : "rectangle.stack.fill",
                  )
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(.green)
                  .padding(.horizontal, 6)
                  .padding(.vertical, 2)
                  .background(Color.green.opacity(0.13), in: .capsule)
                  .lineLimit(1)
                }
                if workspace.apps.contains(where: { $0.layout == .floating }) {
                  Text("Always on Top")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.13), in: .capsule)
                }
                if let key = workspace.keyEquivalent?.uppercased() {
                  Text(verbatim: key)
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 4))
                }
              }
              if group.apps.isEmpty {
                Text("No apps assigned yet")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              } else {
                Text(group.apps.map(\.name).formatted(.list(type: .and)))
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
            }
            Spacer(minLength: 8)
            HStack(spacing: 5) {
              ForEach(group.apps, id: \.bundleIdentifier) { app in
                AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
                  .frame(width: 24, height: 24)
                  .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                  .accessibilityHidden(true)
              }
            }
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 10)
          .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: 11, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
              .strokeBorder(Color.primary.opacity(0.07))
          }
        }
        if store.displays.count > 1, let chains = store.activeProfile?.workspaceChains, !chains.isEmpty {
          let nameByID = Dictionary(uniqueKeysWithValues: store.activeWorkspaces.map { ($0.id, $0.name) })
          let chainDescriptions = chains.compactMap { chain -> String? in
            let names = chain.workspaceIDs.compactMap { nameByID[$0] }
            return names.count >= 2 ? names.joined(separator: " ↔ ") : nil
          }
          if !chainDescriptions.isEmpty {
            HStack(spacing: 11) {
              Image(systemName: "link")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 30, height: 30)
                .background(Color.blue.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
              VStack(alignment: .leading, spacing: 3) {
                Text("Linked Displays")
                  .font(.callout.weight(.semibold))
                Text(chainDescriptions.joined(separator: " · "))
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer(minLength: 8)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.blue.opacity(0.05), in: .rect(cornerRadius: 11, style: .continuous))
            .overlay {
              RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.blue.opacity(0.20), lineWidth: 1)
            }
          }
        }
      }

      HStack {
        Button {
          withAnimation(OnboardingMotion.interaction) {
            isEditing.toggle()
          }
        } label: {
          Label(
            isEditing ? "Hide Editor" : "Customize Workspaces",
            systemImage: isEditing ? "chevron.up" : "slider.horizontal.3",
          )
        }
        Spacer()
      }
      .padding(.top, 2)
    }
  }
}

// MARK: - OnboardingWorkspaceDraftCard

private struct OnboardingWorkspaceDraftCard: View {
  let group: OnboardingWorkspaceAppGroup
  let store: StoreOf<OnboardingFeature>

  var body: some View {
    let workspace = group.workspace
    VStack(alignment: .leading, spacing: 10) {
      OnboardingWorkspaceEditorRow(
        workspace: workspace,
        displays: store.displays,
        canDelete: workspace.kind == .scratchpad || store.normalWorkspaces.count > 1,
        onNameChanged: { store.send(.workspaceNameChanged(workspace.id, $0)) },
        onKeyChanged: { store.send(.workspaceKeyChanged(workspace.id, $0)) },
        onDisplayChanged: { store.send(.workspaceDisplayChanged(workspace.id, $0)) },
        onDelete: { store.send(.deleteWorkspaceButtonTapped(workspace.id)) },
      )

      HStack {
        Menu {
          ForEach(store.unassignedApps, id: \.bundleIdentifier) { app in
            Button(app.name) {
              store.send(.appDestinationChanged(app.bundleIdentifier, .workspace(workspace.id)))
            }
          }
          if !store.unassignedApps.isEmpty {
            Divider()
          }
          Button("Choose an App from Files…") {
            store.send(.chooseAppButtonTapped(workspaceID: workspace.id))
          }
        } label: {
          Label("Add App", systemImage: "plus")
        }
        Spacer()
      }

      if !group.apps.isEmpty {
        OnboardingAppGrid(
          apps: group.apps,
          workspaces: store.activeWorkspaces,
          destination: { _ in .workspace(workspace.id) },
          onDestinationChanged: { app, destination in
            store.send(.appDestinationChanged(app.bundleIdentifier, destination, from: workspace.id))
          },
        )
      }
    }
    .padding(14)
    .background(.background, in: .rect(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(Color.primary.opacity(0.09))
        .allowsHitTesting(false)
    }
  }
}

// MARK: - OnboardingWorkflowPlanner

private struct OnboardingWorkflowPlanner: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>
  let hasConfiguredWorkspaces: Bool

  var body: some View {
    OnboardingSection(
      title: "Shape Your Daily Workflow",
      subtitle: "Pick the tags and apps that match how you work, and let AI draft your workspaces.",
    ) {
      DisclosureGroup(isExpanded: $showsAIPlanner) {
        OnboardingAIRecommendationSection(store: store)
          .padding(.top, 14)
      } label: {
        Label("Get AI Workspace Suggestions", systemImage: "sparkles")
          .font(.callout.weight(.semibold))
          .foregroundStyle(.primary)
      }
      .onAppear {
        if !didInitializeDisclosure {
          didInitializeDisclosure = true
          showsAIPlanner = !hasConfiguredWorkspaces
        }
      }
      .onChange(of: hasConfiguredWorkspaces) { wasConfigured, isConfigured in
        if !wasConfigured, isConfigured {
          showsAIPlanner = false
        }
      }

      if let recommendation = store.aiRecommendation {
        Divider()
          .padding(.vertical, 4)
        OnboardingWorkflowProposal(
          recommendation: recommendation,
          changes: store.aiRecommendationChanges,
          sharedApps: store.aiRecommendationSharedApps,
          onDismiss: { store.send(.aiRecommendationDismissButtonTapped) },
          onApply: { store.send(.aiRecommendationApplyButtonTapped) },
        )
        .id(OnboardingScrollAnchor.aiRecommendation)
      }
    }
  }

  // MARK: Private

  @State private var showsAIPlanner = true
  @State private var didInitializeDisclosure = false

}

// MARK: - OnboardingWorkflowProposal

private struct OnboardingWorkflowProposal: View {
  let recommendation: OnboardingRecommendation
  let changes: [OnboardingRecommendationChange]
  let sharedApps: [MacApp]
  let onDismiss: () -> Void
  let onApply: () -> Void

  var body: some View {
    let aiGradient = LinearGradient(
      colors: [.indigo, .purple, .pink],
      startPoint: .topLeading,
      endPoint: .bottomTrailing,
    )
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 7) {
        Image(systemName: "sparkles")
          .font(.callout.weight(.semibold))
          .foregroundStyle(aiGradient)
          .accessibilityHidden(true)
        Text("Suggested Workspaces")
          .font(.headline)
      }
      VStack(spacing: 8) {
        ForEach(recommendation.workspaces, id: \.name) { workspace in
          let apps = changes.filter { $0.destinationName == workspace.name }.map(\.app)
          let appNameByID = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleIdentifier, $0.name) })
          let stackGroupLabels: [(names: [String], isSingleApp: Bool)] = workspace.stackGroups.compactMap { group in
            let names = group.compactMap { appNameByID[$0] }
            guard !names.isEmpty else { return nil }
            return (names, names.count == 1)
          }
          let floatingNames = apps
            .filter { workspace.floatingBundleIdentifiers.contains($0.bundleIdentifier) }
            .map(\.name)
          let symbol = workspace.symbolIconName
            ?? (workspace.kind == .scratchpad ? "rectangle.righthalf.inset.filled" : "square.stack.3d.up")
          HStack(spacing: 11) {
            Image(systemName: symbol)
              .font(.callout.weight(.semibold))
              .foregroundStyle(Color.accentColor)
              .frame(width: 30, height: 30)
              .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
              HStack(spacing: 6) {
                Text(workspace.name)
                  .font(.callout.weight(.semibold))
                if workspace.kind == .scratchpad {
                  Text("Scratchpad")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12), in: .capsule)
                }
                if let displayName = workspace.displayName {
                  Label(displayName, systemImage: "display")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.12), in: .capsule)
                    .lineLimit(1)
                }
                ForEach(Array(stackGroupLabels.enumerated()), id: \.offset) { _, group in
                  Label(
                    group.isSingleApp
                      ? LocalizedStringResource("\(group.names[0]) windows")
                      : LocalizedStringResource(stringLiteral: group.names.formatted(.list(type: .and))),
                    systemImage: group.isSingleApp ? "square.stack.3d.down.right" : "rectangle.stack.fill",
                  )
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(.green)
                  .padding(.horizontal, 6)
                  .padding(.vertical, 2)
                  .background(Color.green.opacity(0.13), in: .capsule)
                  .lineLimit(1)
                }
                if !floatingNames.isEmpty {
                  Label(
                    floatingNames.formatted(.list(type: .and)),
                    systemImage: "macwindow.on.rectangle",
                  )
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(.orange)
                  .padding(.horizontal, 6)
                  .padding(.vertical, 2)
                  .background(Color.orange.opacity(0.13), in: .capsule)
                  .lineLimit(1)
                }
              }
              if apps.isEmpty {
                Text("No apps assigned yet")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              } else {
                Text(apps.map(\.name).formatted(.list(type: .and)))
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
            }
            Spacer(minLength: 8)
            HStack(spacing: 5) {
              ForEach(apps, id: \.bundleIdentifier) { app in
                AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
                  .frame(width: 24, height: 24)
                  .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                  .accessibilityHidden(true)
              }
            }
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 10)
          .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: 11, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
              .strokeBorder(aiGradient.opacity(0.24), lineWidth: 1)
          }
        }

        if !recommendation.workspaceChains.isEmpty {
          HStack(spacing: 11) {
            Image(systemName: "link")
              .font(.callout.weight(.semibold))
              .foregroundStyle(.blue)
              .frame(width: 30, height: 30)
              .background(Color.blue.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
              Text("Linked Displays")
                .font(.callout.weight(.semibold))
              Text(
                recommendation.workspaceChains
                  .lazy.map { $0.joined(separator: " ↔ ") }
                  .joined(separator: " · ")
              )
              .font(.caption)
              .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 10)
          .background(Color.blue.opacity(0.05), in: .rect(cornerRadius: 11, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
              .strokeBorder(Color.blue.opacity(0.22), lineWidth: 1)
          }
        }

        if !sharedApps.isEmpty {
          HStack(spacing: 11) {
            Image(systemName: "person.2.fill")
              .font(.callout.weight(.semibold))
              .foregroundStyle(.teal)
              .frame(width: 30, height: 30)
              .background(Color.teal.opacity(0.14), in: .rect(cornerRadius: 8, style: .continuous))
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
              Text("Shared Apps")
                .font(.callout.weight(.semibold))
              Text(sharedApps.map(\.name).formatted(.list(type: .and)))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            HStack(spacing: 5) {
              ForEach(sharedApps, id: \.bundleIdentifier) { app in
                AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
                  .frame(width: 24, height: 24)
                  .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                  .accessibilityHidden(true)
              }
            }
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 10)
          .background(Color.teal.opacity(0.05), in: .rect(cornerRadius: 11, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
              .strokeBorder(Color.teal.opacity(0.24), lineWidth: 1)
          }
        }
      }
      HStack {
        Spacer()
        Button("Dismiss", action: onDismiss)
        Button("Use These Workspaces", action: onApply)
          .buttonStyle(.borderedProminent)
      }
      .padding(.top, 2)
    }
  }
}

// MARK: - OnboardingAIRecommendationSection

private struct OnboardingAIRecommendationSection: View {
  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    let selectedTagCount =
      store.selectedWorkflowRoles.count
        + store.selectedWorkflowActivities.count
        + store.selectedWorkflowHabits.count
        + store.selectedAppDecisionIDs.count
    let appByID = Dictionary(uniqueKeysWithValues: store.allKnownApps.map { ($0.bundleIdentifier, $0) })

    VStack(alignment: .leading, spacing: 18) {
      if store.displays.count > 1 {
        HStack(spacing: 8) {
          Image(systemName: "display.2")
            .font(.callout.weight(.semibold))
            .foregroundStyle(.blue)
            .accessibilityHidden(true)
          Text("\(store.displays.count) displays connected")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary)
          FlowLayout(spacing: 6) {
            ForEach(Array(store.displays.enumerated()), id: \.element) { index, display in
              HStack(spacing: 4) {
                Text(display.name)
                  .font(.caption2.weight(.medium))
                if index == 0 {
                  Text("Main")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.blue)
                }
              }
              .padding(.horizontal, 7)
              .padding(.vertical, 3)
              .background(Color.blue.opacity(0.09), in: .capsule)
            }
          }
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.blue.opacity(0.05), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.blue.opacity(0.18), lineWidth: 1)
        }
      }

      VStack(alignment: .leading, spacing: 9) {
        HStack(spacing: 8) {
          Text("Apps you use often")
            .font(.callout.weight(.semibold))
          if !store.selectedRecommendationAppIDs.isEmpty {
            Text(verbatim: "\(store.selectedRecommendationAppIDs.count)")
              .font(.caption2.monospacedDigit().weight(.semibold))
              .foregroundStyle(Color.accentColor)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(Color.accentColor.opacity(0.12), in: .capsule)
          }
          Spacer()
          if !store.selectedRecommendationAppIDs.isEmpty {
            Button("Clear") {
              store.send(.clearRecommendationAppsButtonTapped)
            }
            .buttonStyle(.borderless)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
          }
        }
        VStack(alignment: .leading, spacing: 10) {
          FlowLayout(spacing: 8) {
            ForEach(store.recommendationAppChoices, id: \.bundleIdentifier) { app in
              let selected = store.selectedRecommendationAppIDs.contains(app.bundleIdentifier)
              OnboardingAppChip(app: app, selected: selected) {
                store.send(.recommendationAppToggled(app.bundleIdentifier))
              }
            }
            OnboardingAddAppChip {
              store.send(.chooseRecommendationAppButtonTapped)
            }
          }
          Text(
            store.selectedRecommendationAppIDs.isEmpty
              ? "Pick the apps you use most, and matching workflow tags will appear below."
              : "AI will organize the \(store.selectedRecommendationAppIDs.count) selected apps into workspaces."
          )
          .font(.caption)
          .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.028), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.07))
        }
      }

      VStack(alignment: .leading, spacing: 9) {
        HStack(spacing: 8) {
          Text("Tags that fit your workflow")
            .font(.callout.weight(.semibold))
          if selectedTagCount > 0 {
            Text(verbatim: "\(selectedTagCount)")
              .font(.caption2.monospacedDigit().weight(.semibold))
              .foregroundStyle(Color.accentColor)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(Color.accentColor.opacity(0.12), in: .capsule)
          }
          if store.isSuggestingAppDecisions {
            HStack(spacing: 5) {
              ProgressView()
                .controlSize(.mini)
              Text("Tailoring for your apps…")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .transition(.opacity)
          }
        }
        .animation(OnboardingMotion.interaction, value: store.isSuggestingAppDecisions)

        FlowLayout(spacing: 8) {
          ForEach(OnboardingWorkflowRole.allCases) { role in
            let selected = store.selectedWorkflowRoles.contains(role)
            OnboardingTagChip(
              title: role.displayName,
              icon: role.icon,
              selected: selected,
            ) {
              store.send(.workflowRoleTapped(role))
            }
          }
          ForEach(store.visibleWorkflowActivities) { activity in
            let selected = store.selectedWorkflowActivities.contains(activity)
            OnboardingTagChip(
              title: activity.displayName,
              icon: activity.icon,
              selected: selected,
            ) {
              store.send(.workflowActivityToggled(activity))
            }
            .transition(.scale(scale: 0.92).combined(with: .opacity))
          }
          ForEach(store.visibleWorkflowHabits) { habit in
            let selected = store.selectedWorkflowHabits.contains(habit)
            OnboardingTagChip(
              title: habit.displayName,
              icon: habit.icon,
              selected: selected,
            ) {
              store.send(.workflowHabitToggled(habit))
            }
            .transition(.scale(scale: 0.92).combined(with: .opacity))
          }
          ForEach(store.suggestedAppDecisions) { decision in
            let apps = decision.bundleIdentifiers.compactMap { appByID[$0] }
            if !apps.isEmpty {
              let selected = store.selectedAppDecisionIDs.contains(decision.id)
              OnboardingAIDecisionChip(
                decision: decision,
                apps: apps,
                selected: selected,
              ) {
                store.send(.appDecisionToggled(decision.id))
              }
              .transition(.scale(scale: 0.90).combined(with: .opacity))
            }
          }
        }
        .animation(OnboardingMotion.interaction, value: store.visibleWorkflowActivities)
        .animation(OnboardingMotion.interaction, value: store.visibleWorkflowHabits)
        .animation(OnboardingMotion.interaction, value: store.suggestedAppDecisions)
      }

      TextField(
        "Optional note (e.g. peek at chat only when needed)",
        text: $store.recurringWork,
      )
      .textFieldStyle(.roundedBorder)

      if store.availableLocalAIAgentStatuses.isEmpty, !store.hasCheckedLocalAgents {
        HStack {
          ProgressView().controlSize(.small)
          Text("Looking for Codex, Claude Code, and Antigravity…").font(.callout)
        }
      } else if !store.availableLocalAIAgentStatuses.isEmpty {
        OnboardingLocalAIAgentCard(
          allStatuses: store.localAIAgentStatuses,
          availableStatuses: store.availableLocalAIAgentStatuses,
          customPaths: store.customLocalAIAgentPaths,
          customModels: store.customLocalAIAgentModels,
          customEfforts: store.customLocalAIAgentEfforts,
          activeAgent: store.activeLocalAIAgent,
          isGenerating: store.isGeneratingRecommendation,
          canRequest: store.canRequestAIRecommendation && store.hasCheckedLocalAgents,
          onSelectAgent: { store.send(.localAIAgentRecommendationButtonTapped($0)) },
          onCancel: { store.send(.aiRecommendationCancelButtonTapped) },
          onPathChanged: { store.send(.localAIAgentPathChanged($0, $1)) },
          onModelChanged: { store.send(.localAIAgentModelChanged($0, $1)) },
          onEffortChanged: { store.send(.localAIAgentEffortChanged($0, $1)) },
          onChooseBinary: { store.send(.chooseLocalAIAgentBinaryButtonTapped($0)) },
          onResetPath: { store.send(.resetLocalAIAgentPathButtonTapped($0)) },
        )
      } else {
        OnboardingExternalAIRecommendationCard(
          canCopyPrompt: store.canRequestAIRecommendation,
          promptCopied: store.externalAIPromptCopied,
          isPrimary: true,
          onCopyPrompt: { store.send(.externalAIPromptCopyButtonTapped) },
          onPasteResult: { store.send(.externalAIResponsePasteButtonTapped) },
        )
      }

      HStack(spacing: 12) {
        Image(systemName: "desktopcomputer")
          .font(.callout.weight(.semibold))
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 7, style: .continuous))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text("Quick suggestion on this Mac")
            .font(.callout.weight(.medium))
          if case .unavailable(let reason) = store.aiRecommendationAvailability {
            Text(reason)
              .font(.caption)
              .foregroundStyle(.secondary)
          } else {
            Text("Runs privately offline with Apple Intelligence.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Spacer(minLength: 8)
        Button {
          store.send(.aiRecommendationButtonTapped)
        } label: {
          if store.isGeneratingRecommendation, store.activeLocalAIAgent == nil {
            HStack(spacing: 6) {
              ProgressView().controlSize(.small)
              Text("Thinking…")
            }
          } else {
            Label("Suggest on This Mac", systemImage: "sparkles")
          }
        }
        .buttonStyle(.bordered)
        .disabled(
          store.aiRecommendationAvailability != .available
            || !store.canRequestAIRecommendation
            || store.isGeneratingRecommendation
        )
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
      .background(Color.primary.opacity(0.025), in: .rect(cornerRadius: 11, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
      }

      if !store.availableLocalAIAgentStatuses.isEmpty {
        DisclosureGroup("Or Copy Prompt for Web AI") {
          OnboardingExternalAIRecommendationCard(
            canCopyPrompt: store.canRequestAIRecommendation,
            promptCopied: store.externalAIPromptCopied,
            isPrimary: false,
            onCopyPrompt: { store.send(.externalAIPromptCopyButtonTapped) },
            onPasteResult: { store.send(.externalAIResponsePasteButtonTapped) },
          )
          .padding(.top, 8)
        }
      } else if store.hasCheckedLocalAgents {
        DisclosureGroup("Set Custom AI CLI Paths") {
          OnboardingLocalAIAgentPathsEditor(
            statuses: store.localAIAgentStatuses,
            customPaths: store.customLocalAIAgentPaths,
            customModels: store.customLocalAIAgentModels,
            customEfforts: store.customLocalAIAgentEfforts,
            onPathChanged: { store.send(.localAIAgentPathChanged($0, $1)) },
            onModelChanged: { store.send(.localAIAgentModelChanged($0, $1)) },
            onEffortChanged: { store.send(.localAIAgentEffortChanged($0, $1)) },
            onChooseBinary: { store.send(.chooseLocalAIAgentBinaryButtonTapped($0)) },
            onResetPath: { store.send(.resetLocalAIAgentPathButtonTapped($0)) },
          )
          .padding(.top, 8)
        }
      }

      DisclosureGroup("Suggestion Options") {
        VStack(alignment: .leading, spacing: 8) {
          Picker("Context density", selection: $store.contextStyle) {
            ForEach(OnboardingContextStyle.allCases) { style in
              Text(style.displayName).tag(style)
            }
          }
          .pickerStyle(.segmented)
          Text(store.contextStyle.detail)
            .font(.caption)
            .foregroundStyle(.secondary)
          VStack(alignment: .leading, spacing: 4) {
            Toggle("Include a one-app quick-access context for brief side work", isOn: $store.prefersScratchpads)
            Text(
              "This stays out of normal cycling and is summoned temporarily. AI only uses it when that app remains useful beside another workspace on your available screen space."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
          }
        }
        .padding(.top, 8)
      }

      if let error = store.aiRecommendationError {
        Label(error, systemImage: "exclamationmark.triangle.fill")
          .font(.caption)
          .foregroundStyle(.orange)
          .id(OnboardingScrollAnchor.aiError)
      }
    }
  }
}

// MARK: - OnboardingLocalAIAgentCard

private struct OnboardingLocalAIAgentCard: View {

  // MARK: Internal

  let allStatuses: [OnboardingLocalAIAgentStatus]
  let availableStatuses: [OnboardingLocalAIAgentStatus]
  let customPaths: [OnboardingLocalAIAgent: String]
  let customModels: [OnboardingLocalAIAgent: String]
  let customEfforts: [OnboardingLocalAIAgent: String]
  let activeAgent: OnboardingLocalAIAgent?
  let isGenerating: Bool
  let canRequest: Bool
  let onSelectAgent: (OnboardingLocalAIAgent) -> Void
  let onCancel: () -> Void
  let onPathChanged: (OnboardingLocalAIAgent, String) -> Void
  let onModelChanged: (OnboardingLocalAIAgent, String?) -> Void
  let onEffortChanged: (OnboardingLocalAIAgent, String?) -> Void
  let onChooseBinary: (OnboardingLocalAIAgent) -> Void
  let onResetPath: (OnboardingLocalAIAgent) -> Void

  var body: some View {
    let aiGradient = LinearGradient(
      colors: [.cyan, .indigo, .purple, .pink],
      startPoint: .topLeading,
      endPoint: .bottomTrailing,
    )

    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "sparkles")
          .font(.callout.weight(.bold))
          .foregroundStyle(aiGradient)
          .frame(width: 28, height: 28)
          .background(aiGradient.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text("Ask Your Installed AI CLI")
              .font(.callout.weight(.semibold))
            Text("Recommended")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(Color.accentColor)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(Color.accentColor.opacity(0.14), in: .capsule)
          }
          Text("Runs directly through your local CLI with your existing sign-in, no copy-paste needed.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        Spacer(minLength: 4)

        Button {
          withAnimation(OnboardingMotion.interaction) {
            showsPathEditor.toggle()
          }
        } label: {
          Label("CLI Settings", systemImage: "slider.horizontal.3")
            .font(.caption.weight(.medium))
            .foregroundStyle(showsPathEditor ? Color.accentColor : .secondary)
        }
        .buttonStyle(.borderless)
      }

      FlowLayout(spacing: 8) {
        ForEach(availableStatuses) { status in
          let agent = status.agent
          let isRunningThis = isGenerating && activeAgent == agent
          let modelSummary = activeModelEffortSummary(for: status)
          Button {
            onSelectAgent(agent)
          } label: {
            HStack(spacing: 8) {
              if isRunningThis {
                ProgressView()
                  .controlSize(.small)
              } else {
                agentIcon(for: agent)
              }
              VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                  Text(verbatim: agent.displayName)
                    .font(.callout.weight(.semibold))
                  if let modelSummary {
                    Text(verbatim: modelSummary)
                      .font(.caption2.weight(.medium))
                      .foregroundStyle(.secondary)
                      .padding(.horizontal, 5)
                      .padding(.vertical, 1)
                      .background(Color.primary.opacity(0.06), in: .capsule)
                      .lineLimit(1)
                  }
                }
                accountBadge(for: status.accountState)
              }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isRunningThis ? Color.accentColor : .primary)
            .background(
              isRunningThis ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06),
              in: .rect(cornerRadius: 10, style: .continuous),
            )
            .overlay {
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                  isRunningThis ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.12),
                  lineWidth: 1,
                )
            }
          }
          .buttonStyle(.plain)
          .disabled(!canRequest || isGenerating)
          .opacity((!canRequest || (isGenerating && !isRunningThis)) ? 0.5 : 1)
          .help(status.effectivePath ?? "")
        }

        if isGenerating, let activeAgent {
          HStack(spacing: 8) {
            Text("Asking \(activeAgent.displayName)…")
              .font(.caption)
              .foregroundStyle(.secondary)
            Button("Cancel", action: onCancel)
              .buttonStyle(.borderless)
              .font(.caption.weight(.medium))
          }
          .padding(.leading, 4)
        }
      }

      if showsPathEditor {
        Divider()
          .opacity(0.6)
        OnboardingLocalAIAgentPathsEditor(
          statuses: allStatuses,
          customPaths: customPaths,
          customModels: customModels,
          customEfforts: customEfforts,
          onPathChanged: onPathChanged,
          onModelChanged: onModelChanged,
          onEffortChanged: onEffortChanged,
          onChooseBinary: onChooseBinary,
          onResetPath: onResetPath,
        )
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      RoundedRectangle(cornerRadius: 13, style: .continuous)
        .fill(Color.primary.opacity(0.03))
        .overlay {
          RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(aiGradient.opacity(0.05))
        }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 13, style: .continuous)
        .strokeBorder(aiGradient.opacity(0.34), lineWidth: 1.1)
    }
  }

  // MARK: Private

  @State private var showsPathEditor = false

  private func activeModelEffortSummary(for status: OnboardingLocalAIAgentStatus) -> String? {
    let model = customModels[status.agent] ?? status.detectedModel
    let effort = customEfforts[status.agent] ?? status.detectedEffort
    let parts = [model, effort].compactMap { value -> String? in
      guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
        return nil
      }
      return trimmed
    }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  private func agentIcon(for agent: OnboardingLocalAIAgent) -> some View {
    AppIcon(bundleIdentifier: agent.companionAppBundleIdentifier, iconPath: nil, fallbackSystemImage: "terminal.fill")
      .frame(width: 20, height: 20)
      .font(.callout.weight(.semibold))
      .foregroundStyle(Color.accentColor)
      .shadow(color: .black.opacity(0.14), radius: 1.5, y: 0.5)
      .accessibilityHidden(true)
  }

  @ContentBuilder
  private func accountBadge(for accountState: OnboardingLocalAIAgentStatus.AccountState) -> some View {
    switch accountState {
    case .signedIn(let detail):
      HStack(spacing: 4) {
        Circle()
          .fill(.green)
          .frame(width: 5.5, height: 5.5)
        if let detail, !detail.isEmpty {
          Text(verbatim: detail)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        } else {
          Text("Signed in")
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
      }

    case .customProvider(let provider):
      Text("Provider · \(provider)")
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)

    case .signedOut:
      HStack(spacing: 4) {
        Circle()
          .fill(.orange)
          .frame(width: 5.5, height: 5.5)
        Text("Not signed in")
          .font(.caption2)
          .foregroundStyle(.orange)
      }

    case .unknown:
      Text("CLI detected")
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
  }

}

// MARK: - OnboardingAgentPathField

/// Keep editing local. Probing every partial path can remove the editor
/// itself while the user is still typing the path to their only CLI.
private struct OnboardingAgentPathField: View {

  // MARK: Internal

  let placeholder: String
  let path: String
  let onCommit: (String) -> Void

  var body: some View {
    TextField(placeholder, text: Binding(get: { draft ?? path }, set: { draft = $0 }))
      .textFieldStyle(.roundedBorder)
      .font(.caption.monospaced())
      .focused($focused)
      .onSubmit(commit)
      .onChange(of: focused) { _, isFocused in
        if !isFocused {
          commit()
        }
      }
  }

  // MARK: Private

  @State private var draft: String?
  @FocusState private var focused: Bool

  private func commit() {
    guard let draft else { return }
    self.draft = nil
    if draft != path {
      onCommit(draft)
    }
  }

}

// MARK: - OnboardingLocalAIAgentPathsEditor

private struct OnboardingLocalAIAgentPathsEditor: View {
  let statuses: [OnboardingLocalAIAgentStatus]
  let customPaths: [OnboardingLocalAIAgent: String]
  let customModels: [OnboardingLocalAIAgent: String]
  let customEfforts: [OnboardingLocalAIAgent: String]
  let onPathChanged: (OnboardingLocalAIAgent, String) -> Void
  let onModelChanged: (OnboardingLocalAIAgent, String?) -> Void
  let onEffortChanged: (OnboardingLocalAIAgent, String?) -> Void
  let onChooseBinary: (OnboardingLocalAIAgent) -> Void
  let onResetPath: (OnboardingLocalAIAgent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(statuses) { status in
        let agent = status.agent
        let modelBinding = Binding<String>(
          get: { customModels[agent] ?? "" },
          set: { onModelChanged(agent, $0.isEmpty ? nil : $0) },
        )
        let effortBinding = Binding<String>(
          get: { customEfforts[agent] ?? "" },
          set: { onEffortChanged(agent, $0.isEmpty ? nil : $0) },
        )
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 8) {
            Text(verbatim: agent.displayName)
              .font(.caption.weight(.semibold))
              .frame(width: 82, alignment: .leading)
            OnboardingAgentPathField(
              placeholder: status.detectedPath ?? String(localized: "Not found in PATH"),
              path: customPaths[agent] ?? "",
              onCommit: { onPathChanged(agent, $0) },
            )
            Button("Choose…") {
              onChooseBinary(agent)
            }
            .controlSize(.small)
            if customPaths[agent]?.isEmpty == false {
              Button("Reset") {
                onResetPath(agent)
              }
              .buttonStyle(.borderless)
              .font(.caption)
            }
          }

          HStack(spacing: 10) {
            Spacer()
              .frame(width: 82)
            HStack(spacing: 6) {
              Text("Model")
                .font(.caption2)
                .foregroundStyle(.secondary)
              Picker("Model", selection: modelBinding) {
                if let detected = status.detectedModel {
                  Text("Default (\(detected))").tag("")
                } else {
                  Text("CLI Default").tag("")
                }
                ForEach(status.availableModels) { option in
                  Text(verbatim: option.displayName).tag(option.id)
                }
              }
              .labelsHidden()
              .controlSize(.small)
              .frame(maxWidth: 190)
            }

            HStack(spacing: 6) {
              Text("Effort")
                .font(.caption2)
                .foregroundStyle(.secondary)
              Picker("Effort", selection: effortBinding) {
                if let detected = status.detectedEffort {
                  Text("Default (\(detected))").tag("")
                } else {
                  Text("CLI Default").tag("")
                }
                ForEach(status.supportedEfforts, id: \.self) { effort in
                  Text(verbatim: effort).tag(effort)
                }
              }
              .labelsHidden()
              .controlSize(.small)
              .frame(maxWidth: 120)
            }
            Spacer(minLength: 0)
          }
        }
      }
    }
  }
}

// MARK: - OnboardingExternalAIRecommendationCard

private struct OnboardingExternalAIRecommendationCard: View {

  // MARK: Internal

  let canCopyPrompt: Bool
  let promptCopied: Bool
  let isPrimary: Bool
  let onCopyPrompt: () -> Void
  let onPasteResult: () -> Void

  var body: some View {
    let aiGradient = LinearGradient(
      colors: [.cyan, .indigo, .purple, .pink],
      startPoint: .topLeading,
      endPoint: .bottomTrailing,
    )

    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "sparkles")
          .font(.callout.weight(.bold))
          .foregroundStyle(aiGradient)
          .frame(width: 28, height: 28)
          .background(aiGradient.opacity(0.12), in: .rect(cornerRadius: 8, style: .continuous))
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text("Ask ChatGPT, Claude, or Gemini")
              .font(.callout.weight(.semibold))
            if isPrimary {
              Text("Recommended")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.accentColor.opacity(0.14), in: .capsule)
            }
          }
          Text("Best results for custom apps, multi-window stacks, and multi-display setups.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }

      FlowLayout(spacing: 8) {
        if promptCopied {
          Button(action: onCopyPrompt) {
            Label("1. Prompt Copied", systemImage: "checkmark.circle.fill")
          }
          .buttonStyle(.bordered)
          .tint(.green)
          .disabled(!canCopyPrompt)
        } else {
          Button(action: onCopyPrompt) {
            Label("1. Copy Prompt", systemImage: "doc.on.doc")
          }
          .buttonStyle(.borderedProminent)
          .disabled(!canCopyPrompt)
        }

        HStack(spacing: 5) {
          Text(verbatim: "2.")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          externalAILink(title: "ChatGPT", urlString: "https://chatgpt.com")
          externalAILink(title: "Claude", urlString: "https://claude.ai")
          externalAILink(title: "Gemini", urlString: "https://gemini.google.com")
        }

        if promptCopied {
          Button(action: onPasteResult) {
            Label("3. Paste Result", systemImage: "doc.on.clipboard")
          }
          .buttonStyle(.borderedProminent)
        } else {
          Button(action: onPasteResult) {
            Label("3. Paste Result", systemImage: "doc.on.clipboard")
          }
          .buttonStyle(.bordered)
        }
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      RoundedRectangle(cornerRadius: 13, style: .continuous)
        .fill(Color.primary.opacity(0.03))
        .overlay {
          RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(aiGradient.opacity(0.045))
        }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 13, style: .continuous)
        .strokeBorder(aiGradient.opacity(0.32), lineWidth: 1.1)
    }
  }

  // MARK: Private

  @ContentBuilder
  private func externalAILink(title: String, urlString: String) -> some View {
    if let url = URL(string: urlString) {
      Link(destination: url) {
        HStack(spacing: 3) {
          Text(verbatim: title)
            .font(.caption.weight(.medium))
          Image(systemName: "arrow.up.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .foregroundStyle(.primary)
        .background(Color.primary.opacity(0.055), in: .capsule)
        .overlay {
          Capsule()
            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        }
      }
      .buttonStyle(.plain)
    }
  }

}

// MARK: - OnboardingAddAppChip

private struct OnboardingAddAppChip: View {

  // MARK: Internal

  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Add App…", systemImage: "plus")
        .font(.callout.weight(.medium))
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .foregroundStyle(isHovered ? .primary : .secondary)
        .background(Color.primary.opacity(isHovered ? 0.07 : 0.03), in: .capsule)
        .overlay {
          Capsule()
            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .foregroundStyle(Color.primary.opacity(isHovered ? 0.30 : 0.18))
        }
        .contentShape(.capsule)
        .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: isHovered)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }

  // MARK: Private

  @State private var isHovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - OnboardingAppChip

private struct OnboardingAppChip: View {

  // MARK: Internal

  let app: MacApp
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
          .frame(width: 18, height: 18)
          .shadow(color: .black.opacity(0.14), radius: 1.5, y: 0.5)
          .accessibilityHidden(true)
        Text(app.name)
          .font(.callout.weight(selected ? .semibold : .regular))
          .lineLimit(1)
        if selected {
          Image(systemName: "checkmark.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
        }
      }
      .padding(.leading, 8)
      .padding(.trailing, selected ? 9 : 11)
      .padding(.vertical, 5)
      .foregroundStyle(selected ? Color.accentColor : .primary)
      .background(
        selected
          ? Color.accentColor.opacity(0.13)
          : Color.primary.opacity(isHovered ? 0.07 : 0.04),
        in: .capsule,
      )
      .overlay {
        Capsule()
          .strokeBorder(
            selected
              ? Color.accentColor.opacity(0.55)
              : Color.primary.opacity(isHovered ? 0.16 : 0.09),
            lineWidth: selected ? 1.25 : 1,
          )
      }
      .contentShape(.capsule)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: selected)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: isHovered)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  // MARK: Private

  @State private var isHovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - OnboardingAIDecisionChip

private struct OnboardingAIDecisionChip: View {

  // MARK: Internal

  let decision: OnboardingAppDecision
  let apps: [MacApp]
  let selected: Bool
  let action: () -> Void

  var body: some View {
    let aiGradient = LinearGradient(
      colors: [.cyan, .indigo, .purple, .pink],
      startPoint: .topLeading,
      endPoint: .bottomTrailing,
    )
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: "sparkles")
          .font(.caption2.weight(.bold))
          .foregroundStyle(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(aiGradient))
          .accessibilityHidden(true)
        HStack(spacing: -4) {
          ForEach(apps, id: \.bundleIdentifier) { app in
            AppIcon(bundleIdentifier: app.bundleIdentifier, iconPath: app.iconPath)
              .frame(width: 16, height: 16)
              .shadow(color: .black.opacity(0.16), radius: 1.5, y: 0.5)
              .accessibilityHidden(true)
          }
        }
        Text(label)
          .font(.callout.weight(selected ? .semibold : .medium))
          .lineLimit(1)
        if selected {
          Image(systemName: "checkmark.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
        }
      }
      .padding(.leading, 9)
      .padding(.trailing, selected ? 9 : 11)
      .padding(.vertical, 6)
      .foregroundStyle(selected ? Color.accentColor : .primary)
      .background {
        if selected {
          Capsule()
            .fill(Color.accentColor.opacity(0.16))
        } else {
          Capsule()
            .fill(Color.primary.opacity(isHovered ? 0.06 : 0.03))
            .overlay {
              Capsule()
                .fill(aiGradient.opacity(isHovered ? 0.11 : 0.06))
            }
        }
      }
      .overlay {
        Capsule()
          .strokeBorder(
            selected
              ? AnyShapeStyle(Color.accentColor.opacity(0.65))
              : AnyShapeStyle(aiGradient.opacity(isHovered ? 0.72 : 0.45)),
            lineWidth: selected ? 1.4 : 1.1,
          )
      }
      .contentShape(.capsule)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: selected)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: isHovered)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  // MARK: Private

  @State private var isHovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var label: LocalizedStringResource {
    let first = apps.first?.name ?? ""
    let second = apps.dropFirst().first?.name ?? ""
    return switch decision.kind {
    case .stackTogether:
      "Flip \(first) & \(second) in the same spot"
    case .stackOwnWindows:
      "Stack \(first) windows in one spot"
    case .pairInWorkspace:
      "Use \(first) & \(second) side by side"
    case .makeScratchpad:
      "Peek at \(first) only when needed"
    case .makeShared:
      "Keep \(first) with me everywhere"
    case .floatAlwaysOnTop:
      "Keep \(first) floating over other windows"
    }
  }

}

// MARK: - OnboardingTagChip

private struct OnboardingTagChip: View {

  // MARK: Internal

  let title: LocalizedStringResource
  let icon: String
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: icon)
          .font(.caption.weight(.semibold))
          .foregroundStyle(selected ? Color.accentColor : .secondary)
          .accessibilityHidden(true)
        Text(title)
          .font(.callout.weight(selected ? .semibold : .regular))
        if selected {
          Image(systemName: "checkmark")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.accentColor)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 11)
      .padding(.vertical, 6)
      .foregroundStyle(selected ? Color.accentColor : .primary)
      .background(
        selected
          ? Color.accentColor.opacity(0.13)
          : Color.primary.opacity(isHovered ? 0.07 : 0.04),
        in: .capsule,
      )
      .overlay {
        Capsule()
          .strokeBorder(
            selected
              ? Color.accentColor.opacity(0.55)
              : Color.primary.opacity(isHovered ? 0.16 : 0.09),
            lineWidth: selected ? 1.25 : 1,
          )
      }
      .contentShape(.capsule)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: selected)
      .animation(reduceMotion ? nil : OnboardingMotion.interaction, value: isHovered)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  // MARK: Private

  @State private var isHovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - OnboardingSwitchingStep

private struct OnboardingSwitchingStep: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      OnboardingGesturePractice(
        enabled: store.draft.settings.gestures.enabled,
        workspaces: store.normalWorkspaces,
        activeWorkspace: store.activeDemoWorkspace,
        apps: store.gestureDemoApps,
        switchModifiers: HotKey.modifierSymbols(from: store.draft.settings.shortcuts.keyEquivalentModifiers),
        selectedWindowIndex: store.demoGestureWindowIndex,
        actionResult: store.demoActionResult,
        onWorkspaceTapped: { store.send(.demoWorkspaceTapped($0)) },
        onSimulate: { store.send(.demoGesturePerformed($0)) },
        onGesturesEnabled: { store.send(.demoGestureEnabledChanged($0)) },
      )

      if store.gestureDemoApps.isEmpty {
        Button("Edit Workspaces") { store.send(.stepSelected(.workspaces)) }
      }

      DisclosureGroup("Switching Options") {
        VStack(alignment: .leading, spacing: 16) {
          OnboardingSection(
            title: "Use the real workspace shortcuts",
            subtitle: "Press either shortcut while Guided Setup is open. The virtual display follows the same loop and skip-empty rules as Tatami.",
          ) {
            VStack(spacing: 9) {
              shortcutRow(
                "Next workspace",
                "Move forward through normal workspaces without memorizing each workspace key",
                .switchToNextWorkspace,
              )
              shortcutRow(
                "Previous workspace",
                "Move backward through the same workspace cycle",
                .switchToPreviousWorkspace,
              )
            }
          }

          OnboardingSection(
            title: "Switching behavior",
            subtitle: "These defaults keep cycling predictable as your contexts grow.",
          ) {
            VStack(alignment: .leading, spacing: 11) {
              OnboardingSettingToggle(
                title: "Loop around",
                detail: "Going past the last workspace returns to the first, so repeated Next/Previous commands never dead-end.",
                isOn: $store.draft.settings.switching.loop,
              )
              Divider()
              OnboardingSettingToggle(
                title: "Follow app focus",
                detail: "If you focus a managed app that belongs to another workspace, Tatami follows it to the owning context instead of exposing mixed contexts.",
                isOn: $store.draft.settings.switching.followAppFocus,
              )
              Divider()
              OnboardingSettingToggle(
                title: "Skip empty workspaces",
                detail: "Normal cycling ignores contexts with no assigned apps. Their direct shortcut still remains available.",
                isOn: $store.draft.settings.switching.skipEmpty,
              )
              if store.displays.count > 1 {
                Divider()
                OnboardingSettingToggle(
                  title: "Cycle across all displays",
                  detail: "Next/Previous walks the full profile rather than staying on the pointer display's workspace list.",
                  isOn: $store.draft.settings.switching.cycleAcrossDisplays,
                )
                Divider()
                OnboardingSettingToggle(
                  title: "Recent workspace crosses displays",
                  detail: "Recent may jump to the last context used on another monitor; Off keeps the recall local to one display.",
                  isOn: $store.draft.settings.switching.recentAcrossDisplays,
                )
              }
            }
          }
        }
        .padding(.top, 12)
      }
    }
  }

  // MARK: Private

  private func shortcutRow(
    _ title: LocalizedStringResource,
    _ detail: LocalizedStringResource,
    _ action: HotKeyAction,
  ) -> some View {
    OnboardingShortcutPracticeRow(
      title: title,
      detail: detail,
      action: action,
      hotKey: store.state.shortcut(for: action),
      config: store.draft,
      lastShortcut: store.demoLastShortcut,
      onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
      onChange: { store.send(.shortcutChanged(action, $0)) },
    )
  }

}

// MARK: - OnboardingTilingStep

private struct OnboardingTilingStep: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      OnboardingSection(
        title: "Learn the split tree on one workspace",
        subtitle: "Each new tiled window splits one region into two. Tatami stores that structure as a BSP tree, using the apps you assigned—not a canned demo.",
      ) {
        VStack(spacing: 12) {
          OnboardingWorkspaceContextPicker(
            workspaces: store.workspaceAppGroups,
            selectedID: store.demoActiveWorkspaceID,
            onSelect: { store.send(.demoWorkspaceSelectionChanged($0)) },
          )
          if store.demoLayoutTree == nil {
            OnboardingInlineNotice(
              icon: "square.stack.3d.up.slash",
              title: "This workspace has no assigned apps yet",
              detail: "Go back to Workspaces and assign at least two apps to practice moving and resizing tiles.",
              tint: .orange,
              buttonTitle: nil,
              action: { },
            )
          } else {
            if (store.demoLayoutTree?.windows.count ?? 0) < 2 {
              OnboardingInlineNotice(
                icon: "rectangle.split.2x1",
                title: "Add a second app to practice structural edits",
                detail: "Use two or more tiles to practice resizing, balancing, and resetting the layout.",
                tint: .orange,
                buttonTitle: nil,
                action: { },
              )
            }
            OnboardingDemoMonitor(
              title: store.activeDemoWorkspace?.name ?? String(localized: "Tiling Lab"),
              status: String(localized: "Split-tree layout · safe draft"),
              hud: store.demoActionResult,
            ) {
              OnboardingLayoutEditor(
                tree: store.demoLayoutTree,
                apps: store.demoAppBySlot,
                selectedSlot: store.demoSelectedSlot,
                fullscreenSlots: store.demoFullscreenSlots,
                windowOrder: store.demoActiveWorkspaceID
                  .flatMap { store.demoWindowMRU[$0] } ?? [],
                innerGap: store.draft.settings.layout.gapInner,
                outerGap: store.draft.settings.layout.gapOuter,
                specialMode: nil,
                allowsEditing: true,
                onTileTapped: { store.send(.demoTileTapped(.host, $0)) },
                onTileMoved: { source, target, zone in
                  store.send(.demoTileMoved(source: source, target: target, zone: zone))
                },
                onDividerResized: { store.send(.demoDividerResized($0, $1)) },
              )
            }
            OnboardingDemoControlPanel(
              title: "Tiling controls",
              detail: "These controls act on the focused window in the virtual display above; they are not part of its screen.",
            ) {
              OnboardingLayoutToolbar { store.send(.demoCommandTapped($0)) }
            }
            OnboardingLessonPrompt(
              step: tilingLesson.step,
              title: tilingLesson.title,
              detail: tilingLesson.detail,
              completed: tilingLesson.completed,
            )
          }
        }
      }

      OnboardingSection(
        title: "Use the real shortcuts",
        subtitle: "Record a combo, then press it while Guided Setup is open. Tatami updates only this preview.",
      ) {
        VStack(spacing: 9) {
          shortcutRow("Focus right", "Move selection to another tile", .focusRight)
          shortcutRow(
            "Cycle next",
            "Walk through this Tatami context—not the global ⌘Tab list or only one app like ⌘`",
            .cycleNextWindow,
          )
          shortcutRow(
            "Swap right",
            "Exchange with the right neighbour, or turn the parent split right at an outer edge",
            .swapRight,
          )
          shortcutRow("Grow", "Adjust the selected split ratio", .resizeGrow)
          shortcutRow("Flip split", "Toggle the selected branch between horizontal and vertical", .toggleOrientation)
          shortcutRow("Zoom", "Toggle workspace fullscreen for the selected tile", .toggleFullscreen)
          shortcutRow("Balance layout", "Even out rows and columns while keeping the current arrangement.", .balance)
          shortcutRow("Reset layout", "Rebuild the layout from the current tile order and keep stacks together.", .resetLayout)
        }
      }

      OnboardingSection(title: "Layout defaults", subtitle: "The editor above uses these gap values immediately.") {
        VStack(alignment: .leading, spacing: 16) {
          VStack(alignment: .leading, spacing: 4) {
            Picker("Split direction", selection: $store.draft.settings.layout.splitType) {
              ForEach(SplitTypePreference.allCases) { type in
                Text(type.displayName).tag(type)
              }
            }
            Text(
              "Auto chooses the long axis of the available region; fixed Horizontal or Vertical makes every newly inserted branch predictable."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
          }
          VStack(alignment: .leading, spacing: 4) {
            Picker("Auto-balance", selection: $store.draft.settings.layout.autoBalance) {
              ForEach(AutoBalanceMode.allCases) { mode in
                Text(mode.displayName).tag(mode)
              }
            }
            Text(
              "Off preserves ratios you shaped by hand. Other modes may redistribute space when apps enter or leave the BSP tree."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
          }
          Stepper(
            "Inner gap: \(store.draft.settings.layout.gapInner) px",
            value: $store.draft.settings.layout.gapInner,
            in: 0 ... 40,
          )
          Stepper(
            "Outer gap: \(store.draft.settings.layout.gapOuter) px",
            value: $store.draft.settings.layout.gapOuter,
            in: 0 ... 40,
          )
          Text(
            "Inner gap separates neighboring tiles. Outer gap reserves breathing room between the BSP canvas and the display edge."
          )
          .font(.caption)
          .foregroundStyle(.secondary)
        }
      }

      OnboardingRecommendationCallout(
        "Auto split, 8 px gaps, and auto-balance Off preserve the shape you create instead of flattening intentional ratios."
      )
    }
  }

  // MARK: Private

  private var tilingLesson: (
    step: LocalizedStringResource,
    title: LocalizedStringResource,
    detail: LocalizedStringResource,
    completed: Bool,
  ) {
    let lessons: [(OnboardingPractice, LocalizedStringResource, LocalizedStringResource)] = [
      (
        .focus,
        "Focus a neighboring tile",
        "Focus changes the target for the next command without moving any window. Click Focus or use the recorded focus shortcut.",
      ),
      (
        .cycle,
        "Cycle windows in this workspace",
        "Cycle walks through apps or windows in this Tatami context. Unlike ⌘Tab it does not search every running app, and unlike ⌘` it can cross between apps in the same context.",
      ),
      (
        .swap,
        "Swap or warp the focused tile",
        "With a neighbor, Swap exchanges BSP leaves. At an outer edge it turns the parent split toward that direction—for example, side-by-side windows can become stacked.",
      ),
      (
        .resize,
        "Resize one split",
        "Grow/Shrink changes the ratio of the split that owns the focused tile; dragging a divider writes the same value.",
      ),
      (
        .orientation,
        "Flip a split's direction",
        "Split toggles the selected branch between horizontal and vertical while keeping the same apps.",
      ),
      (
        .fullscreen,
        "Zoom one tile",
        "Zoom temporarily gives the selected tile the workspace canvas. Toggle it again to restore the remembered tree.",
      ),
      (
        .balance,
        "Balance the current layout",
        "Even out rows and columns while keeping the current arrangement.",
      ),
      (
        .resetLayout,
        "Reset Layout",
        "Rebuild the layout from the current tile order and keep stacks together.",
      ),
    ]
    if let index = lessons.firstIndex(where: { !store.practices.contains($0.0) }) {
      let lesson = lessons[index]
      return ("Step \(index + 1) of \(lessons.count)", lesson.1, lesson.2, false)
    }
    return (
      "Complete",
      "You exercised the full tiling toolset",
      "You practiced these commands on the sample display.",
      true,
    )
  }

  private func shortcutRow(
    _ title: LocalizedStringResource,
    _ detail: LocalizedStringResource,
    _ action: HotKeyAction,
  ) -> some View {
    OnboardingShortcutPracticeRow(
      title: title,
      detail: detail,
      action: action,
      hotKey: store.state.shortcut(for: action),
      config: store.draft,
      lastShortcut: store.demoLastShortcut,
      onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
      onChange: { store.send(.shortcutChanged(action, $0)) },
    )
  }

}

// MARK: - OnboardingBorrowStep

private struct OnboardingBorrowStep: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    let hostGroups = store.workspaceAppGroups.filter { $0.workspace.kind == .normal }
    let borrowGroups = store.workspaceAppGroups.filter { $0.id != store.demoActiveWorkspaceID }
    VStack(alignment: .leading, spacing: 24) {
      OnboardingSection(
        title: "Borrow a context",
        subtitle: "A borrowed workspace docks beside the host, then leaves without merging either layout.",
      ) {
        VStack(spacing: 14) {
          OnboardingWorkspaceContextPicker(
            label: "Host",
            workspaces: hostGroups,
            selectedID: store.demoActiveWorkspaceID,
            onSelect: { store.send(.demoWorkspaceSelectionChanged($0)) },
          )
          OnboardingWorkspaceContextPicker(
            label: "Borrow",
            workspaces: borrowGroups,
            selectedID: store.demoBorrowWorkspaceID,
            onSelect: { store.send(.demoBorrowWorkspaceTapped($0)) },
          )
          OnboardingDemoMonitor(
            title: String(localized: "Borrow Lab"),
            status: String(localized: "Two layouts · no merge"),
            hud: store.demoActionResult,
          ) {
            OnboardingBorrowDemo(
              hostName: store.activeDemoWorkspace?.name ?? String(localized: "Host workspace"),
              hostApps: store.activeDemoApps,
              borrowedName: store.demoBorrowWorkspace?.name
                ?? String(localized: "Borrowed workspace"),
              borrowedApps: store.demoBorrowApps,
              borrowed: store.demoBorrowed,
              edge: store.demoEffectiveBorrowEdge,
              fraction: store.demoEffectiveBorrowFraction,
            )
          }
          if store.demoBorrowPendingWorkspaceID != nil {
            HStack(spacing: 8) {
              Label("Choose a dock edge", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                .font(.caption.weight(.semibold))
              Spacer()
              borrowDirectionButton("Left", symbol: "arrow.left", edge: .left)
              borrowDirectionButton("Bottom", symbol: "arrow.down", edge: .bottom)
              borrowDirectionButton("Top", symbol: "arrow.up", edge: .top)
              borrowDirectionButton("Right", symbol: "arrow.right", edge: .right)
              Button("Cancel") { store.send(.demoBorrowCancelButtonTapped) }
                .controlSize(.small)
            }
            .padding(10)
            .background(Color.accentColor.opacity(0.07), in: .rect(cornerRadius: 10))
          }
          OnboardingLessonPrompt(
            step: borrowLesson.step,
            title: borrowLesson.title,
            detail: borrowLesson.detail,
            completed: borrowLesson.completed,
          )
          if let workspace = store.demoBorrowWorkspace {
            OnboardingShortcutPracticeRow(
              title: "Borrow \(workspace.name)",
              detail: borrowShortcutDetail(workspace),
              action: .borrowWorkspace(workspace.id),
              hotKey: store.state.shortcut(for: .borrowWorkspace(workspace.id)),
              config: store.draft,
              lastShortcut: store.demoLastShortcut,
              onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
              onChange: { store.send(.shortcutChanged(.borrowWorkspace(workspace.id), $0)) },
            )
          }
          HStack {
            Button {
              store.send(.demoBorrowButtonTapped)
            } label: {
              let dismisses = store.demoBorrowed
                && store.draft.settings.switching.toggleBorrowOnRepeat
              Label(
                dismisses ? "Dismiss Borrow" : (store.demoBorrowed ? "Re-dock Borrow" : "Borrow Workspace"),
                systemImage: dismisses ? "rectangle" : "rectangle.righthalf.inset.filled",
              )
            }
            .buttonStyle(.borderedProminent)
            .disabled(store.demoBorrowWorkspace == nil)
            Spacer()
            if store.practices.contains(.borrow) {
              Label("Tried", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            }
          }
        }
      }

      HStack(alignment: .top, spacing: 18) {
        OnboardingSection(
          title: "Borrow defaults",
          subtitle: "Choose the edge and how much room the visiting context receives.",
        ) {
          VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
              Picker("Direction", selection: $store.draft.settings.switching.borrowDefaultEdge) {
                Text("Ask every time").tag(BorrowEdge?.none)
                ForEach(BorrowEdge.allCases, id: \.self) { edge in
                  Text(edge.displayName).tag(BorrowEdge?.some(edge))
                }
              }
              Text(
                "Ask every time lets the final arrow/HJKL decide placement. A fixed edge makes the Borrow shortcut complete immediately."
              )
              .font(.caption)
              .foregroundStyle(.secondary)
            }
            HStack {
              Text("Size")
              Slider(value: $store.draft.settings.switching.borrowFraction, in: 0.3 ... 0.7, step: 0.1)
              Text("\(Int((store.draft.settings.switching.borrowFraction * 100).rounded()))%")
                .monospacedDigit()
                .frame(width: 38, alignment: .trailing)
            }
            Text(
              "Size is the visitor's share of the display; the host receives the remaining space without changing either saved layout."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            OnboardingSettingToggle(
              title: "Dismiss when summoned again",
              detail: "Repeating the same Borrow command becomes a toggle. Off keeps repeat presses idempotent until you use Dismiss Borrow.",
              isOn: $store.draft.settings.switching.toggleBorrowOnRepeat,
            )
          }
        }

        OnboardingSection(
          title: "One-app quick access",
          subtitle: "After learning Borrow, the special case is easier: Tatami calls a borrow-only, non-cycling workspace a Scratchpad.",
        ) {
          HStack {
            VStack(alignment: .leading, spacing: 3) {
              if let scratchpadName = store.scratchpads.first?.name {
                Text(scratchpadName)
              } else {
                Text("No Scratchpad configured yet")
              }
              let scratchpadAppCount = store.scratchpads.first.map {
                store.state.apps(in: $0.id).count
              } ?? 0
              if scratchpadAppCount > 1 {
                Text("\(scratchpadAppCount) apps assigned. Scratchpads work best with exactly one.")
                  .font(.caption)
                  .foregroundStyle(.orange)
              } else {
                Text("Keep exactly one app here, such as a terminal or notes window. Then Borrow it only when needed.")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
            }
            Spacer()
            if store.scratchpads.isEmpty {
              Button("Add Scratchpad") { store.send(.addScratchpadButtonTapped) }
            } else {
              Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            }
          }
        }
      }
    }
  }

  // MARK: Private

  private var borrowLesson: (
    step: LocalizedStringResource,
    title: LocalizedStringResource,
    detail: LocalizedStringResource,
    completed: Bool,
  ) {
    if !store.demoBorrowed, !store.practices.contains(.borrowDismiss) {
      return (
        "Step 1 of 2",
        "Dock the visiting workspace",
        "Borrow keeps the host and visitor as two independent layouts. With Ask every time, summon it first and then choose an edge; a fixed edge docks immediately.",
        false,
      )
    }
    if store.demoBorrowed {
      return (
        "Step 2 of 2",
        "Dismiss it without changing either layout",
        "Use Dismiss Borrow, or repeat the same summon when the repeat-toggle setting is on. The host expands and both remembered trees stay intact.",
        false,
      )
    }
    return (
      "Complete",
      "You borrowed and returned a context",
      "Borrow is temporary composition: it never moves the visiting apps into the host workspace.",
      true,
    )
  }

  private func borrowDirectionButton(
    _ title: LocalizedStringResource,
    symbol: String,
    edge: BorrowEdge,
  ) -> some View {
    Button {
      store.send(.demoBorrowDirectionTapped(edge))
    } label: {
      Image(systemName: symbol)
        .frame(width: 14, height: 14)
    }
    .buttonStyle(.bordered)
    .controlSize(.small)
    .help(Text(title))
    .accessibilityLabel(Text(title))
  }

  private func borrowShortcutDetail(_ workspace: Workspace) -> LocalizedStringResource {
    let scratchpadSwitchDetail =
      if workspace.kind == .scratchpad {
        store.state.shortcut(for: .activateWorkspace(workspace.id))
          .map {
            String(localized: "Its \($0.symbols) workspace shortcut takes this same Borrow path.")
          }
          ?? String(localized: "Its workspace shortcut takes this same Borrow path.")
      } else {
        ""
      }
    if let edge = workspace.borrowEdge ?? store.draft.settings.switching.borrowDefaultEdge {
      let edgeName = String(localized: edge.displayName)
      return "The shortcut docks on the \(edgeName). Repeating it dismisses only when ‘Dismiss when summoned again’ is on. \(scratchpadSwitchDetail)"
    }
    return "The shortcut arms Borrow first; finish with an arrow or H/J/K/L direction, just like the real command. \(scratchpadSwitchDetail)"
  }

}

// MARK: - OnboardingFloatingStep

private struct OnboardingFloatingStep: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      OnboardingSharedAppsScenario(store: store)

      OnboardingSection(
        title: "Choose a workspace and app",
        subtitle: "Handling is saved on that app assignment inside this draft workspace.",
      ) {
        VStack(spacing: 12) {
          OnboardingWorkspaceContextPicker(
            workspaces: store.workspaceAppGroups,
            selectedID: store.demoActiveWorkspaceID,
            onSelect: { store.send(.demoWorkspaceSelectionChanged($0)) },
          )
          if store.demoLayoutTree == nil {
            OnboardingInlineNotice(
              icon: "rectangle.on.rectangle.slash",
              title: "Assign an app to this workspace first",
              detail: "Float and Ignore are workspace-specific contracts, so the preview needs one of its assigned apps.",
              tint: .orange,
              buttonTitle: nil,
              action: { },
            )
          } else {
            Picker(
              "App to configure",
              selection: Binding(
                get: { store.demoPrimarySlot },
                set: {
                  if let slot = $0 {
                    store.send(.demoTileTapped(.host, slot))
                  }
                },
              ),
            ) {
              ForEach(store.demoLayoutTree?.windows ?? [], id: \.self) { slot in
                Text(store.demoAppBySlot[slot]?.name ?? slot.bundleId)
                  .tag(SlotID?.some(slot))
              }
            }
            OnboardingDemoMonitor(
              title: store.activeDemoWorkspace?.name
                ?? String(localized: "Window Handling Lab"),
              status: String(
                localized: "Selected app · \(String(localized: store.demoLayoutMode.displayName))"
              ),
              hud: store.demoActionResult,
            ) {
              OnboardingLayoutEditor(
                tree: store.demoLayoutTree,
                apps: store.demoAppBySlot,
                selectedSlot: store.demoPrimarySlot,
                fullscreenSlots: [],
                innerGap: store.draft.settings.layout.gapInner,
                outerGap: store.draft.settings.layout.gapOuter,
                specialMode: store.demoLayoutMode,
                allowsEditing: false,
                onTileTapped: { store.send(.demoTileTapped(.host, $0)) },
                onTileMoved: { _, _, _ in },
                onDividerResized: { _, _ in },
              )
            }
            OnboardingLessonPrompt(
              step: handlingLesson.step,
              title: handlingLesson.title,
              detail: handlingLesson.detail,
              completed: handlingLesson.completed,
            )
          }
        }
      }

      OnboardingSection(
        title: "Try the floating shortcut",
        subtitle: "The global shortcut is temporarily routed into this selected app preview.",
      ) {
        OnboardingShortcutPracticeRow(
          title: "Toggle floating",
          detail: "Press again to return the selected app to the BSP tree.",
          action: .toggleFloating,
          hotKey: store.state.shortcut(for: .toggleFloating),
          config: store.draft,
          lastShortcut: store.demoLastShortcut,
          onRecordingChanged: { store.send(.shortcutRecordingChanged($0)) },
          onChange: { store.send(.shortcutChanged(.toggleFloating, $0)) },
        )
      }

      OnboardingSection(title: "Handling mode", subtitle: "Choose the contract Tatami should keep with this app.") {
        VStack(spacing: 16) {
          Picker(
            "How should Tatami handle this app?",
            selection: Binding(
              get: { store.demoLayoutMode },
              set: { store.send(.demoLayoutModeChanged($0)) },
            ),
          ) {
            Label("Tiled", systemImage: "rectangle.split.2x2").tag(LayoutMode.tiled)
            Label("Floating", systemImage: "rectangle.on.rectangle").tag(LayoutMode.floating)
            Label("Ignore", systemImage: "nosign").tag(LayoutMode.unmanaged)
          }
          .pickerStyle(.segmented)

          HStack(alignment: .top, spacing: 14) {
            OnboardingModeCard(
              title: "Tiled",
              detail: "Part of the BSP tree. Tatami writes its frame.",
              selected: store.demoLayoutMode == .tiled,
            )
            OnboardingModeCard(
              title: "Floating",
              detail: "A compact mirror stays above the tiles without replacing them.",
              selected: store.demoLayoutMode == .floating,
            )
            OnboardingModeCard(
              title: "Ignore",
              detail: "The app belongs to the context, but its real window stays untouched.",
              selected: store.demoLayoutMode == .unmanaged,
            )
          }
        }
      }

      if store.demoLayoutMode == .floating, !store.hasScreenRecording {
        OnboardingInlineNotice(
          icon: "record.circle",
          title: "Floating needs Screen Recording",
          detail: "Tatami uses it only for per-window always-on-top mirrors. Ignore needs no capture permission.",
          tint: .orange,
          buttonTitle: "Grant…",
          action: { store.send(.grantScreenRecordingButtonTapped) },
        )
      }

      OnboardingRecommendationCallout(
        "Use Floating only for windows that must stay above the layout, such as a simulator or call. Prefer Ignore when the app should keep its own geometry."
      )
    }
  }

  // MARK: Private

  private var handlingLesson: (
    step: LocalizedStringResource,
    title: LocalizedStringResource,
    detail: LocalizedStringResource,
    completed: Bool,
  ) {
    if !store.practices.contains(.floating) {
      return (
        "Step 1 of 3",
        "Lift one app above the tiles",
        "Choose Floating. Tatami removes this app from the BSP tree and keeps a compact live mirror above the remaining tiles.",
        false,
      )
    }
    if !store.practices.contains(.ignore) {
      return (
        "Step 2 of 3",
        "Leave one app's real window untouched",
        "Choose Ignore. The app still belongs to this workspace, but Tatami stops writing its frame or replacing it with a mirror.",
        false,
      )
    }
    if !store.practices.contains(.tiledHandling) {
      return (
        "Step 3 of 3",
        "Return it to the BSP tree",
        "Choose Tiled. The app becomes a managed leaf again and shares the remembered layout with its workspace peers.",
        false,
      )
    }
    return (
      "Complete",
      "You compared all three window contracts",
      "Tiled lets Tatami place the window, Floating creates an always-on-top mirror, and Ignore preserves the app's own geometry.",
      true,
    )
  }

}

// MARK: - OnboardingFocusCyclingStep

private struct OnboardingFocusCyclingStep: View {

  // MARK: Internal

  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      OnboardingSection(title: "Preview") {
        HStack(alignment: .top, spacing: 18) {
          OnboardingPointerPreviewControl(
            title: "Mouse follows focus (MFF)",
            input: "Next window",
            inputSymbol: "keyboard",
            output: "Pointer Moves",
            outputSymbol: "cursorarrow",
            enabled: Binding(get: { store.demoFocusSettings.mouseFollowsFocus }) { enabled in
              store.send(.demoFocusSettingsChanged(
                mouseFollowsFocus: enabled,
                focusFollowsMouse: store.demoFocusSettings.focusFollowsMouse,
              ))
            },
          )
          OnboardingPointerPreviewControl(
            title: "Focus follows mouse (FFM)",
            input: "Move the Pointer",
            inputSymbol: "cursorarrow",
            output: "Keyboard Focus Changes",
            outputSymbol: "scope",
            enabled: Binding(get: { store.demoFocusSettings.focusFollowsMouse }) { enabled in
              store.send(.demoFocusSettingsChanged(
                mouseFollowsFocus: store.demoFocusSettings.mouseFollowsFocus,
                focusFollowsMouse: enabled,
              ))
            },
          )
        }

        OnboardingWorkspaceContextPicker(
          workspaces: store.workspaceAppGroups,
          selectedID: store.demoActiveWorkspaceID,
          onSelect: { store.send(.demoWorkspaceSelectionChanged($0)) },
        )

        if store.demoLayoutTree == nil {
          OnboardingInlineNotice(
            icon: "rectangle.3.group.bubble.left.fill",
            title: "Assign an app to a normal workspace first",
            detail: "This lab uses the layout and window handling you configured in the earlier steps.",
            tint: .orange,
            buttonTitle: "Edit Workspaces",
            action: { store.send(.stepSelected(.workspaces)) },
          )
        } else {
          HStack {
            Button {
              store.send(.demoShortcutPerformed(.cycleNextWindow))
            } label: {
              Label("Next window", systemImage: "keyboard")
            }
            Button {
              if store.demoBorrowed {
                store.send(.demoShortcutPerformed(.dismissBorrow))
              } else {
                store.send(.demoBorrowButtonTapped)
              }
            } label: {
              Text(store.demoBorrowed ? "Dismiss Borrow" : "Borrow")
            }
            .disabled(!store.demoBorrowed && store.demoBorrowWorkspace == nil)
            Spacer()
            Button("Apply Focus Settings") { store.send(.applyDemoFocusSettingsButtonTapped) }
              .buttonStyle(.borderedProminent)
              .disabled(store.demoFocusSettings == store.draft.settings.focus)
          }

          OnboardingDemoMonitor(
            title: store.activeDemoWorkspace?.name ?? String(localized: "Focus & Cycling Lab"),
            status: String(localized: "Preview"),
            hud: store.demoActionResult,
          ) {
            OnboardingCumulativeLayoutStage(store: store)
          }

          if store.demoBorrowPendingWorkspaceID != nil {
            HStack(spacing: 8) {
              Label("Choose where the borrowed workspace should dock", systemImage: "rectangle.split.2x1")
                .font(.caption.weight(.semibold))
              Spacer()
              borrowDirectionButton("Left", symbol: "arrow.left", edge: .left)
              borrowDirectionButton("Bottom", symbol: "arrow.down", edge: .bottom)
              borrowDirectionButton("Top", symbol: "arrow.up", edge: .top)
              borrowDirectionButton("Right", symbol: "arrow.right", edge: .right)
              Button("Cancel") { store.send(.demoBorrowCancelButtonTapped) }
                .controlSize(.small)
            }
          }

          DisclosureGroup("Tiling controls") {
            OnboardingLayoutToolbar { store.send(.demoCommandTapped($0)) }
              .padding(.top, 8)
          }
        }
      }

      DisclosureGroup("Focus & Switching") {
        VStack(alignment: .leading, spacing: 13) {
          OnboardingWindowCyclingComparison(
            tatamiShortcut: store.state.shortcut(for: .cycleNextWindow)?.symbols
              ?? String(localized: "Not set")
          )
          Divider()
          OnboardingSettingToggle(
            title: "Cycle through every window",
            detail: "On makes every context window a stop, including multiple windows from one app. Off cycles app-by-app and recalls each app's most recently used window.",
            isOn: $store.draft.settings.switching.cycleSameAppWindows,
          )
        }
        .padding(.top, 10)
      }
    }
  }

  // MARK: Private

  private func borrowDirectionButton(
    _ title: LocalizedStringResource,
    symbol: String,
    edge: BorrowEdge,
  ) -> some View {
    Button {
      store.send(.demoBorrowDirectionTapped(edge))
    } label: {
      Label(title, systemImage: symbol)
    }
    .controlSize(.small)
  }

}

// MARK: - OnboardingPointerPreviewControl

private struct OnboardingPointerPreviewControl: View {
  let title: LocalizedStringResource
  let input: LocalizedStringResource
  let inputSymbol: String
  let output: LocalizedStringResource
  let outputSymbol: String

  @Binding var enabled: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      Toggle(isOn: $enabled) {
        Text(title).font(.callout.weight(.semibold))
      }
      .toggleStyle(.switch)
      HStack(spacing: 6) {
        Label(input, systemImage: inputSymbol)
        Image(systemName: "arrow.forward")
          .accessibilityHidden(true)
        Label(output, systemImage: outputSymbol)
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - OnboardingCumulativeLayoutStage

private struct OnboardingCumulativeLayoutStage: View {

  // MARK: Internal

  let store: StoreOf<OnboardingFeature>

  var body: some View {
    GeometryReader { geometry in
      let bounds = CGRect(origin: .zero, size: geometry.size)
      if store.demoBorrowed, let borrowed = borrowedFrames(in: bounds) {
        layoutEditor(
          tree: store.demoLayoutTree,
          apps: store.demoAppBySlot,
          frame: borrowed.host,
          selectedSlot: store.demoFocusedBlock == .host ? store.demoSelectedSlot : nil,
          fullscreenSlots: store.demoFullscreenSlots,
          windowOrder: store.demoActiveWorkspaceID
            .flatMap { store.demoWindowMRU[$0] } ?? [],
          specialMode: store.demoLayoutMode,
          pointerLocation: store.demoPointerBlock == .host ? store.demoPointerLocation : nil,
          block: .host,
        )
        layoutEditor(
          tree: store.demoBorrowLayoutTree,
          apps: store.demoBorrowAppBySlot,
          frame: borrowed.visitor,
          selectedSlot: store.demoFocusedBlock == .borrowed ? store.demoBorrowSelectedSlot : nil,
          fullscreenSlots: store.demoBorrowFullscreenSlots,
          windowOrder: store.demoBorrowWorkspaceID
            .flatMap { store.demoWindowMRU[$0] } ?? [],
          specialMode: nil,
          pointerLocation: store.demoPointerBlock == .borrowed ? store.demoPointerLocation : nil,
          block: .borrowed,
        )
      } else {
        layoutEditor(
          tree: store.demoLayoutTree,
          apps: store.demoAppBySlot,
          frame: bounds,
          selectedSlot: store.demoSelectedSlot,
          fullscreenSlots: store.demoFullscreenSlots,
          windowOrder: store.demoActiveWorkspaceID
            .flatMap { store.demoWindowMRU[$0] } ?? [],
          specialMode: store.demoLayoutMode,
          pointerLocation: store.demoPointerLocation,
          block: .host,
        )
      }
    }
    .frame(height: 220)
  }

  // MARK: Private

  private func layoutEditor(
    tree: BSPNode<SlotID>?,
    apps: [SlotID: MacApp],
    frame: CGRect,
    selectedSlot: SlotID?,
    fullscreenSlots: Set<SlotID>,
    windowOrder: [SlotID],
    specialMode: LayoutMode?,
    pointerLocation: OnboardingDemoPoint?,
    block: OnboardingDemoBlock,
  ) -> some View {
    let isHost = block == .host
    return OnboardingLayoutEditor(
      tree: tree,
      apps: apps,
      selectedSlot: selectedSlot,
      fullscreenSlots: fullscreenSlots,
      windowOrder: windowOrder,
      innerGap: store.draft.settings.layout.gapInner,
      outerGap: store.draft.settings.layout.gapOuter,
      specialMode: specialMode,
      allowsEditing: isHost,
      height: frame.height,
      pointerLocation: pointerLocation,
      tracksPointerPosition: true,
      onTileTapped: { store.send(.demoTileTapped(block, $0)) },
      onTileHovered: { slot, location in
        store.send(.demoPointerHovered(block, slot, location))
      },
      onTileMoved: { source, target, zone in
        if isHost {
          store.send(.demoTileMoved(source: source, target: target, zone: zone))
        }
      },
      onDividerResized: { path, ratio in
        if isHost {
          store.send(.demoDividerResized(path, ratio))
        }
      },
    )
    .frame(width: frame.width, height: frame.height)
    .position(x: frame.midX, y: frame.midY)
    .overlay(alignment: .topLeading) {
      Group {
        if isHost {
          if let name = store.activeDemoWorkspace?.name {
            Text(name)
          } else {
            Text("Host")
          }
        } else if let name = store.demoBorrowWorkspace?.name {
          Text(name)
        } else {
          Text("Borrowed")
        }
      }
      .font(.caption2.weight(.bold))
      .padding(.horizontal, 8)
      .padding(.vertical, 5)
      .background(.ultraThinMaterial, in: .capsule)
      .padding(8)
      .allowsHitTesting(false)
    }
  }

  private func borrowedFrames(in bounds: CGRect) -> (host: CGRect, visitor: CGRect)? {
    let gap = CGFloat(store.draft.settings.layout.gapInner)
    let fraction = CGFloat(min(0.7, max(0.3, store.demoEffectiveBorrowFraction)))
    switch store.demoEffectiveBorrowEdge {
    case .left:
      let visitorWidth = (bounds.width - gap) * fraction
      return (
        CGRect(
          x: bounds.minX + visitorWidth + gap,
          y: bounds.minY,
          width: bounds.width - visitorWidth - gap,
          height: bounds.height,
        ),
        CGRect(x: bounds.minX, y: bounds.minY, width: visitorWidth, height: bounds.height),
      )

    case .right:
      let visitorWidth = (bounds.width - gap) * fraction
      return (
        CGRect(
          x: bounds.minX,
          y: bounds.minY,
          width: bounds.width - visitorWidth - gap,
          height: bounds.height,
        ),
        CGRect(
          x: bounds.maxX - visitorWidth,
          y: bounds.minY,
          width: visitorWidth,
          height: bounds.height,
        ),
      )

    case .top:
      let visitorHeight = (bounds.height - gap) * fraction
      return (
        CGRect(
          x: bounds.minX,
          y: bounds.minY + visitorHeight + gap,
          width: bounds.width,
          height: bounds.height - visitorHeight - gap,
        ),
        CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: visitorHeight),
      )

    case .bottom:
      let visitorHeight = (bounds.height - gap) * fraction
      return (
        CGRect(
          x: bounds.minX,
          y: bounds.minY,
          width: bounds.width,
          height: bounds.height - visitorHeight - gap,
        ),
        CGRect(
          x: bounds.minX,
          y: bounds.maxY - visitorHeight,
          width: bounds.width,
          height: visitorHeight,
        ),
      )
    }
  }

}

// MARK: - OnboardingFinishStep

private struct OnboardingFinishStep: View {
  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      OnboardingSetupSummary(
        workspaces: store.activeWorkspaces,
        sharedApps: store.draft.sharedApps.map(\.app),
        switchModifiers: HotKey.modifierSymbols(from: store.draft.settings.shortcuts.keyEquivalentModifiers),
        borrowModifiers: HotKey.modifierSymbols(from: store.draft.settings.shortcuts.borrowModifiers),
        onEdit: { store.send(.stepSelected(.workspaces)) },
      )

      DisclosureGroup("More Setup Options") {
        OnboardingFinishOptions(store: store)
          .padding(.top, 12)
      }
    }
  }
}

// MARK: - OnboardingAccessibilityRow

private struct OnboardingAccessibilityRow: View {
  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingPermissionRow(
      title: "Accessibility",
      detail: store.hasAccessibility
        ? "Tatami can move, resize, and focus windows."
        : "Required for workspace switching and tiling.",
      granted: store.hasAccessibility,
      buttonTitle: store.hasAccessibility ? nil : "Open System Settings",
      action: { store.send(.grantAccessibilityButtonTapped) },
    )
  }
}

// MARK: - OnboardingConfigurationConflict

struct OnboardingConfigurationConflict: View {
  let store: StoreOf<OnboardingFeature>

  var body: some View {
    OnboardingInlineNotice(
      icon: "exclamationmark.triangle.fill",
      title: "Configuration changed while Guided Setup was open",
      detail: "Reload the latest config so no external edit is overwritten.",
      tint: .orange,
      buttonTitle: "Reload",
      action: { store.send(.reloadConfigurationButtonTapped) },
    )
  }
}

// MARK: - OnboardingFinishOptions

private struct OnboardingFinishOptions: View {
  @Bindable var store: StoreOf<OnboardingFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      OnboardingSection(
        title: "Profiles",
        subtitle: "Keep one setup for the laptop, or add another for a desk display arrangement.",
      ) {
        VStack(spacing: 14) {
          ForEach(store.draft.profiles) { profile in
            HStack(spacing: 11) {
              Image(systemName: profile.symbolIconName ?? "rectangle.stack")
                .frame(width: 22)
              TextField(
                "Profile name",
                text: Binding(
                  get: { profile.name },
                  set: { store.send(.profileNameChanged(profile.id, $0)) },
                ),
              )
              if let rule = profile.autoActivation, rule.hasConditions {
                Label("Automatic", systemImage: "display.2")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              if store.draft.profiles.count > 1 {
                Button(role: .destructive) {
                  store.send(.deleteProfileButtonTapped(profile.id))
                } label: {
                  Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
              }
            }
          }
          Button {
            store.send(.addProfileButtonTapped)
          } label: {
            Label("Add Laptop / Desk Profile", systemImage: "plus")
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }

      DisclosureGroup("Keyboard Shortcut Reference") {
        OnboardingCommandReference(
          config: store.draft,
          shortcut: { store.state.shortcut(for: $0) },
        )
        .padding(.top, 10)
      }

      OnboardingSection(title: "Daily behavior", subtitle: "Recommended defaults; every item stays editable in Settings.") {
        VStack(alignment: .leading, spacing: 11) {
          OnboardingSettingToggle(
            title: "Refocus when a window closes",
            detail: "When the focused window disappears, Tatami selects the next managed window instead of leaving keyboard focus nowhere.",
            isOn: $store.draft.settings.focus.refocusOnClose,
          )
          Divider()
          OnboardingSettingToggle(
            title: "Mouse follows focus (MFF)",
            detail: "Keep the pointer attached to the focused managed window. It moves to that window's center after Tatami focus/cycle and workspace changes, focus changes caused by open/close, or a Swap that relocates the focused tile. Clicking a window preserves the click position.",
            isOn: $store.draft.settings.focus.mouseFollowsFocus,
          )
          Divider()
          OnboardingSettingToggle(
            title: "Focus follows mouse (FFM)",
            detail: "Moving the pointer over a managed window gives it keyboard focus. Leave this Off if you prefer clicks and shortcuts to control focus explicitly.",
            isOn: $store.draft.settings.focus.focusFollowsMouse,
          )
          Divider()
          UpdateChannelPicker(selection: $store.draft.settings.general.updateChannel)
          Divider()
          OnboardingSettingToggle(
            title: "Check for updates automatically",
            detail: "Sparkle checks in the background on Tatami's configured schedule; installing an update still remains explicit.",
            isOn: $store.draft.settings.general.checkForUpdatesAutomatically,
          )
        }
      }
      Label(
        "Your final configuration remains readable at ~/.config/tatami/config.toml.",
        systemImage: "doc.text",
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

extension OnboardingStep {
  fileprivate var navigationTitle: LocalizedStringResource {
    switch self {
    case .welcome: "Welcome"
    case .workspaces: "Build Workspaces"
    case .switching: "Try Switching"
    case .finish: "Review Setup"
    case .floating: "Window Rules"
    case .environment: "Displays & Profiles"
    case .focusAndCycling: "Focus & Mouse"
    default: title
    }
  }

  fileprivate var heading: LocalizedStringResource {
    switch self {
    case .workspaces: "Group apps by task"
    case .switching: "Bring the whole task back"
    case .finish: "Make it yours"
    case .floating,
         .environment,
         .focusAndCycling: navigationTitle
    default: title
    }
  }

  fileprivate var subtitle: LocalizedStringResource {
    switch self {
    case .welcome: ""
    case .environment: "Manage access, startup, and displays."
    case .controlsAndAutomation: "Switch workspaces with shortcuts, gestures, and automation."
    case .workspaces: "Think of the work you switch between during the day. Give each task its own workspace and group the apps you use together."
    case .switching: "Click a workspace or press its shortcut. Your real windows stay where they are."
    case .tiling: "Drag windows and adjust their size. Tatami remembers the layout."
    case .borrow: "Bring another workspace beside the one you’re using."
    case .floating: "Choose which windows tile, stay on top, or keep their position."
    case .focusAndCycling: "Try different ways to focus and switch windows."
    case .finish: "Check the workspaces and shortcuts you’ll use day to day. You can edit them anytime in Settings."
    }
  }
}

extension OnboardingAppDestination {
  fileprivate func displayName(in config: AppConfig) -> String {
    switch self {
    case .shared: String(localized: "Shared Apps")
    case .unassigned: String(localized: "Not managed")
    case .workspace(let id): config.workspace(id: id)?.name ?? String(localized: "Workspace")
    }
  }
}
