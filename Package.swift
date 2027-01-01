// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Rocket", platforms: [.macOS(.v26)],
  dependencies: [
    .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.2")
  ],
  targets: [
    .executableTarget(name: "Rocket", dependencies: [.product(name: "Sparkle", package: "Sparkle")],
      linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
    .testTarget(name: "RocketTests", dependencies: ["Rocket"]),
  ], swiftLanguageModes: [.v5])
