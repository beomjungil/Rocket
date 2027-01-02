import SwiftUI
import Testing
@testable import Rocket

@MainActor @Test func folderUsesLiveCalendarIcon() throws {
  let lib = Library()
  let calendar = "/System/Applications/Calendar.app"
  let folder = Tile(group: "Folder", items: [calendar, "/System/Applications/Mail.app"])
  let preview = Icon(tile: folder, side: 128, lib: lib)
  let renderer = ImageRenderer(content: preview.environment(\.locale, Locale(identifier: "ko_KR")))
  renderer.scale = 2
  let image = try #require(renderer.cgImage)
  #expect(image.width == 256)
  #expect(lib.icons[calendar] == nil)
  #expect(lib.icons[folder.apps[1]] != nil)
}
