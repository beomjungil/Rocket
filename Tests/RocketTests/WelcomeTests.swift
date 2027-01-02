import Foundation
import Testing
@testable import Rocket

@Test func firstLaunchTour() throws {
  let suite = "rocket.welcome." + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  #expect(WelcomeStep.pending(defaults))
  defaults.set(Data([1]), forKey: "layout")
  #expect(WelcomeStep.pending(defaults))
  defaults.set(true, forKey: "welcomeCompleted")
  #expect(!WelcomeStep.pending(defaults))
  defaults.removeObject(forKey: "welcomeCompleted")
  #expect(!WelcomeStep.pending(defaults))
}

@Test func trackpadStepOnlyWithHardware() {
  #expect(WelcomeStep.steps(trackpad: false) == [.welcome, .launch, .search, .mode, .organize, .folder, .icon, .dock, .practice])
  #expect(WelcomeStep.steps(trackpad: true) == [.welcome, .launch, .search, .mode, .organize, .folder, .icon, .dock, .trackpad, .practice])
}

@MainActor @Test func highlightCoordinates() {
  let target = CGRect(x: -400, y: -125, width: 50, height: 24)
  #expect(TrackpadGuide.appKitRect(target, top: 900) == CGRect(x: -400, y: 1001, width: 50, height: 24))
}

@Test func trackpadGuideOrder() {
  let bottom = CGRect(x: 788, y: 968, width: 36, height: 16)
  let top = CGRect(x: 788, y: 915, width: 36, height: 16)
  for (desktop, apps, stage) in [(true, true, TrackpadTarget.Stage.desktop),
    (true, false, .desktop), (false, true, .apps), (false, false, .off)] {
    let result = TrackpadTarget.next(desktop: .init(frame: bottom, enabled: desktop),
      apps: .init(frame: top, enabled: apps), more: nil)
    #expect(result.stage == stage)
    #expect(result.frame == (desktop ? bottom : top))
  }
}

@MainActor @Test func hintStaysBesideSwitch() {
  let area = CGRect(x: 0, y: 0, width: 1440, height: 900)
  let size = CGSize(width: 342, height: 130)
  for x in [100, 720, 1380] {
    let target = CGRect(x: x, y: 480, width: 36, height: 16)
    let origin = TrackpadGuide.hintOrigin(anchor: target, size: size, area: area)
    let hint = CGRect(origin: origin, size: size)
    #expect(area.contains(hint))
    #expect(!target.intersects(hint))
    #expect(target.midY == hint.midY)
  }
}

@Test func gridContinuity() {
  var scene = TourScene()
  scene.query = "Ma"
  #expect(scene.position(4) == TourScene.slot(1))
  scene.query = "Maps"
  #expect(scene.position(4) == TourScene.slot(0))
  scene.query = ""
  scene.rearranged = true
  #expect(scene.position(1) == TourScene.slot(3))
  #expect(scene.position(2) == TourScene.slot(1))
  scene.folder = true
  #expect(scene.position(5) == TourScene.slot(4))
  #expect(scene.position(4).x < scene.position(5).x - 60)
  scene.expanded = true
  #expect(scene.position(1).x < scene.position(4).x)
}

@MainActor @Test func tourRequiresCompletedInwardPinch() {
  let practice = TourPractice()
  let ignored = practice.receive(.began(inward: true), device: 1)
  #expect(!ignored)
  practice.ready = true
  _ = practice.receive(.began(inward: false), device: 1)
  #expect(!practice.receive(.ended(commit: true), device: 1))
  _ = practice.receive(.began(inward: true), device: 1)
  _ = practice.receive(.progress(0.65), device: 1)
  #expect(practice.progress == 0.65)
  #expect(!practice.receive(.ended(commit: true), device: 2))
  #expect(!practice.receive(.ended(commit: false), device: 1))
  #expect(practice.progress == 0)
  _ = practice.receive(.began(inward: true), device: 1)
  #expect(practice.receive(.ended(commit: true), device: 1))
}

@Test func gestureSettingsAcrossVersions() {
  #expect(GestureSettings.permissionTitle(modern: true) == tr("System & App Protection Override"))
  #expect(GestureSettings.permissionTitle(modern: false) == tr("Allow Accessibility…"))
  #expect(GestureSettings.bothOff([:]) == nil)
  for key in ["showSpotlightGestureEnabled", "showLaunchpadGestureEnabled"] {
    #expect(GestureSettings.bothOff([key: false]) == nil)
    #expect(GestureSettings.bothOff([key: false, "showDesktopGestureEnabled": false]) == true)
    #expect(GestureSettings.bothOff([key: true, "showDesktopGestureEnabled": false]) == false)
    #expect(GestureSettings.bothOff([key: false, "showDesktopGestureEnabled": true]) == false)
  }
}

@Test func guideRequiresConfirmedGestureState() {
  #expect(GestureSettings.complete(.off, fallback: nil))
  #expect(GestureSettings.complete(.manual, fallback: true))
  #expect(!GestureSettings.complete(.manual, fallback: nil))
  #expect(!GestureSettings.complete(.apps, fallback: true))
  #expect(!GestureSettings.complete(.desktop, fallback: true))
  #expect(!GestureSettings.complete(.permission, fallback: true))
}

@MainActor @Test func finishEditingClearsTransientState() {
  let b = Board()
  b.page = 2
  b.organize(true)
  let tile = Tile("test", "Test")
  b.toggleSelection(tile)
  b.drag = tile
  b.target = "other"
  b.organize(false)
  #expect(!b.organizing && b.marked.isEmpty)
  #expect(b.drag == nil && b.target == nil)
  #expect(b.page == 2)
}
