// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import ComposableArchitecture
import SwiftUI
import TatamiKit

// MARK: - ProfileWorkspaceChainsSection

/// Profile-scoped overview. A chain is symmetric, so it lives beside profile
/// activation rather than under any one workspace detail.
struct ProfileWorkspaceChainsSection: View {

  // MARK: Internal

  @Bindable var store: StoreOf<ProfileDetailFeature>

  var body: some View {
    if let profile = store.profile {
      let invalidIDs = store.invalidChainIDs
      Section {
        if profile.workspaceChains.isEmpty {
          Text("No workspace chains yet.")
            .foregroundStyle(.secondary)
        } else {
          ForEach(chainEntries(in: profile)) { entry in
            WorkspaceChainSettingsRow(
              chain: entry.chain,
              profile: profile,
              hasIssues: invalidIDs.contains(entry.chain.id),
              onEdit: { store.send(.workspaceChainTapped(entry.chain)) },
              onDelete: { store.send(.deleteWorkspaceChainRequested(entry.chain)) },
            )
          }
        }

        Button {
          store.send(.workspaceChainTapped(nil))
        } label: {
          Label("Add Workspace Chain", systemImage: "plus")
        }
      } header: {
        Text("Workspace Chains")
      } footer: {
        Text(
          "Switching to any member always keeps that workspace active. Tatami considers the rest in list order: connected pins and Chain Dynamic workspaces run before the ordinary empty-display fallback."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }
    }
  }

  // MARK: Private

  private func chainEntries(in profile: Profile) -> [WorkspaceChainListEntry] {
    var occurrences = [WorkspaceChain.ID: Int]()
    return profile.workspaceChains.map { chain in
      let occurrence = occurrences[chain.id, default: 0]
      occurrences[chain.id] = occurrence + 1
      return WorkspaceChainListEntry(
        id: .init(chainID: chain.id, occurrence: occurrence),
        chain: chain,
      )
    }
  }

}

// MARK: - WorkspaceChainListEntry

private struct WorkspaceChainListEntry: Identifiable {
  struct ID: Hashable {
    let chainID: WorkspaceChain.ID
    let occurrence: Int
  }

  let id: ID
  let chain: WorkspaceChain
}

// MARK: - WorkspaceChainSettingsRow

private struct WorkspaceChainSettingsRow: View {

  // MARK: Internal

  let chain: WorkspaceChain
  let profile: Profile
  let hasIssues: Bool
  let onEdit: () -> Void
  let onDelete: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Button(action: onEdit) {
        HStack(spacing: 10) {
          Image(systemName: hasIssues ? "exclamationmark.triangle.fill" : "link")
            .foregroundStyle(hasIssues ? Color.orange : Color.accentColor)
            .frame(width: 18)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(summary)
              .font(.caption)
              .foregroundStyle(hasIssues ? Color.orange : Color.secondary)
              .lineLimit(2)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(title))
      .accessibilityValue(hasIssues ? Text("Needs repair. \(summary)") : Text(summary))
      .accessibilityHint("Edit this workspace chain")

      Button(role: .destructive, action: onDelete) {
        Image(systemName: "trash")
      }
      .buttonStyle(.borderless)
      .help("Delete this workspace chain")
      .accessibilityLabel("Delete \(title)")
    }
  }

  // MARK: Private

  private var title: String {
    let name = chain.name?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let name, !name.isEmpty {
      return name
    }
    return String(localized: "Untitled Workspace Chain")
  }

  private var summary: String {
    let names = chain.workspaceIDs.map { workspaceID in
      profile.workspaces[id: workspaceID]?.name
        ?? String(localized: "Missing workspace")
    }
    return names.isEmpty
      ? String(localized: "No linked workspaces")
      : names.joined(separator: " · ")
  }

}

// MARK: - WorkspaceChainEditorView

/// Draft-based editor: no invalid partial chain is published while the user is
/// adding, removing, or ordering its workspaces. Placement stays owned by each
/// workspace and is shown here as context rather than edited a second time.
struct WorkspaceChainEditorView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<WorkspaceChainEditorFeature>

  var body: some View {
    let validation = store.validation
    let validationMessage = validation.blockingMessage
    NavigationStack {
      if let profile = store.profile {
        Form {
          Section("Workspace Chain") {
            TextField("Name", text: chainName)
          }

          Section {
            if selectedEntries.isEmpty {
              Text("No workspaces yet. Tap + to add one.")
                .foregroundStyle(.secondary)
            } else {
              ForEach(selectedEntries) { entry in
                workspaceRow(entry, profile: profile)
              }
            }

            if let validationMessage {
              Label {
                Text(validationMessage)
              } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                  .foregroundStyle(.orange)
              }
              .font(.caption)
              .foregroundStyle(.orange)
              .accessibilityElement(children: .combine)
            } else if case .repair(let repairMessage) = validation {
              Label(repairMessage, systemImage: "wrench.and.screwdriver")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            }
          } header: {
            HStack {
              Text("Workspaces")
              Spacer()
              Button {
                isWorkspacePickerPresented = true
              } label: {
                Label("Add", systemImage: "plus.circle")
                  .labelStyle(.iconOnly)
              }
              .buttonStyle(.borderless)
              .help("Add Workspace")
            }
          } footer: {
            VStack(alignment: .leading, spacing: 4) {
              Text("Add at least two workspaces. Switching to any one applies this priority order.")
              Text(
                "The workspace you switch to is always included. The order below sets the priority for the rest: Tatami places them from top to bottom on displays they can use."
              )
              Text(
                "A pinned companion is skipped when its display is unavailable. Dynamic in this chain uses the next free display before Tatami applies the ordinary fallback."
              )
            }
            .font(.caption)
            .foregroundStyle(.secondary)
          }
        }
        .formStyle(.grouped)
        .navigationTitle(editorTitle)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Save") { store.send(.saveTapped) }
              .disabled(validationMessage != nil)
              .help(validationMessage ?? String(localized: "Save this workspace chain"))
          }
        }
        .sheet(isPresented: $isWorkspacePickerPresented) {
          WorkspaceChainWorkspacePicker(
            workspaces: store.candidateWorkspaces,
            onSelect: { workspace in
              store.send(.workspaceAdded(workspace.id))
              isWorkspacePickerPresented = false
            },
            onCancel: { isWorkspacePickerPresented = false },
          )
        }
      } else {
        ContentUnavailableView(
          "Profile Unavailable",
          systemImage: "rectangle.stack",
          description: Text("This profile no longer exists."),
        )
      }
    }
    .frame(minWidth: 560, minHeight: 440)
  }

  // MARK: Private

  /// The edge of a row where the dragged workspace will be inserted. The edge
  /// follows the source/target direction: moving down inserts after the target,
  /// while moving up inserts before it.
  private struct DropIndicator: Equatable {
    let entryID: WorkspaceChainReferenceEntry.ID
    let after: Bool
  }

  @Environment(\.dismiss) private var dismiss
  @State private var activeDragEntryID: WorkspaceChainReferenceEntry.ID?
  @State private var dropTargetEntryID: WorkspaceChainReferenceEntry.ID?
  @State private var isWorkspacePickerPresented = false

  private var draft: WorkspaceChain {
    store.draft
  }

  private var isExisting: Bool {
    store.original != nil
  }

  private var editorTitle: LocalizedStringResource {
    isExisting ? "Edit Workspace Chain" : "New Workspace Chain"
  }

  private var chainName: Binding<String> {
    Binding(
      get: { draft.name ?? "" },
      set: { store.send(.nameChanged($0)) },
    )
  }

  private var selectedEntries: [WorkspaceChainReferenceEntry] {
    store.selectedEntries
  }

  private var dropIndicator: DropIndicator? {
    guard
      let activeDragEntryID,
      let dropTargetEntryID,
      let sourceIndex = selectedEntries.firstIndex(where: { $0.id == activeDragEntryID }),
      let targetIndex = selectedEntries.firstIndex(where: { $0.id == dropTargetEntryID }),
      sourceIndex != targetIndex
    else { return nil }
    return DropIndicator(
      entryID: dropTargetEntryID,
      after: sourceIndex < targetIndex,
    )
  }

  private func workspaceRow(
    _ entry: WorkspaceChainReferenceEntry,
    profile: Profile,
  ) -> some View {
    let workspace = profile.workspaces[id: entry.workspaceID]
    return WorkspaceChainWorkspaceRow(
      dragPayload: entry.id.dragPayload,
      name: workspace?.name ?? String(localized: "Missing workspace"),
      symbolName: workspace?.symbolIconName ?? "exclamationmark.triangle.fill",
      displayHint: workspace?.displayHint,
      isDynamicInChain: workspace.map { draft.isDynamicInChain($0) } ?? false,
      showsPlacement: workspace != nil,
      issue: store.state.referenceIssue(for: entry),
      position: entry.index + 1,
      positionCount: draft.workspaceIDs.count,
      canMoveEarlier: entry.index > draft.workspaceIDs.startIndex,
      canMoveLater: entry.index < draft.workspaceIDs.index(before: draft.workspaceIDs.endIndex),
      onMoveEarlier: { store.send(.move(entry.id, by: -1), animation: .snappy(duration: 0.2)) },
      onMoveLater: { store.send(.move(entry.id, by: 1), animation: .snappy(duration: 0.2)) },
      onRemove: { store.send(.workspaceRemoved(entry.id)) },
      onSetDynamicInChain: { store.send(.dynamicChanged(entry.workspaceID, $0)) },
      onDragBegan: { beginDragging(entry.id) },
      onDragEnded: { endDragging(entry.id) },
    )
    // Keep the target on the row itself. A transparent overlay here steals
    // pointer hit-testing from the handle and prevents its drag from starting.
    .dropDestination(for: String.self) { payloads, _ in
      dropWorkspaces(payloads, onto: entry.id)
    } isTargeted: { targeted in
      updateDropTarget(entry.id, isTargeted: targeted)
    }
    .overlay(alignment: .top) {
      insertionLine(
        visible: dropIndicator == DropIndicator(entryID: entry.id, after: false)
      )
    }
    .overlay(alignment: .bottom) {
      insertionLine(
        visible: dropIndicator == DropIndicator(entryID: entry.id, after: true)
      )
    }
  }

  private func updateDropTarget(
    _ entryID: WorkspaceChainReferenceEntry.ID,
    isTargeted: Bool,
  ) {
    withAnimation(.easeOut(duration: 0.12)) {
      if isTargeted {
        dropTargetEntryID = entryID
      } else if dropTargetEntryID == entryID {
        dropTargetEntryID = nil
      }
    }
  }

  private func insertionLine(visible: Bool) -> some View {
    Capsule()
      .fill(.tint)
      .frame(height: 2)
      .padding(.horizontal, 4)
      .opacity(visible ? 1 : 0)
      .scaleEffect(x: visible ? 1 : 0.92)
      .animation(.easeOut(duration: 0.12), value: visible)
      .allowsHitTesting(false)
  }

  private func beginDragging(_ entryID: WorkspaceChainReferenceEntry.ID) {
    activeDragEntryID = entryID
  }

  private func endDragging(_ entryID: WorkspaceChainReferenceEntry.ID) {
    guard activeDragEntryID == entryID else { return }
    withAnimation(.easeOut(duration: 0.12)) {
      activeDragEntryID = nil
      dropTargetEntryID = nil
    }
  }

  private func dropWorkspaces(
    _ payloads: [String],
    onto targetID: WorkspaceChainReferenceEntry.ID,
  ) -> Bool {
    guard
      let payload = payloads.first,
      let sourceID = WorkspaceChainReferenceEntry.ID(dragPayload: payload),
      selectedEntries.contains(where: { $0.id == sourceID }),
      selectedEntries.contains(where: { $0.id == targetID })
    else { return false }
    withAnimation(.snappy(duration: 0.2)) {
      store.send(.dropped(sourceID, onto: targetID))
      activeDragEntryID = nil
      dropTargetEntryID = nil
    }
    return true
  }

}

extension WorkspaceChainReferenceEntry.ID {

  // MARK: Lifecycle

  fileprivate init?(dragPayload: String) {
    guard
      let separator = dragPayload.lastIndex(of: ":"),
      let workspaceID = UUID(uuidString: String(dragPayload[..<separator])),
      let occurrence = Int(dragPayload[dragPayload.index(after: separator)...]),
      occurrence >= 0
    else { return nil }
    self.init(workspaceID: workspaceID, occurrence: occurrence)
  }

  // MARK: Fileprivate

  fileprivate var dragPayload: String {
    "\(workspaceID.uuidString):\(occurrence)"
  }

}

// MARK: - WorkspaceChainWorkspaceRow

private struct WorkspaceChainWorkspaceRow: View {
  let dragPayload: String
  let name: String
  let symbolName: String
  let displayHint: DisplayName?
  let isDynamicInChain: Bool
  let showsPlacement: Bool
  let issue: String?
  let position: Int
  let positionCount: Int
  let canMoveEarlier: Bool
  let canMoveLater: Bool
  let onMoveEarlier: () -> Void
  let onMoveLater: () -> Void
  let onRemove: () -> Void
  let onSetDynamicInChain: (Bool) -> Void
  let onDragBegan: () -> Void
  let onDragEnded: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "line.3.horizontal")
        .font(.body.weight(.medium))
        .foregroundStyle(.tertiary)
        .frame(width: 24, height: 28)
        .contentShape(Rectangle())
        .draggable(dragPayload) {
          Label(name, systemImage: symbolName)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .onAppear(perform: onDragBegan)
            .onDisappear(perform: onDragEnded)
        }
        .help("Drag to reorder")
        .accessibilityLabel("Reorder \(name)")
        .accessibilityValue("Position \(position) of \(positionCount)")
        .accessibilityHint("Drag to change the workspace order")
        .accessibilityActions {
          if canMoveEarlier {
            Button("Move earlier", action: onMoveEarlier)
          }
          if canMoveLater {
            Button("Move later", action: onMoveLater)
          }
        }

      Image(systemName: symbolName)
        .foregroundStyle(issue == nil ? Color.accentColor : Color.orange)
        .frame(width: 20)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text(name)
        if showsPlacement {
          if let displayHint {
            WorkspaceChainPlacementMenu(
              displayHint: displayHint,
              isDynamicInChain: isDynamicInChain,
              onSelect: onSetDynamicInChain,
            )
          } else {
            WorkspaceChainPlacementLabel(displayHint: nil)
          }
        }
        if let issue {
          Text(issue)
            .font(.caption)
            .foregroundStyle(.orange)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      Button(role: .destructive, action: onRemove) {
        Image(systemName: "minus.circle.fill")
          .foregroundStyle(.red)
      }
      .buttonStyle(.borderless)
      .help("Remove from workspace chain")
      .accessibilityLabel("Remove \(name) from workspace chain")
    }
  }
}

// MARK: - WorkspaceChainPlacementLabel

private struct WorkspaceChainPlacementLabel: View {
  let displayHint: DisplayName?

  var body: some View {
    Group {
      if let displayHint {
        Text("Pinned to \(displayHint.name)")
      } else {
        Label("Dynamic · follows the pointer", systemImage: "cursorarrow.motionlines")
      }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
  }
}

// MARK: - WorkspaceChainPlacementMenu

/// A pinned workspace can opt into dynamic placement for this chain without
/// changing its ordinary workspace pin.
private struct WorkspaceChainPlacementMenu: View {

  // MARK: Internal

  let displayHint: DisplayName
  let isDynamicInChain: Bool
  let onSelect: (Bool) -> Void

  var body: some View {
    Menu {
      Button {
        onSelect(false)
      } label: {
        Label(
          "Pinned to \(displayHint.name)",
          systemImage: isDynamicInChain ? "display" : "checkmark",
        )
      }
      Button {
        onSelect(true)
      } label: {
        Label(
          "Dynamic in this chain",
          systemImage: isDynamicInChain ? "checkmark" : "cursorarrow.motionlines",
        )
      }
    } label: {
      HStack(spacing: 4) {
        Image(systemName: isDynamicInChain ? "cursorarrow.motionlines" : "display")
        Text(placementName)
        Image(systemName: "chevron.up.chevron.down")
          .font(.caption2)
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .menuStyle(.borderlessButton)
    .fixedSize(horizontal: true, vertical: false)
    .accessibilityLabel("Placement in this chain")
    .accessibilityValue(placementName)
    .help("Choose how this workspace is placed when the chain runs")
  }

  // MARK: Private

  private var placementName: String {
    if isDynamicInChain {
      return String(localized: "Dynamic in this chain")
    }
    return String(localized: "Pinned to \(displayHint.name)")
  }

}

// MARK: - WorkspaceChainWorkspacePicker

/// Mirrors the app picker: searchable native rows, one click to add, and a
/// stable empty state when every eligible workspace is already used.
private struct WorkspaceChainWorkspacePicker: View {

  // MARK: Internal

  let workspaces: [Workspace]
  let onSelect: (Workspace) -> Void
  let onCancel: () -> Void

  var body: some View {
    NavigationStack {
      List(filteredWorkspaces) { workspace in
        Button {
          onSelect(workspace)
        } label: {
          HStack(spacing: 10) {
            Image(systemName: workspace.symbolIconName ?? "square.stack.3d.up")
              .foregroundStyle(.tint)
              .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
              Text(workspace.name)
              WorkspaceChainPlacementLabel(displayHint: workspace.displayHint)
            }
            Spacer()
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
      .overlay {
        if filteredWorkspaces.isEmpty {
          ContentUnavailableView {
            Label(emptyStateTitle, systemImage: "magnifyingglass")
          } description: {
            if workspaces.isEmpty {
              Text("Create a normal workspace, or remove one from another workspace chain.")
            } else {
              Text("No workspace matches “\(query)”.")
            }
          }
        }
      }
      .navigationTitle("Add Workspace")
      .searchable(text: $query, prompt: "Search workspaces")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", action: onCancel)
        }
      }
    }
    .frame(width: 420, height: 480)
  }

  // MARK: Private

  @State private var query = ""

  private var emptyStateTitle: LocalizedStringResource {
    workspaces.isEmpty ? "No Workspaces Available" : "No Matches"
  }

  private var filteredWorkspaces: [Workspace] {
    let trimmed = query.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return workspaces }
    return workspaces.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
  }

}
