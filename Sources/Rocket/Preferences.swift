import SwiftUI
import UniformTypeIdentifiers

struct Preferences: View {
  @ObservedObject var b: Board
  @AppStorage(RocketLanguage.key) private var language = ""
  @State private var tab = 0
  @State private var x: Int
  @State private var y: Int
  init(b: Board) {
    self.b = b
    _x = State(initialValue: b.layout.columns)
    _y = State(initialValue: b.layout.rows)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        ForEach(0..<4) { index in
          let title = [tr("General"), tr("Grid"), tr("Manage"), "Rocket"][index]
          let symbol = ["gearshape", "square.grid.3x3", "folder", "info.circle"][index]
          Button {
            tab = index
          } label: {
            VStack(spacing: 4) {
              Image(systemName: symbol).font(.system(size: 19, weight: .medium)).frame(height: 23)
              Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(
                0.78)
            }
            .frame(minWidth: 54, maxWidth: 86).padding(.horizontal, 4).padding(.vertical, 7)
            .background(.primary.opacity(tab == index ? 0.13 : 0), in: .rect(cornerRadius: 13))
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .foregroundStyle(tab == index ? Color.primary : Color.secondary)
          .accessibilityAddTraits(tab == index ? .isSelected : [])
        }
        Spacer(minLength: 10)
        Button(tr("Done")) { b.configure() }.buttonStyle(.glassProminent).keyboardShortcut(
          .defaultAction)
      }.padding(.horizontal, 18).padding(.top, 15).padding(.bottom, 12)
      Divider()
      Form {
        settingsContent
      }.formStyle(.grouped).scrollContentBackground(.hidden)
        .toggleStyle(.switch).buttonStyle(.bordered)
        .id(tab).scrollBounceBehavior(.basedOnSize)
        .frame(height: max(180, min(512, b.height - 152)))
    }.frame(width: min(526, b.width - 32))
      .background(.regularMaterial, in: .rect(cornerRadius: 30))
      .glassEffect(.regular, in: .rect(cornerRadius: 30))
      .accessibilityLabel(tr("Settings"))
      .onChange(of: tab) { Integrations.shared.recording = false }
      .onChange(of: b.layout.columns) { x = b.layout.columns }
      .onChange(of: b.layout.rows) { y = b.layout.rows }
      .onChange(of: x) { resize() }.onChange(of: y) { resize() }
  }
  @ViewBuilder private var settingsContent: some View {
    switch tab {
    case 0:
      Section {
        ModePicker()
        Picker(
          tr("Language"),
          selection: Binding(
            get: { RocketLanguage.available.contains(language) ? language : "" },
            set: { code in
              RocketLanguage.choose(code)
              (NSApp.delegate as? Controller)?.updateMenu()
            }
          )
        ) {
          Text(tr("System Default")).tag("")
          Divider()
          ForEach(RocketLanguage.available, id: \.self) { code in
            Text(verbatim: RocketLanguage.name(code)).tag(code)
          }
        }.pickerStyle(.menu)
      }
      Section(tr("Open Rocket")) {
        ShortcutSettings()
        Toggle(tr("Pinch with thumb and three fingers"), isOn: $b.pinchEnabled)
          .onChange(of: b.pinchEnabled) { b.setPinch() }
        HStack {
          if b.deviceCount == 0 {
            Text(tr("Trackpad unavailable")).font(.callout).foregroundStyle(.secondary)
          }
          Spacer()
          Button(tr("Open Trackpad Settings")) {
            b.close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.33) { GestureSettings.open() }
          }
        }
      }
      Section {
        IndicatorSettings()
      } header: {
        Text(tr("Apps"))
      } footer: {
        Text(tr("Option-drag an app to Finder."))
      }
    case 1:
      Section {
        HStack(spacing: 26) {
          VStack(spacing: 12) {
            Stepper(value: $x, in: 4...12) {
              HStack {
                Text(tr("Columns", "열"))
                Spacer()
                Text(String(x))
              }
            }
            Stepper(value: $y, in: 3...8) {
              HStack {
                Text(tr("Rows", "행"))
                Spacer()
                Text(String(y))
              }
            }
          }
          Spacer()
          VStack(spacing: 3) {
            ForEach(0..<y, id: \.self) { _ in
              HStack(spacing: 3) {
                ForEach(0..<x, id: \.self) { _ in
                  RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.8)).frame(
                    width: 7, height: 7)
                }
              }
            }
          }.frame(width: 158, height: 94).background(
            .black.opacity(0.2), in: .rect(cornerRadius: 14))
        }
      }
      Section { AppearanceSettings(b: b) }
      Section(tr("Rocket icon")) {
        HStack {
          ForEach(RocketIcon.allCases, id: \.self) { choice in
            Button {
              b.chooseIcon(choice)
            } label: {
              VStack(spacing: 3) {
                Image(nsImage: choice.image).resizable().frame(width: 55, height: 55)
                Text(choice.title).lineLimit(2).minimumScaleFactor(0.78).multilineTextAlignment(
                  .center
                )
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
      }
    case 2:
      SmartSettings(b: b)
      Section(tr("Grid")) { LayoutSettings(b: b) }
      Section(tr("iCloud Drive")) { CloudSettings(b: b, cloud: b.cloud) }
    default:
      VStack(spacing: 8) {
        Image(nsImage: b.iconChoice.image).resizable().frame(width: 90, height: 90)
        Text("Rocket").font(.title.bold())
        Text(
          Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        )
        .foregroundStyle(.secondary)
      }.frame(maxWidth: .infinity).padding(.vertical, 8).listRowBackground(Color.clear)
      Section { UpdateSettings() }
      Section {
        HStack {
          Spacer()
          Button(action: b.replayWelcome) {
            Label(tr("Replay Welcome Tour"), systemImage: "arrow.counterclockwise")
          }
          Spacer()
        }
      }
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
      if !b.layout.hidden.isEmpty {
        DisclosureGroup(tr("Hidden Apps") + " (\(b.layout.hidden.count))") {
          ForEach(
            b.layout.hidden.compactMap { b.library.catalog[$0] }
              .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
          ) { tile in
            HStack {
              Icon(tile: tile, side: 26, lib: b.library)
              Text(b.library.title(tile)).lineLimit(1).help(tile.id)
              Spacer()
              Button {
                b.update { $0.reveal(tile) }
              } label: {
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
          Text(
            tr("Apps") + " · \(proposal.all.flatMap(\.apps).count)     " + tr("Hidden Apps")
              + " · \(proposal.hidden.count)")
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
          ViewThatFits(in: .horizontal) {
            HStack { layoutActions }
            VStack(alignment: .leading, spacing: 4) { layoutActions }
          }
        }
        if let failure { Text(failure).font(.caption).foregroundStyle(.secondary) }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
      .onChange(of: b.layout) {
        proposal = nil
        failure = nil
      }
  }
  @ViewBuilder private var layoutActions: some View {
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
        if result == snapshot { failure = tr("No matching apps") } else { proposal = result }
      }
    }
    Spacer(minLength: 4)
    HStack {
      Button(tr("Back Up Layout…")) { chooseFile(saving: true) }
      Button(tr("Restore…")) { chooseFile(saving: false) }
    }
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
          let data = try JSONEncoder().encode(b.layout)
          guard data.count <= CloudFile.limit else { throw CocoaError(.fileWriteOutOfSpace) }
          try data.write(to: url, options: .atomic)
        } else {
          let file = try FileHandle(forReadingFrom: url)
          defer { try? file.close() }
          let limit = CloudFile.limit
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

private struct SmartSettings: View {
  @ObservedObject var b: Board
  var body: some View {
    Section {
      ForEach(SmartRule.allCases, id: \.self) { rule in
        Toggle(
          isOn: Binding(
            get: {
              b.layout.placements.contains { $0.rule == rule }
            },
            set: { value in
              b.update { $0.setSmart(rule, enabled: value, page: b.page) }
            })
        ) {
          Label {
            VStack(alignment: .leading, spacing: 3) {
              Text(rule.title)
              if rule == .recent {
                Text(tr("Last 7 days", "최근 7일")).font(.caption).foregroundStyle(.secondary)
              } else if rule == .frequent {
                Text(tr("Opened with Rocket", "Rocket에서 실행한 횟수 기준")).font(.caption).foregroundStyle(
                  .secondary)
              }
            }
          } icon: {
            Image(systemName: rule.symbol).frame(width: 28)
          }
        }
      }
    } header: {
      Text(tr("Smart Folders"))
    } footer: {
      Text(tr("Smart folders update automatically. Apps stay in their original locations."))
    }
  }
}

private struct AppearanceSettings: View {
  @ObservedObject var b: Board
  @State private var draft = GridAppearance()
  @State private var start: GridAppearance?
  var body: some View {
    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
      row(tr("Icon Size", "아이콘 크기"), \.scale, 0.60...1.25)
      row(tr("Spacing", "간격"), \.spacing, 0.78...1.1)
      row(tr("Background Blur", "배경 블러"), \.blur, 0...1)
    }
    .onAppear { draft = b.layout.appearance }
    .onChange(of: b.layout.appearance) { if start == nil { draft = b.layout.appearance } }
    .onDisappear { commit() }
    Button(tr("Reset", "재설정")) { b.update { $0.appearance = GridAppearance() } }
      .frame(maxWidth: .infinity, alignment: .trailing).disabled(
        b.layout.appearance == GridAppearance())
  }
  func row(
    _ title: String, _ key: WritableKeyPath<GridAppearance, Double>,
    _ limits: ClosedRange<Double>
  ) -> some View {
    GridRow {
      Text(title)
      Slider(
        value: Binding(
          get: { draft[keyPath: key] },
          set: { raw in
            let v = (raw * 100).rounded() / 100
            if start == nil { start = b.layout.appearance }
            draft[keyPath: key] = v
            b.layout.appearance = draft
          }), in: limits
      ) {
        Text(title)
      } onEditingChanged: {
        if !$0 { commit() }
      }
      .labelsHidden()
      Text(draft[keyPath: key], format: .percent.precision(.fractionLength(0)))
        .monospacedDigit().foregroundStyle(.secondary).frame(width: 54, alignment: .trailing)
    }
  }
  func commit() {
    guard let start else { return }
    self.start = nil
    guard start != draft else { return }
    var previous = b.layout
    previous.appearance = start
    b.undo.append(previous)
    if b.undo.count > 50 { b.undo.removeFirst() }
    b.redo.removeAll()
    b.save()
  }
}
