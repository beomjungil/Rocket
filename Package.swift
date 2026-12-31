// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Rocket", platforms: [.macOS(.v26)],
  targets: [
    .executableTarget(name: "Rocket"),
    .testTarget(name: "RocketTests", dependencies: ["Rocket"]),
  ], swiftLanguageModes: [.v5])
