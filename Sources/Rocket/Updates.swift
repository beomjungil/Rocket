import Combine
import Sparkle
import AppKit

@MainActor final class Updates: NSObject, ObservableObject, @preconcurrency SPUStandardUserDriverDelegate {
  static let shared = Updates()
  private var controller: SPUStandardUpdaterController?
  @Published private(set) var canCheck = false
  @Published private(set) var checks = false
  @Published private(set) var installs = false

  func start() {
    guard controller == nil, Bundle.main.bundleURL.pathExtension == "app" else { return }
    let driver = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil,
                                               userDriverDelegate: self)
    controller = driver
    let updater = driver.updater
    updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$checks)
    updater.publisher(for: \.automaticallyDownloadsUpdates).assign(to: &$installs)
  }

  func setChecks(_ enabled: Bool) {
    guard let updater = controller?.updater else { return }
    if !enabled { updater.automaticallyDownloadsUpdates = false }
    updater.automaticallyChecksForUpdates = enabled
  }

  func setInstalls(_ enabled: Bool) {
    guard let updater = controller?.updater, updater.automaticallyChecksForUpdates else { return }
    updater.automaticallyDownloadsUpdates = enabled
  }

  func check() {
    guard canCheck, let controller else { return }
    // The launcher sits above regular windows, including Sparkle's dialogs.
    (NSApp.delegate as? Controller)?.dismiss(forUpdate: true)
    controller.checkForUpdates(nil)
  }

  func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
    forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
    if handleShowingUpdate, let launcher = NSApp.delegate as? Controller, !launcher.b.cleaning {
      launcher.dismiss(forUpdate: true)
    }
  }
}
