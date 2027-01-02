import AppKit

enum LauncherMode: String, CaseIterable {
  case fullScreen, compact
  static let key = "launcherMode"
  static func current(_ defaults: UserDefaults = .standard) -> Self {
    defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .fullScreen
  }
  var title: String {
    self == .compact ? tr("Compact") : tr("Full Screen")
  }
}
