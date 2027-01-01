import SwiftUI
import os

// Keep Apple's per-app language in effect unless the user chooses an override.
enum RocketLanguage {
  static let key = "rocketLanguage"
  static let available = Bundle.main.localizations.filter { $0 != "Base" }
    .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
  static let system = Bundle.main.preferredLocalizations.first ?? "en"

  static func bundle(_ code: String, in root: Bundle = .main) -> Bundle? {
    guard !code.isEmpty, root.localizations.contains(code),
      let url = root.url(forResource: code, withExtension: "lproj") else { return nil }
    return Bundle(url: url)
  }

  static func name(_ code: String) -> String {
    let region = ["en": "en_US", "fr": "fr_FR", "es": "es_ES"][code] ?? code
    return Locale(identifier: code).localizedString(forIdentifier: region) ?? code
  }

  // File discovery can request strings on a background task.
  private static let selected = OSAllocatedUnfairLock(initialState:
    bundle(UserDefaults.standard.string(forKey: key) ?? "") ?? Bundle.main)
  static var current: Bundle { selected.withLock { $0 } }
  static func choose(_ code: String) {
    let language = bundle(code)
    selected.withLock { $0 = language ?? Bundle.main }
    UserDefaults.standard.set(language == nil ? nil : code, forKey: key)
  }

  // System Settings can have a different language than Rocket.
  static let trackpadLabels: [String: Set<String>] = {
    let bundles = available.compactMap { bundle($0) }
    return Dictionary(uniqueKeysWithValues: ["More Gestures", "Show Desktop", "Apps"].map { key in
      (key, Set(bundles.map { $0.localizedString(forKey: key, value: key, table: nil) }))
    })
  }()
}

func tr(_ key: String, _ korean: String? = nil) -> String {
  let bundle = RocketLanguage.current
  let fallback = bundle.preferredLocalizations.first == "ko" ? korean : nil
  return bundle.localizedString(forKey: key, value: fallback ?? key, table: nil)
}

struct LocalizedRoot<Content: View>: View {
  @AppStorage(RocketLanguage.key) private var override = ""
  let content: Content

  var body: some View {
    let code = RocketLanguage.available.contains(override) ? override : RocketLanguage.system
    let locale = Locale(identifier: code)
    content.id(code)
      .environment(\.locale, override.isEmpty ? .current : locale)
      .environment(\.layoutDirection, locale.language.characterDirection == .rightToLeft
                   ? .rightToLeft : .leftToRight)
  }
}
