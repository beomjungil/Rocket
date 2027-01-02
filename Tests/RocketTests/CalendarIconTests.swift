import AppKit
import Testing

@testable import Rocket

@MainActor @Test func folderUsesLiveCalendarIcon() throws {
  let lib = Library()
  let calendar = "/System/Applications/Calendar.app"
  let folder = Tile(group: "Folder", items: [calendar, "/System/Applications/Mail.app"])
  let preview = Artwork(folder, lib)
  preview.frame = CGRect(x: 0, y: 0, width: 128, height: 128)
  preview.layoutSubtreeIfNeeded()
  #expect(preview.images.count == 2)
  #expect(preview.images.first?.image?.size.width == 128)
  #expect(lib.icons[calendar] == nil)
  #expect(lib.icons[folder.apps[1]] != nil)
}
