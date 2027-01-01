import Foundation
import Testing
@testable import Rocket

private let repository = URL(fileURLWithPath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let languages = """
ar ca cs da de el en en_AU en_CA en_GB en_IE en_IN en_NZ en_PH en_SG en_ZA es es_419 es_MX es_US fi fr fr_CA he hi hr hu id it ja ko ms nl no pl pt_BR pt_PT ro ru sk sl sv th tr uk vi zh_CN zh_HK zh_TW
""".split(separator: " ").map(String.init)

private func catalog(_ language: String) throws -> [String: String] {
  let file = repository.appendingPathComponent("Localizations/\(language).lproj/Localizable.strings")
  let data = try Data(contentsOf: file)
  return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
}

@Test func completeTranslations() throws {
  let english = try catalog("en")
  for language in languages {
    let translated = try catalog(language)
    #expect(translated.keys == english.keys, "\(language)")
    let invalid = translated.filter { key, value in
      value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        key.components(separatedBy: "%@").count != value.components(separatedBy: "%@").count
    }
    #expect(invalid.isEmpty, "\(language)")
  }
}

@Test func translationKeysInSource() throws {
  let english = try catalog("en")
  let sources = repository.appendingPathComponent("Sources/Rocket")
  for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
    where file.pathExtension == "swift" {
    let text = try String(contentsOf: file, encoding: .utf8)
    for match in text.matches(of: #/\btr\(\s*"([^"]+)"/#) {
      let key = String(match.1).replacingOccurrences(of: "\\n", with: "\n")
      #expect(english[key] != nil, "\(file.lastPathComponent) — \(key)")
    }
  }
}

@Test func macLanguageMatching() {
  for (preference, code) in ["pt-PT":"pt_PT", "pt-BR":"pt_BR", "es-MX":"es_MX",
    "zh-Hans":"zh_CN", "zh-Hant-HK":"zh_HK", "zh-Hant-TW":"zh_TW", "nb-NO":"no",
    "en-NZ":"en_NZ", "ko-KR":"ko", "ar-SA":"ar", "he-IL":"he"] {
    #expect(Bundle.preferredLocalizations(from: languages, forPreferences: [preference]).first == code)
  }
}
