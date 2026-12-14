// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import CoreGraphics
import Dependencies
import DependenciesMacros
import Foundation
import os

/// AppKit can report -1 for a live application (observed with Preview).
/// Recover the process from its WindowServer ownership, verifying application
/// identity rather than matching a display name or guessing a process.
func applicationProcessIdentifiers(
  _ applications: [NSRunningApplication]
) async -> [NSRunningApplication: pid_t] {
  @Dependency(\.runningApps) var runningApps
  return await runningApps.processIdentifiers(applications)
}

func applicationProcessIdentifier(_ app: NSRunningApplication) async -> pid_t? {
  await applicationProcessIdentifiers([app])[app]
}

/// Reducer and notification callbacks may read a known identity, but must never
/// trigger WindowServer discovery synchronously.
func cachedApplicationProcessIdentifier(_ app: NSRunningApplication) -> pid_t? {
  @Dependency(\.runningApps) var runningApps
  return runningApps.cachedProcessIdentifier(app)
}

func isFrontmostApplication(pid: pid_t) -> Bool {
  guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return false }
  return NSWorkspace.shared.frontmostApplication?.isEqual(app) == true
}

func resolveApplicationProcessIdentifier(
  reportedPID: pid_t,
  windowOwnerPIDs: [pid_t],
  belongsToApplication: (pid_t) -> Bool,
) -> pid_t? {
  if reportedPID > 0 {
    return reportedPID
  }
  let matching = Set(windowOwnerPIDs).filter { $0 > 0 && belongsToApplication($0) }
  // Ambiguous ownership is not evidence for selecting an arbitrary process.
  return matching.count == 1 ? matching.first : nil
}

// MARK: - ApplicationProcessIdentifierCache

/// Cache only proven process identities. Every reuse validates ownership;
/// negative results are not cached because a launching app can gain a window.
struct ApplicationProcessIdentifierCache<Application: Hashable & Sendable>: Sendable {

  // MARK: Internal

  func verifiedIdentifier(for application: Application, belongsToApplication: (pid_t) -> Bool) -> pid_t? {
    guard let pid = entries[application], belongsToApplication(pid) else { return nil }
    return pid
  }

  mutating func removeTerminated(where isTerminated: (Application) -> Bool) {
    entries = entries.filter { !isTerminated($0.key) }
  }

  mutating func resolve(
    application: Application,
    reportedPID: pid_t,
    belongsToApplication: (pid_t) -> Bool,
    windowOwnerPIDs: () -> [pid_t],
  ) -> pid_t? {
    if reportedPID > 0 {
      entries.removeValue(forKey: application)
      return reportedPID
    }
    if let pid = verifiedIdentifier(for: application, belongsToApplication: belongsToApplication) {
      return pid
    }
    let pid = resolveApplicationProcessIdentifier(
      reportedPID: reportedPID,
      windowOwnerPIDs: windowOwnerPIDs(),
      belongsToApplication: belongsToApplication,
    )
    entries[application] = pid
    return pid
  }

  // MARK: Private

  private var entries = [Application: pid_t]()

}

// MARK: - ReportedApplicationPIDs

/// AppKit may temporarily lose a previously reported PID. Remember only the
/// candidate IDs, without retaining or comparing every NSRunningApplication
/// on each scan. An identity check is still required on a pidless lookup.
struct ReportedApplicationPIDs: Sendable {

  // MARK: Internal

  private(set) var terminationRevision: UInt64 = 0

  mutating func record(_ reports: [pid_t: String], revision: UInt64) {
    guard revision == terminationRevision else { return }
    bundles.merge(reports) { _, latest in latest }
  }

  mutating func remove(pid: pid_t, bundleID: String) {
    terminationRevision &+= 1
    if pid > 0 {
      if bundles[pid] == bundleID {
        bundles[pid] = nil
      }
    } else {
      bundles = bundles.filter { $0.value != bundleID }
    }
  }

  func candidates(for bundleID: String) -> [pid_t] {
    bundles.compactMap { $0.value == bundleID ? $0.key : nil }
  }

  // MARK: Private

  private var bundles = [pid_t: String]()

}

// MARK: - ApplicationProcessResolver

private final class ApplicationProcessResolver: Sendable {

  // MARK: Lifecycle

  init() { }

  // MARK: Internal

  func identifiers(_ applications: [NSRunningApplication]) async -> [NSRunningApplication: pid_t] {
    guard !applications.isEmpty else { return [:] }
    @Dependency(\.debugLog) var debugLog
    return await worker.run {
      // The serial worker is the only writer. NSRunningApplication equality,
      // hashing and liveness checks can all call LaunchServices synchronously.
      // Only copy/swap the value under the reader lock, never look up a key.
      let revision = self.reportedPIDs.withLock { $0.terminationRevision }
      var cache = self.cache.withLock { $0 }
      cache.removeTerminated { $0.isTerminated }
      var result = [NSRunningApplication: pid_t]()
      var reports = [pid_t: String]()
      var ownerPIDs: [pid_t]?
      for app in applications where !app.isTerminated {
        var scanned = false
        let reportedPID = app.processIdentifier
        if reportedPID > 0 {
          reports[reportedPID] = app.bundleIdentifier
        }
        let pid = cache.resolve(
          application: app,
          reportedPID: reportedPID,
          belongsToApplication: { pid in
            guard let owner = NSRunningApplication(processIdentifier: pid), !owner.isTerminated
            else { return false }
            return owner.isEqual(app)
          },
          windowOwnerPIDs: {
            scanned = true
            if ownerPIDs == nil {
              let windows = CGWindowListCopyWindowInfo(
                [.optionAll, .excludeDesktopElements],
                kCGNullWindowID,
              ) as? [[String: Any]] ?? []
              ownerPIDs = windows.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t }
            }
            return ownerPIDs ?? []
          },
        )
        result[app] = pid
        if scanned {
          debugLog.log(
            "ProcessIdentity",
            "\(app.bundleIdentifier ?? "?") reportedPID=\(reportedPID) windowOwnerPID=\(pid.map(String.init) ?? "unresolved")",
          )
        }
      }
      self.cache.withLock { [cache] in $0 = cache }
      self.reportedPIDs.withLock { [reports] in $0.record(reports, revision: revision) }
      return result
    }
  }

  func cachedIdentifier(_ app: NSRunningApplication) -> pid_t? {
    guard !app.isTerminated else { return nil }
    let reported = app.processIdentifier
    if reported > 0 {
      return reported
    }
    func belongsToApplication(_ pid: pid_t) -> Bool {
      guard let owner = NSRunningApplication(processIdentifier: pid), !owner.isTerminated else { return false }
      return owner.isEqual(app)
    }
    let snapshot = cache.withLock { $0 }
    if let cached = snapshot.verifiedIdentifier(for: app, belongsToApplication: belongsToApplication) {
      return cached
    }
    guard let bundleID = app.bundleIdentifier else { return nil }
    let reports = reportedPIDs.withLock { $0 }
    return resolveApplicationProcessIdentifier(
      reportedPID: reported,
      windowOwnerPIDs: reports.candidates(for: bundleID),
      belongsToApplication: belongsToApplication,
    )
  }

  func terminated(_ pid: pid_t, bundleID: String) {
    reportedPIDs.withLock { $0.remove(pid: pid, bundleID: bundleID) }
  }

  // MARK: Private

  private let worker = BlockingWorkQueue(label: "dev.PangMo5.Tatami.process-identity")
  private let reportedPIDs = OSAllocatedUnfairLock(initialState: ReportedApplicationPIDs())
  private let cache = OSAllocatedUnfairLock(initialState: ApplicationProcessIdentifierCache<NSRunningApplication>())

}

// MARK: - RunningAppsClient

/// Snapshot of the macOS apps currently runnable by the user. Wrapping
/// `NSWorkspace.shared.runningApplications` behind a `@Dependency` lets
/// reducers stay testable.
@DependencyClient
struct RunningAppsClient: Sendable {
  struct WindowOwner: Sendable {
    var bundleID: String?
    var name: String?
  }

  var current: @Sendable () -> [MacApp] = { [] }
  var resolveInstalled: @Sendable ([String]) async -> [MacApp] = { bundleIds in
    bundleIds.map { MacApp(bundleIdentifier: $0, name: $0) }
  }

  /// Only resolve identities needed for surfaces in this observation.
  var windowOwners: @Sendable (Set<pid_t>) async -> [pid_t: WindowOwner] = { _ in [:] }

  var processIdentifiers: @Sendable ([NSRunningApplication]) async
    -> [NSRunningApplication: pid_t] = { _ in [:] }
  var processTerminated: @Sendable (pid_t, String) -> Void
  var cachedProcessIdentifier: @Sendable (NSRunningApplication) -> pid_t? = { _ in nil }
}

// MARK: DependencyKey

extension RunningAppsClient: DependencyKey {
  /// UI callers capture this snapshot on the main actor. AppKit allows these
  /// reads from other threads; its time-varying application properties update
  /// as the main run loop advances. This isolation is our caller/cache policy,
  /// not an AppKit requirement.
  static let liveValue: RunningAppsClient = {
    let resolver = ApplicationProcessResolver()
    let metadataWorker = BlockingWorkQueue(label: "dev.PangMo5.Tatami.installed-apps")
    return RunningAppsClient(
      current: {
        MainActor.assumeIsolated {
          NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> MacApp? in
              guard let bundleId = app.bundleIdentifier, !bundleId.isEmpty else {
                return nil
              }
              return MacApp(
                bundleIdentifier: bundleId,
                name: app.localizedName ?? bundleId,
                iconPath: app.bundleURL?.path,
              )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
      },
      resolveInstalled: { bundleIds in
        await metadataWorker.run {
          bundleIds.map { bundleId in
            guard
              let url = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: bundleId
              )
            else {
              return MacApp(bundleIdentifier: bundleId, name: bundleId)
            }
            let bundle = Bundle(url: url)
            let name = bundle?.infoDictionary?["CFBundleDisplayName"] as? String
              ?? bundle?.infoDictionary?["CFBundleName"] as? String
              ?? url.deletingPathExtension().lastPathComponent
            return MacApp(
              bundleIdentifier: bundleId,
              name: name,
              iconPath: url.path,
            )
          }
        }
      },
      windowOwners: { pids in
        await metadataWorker.run {
          var owners = [pid_t: WindowOwner]()
          for pid in pids where pid > 0 {
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { continue }
            owners[pid] = WindowOwner(bundleID: app.bundleIdentifier, name: app.localizedName)
          }
          return owners
        }
      },
      processIdentifiers: { await resolver.identifiers($0) },
      processTerminated: { resolver.terminated($0, bundleID: $1) },
      cachedProcessIdentifier: { resolver.cachedIdentifier($0) },
    )
  }()

  static let testValue = RunningAppsClient(
    current: { [] },
    resolveInstalled: { bundleIds in
      bundleIds.map { MacApp(bundleIdentifier: $0, name: $0) }
    },
    windowOwners: { _ in [:] },
    processIdentifiers: { _ in [:] },
    processTerminated: { _, _ in },
    cachedProcessIdentifier: { _ in nil },
  )
  static let previewValue = RunningAppsClient(
    current: {
      [
        MacApp(bundleIdentifier: "com.apple.Safari", name: "Safari"),
        MacApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode"),
        MacApp(bundleIdentifier: "com.apple.Terminal", name: "Terminal"),
      ]
    },
    resolveInstalled: { bundleIds in
      bundleIds.map { MacApp(bundleIdentifier: $0, name: $0) }
    },
    windowOwners: { _ in [:] },
    processIdentifiers: { _ in [:] },
    processTerminated: { _, _ in },
    cachedProcessIdentifier: { _ in nil },
  )
}

extension DependencyValues {
  var runningApps: RunningAppsClient {
    get { self[RunningAppsClient.self] }
    set { self[RunningAppsClient.self] = newValue }
  }
}
