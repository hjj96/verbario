// swift-tools-version:5.9
// The Last Thread, native. NitiCore: the engine, ported line by line from niti/src/core.js, with the levels.
// NitiDraw: the stage drawn as niti/src/ui.js draws it, onto a canvas with the rules of a web canvas (Core Graphics on
// Apple). On Linux, NitiCairo draws the same canvas with Cairo, so frames can be held to the web build's (nitishot).
import PackageDescription

var drawTestDeps: [Target.Dependency] = ["NitiCore", "NitiDraw"]
#if os(Linux)
drawTestDeps.append("NitiCairo")
#endif

var targets: [Target] = [
  .target(name: "NitiCore", resources: [.copy("Resources/levels.json")]),
  .target(name: "NitiDraw", dependencies: ["NitiCore"]),
  .executableTarget(name: "nititrace", dependencies: ["NitiCore"]),
  .testTarget(name: "NitiCoreTests", dependencies: ["NitiCore"], resources: [.copy("Resources/web-traces.txt")]),
  .testTarget(name: "NitiDrawTests", dependencies: drawTestDeps,
              resources: [.copy("Resources/card-basic.json"), .copy("Resources/card-basic-web.png")]),
]
#if os(Linux)
targets += [
  .systemLibrary(name: "CCairo", pkgConfig: "cairo", providers: [.apt(["libcairo2-dev"])]),
  .target(name: "NitiCairo", dependencies: ["NitiDraw", "CCairo"]),
  .executableTarget(name: "nitishot", dependencies: ["NitiCore", "NitiDraw", "NitiCairo"]),
]
#endif

let package = Package(
  name: "Niti",
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: [
    .library(name: "NitiCore", targets: ["NitiCore"]),
    .library(name: "NitiDraw", targets: ["NitiDraw"]),
  ],
  targets: targets
)
