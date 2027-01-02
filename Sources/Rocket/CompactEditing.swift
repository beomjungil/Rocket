import AppKit

extension CompactModel {
  func ordered(_ ids: [String], key: String) -> [String] {
    guard let saved = storage.stringArray(forKey: "compact.order." + key) else { return ids }
    var remaining = Set(ids)
    return saved.filter { remaining.remove($0) != nil } + ids.filter { remaining.contains($0) }
  }

  func reorder(_ id: String, group: Int?, translation: CGSize) {
    guard editing else { return }
    if let group, !groups.indices.contains(group) { return }
    let values = group.map { groups[$0].1 } ?? matches
    guard let from = values.firstIndex(of: id) else { return }
    let columns = group == nil ? 1 : folder == nil ? 2 : 3
    let step =
      columns == 1
      ? CGSize(width: 1, height: 53)
      : columns == 2
        ? CGSize(width: 62, height: 59) : CGSize(width: 96, height: Self.folderRowHeight)
    let column = min(
      columns - 1, max(0, from % columns + Int((translation.width / step.width).rounded())))
    let row = max(0, from / columns + Int((translation.height / step.height).rounded()))
    let to = min(values.count - 1, row * columns + column)
    guard from != to else { return }
    var moved = values
    moved.remove(at: from)
    moved.insert(id, at: to)
    if let group {
      groups[group].1 = moved
      storage.set(moved, forKey: "compact.order." + groupKeys[group])
    } else {
      let visible = Set(values)
      var iter = moved.makeIterator()
      apps = apps.map { visible.contains($0) ? (iter.next() ?? $0) : $0 }
      matches = moved
      storage.set(apps, forKey: "compact.order.list")
    }
  }

  func refreshAfterReview() {
    let key = folder.map { groupKeys[$0] }
    let previous = (text, list, editing)
    prepare()
    folder = key.flatMap { groupKeys.firstIndex(of: $0) }
    text = previous.0
    list = previous.1
    editing = previous.2
  }
}
