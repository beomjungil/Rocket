import SwiftUI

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

struct ModePicker: View {
  @AppStorage(LauncherMode.key) private var mode = LauncherMode.fullScreen
  var body: some View {
    LabeledContent(tr("View Mode")) {
      Picker(tr("View Mode"), selection: $mode) {
        ForEach(LauncherMode.allCases, id: \.self) { choice in
          Text(choice.title).tag(choice)
        }
      }.labelsHidden().pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
    }
  }
}

struct ModeTour: View {
  @AppStorage(LauncherMode.key) private var mode = LauncherMode.fullScreen
  let icon: RocketIcon
  private static let images = TourScene.names.map {
    NSWorkspace.shared.icon(forFile: "/System/Applications/\($0).app")
  }
  var body: some View {
    HStack(spacing: 18) {
      ForEach(LauncherMode.allCases, id: \.self) { choice in
        Button {
          mode = choice
        } label: {
          VStack(spacing: 16) {
            ZStack {
              if choice == .fullScreen {
                VStack(spacing: 12) {
                  Capsule().fill(.white.opacity(0.18)).frame(width: 80, height: 12)
                  LazyVGrid(columns: Array(repeating: GridItem(.fixed(34)), count: 5)) {
                    ForEach(0..<10) { i in
                      Image(nsImage: Self.images[i]).resizable().frame(width: 34, height: 34)
                    }
                  }
                }
              } else {
                VStack(spacing: 6) {
                  LazyVGrid(columns: Array(repeating: GridItem(.fixed(35)), count: 2)) {
                    ForEach(0..<6) { i in
                      HStack(spacing: 0) {
                        ForEach(0..<2) { j in
                          Image(nsImage: Self.images[(i * 2 + j) % 10]).resizable().frame(
                            width: 15, height: 15)
                        }
                      }.padding(3).background(.white.opacity(0.14), in: .rect(cornerRadius: 7))
                    }
                  }.frame(width: 78).padding(8).glassEffect(in: .rect(cornerRadius: 16))
                  HStack(spacing: 2) {
                    ForEach(0..<5) { i in
                      Image(nsImage: i == 2 ? icon.image : Self.images[i]).resizable().frame(
                        width: 21, height: 21)
                    }
                  }.padding(3).glassEffect()
                }
              }
            }.frame(width: 244, height: 174).background(
              .black.opacity(0.16), in: .rect(cornerRadius: 18))
            HStack {
              Image(systemName: mode == choice ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(mode == choice ? Color.accentColor : .secondary)
              Text(choice.title).font(.headline)
            }
          }.padding(10).background(
            .white.opacity(mode == choice ? 0.14 : 0.055), in: .rect(cornerRadius: 26)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 26).stroke(
              mode == choice ? Color.accentColor : .clear, lineWidth: 2))
        }.buttonStyle(.plain).accessibilityAddTraits(mode == choice ? .isSelected : [])
      }
    }
  }
}
