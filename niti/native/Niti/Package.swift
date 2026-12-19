// swift-tools-version:5.9
// The Last Thread, native. NitiCore: the engine, ported line by line from niti/src/core.js, with the levels.
// NitiDraw: a canvas with the rules of a web canvas (Core Graphics on Apple). NitiStage: the stage of niti/src/ui.js,
// ported line by line, drawn onto that canvas. On Linux, NitiCairo draws the same canvas with Cairo, so frames can be
// held to the web build's (nitishot).
import PackageDescription

var drawTestDeps: [Target.Dependency] = ["NitiCore", "NitiDraw"]
var stageTestDeps: [Target.Dependency] = ["NitiCore", "NitiDraw", "NitiStage"]
#if os(Linux)
drawTestDeps.append("NitiCairo")
stageTestDeps.append("NitiCairo")
#endif

var targets: [Target] = [
  .target(name: "NitiCore", resources: [.copy("Resources/levels.json")]),
  .target(name: "NitiDraw", dependencies: ["NitiCore"]),
  .target(name: "NitiStage", dependencies: ["NitiCore", "NitiDraw"]),
  .executableTarget(name: "nititrace", dependencies: ["NitiCore"]),
  .testTarget(name: "NitiCoreTests", dependencies: ["NitiCore"], resources: [.copy("Resources/web-traces.txt")]),
  .testTarget(name: "NitiDrawTests", dependencies: drawTestDeps,
              resources: [.copy("Resources/card-basic.json"), .copy("Resources/card-basic-web.png")]),
  .testTarget(name: "NitiStageTests", dependencies: stageTestDeps),
]
#if os(Linux)
targets += [
  .systemLibrary(name: "CCairo", pkgConfig: "cairo", providers: [.apt(["libcairo2-dev"])]),
  .target(name: "NitiCairo", dependencies: ["NitiDraw", "CCairo"]),
  .executableTarget(name: "nitishot", dependencies: ["NitiCore", "NitiDraw", "NitiStage", "NitiCairo"]),
]
#endif

let package = Package(
  name: "Niti",
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: [
    .library(name: "NitiCore", targets: ["NitiCore"]),
    .library(name: "NitiDraw", targets: ["NitiDraw"]),
    .library(name: "NitiStage", targets: ["NitiStage"]),
  ],
  targets: targets
)
