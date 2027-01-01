import AppKit

// Persisted values must remain compatible with existing installations.
enum RocketIcon: Int, CaseIterable {
  case grid = 0, launchpad = 1, apps = 2, silverRocket = 3

  var title: String {
    switch self {
    case .grid: tr("Grid", "격자")
    case .launchpad: tr("Launchpad", "런치패드")
    case .apps: tr("Apps icon", "앱스")
    case .silverRocket: tr("Silver Rocket", "은색 로켓")
    }
  }

  @MainActor var image: NSImage {
    switch self {
    case .grid: NSImage(named: "Grid") ?? NSImage()
    case .launchpad: NSImage(named: "Launchpad") ?? NSImage()
    case .apps: NSWorkspace.shared.icon(forFile: "/System/Applications/Apps.app")
    case .silverRocket: NSImage(named: "SilverRocket") ?? NSImage()
    }
  }

  @MainActor func persist(_ image: NSImage, at bundle: URL) -> Bool {
    guard bundle.pathExtension == "app" else { return false }
    // The signed bundle already supplies the silver rocket. Clear any Finder override.
    if self == .silverRocket && !FileManager.default.fileExists(
      atPath: bundle.appendingPathComponent("Icon\r").path
    ) { return true }
    guard self == .silverRocket || image.isValid else { return false }
    let workspace = NSWorkspace.shared
    guard workspace.setIcon(self == .silverRocket ? nil : image, forFile: bundle.path, options: [])
    else { return false }
    workspace.noteFileSystemChanged(bundle.path)
    return true
  }
}
