import SwiftUI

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
