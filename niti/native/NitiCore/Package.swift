// swift-tools-version:5.9
// NitiCore: the engine of The Last Thread, ported line by line from niti/src/core.js, with the levels.
// It builds on Linux too, so its runs can be held to the web build's anywhere (Sources/nititrace).
import PackageDescription

let package = Package(
  name: "NitiCore",
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: [.library(name: "NitiCore", targets: ["NitiCore"])],
  targets: [
    .target(name: "NitiCore", resources: [.copy("Resources/levels.json")]),
    .executableTarget(name: "nititrace", dependencies: ["NitiCore"]),
    .testTarget(name: "NitiCoreTests", dependencies: ["NitiCore"], resources: [.copy("Resources/web-traces.txt")]),
  ]
)
