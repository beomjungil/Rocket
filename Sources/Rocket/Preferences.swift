import SwiftUI
import UniformTypeIdentifiers

struct Preferences: View {
  @ObservedObject var b: Board
  @AppStorage(RocketLanguage.key) private var language = ""
  @State private var x: Int
  @State private var y: Int
  init(b: Board) {
    self.b = b
    _x = State(initialValue: b.layout.columns)
    _y = State(initialValue: b.layout.rows)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(tr("Settings", "설정")).font(.title2.bold())
        Spacer()
        Button(tr("Done", "완료")) { b.configure() }.buttonStyle(.glassProminent).keyboardShortcut(
          .defaultAction)
      }
      ScrollView {
        settingsContent.padding(4)
      }.scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: max(220, min(635, b.height - 138)))
    }.padding(22).frame(width: 500).glassEffect(
      .regular.tint(.black.opacity(0.36)), in: .rect(cornerRadius: 32)
    )
    .onChange(of: b.layout.columns) { x = b.layout.columns }
    .onChange(of: b.layout.rows) { y = b.layout.rows }
    .onChange(of: x) { resize() }.onChange(of: y) { resize() }
  }
  private var settingsContent: some View {
    VStack(alignment: .leading, spacing: 14) {
      Picker(tr("Language"), selection: Binding(
        get: { RocketLanguage.available.contains(language) ? language : "" },
        set: { code in
          RocketLanguage.choose(code)
          (NSApp.delegate as? Controller)?.updateMenu()
        }
      )) {
        Text(tr("System Default")).tag("")
        Divider()
        ForEach(RocketLanguage.available, id: \.self) { code in
          Text(verbatim: RocketLanguage.name(code)).tag(code)
        }
      }.pickerStyle(.menu)
      HStack(spacing: 26) {
        VStack(spacing: 12) {
          Stepper(tr("Columns", "열") + "  \(x)", value: $x, in: 4...12)
          Stepper(tr("Rows", "행") + "  \(y)", value: $y, in: 3...8)
        }
        VStack(spacing: 3) {
          ForEach(0..<y, id: \.self) { _ in
            HStack(spacing: 3) {
              ForEach(0..<x, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.8)).frame(
                  width: 7, height: 7)
              }
            }
          }
        }.frame(width: 142, height: 94).background(.black.opacity(0.2), in: .rect(cornerRadius: 14))
      }
      Divider()
      Text(tr("Rocket icon", "Rocket 아이콘")).font(.headline)
      HStack {
        ForEach(RocketIcon.allCases, id: \.self) { choice in
          Button {
            b.chooseIcon(choice)
          } label: {
            VStack(spacing: 3) {
              Image(nsImage: choice.image).resizable().frame(width: 68, height: 68)
              Text(choice.title).lineLimit(2).minimumScaleFactor(0.78).multilineTextAlignment(.center)
                .frame(height: 32)
            }.frame(maxWidth: .infinity).padding(.vertical, 8)
              .background(
                .white.opacity(b.iconChoice == choice ? 0.16 : 0.04), in: .rect(cornerRadius: 14)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 14).stroke(
                  b.iconChoice == choice ? Color.accentColor : .clear, lineWidth: 2))
          }.buttonStyle(.plain).accessibilityAddTraits(b.iconChoice == choice ? .isSelected : [])
        }
      }
      if b.iconSaveFailed {
        Text(tr("Couldn’t save the icon to Rocket.app.", "Rocket.app에 아이콘을 저장하지 못했습니다."))
          .font(.caption)
      }
      Divider()
      Toggle(tr("Pinch with thumb and three fingers", "엄지와 세 손가락 모으기"), isOn: $b.pinchEnabled)
        .toggleStyle(.switch)
        .onChange(of: b.pinchEnabled) { b.setPinch() }
      Button {
        b.close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.33) { GestureSettings.open() }
      } label: {
        Label(tr("Open Trackpad Settings"), systemImage: "gearshape")
      }.buttonStyle(.glass)
      if b.deviceCount == 0 {
        Text(tr("Trackpad unavailable", "트랙패드를 찾을 수 없습니다")).foregroundStyle(.secondary)
      }
      HStack {
        Text(tr("Open Rocket", "Rocket 열기"))
        Spacer()
        Text("⌃ ⌥ " + tr("Space bar")).foregroundStyle(.secondary)
      }
      Button(action: b.replayWelcome) {
        Label(tr("Replay Welcome Tour", "온보딩 다시 보기"), systemImage: "arrow.counterclockwise")
      }.buttonStyle(.glass)
      Divider()
      LayoutSettings(b: b)
      Divider()
      UpdateSettings()
    }
  }
  func resize() {
    guard x != b.layout.columns || y != b.layout.rows else { return }
    b.update { $0.resize(x, y) }
  }
}
extension Board {
  func setPinch() { UserDefaults.standard.set(pinchEnabled, forKey: "pinchEnabled") }
}

private struct LayoutSettings: View {
  @ObservedObject var b: Board
  @State private var proposal: Layout?
  @State private var imported = false
  @State private var failure: String?
  @State private var loading = false

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(tr("Grid")).font(.headline)
      if !b.layout.hidden.isEmpty {
        DisclosureGroup(tr("Hidden Apps") + " (\(b.layout.hidden.count))") {
          ForEach(b.layout.hidden.compactMap { b.library.catalog[$0] }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { tile in
            HStack {
              Icon(tile: tile, side: 26, lib: b.library)
              Text(tile.name).lineLimit(1).help(tile.id)
              Spacer()
              Button { b.update { $0.reveal(tile) } } label: {
                Image(systemName: "eye")
              }.accessibilityLabel(tr("Restore") + " " + tile.name)
            }
          }
        }
      }
      if let proposal {
        let existing = Set(b.layout.all.map(\.id))
        let folders = proposal.all.filter { $0.folder && !existing.contains($0.id) }
        if imported {
          Label("Rocket · \(proposal.columns) × \(proposal.rows)", systemImage: "square.grid.3x3")
          Text(tr("Apps") + " · \(proposal.all.flatMap(\.apps).count)     " +
               tr("Hidden Apps") + " · \(proposal.hidden.count)")
        }
        ForEach(folders) { folder in
          HStack {
            Icon(tile: folder, side: 32, lib: b.library)
            Text(folder.name)
            Spacer()
            Text(String(folder.apps.count)).foregroundStyle(.secondary)
          }.help(folder.apps.compactMap { b.library.catalog[$0]?.name }.joined(separator: ", "))
        }
        HStack {
          Button(tr("Cancel")) { self.proposal = nil }
          Button(tr(imported ? "Restore" : "Group by Category")) {
            b.update { $0 = proposal }
            self.proposal = nil
          }.buttonStyle(.glassProminent).disabled(proposal == b.layout)
        }
      } else {
        if loading {
          ProgressView().controlSize(.small)
        } else {
          Button(tr("Group by Category")) {
            loading = true
            failure = nil
            let snapshot = b.layout
            Task {
              let result = await Task.detached(priority: .userInitiated) {
                snapshot.grouped(by: Layout.category)
              }.value
              loading = false
              guard snapshot == b.layout else { return }
              imported = false
              if result == snapshot { failure = tr("No matching apps") }
              else { proposal = result }
            }
          }
          HStack {
            Button(tr("Back Up Layout…")) { chooseFile(saving: true) }
            Button(tr("Restore…")) { chooseFile(saving: false) }
          }
        }
        if let failure { Text(failure).font(.caption).foregroundStyle(.secondary) }
      }
    }.buttonStyle(.glass)
      .onChange(of: b.layout) { proposal = nil; failure = nil }
  }

  private func chooseFile(saving: Bool) {
    guard let window = NSApp.keyWindow else { return }
    failure = nil
    let panel: NSSavePanel = saving ? NSSavePanel() : NSOpenPanel()
    if saving { panel.nameFieldStringValue = "Rocket.json" }
    panel.allowedContentTypes = [.json]
    panel.beginSheetModal(for: window) { response in
      guard response == .OK, let url = panel.url else { return }
      do {
        if saving {
          try JSONEncoder().encode(b.layout).write(to: url, options: .atomic)
        } else {
          let file = try FileHandle(forReadingFrom: url)
          defer { try? file.close() }
          let limit = 8 * 1024 * 1024
          guard let data = try file.read(upToCount: limit + 1), data.count <= limit else {
            throw CocoaError(.fileReadCorruptFile)
          }
          proposal = try Layout.restore(data, catalog: b.library.catalog)
          imported = true
        }
      } catch { failure = error.localizedDescription }
    }
  }
}
