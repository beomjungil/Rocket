import Combine
import SwiftUI
import IOKit

enum WelcomeStep: Int, CaseIterable {
  case welcome, launch, search, mode, organize, folder, icon, dock, trackpad, practice

  static func steps(trackpad: Bool) -> [Self] {
    allCases.filter { trackpad || $0 != .trackpad }
  }

  static func pending(_ defaults: UserDefaults) -> Bool {
    let key = "welcomeCompleted"
    if defaults.object(forKey: key) == nil {
      // Record this before a background scan can create the first layout.
      defaults.set(defaults.data(forKey: "layout") != nil, forKey: key)
    }
    return !defaults.bool(forKey: key)
  }

  static var hasTrackpad: Bool {
    // MultitouchSupport also enumerates Magic Mouse devices.
    var devices: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault,
      IOServiceMatching("AppleMultitouchDevice"), &devices) == KERN_SUCCESS else { return false }
    defer { IOObjectRelease(devices) }
    while true {
      let device = IOIteratorNext(devices)
      guard device != 0 else { return false }
      defer { IOObjectRelease(device) }
      for key in ["Product", "HIDScrollAccelerationType"] {
        if let value = IORegistryEntryCreateCFProperty(device, key as CFString, nil, 0)?
          .takeRetainedValue() as? String, value.localizedCaseInsensitiveContains("trackpad") {
          return true
        }
      }
    }
  }

  var demo: Bool { [.launch, .search, .organize, .folder].contains(self) }

  func title(trackpad: Bool) -> String {
    switch self {
    case .welcome: tr("Welcome to Rocket", "Rocket 시작하기")
    case .launch: trackpad ? tr("Open with a pinch", "손가락을 모아 열기") : tr("Open with a shortcut", "단축키로 열기")
    case .search: tr("Type to find an app", "이름으로 앱 찾기")
    case .mode: tr("View Mode")
    case .organize: tr("Move an app", "앱 옮기기")
    case .folder: tr("Create a folder", "폴더 만들기")
    case .icon: tr("Choose your Dock icon", "Dock 아이콘 선택")
    case .dock: tr("Add Rocket to the Dock")
    case .trackpad: tr("Set up the trackpad", "트랙패드 설정")
    case .practice: tr("Give it a try", "직접 열어보세요")
    }
  }
  @MainActor func detail(trackpad: Bool) -> String {
    let input = Integrations.shared
    if input.shortcut != .standard {
      if self == .launch && !trackpad {
        return String(format: tr("Press %@ to open or close Rocket.", "%@ 키로 Rocket을 열거나 닫으세요."), input.shortcutTitle)
      }
      if self == .practice {
        let shortcut = String(format: tr("Press %@ now to open your apps.", "지금 %@ 키를 눌러 앱을 열어보세요."), input.shortcutTitle)
        return trackpad ? tr("Open with a pinch", "손가락을 모아 열기") + "\n" + shortcut : shortcut
      }
    }
    return switch self {
    case .welcome:
      tr("All your apps, right where you left them.\nTake a moment to learn the essentials.",
         "자주 쓰는 앱을 원하는 자리에 두고 바로 열어보세요.\nRocket의 기본 동작을 함께 살펴봅니다.")
    case .launch:
      trackpad ? tr("Bring your thumb and three fingers together.\nSpread them apart to close Rocket.",
                    "엄지와 세 손가락을 모으면 앱이 나타납니다.\n다시 펼치면 Rocket이 닫힙니다.")
        : tr("Press Control, Option, and Space together.\nUse the same shortcut to close Rocket.",
             "Control, Option, 스페이스 바를 함께 누르세요.\n같은 단축키로 Rocket을 닫을 수 있습니다.")
    case .search:
      tr("Start typing as soon as Rocket opens.\nPress Return to open the selected app.",
         "Rocket이 열리면 바로 앱 이름을 입력하세요.\nReturn 키를 누르면 선택된 앱이 열립니다.")
    case .mode:
      tr("You can change this later in Settings.")
    case .organize:
      tr("Press and hold until the icons jiggle.\nDrag an app between two others to move it.",
         "아이콘이 흔들릴 때까지 길게 누르세요.\n다른 앱 사이로 드래그하면 자리가 바뀝니다.")
    case .folder:
      tr("Drag one app onto another and pause.\nRelease to put both apps in a folder.",
         "앱을 다른 앱 위로 끌어 잠시 기다리세요.\n손을 떼면 두 앱이 폴더에 담깁니다.")
    case .icon:
      tr("Choose an icon to see it in the Dock above.\nYou can change it anytime in Settings.",
         "아이콘을 선택하면 위의 Dock에서 확인할 수 있습니다.\n나중에 설정에서 변경할 수 있습니다.")
    case .dock:
      tr("Press and hold the Rocket icon above, then drag it between apps in the Dock and release.")
    case .trackpad:
      tr("Trackpad → More Gestures") + "\n" + tr("1. Turn off Show Desktop.\n2. Turn off Apps.")
    case .practice:
      trackpad ? tr("Pinch now to open your own apps.\nYou can also press ⌃ ⌥ Space.",
                    "지금 엄지와 세 손가락을 모아 앱을 열어보세요.\n⌃ ⌥ Space로도 열 수 있습니다.")
        : tr("Press ⌃ ⌥ Space now to open your apps.", "지금 ⌃ ⌥ Space를 눌러 앱을 열어보세요.")
    }
  }
}

@MainActor final class TourPractice: ObservableObject {
  @Published var progress = 0.0
  @Published var ready = false
  let gesturesConfigured = PassthroughSubject<Void, Never>()
  private var device: UInt?

  func receive(_ event: Pinch.Event, device id: UInt) -> Bool {
    guard ready else { return false }
    switch event {
    case .began(let inward):
      if inward && device == nil { device = id }
    case .progress(let value):
      if device == id { progress = max(0, min(1, value)) }
    case .ended(let commit):
      guard device == id else { return false }
      device = nil
      if commit { return true }
      withAnimation(.smooth(duration: 0.2)) { progress = 0 }
    }
    return false
  }

  func reset() {
    device = nil
    ready = false
    progress = 0
  }
}

@MainActor final class WelcomeController {
  private var window: Panel?
  private var activating = false
  private var showingDock = false
  private var guide: TrackpadGuide?
  private var finish: (() -> Void)?
  private let practice = TourPractice()
  func pinch(_ event: Pinch.Event, device: UInt) {
    guard window?.isKeyWindow == true else { return }
    if practice.receive(event, device: device) { complete() }
  }
  func returnFromSettings() -> Bool {
    guard guide != nil, let screen = window?.screen ?? NSScreen.main else { return false }
    resume(screen)
    return true
  }

  func shortcut() -> Bool {
    if returnFromSettings() { return true }
    guard practice.ready, window?.isKeyWindow == true else { return false }
    complete()
    return true
  }

  var active: Bool { window != nil }

  func present(board: Board, finish: @escaping () -> Void) {
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
      ?? NSScreen.main else { return }
    if window == nil {
      let panel = Panel(contentRect: screen.frame, styleMask: [.borderless],
                        backing: .buffered, defer: false)
      panel.isReleasedWhenClosed = false
      panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
      panel.hidesOnDeactivate = true
      panel.animationBehavior = .none
      panel.level = Controller.overlayLevel
      panel.isOpaque = false
      panel.hasShadow = false
      panel.alphaValue = 0
      panel.backgroundColor = .clear
      panel.appearance = NSAppearance(named: .darkAqua)
      let material = NSVisualEffectView(frame: panel.contentLayoutRect)
      material.blendingMode = .behindWindow
      material.material = .fullScreenUI
      material.state = .active
      material.autoresizingMask = [.width, .height]
      let view = WelcomeView(board: board, tourSteps: WelcomeStep.steps(
        trackpad: board.deviceCount > 0 && board.pinchEnabled && WelcomeStep.hasTrackpad),
        practice: practice,
        dockVisibility: { [weak self] visible in
          self?.showingDock = visible
          self?.updatePresentation()
        },
        settings: { [weak self] guided in self?.openSettings(guided: guided, icon: board.iconChoice) ?? false },
        done: { [weak self] in self?.complete() })
      let host = NSHostingView(rootView: LocalizedRoot(content: view))
      host.sizingOptions = []
      host.frame = material.bounds
      host.autoresizingMask = [.width, .height]
      material.addSubview(host)
      panel.contentView = material
      self.finish = finish
      window = panel
    }
    resume(screen)
  }

  func resize() {
    if let screen = window?.screen ?? NSScreen.main { window?.setFrame(screen.frame, display: true) }
  }

  private func updatePresentation() {
    // The real Dock must sit above the drag source and receive drops at any screen edge.
    NSApp.presentationOptions = showingDock ? [] : [.hideMenuBar, .hideDock]
    window?.level = showingDock ? .floating : Controller.overlayLevel
  }

  private func resume(_ screen: NSScreen) {
    let configured = guide?.completed == true
    guide?.stop()
    guide = nil
    if configured { practice.gesturesConfigured.send() }
    window?.setFrame(screen.frame, display: true)
    updatePresentation()
    if NSApp.isHidden { NSApp.unhide(nil) }
    NSApp.activate()
    let entering = window?.isVisible == false
    window?.makeKeyAndOrderFront(nil)
    if entering, let window {
      window.displayIfNeeded()
      NSAnimationContext.runAnimationGroup { context in
        context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.14 : 0.56
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        window.animator().alphaValue = 1
      }
    }
    if !NSApp.isActive && !activating {
      activating = true
      let config = NSWorkspace.OpenConfiguration()
      config.addsToRecentItems = false
      NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) {
        [weak self] _, _ in
        DispatchQueue.main.async { self?.activating = false }
      }
    }
  }

  private func openSettings(guided: Bool, icon: RocketIcon) -> Bool {
    guard let screen = window?.screen ?? NSScreen.main else { return false }
    let helper = TrackpadGuide()
    window?.orderOut(nil)
    window?.alphaValue = 0
    NSApp.presentationOptions = []
    guide = helper
    if helper.start(on: screen, guided: guided, icon: icon, back: { [weak self] in self?.resume(NSScreen.main ?? screen) }) {
      return true
    }
    resume(screen)
    return false
  }

  private func complete() {
    guard let window else { return }
    guide?.stop()
    guide = nil
    UserDefaults.standard.set(true, forKey: "welcomeCompleted")
    practice.reset()
    showingDock = false
    self.window = nil
    let action = finish
    finish = nil
    action?()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.32
      window.animator().alphaValue = 0
    } completionHandler: { window.orderOut(nil) }
  }
}

private struct WelcomeEntrance: ViewModifier {
  let appeared: Bool
  let delay: Double
  let travel: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduce

  func body(content: Content) -> some View {
    content
      .opacity(appeared ? 1 : 0)
      .offset(y: appeared || reduce ? 0 : travel)
      .animation(reduce ? .linear(duration: 0.14) :
        .timingCurve(0.18, 0.78, 0.26, 1, duration: 0.58).delay(delay), value: appeared)
  }
}

struct WelcomeView: View {
  @ObservedObject var board: Board
  let tourSteps: [WelcomeStep]
  @AppStorage(LauncherMode.key) private var mode = LauncherMode.fullScreen
  private var steps: [WelcomeStep] {
    tourSteps.filter { mode == .fullScreen || ($0 != .organize && $0 != .folder) }
  }
  let practice: TourPractice
  let dockVisibility: (Bool) -> Void
  let settings: (Bool) -> Bool
  @State private var replay = 0
  @State private var trusted = AXIsProcessTrusted()
  let done: () -> Void
  @State private var index = 0
  @State private var failed = false
  @State private var appeared = false
  @Environment(\.accessibilityReduceMotion) private var reduce
  private var step: WelcomeStep { steps[index] }
  private var trackpad: Bool { steps.contains(.trackpad) }
  private var last: Bool { index == steps.count - 1 }
  private var motion: Animation { .easeInOut(duration: reduce ? 0.12 : 0.24) }

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 16)
      VStack(spacing: 0) {
        illustration.frame(height: step == .welcome ? 160 : 280)
          .modifier(WelcomeEntrance(appeared: appeared, delay: 0.13, travel: 28))
        VStack(spacing: 12) {
          Text(step.title(trackpad: trackpad)).font(.system(size: 32, weight: .bold)).minimumScaleFactor(0.8).lineLimit(2)
            .accessibilityAddTraits(.isHeader)
          Text(step.detail(trackpad: trackpad)).font(.system(size: 16)).lineSpacing(3)
            .foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 750).multilineTextAlignment(.center).id(step).transition(.opacity)
        .padding(.top, 20)
        .modifier(WelcomeEntrance(appeared: appeared, delay: 0.23, travel: 22))
        HStack(spacing: 7) {
          ForEach(steps.indices, id: \.self) { i in
            Circle().fill(Color.primary.opacity(i == index ? 0.7 : 0.16))
              .frame(width: 6, height: 6)
          }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(index + 1) / \(steps.count)")
        .padding(.vertical, 22)
        .modifier(WelcomeEntrance(appeared: appeared, delay: 0.31, travel: 16))
        HStack(spacing: 10) {
          if index > 0 {
            Button { withAnimation(motion) { index -= 1 } } label: {
              Text(tr("Back", "이전")).frame(minWidth: 64)
            }.buttonStyle(.bordered)
          }
          Button {
            if last { done() }
            else if step == .trackpad { failed = !settings(trusted) }
            else { advance() }
          } label: {
            Text(primaryLabel).frame(minWidth: 98)
          }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }.controlSize(.large)
        .modifier(WelcomeEntrance(appeared: appeared, delay: 0.36, travel: 18))
        VStack(spacing: 8) {
          if step == .trackpad {
            HStack(spacing: 18) {
              if !trusted {
                Button(GestureSettings.permissionTitle()) { failed = !settings(true) }
              }
              Button(tr("Continue", "계속")) { advance() }
            }.buttonStyle(.link)
            if failed {
              Text(tr("Open System Settings → Trackpad manually.", "시스템 설정에서 트랙패드를 직접 열어주세요."))
            }
          } else {
            if board.iconSaveFailed && step == .icon {
              Text(tr("Couldn't save the Finder icon.", "Finder 아이콘을 저장하지 못했습니다."))
            }
            if !last {
              HStack(spacing: 20) {
                if step.demo && !reduce {
                  Button { replay += 1 } label: {
                    Label(tr("Replay", "다시 보기"), systemImage: "arrow.counterclockwise")
                  }
                }
                Button(tr("Skip Setup", "설정 건너뛰기"), action: done).keyboardShortcut(.cancelAction)
              }.buttonStyle(.link)
            }
          }
        }.padding(.top, 16).frame(height: 64, alignment: .top)
        .modifier(WelcomeEntrance(appeared: appeared, delay: 0.4, travel: 18))
      }
      Spacer(minLength: 16)
    }
    .onReceive(practice.gesturesConfigured) {
      if step == .trackpad { advance() }
    }
    .onChange(of: step) {
      dockVisibility(step == .dock)
      failed = false
      practice.reset()
      practice.ready = step == .practice
      trusted = AXIsProcessTrusted()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      trusted = AXIsProcessTrusted()
    }
    .padding(.horizontal, 24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.black.opacity(0.22).ignoresSafeArea())
    .onAppear { DispatchQueue.main.async { appeared = true } }
  }

  private func advance() {
    if !last { withAnimation(motion) { index += 1 } }
  }

  private var primaryLabel: String {
    if last { return tr("Open Rocket", "Rocket 열기") }
    if step == .trackpad {
      return tr("Open Trackpad Settings", "트랙패드 설정 열기")
    }
    return tr("Continue", "계속")
  }

  @ViewBuilder private var illustration: some View {
    if step == .mode {
      ModeTour(icon: board.iconChoice)
    } else if step.demo {
      TourGrid(step: step, trackpad: trackpad, replay: replay)
    } else if step == .icon {
      DockPicker(board: board)
    } else if step == .dock {
      VStack(spacing: 12) {
        AppDragIcon(icon: board.iconChoice).frame(width: 142, height: 142)
        Image(systemName: "hand.draw").font(.title).foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    } else if step == .trackpad {
      VStack(spacing: 0) {
        ForEach([tr("Show Desktop", "데스크탑 보기"), tr("Apps", "앱")], id: \.self) { title in
          HStack(spacing: 14) {
            Image(systemName: title == tr("Apps", "앱") ? "2.circle" : "1.circle")
              .font(.title2).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Spacer()
            Text(tr("Off", "끔")).foregroundStyle(.secondary)
            Capsule().fill(.white.opacity(0.18)).frame(width: 36, height: 21)
              .overlay(alignment: .leading) { Circle().fill(.white).frame(width: 17).padding(2) }
          }.padding(18)
          if title != tr("Apps", "앱") { Divider() }
        }
      }.frame(width: 356).background(.regularMaterial, in: .rect(cornerRadius: 20))
    } else if step == .practice {
      PracticeDemo(practice: practice, trackpad: trackpad)
    } else {
      Image(nsImage: board.iconChoice.image).resizable().frame(width: 144, height: 144)
    }
  }
}

private struct PracticeDemo: View {
  @ObservedObject var practice: TourPractice
  let trackpad: Bool
  @Environment(\.accessibilityReduceMotion) private var reduce
  var body: some View {
    if trackpad {
      ZStack {
        FingerPad(progress: reduce ? 0 : practice.progress)
          .opacity(1 - practice.progress)
        HStack(spacing: 12) {
          ForEach(["Mail", "Photos", "Maps"], id: \.self) { name in
            Image(nsImage: NSWorkspace.shared.icon(forFile: "/System/Applications/\(name).app"))
              .resizable().frame(width: 86, height: 86)
          }
        }.opacity(practice.progress).scaleEffect(reduce ? 1 : 1.25 - practice.progress * 0.25)
      }
    } else { KeyCaps(pressed: false) }
  }
}
