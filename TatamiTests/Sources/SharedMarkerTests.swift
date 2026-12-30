// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import CoreGraphics
import Foundation
import Testing
@testable import TatamiKit

struct SharedMarkerTests {

  // MARK: Internal

  @Test
  func `a foreground switch only withdraws unmanaged badges on the affected display`() {
    let change = SharedMarkerSwitch(
      display: CGRect(x: -1920, y: 0, width: 1920, height: 1200),
      unmanagedApps: ["shared"],
    )
    let shared = WindowKey(pid: 10, windowID: 100, bundleId: "shared")
    let tiled = WindowKey(pid: 20, windowID: 200, bundleId: "editor")
    let corner = CGRect(x: -220, y: 620, width: 20, height: 20)
    #expect(change.affects(shared, corner: corner))
    #expect(change.expectsCover(of: shared, corner: corner, tiles: [tiled: change.display]))
    #expect(!change.expectsCover(of: shared, corner: corner, tiles: [:]))
    #expect(!change.expectsCover(of: shared, corner: corner, tiles: [shared: corner]))
    #expect(!change.expectsCover(of: shared, corner: corner, tiles: [tiled: corner.offsetBy(dx: 20, dy: 0)]))
    #expect(!change.affects(tiled, corner: corner))
    #expect(!change.affects(shared, corner: corner.offsetBy(dx: 1920, dy: 0)))
    #expect(!change.affects(shared, corner: corner.offsetBy(dx: 0, dy: -1200)))
  }

  @Test
  func `a new foreground window is observed before tiling covers the shared marker`() {
    let owner = Self.surface(10, CGRect(x: 1274, y: 417, width: 400, height: 338))
    let badge = Self.surface(90, CGRect(x: 1642, y: 723, width: 24, height: 24), layer: 1)
    let corner = badge.surface.frame.insetBy(dx: 2, dy: 2)
    let initial = Self.surface(20, CGRect(x: 80, y: 90, width: 860, height: 548))
    let incoming = WindowKey(pid: 20, windowID: 20, bundleId: "")
    let before = MarkerWindowStack([badge, initial, owner])
    #expect(before.exposure(of: corner, on: 10, ignoring: [90]) == .exposed)
    #expect(before.upcomingCover(above: 10, ignoring: [90]) == incoming)
    let tiled = Self.surface(20, CGRect(x: 12, y: 42, width: 1896, height: 1146))
    let after = MarkerWindowStack([badge, tiled, owner])
    #expect(after.exposure(of: corner, on: 10, ignoring: [90]) == .covered(incoming))
    let returned = MarkerWindowStack([badge, owner, tiled])
    #expect(returned.exposure(of: corner, on: 10, ignoring: [90]) == .exposed)
    #expect(returned.upcomingCover(above: 10, ignoring: [90]) == nil)
  }

  @Test
  func `only a real foreground window above a native owner can become its next blocker`() {
    let bounds = CGRect(x: 0, y: 0, width: 200, height: 200)
    let front = Self.surface(1, bounds)
    let native = Self.surface(2, bounds)
    let floating = Self.surface(3, bounds, layer: 3)
    let stack = MarkerWindowStack([
      Self.surface(7, bounds, layer: 1),
      Self.surface(8, .zero),
      Self.surface(9, bounds, alpha: 0),
      Self.surface(11, bounds),
      front,
      Self.surface(12, bounds),
      native,
      floating,
    ])
    #expect(stack.upcomingCover(above: 2, ignoring: [11]) == WindowKey(pid: 1, windowID: 1, bundleId: ""))
    #expect(stack.upcomingCover(above: 3, ignoring: [11]) == nil)
    #expect(stack.upcomingCover(above: 1, ignoring: [11]) == nil)
    #expect(stack.upcomingCover(above: 100, ignoring: [11]) == nil)
  }

  @Test
  func `ordinary badges avoid native snapping and still respect covers at either level`() {
    let frame = CGRect(x: 0, y: 0, width: 200, height: 200)
    let corner = CGRect(x: 165, y: 165, width: 18, height: 18)
    let native = Self.surface(10, frame)
    let layer = MarkerWindowStack.nativeBadgeLevel(ownerLayer: 0)
    #expect(layer == 1)
    #expect(MarkerWindowStack.nativeBadgeLevel(ownerLayer: 3) == 3)
    let badge = Self.surface(90, corner, layer: layer)
    #expect(MarkerWindowStack([badge, native]).exposure(of: corner, on: 10, ignoring: [90]) == .exposed)
    for level in [0, layer] {
      let cover = Self.surface(20, frame, layer: level)
      let stack = MarkerWindowStack([badge, cover, native])
      #expect(stack.exposure(of: corner, on: 10, ignoring: [90]) == .covered(.init(pid: 20, windowID: 20, bundleId: "")))
    }
  }

  @Test
  func `a badge above the front window cannot expose its covered owner`() {
    let firstFrame = CGRect(x: 0, y: 0, width: 240, height: 220)
    let secondFrame = firstFrame.offsetBy(dx: 300, dy: 0)
    let firstCorner = CGRect(x: 200, y: 180, width: 24, height: 24)
    let secondCorner = firstCorner.offsetBy(dx: 300, dy: 0)
    let firstOwner = Self.surface(10, firstFrame)
    let secondOwner = Self.surface(11, secondFrame)
    let badges = [Self.surface(90, firstCorner), Self.surface(91, secondCorner)]
    // The first owner's body is partly visible but the badge's corner is not.
    let cover = Self.surface(20, CGRect(x: 160, y: 140, width: 120, height: 100))
    let hidden = MarkerWindowStack(badges + [cover, firstOwner, secondOwner])
    #expect(hidden.exposure(of: firstCorner, on: 10, ignoring: [90, 91]) == .covered(.init(pid: 20, windowID: 20, bundleId: "")))
    #expect(hidden.exposure(of: secondCorner, on: 11, ignoring: [90, 91]) == .exposed)
    let uncovered = MarkerWindowStack(badges + [firstOwner, secondOwner, cover])
    #expect(uncovered.exposure(of: firstCorner, on: 10, ignoring: [90, 91]) == .exposed)
  }

  @Test
  func `higher layers are composited above the badge without hiding its exposed owner`() {
    let frame = CGRect(x: 0, y: 0, width: 240, height: 220)
    let corner = CGRect(x: 200, y: 180, width: 24, height: 24)
    let dockCanvas = Self.surface(30, frame, layer: 20)
    let owner = Self.surface(10, frame)
    let clearCorner = MarkerWindowStack([dockCanvas, owner])
    #expect(clearCorner.exposure(of: corner, on: 10, ignoring: []) == .exposed)

    let cover = Self.surface(20, frame)
    let coveredCorner = MarkerWindowStack([dockCanvas, cover, owner])
    #expect(coveredCorner.exposure(of: corner, on: 10, ignoring: []) == .covered(.init(pid: 20, windowID: 20, bundleId: "")))
  }

  @Test
  func `a floating marker is authorized by the visible mirror rather than the covered native window`() {
    let frame = CGRect(x: 0, y: 0, width: 240, height: 220)
    let corner = CGRect(x: 200, y: 180, width: 24, height: 24)
    let invisibleCover = Self.surface(30, frame, alpha: 0)
    let stack = MarkerWindowStack([invisibleCover, Self.surface(40, frame), Self.surface(20, frame), Self.surface(10, frame)])
    #expect(stack.exposure(of: corner, on: 40, ignoring: []) == .exposed)
    #expect(stack.exposure(of: corner, on: 10, ignoring: []) == .covered(.init(pid: 40, windowID: 40, bundleId: "")))
    #expect(stack.exposure(of: corner, on: 90, ignoring: []) == .unavailable)
  }

  @Test
  func `window marker states compose without replacing one another`() throws {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    let config = AppSettings.Marker()
    let target = try #require(WorkspaceActivationFeature.markerTargets(
      fullscreenZoomed: [key],
      floatingKeys: [key, key],
      borrowed: [key: "book"],
      cfg: config,
      sharedKeys: [key],
      stackedColors: [key: "#89B4FA"],
    )[key])
    #expect(target.badges == [
      WindowMarker(kind: .fullscreen, colorHex: MarkerPalette.fullscreen),
      WindowMarker(kind: .floating, colorHex: MarkerPalette.floating),
      WindowMarker(kind: .borrowed, colorHex: MarkerPalette.borrowed, symbol: "book"),
      WindowMarker(kind: .shared, colorHex: MarkerPalette.shared, symbol: "person.2.fill"),
      WindowMarker(kind: .stacked, colorHex: "#89B4FA", symbol: "rectangle.stack.fill"),
    ])
  }

  @Test
  func `automatic stacks mark only their actual members and coexist with other badges`() throws {
    let first = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    let second = WindowKey(pid: 2, windowID: 11, bundleId: "app.other")
    var keys = Set<WindowKey>()
    let automatic = try #require(BSPNode<WindowKey>.leaf(first).stackingAutomatically(second, on: first))
    automatic.collectAutomaticallyStackedWindows(into: &keys)
    #expect(keys == [first, second])

    let manual = BSPNode<WindowKey>.leaf(BSPLeaf(windowList: [first, second]))
    var manualKeys = Set<WindowKey>()
    manual.collectAutomaticallyStackedWindows(into: &manualKeys)
    #expect(manualKeys.isEmpty)

    var config = AppSettings.Marker()
    let badges = WorkspaceActivationFeature.markerTargets(
      fullscreenZoomed: [first],
      floatingKeys: [],
      borrowed: [:],
      cfg: config,
      sharedKeys: [first],
      stackedColors: [first: "#89B4FA", second: "#FAB387"],
    )
    #expect(badges[first]?.badges.map(\.kind) == [.fullscreen, .shared, .stacked])
    #expect(badges[first]?.badges.last?.colorHex == "#89B4FA")
    #expect(badges[second]?.badges == [
      WindowMarker(kind: .stacked, colorHex: "#FAB387", symbol: "rectangle.stack.fill")
    ])
    config.stackEnabled = false
    #expect(WorkspaceActivationFeature.markerTargets(
      fullscreenZoomed: [],
      floatingKeys: [],
      borrowed: [:],
      cfg: config,
      stackedColors: [first: "#89B4FA", second: "#FAB387"],
    ).isEmpty)
  }

  @Test
  func `shared only windows have no artificial status dot and the badge can be disabled`() throws {
    let key = WindowKey(pid: 1, windowID: 10, bundleId: "app.shared")
    var config = AppSettings.Marker()
    let shared = try #require(WorkspaceActivationFeature.markerTargets(
      fullscreenZoomed: [],
      floatingKeys: [],
      borrowed: [:],
      cfg: config,
      sharedKeys: [key],
    )[key])
    #expect(shared.badges == [
      WindowMarker(kind: .shared, colorHex: MarkerPalette.shared, symbol: "person.2.fill")
    ])
    config.sharedEnabled = false
    #expect(WorkspaceActivationFeature.markerTargets(
      fullscreenZoomed: [],
      floatingKeys: [],
      borrowed: [:],
      cfg: config,
      sharedKeys: [key],
    ).isEmpty)
  }

  @Test
  func `stored legacy defaults migrate in TOML while other marker choices survive`() throws {
    let config = try decodeTatamiConfig(Data("""
      [settings.marker]
      floatingColorHex = "#FF9500"
      fullscreenColorHex = "#007aff"
      borrowColorHex = "#AF52DE"
      sharedColorHex = "#123456"
      floatingEnabled = false
      size = 8
      corner = "bottomLeading"
      """.utf8))
    #expect(config.settings.marker.floatingColorHex == MarkerPalette.floating)
    #expect(config.settings.marker.fullscreenColorHex == MarkerPalette.fullscreen)
    #expect(config.settings.marker.borrowColorHex == MarkerPalette.borrowed)
    #expect(config.settings.marker.sharedColorHex == "#123456")
    #expect(!config.settings.marker.floatingEnabled)
    #expect(config.settings.marker.size == 8)
    #expect(config.settings.marker.corner == .bottomLeading)
  }

  @Test
  func `a deliberate legacy color survives save and reload after migration`() throws {
    var config = try decodeTatamiConfig(Data("""
      [settings.marker]
      floatingColorHex = "#FF9500"
      fullscreenColorHex = "#123456"
      """.utf8))
    #expect(config.settings.marker.floatingColorHex == MarkerPalette.floating)
    #expect(config.settings.marker.fullscreenColorHex == "#123456")
    config.settings.marker.floatingColorHex = "#FF9500"
    let reloaded = try decodeTatamiConfig(encodeTatamiConfig(config))
    #expect(reloaded.settings.marker == config.settings.marker)
  }

  @Test
  func `Mocha defaults do not overwrite saved custom marker colors`() throws {
    let decoded = try JSONDecoder().decode(AppSettings.Marker.self, from: Data("""
      {"floatingColorHex":"#ABCDEF","fullscreenColorHex":"#123456","borrowColorHex":"#654321"}
      """.utf8))
    #expect(decoded.floatingColorHex == "#ABCDEF")
    #expect(decoded.fullscreenColorHex == "#123456")
    #expect(decoded.borrowColorHex == "#654321")
    #expect(decoded.sharedEnabled)
    #expect(decoded.sharedColorHex == MarkerPalette.shared)
    let defaults = try JSONDecoder().decode(AppSettings.Marker.self, from: Data("{}".utf8))
    #expect(defaults.floatingColorHex == MarkerPalette.floating)
    #expect(defaults.fullscreenColorHex == MarkerPalette.fullscreen)
    #expect(defaults.borrowColorHex == MarkerPalette.borrowed)
  }

  // MARK: Private

  private static func surface(_ id: CGWindowID, _ frame: CGRect, layer: Int = 0, alpha: Double = 1) -> WindowServerWindow {
    WindowServerWindow(
      id: id,
      surface: WindowServerSurface(ownerPID: pid_t(id), layer: layer, frame: frame),
      title: nil,
      alpha: alpha,
    )
  }

}
