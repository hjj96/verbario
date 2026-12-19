// MetalTests.swift — the back of the stage and the house curtain drawn with Metal, held to the web's pictures of the
// same frames (Chromium's WebGL, taken by tools/frameshot.js with "back": 1).
//
// back-crowd, back-door, back-dark: what ui.js gave BACK_FS for a frame (NAME.json, as frameshot.js writes it), the map
// of the shadows it read (NAME-mask.png) and what it drew (NAME.png): three spots with the puppets' shadows on the
// cloth; a won scene, lit by its door; a dark scene, the lamp and the spot. The same numbers and map go to the Metal
// shader here, and its picture is held to the web's.
// curtain-0040, curtain-0200: the web's curtain at two frames of a plan, over grey (level 12, the next act called at
// frame 10: the curtain closes and opens again). The stage plays the same plan here and Metal draws its curtain. At
// frame 40 the back is also checked as the app has it, from the stage's own numbers and map (Core Graphics draws it).
// Each picture is printed into the log as a PNG in base64 (between SHOT and END lines), with a line `metal: …`.
// The limits sit several times above what a Mac in CI gives: a mean gap of 0.01–0.02 (of 255) for the back, with no
// pixel off by more than 13; 0.05 and 0.28 for the curtain, its folds' edges off by more than 32 in 0.05% of pixels.

#if canImport(Metal)
import Foundation
import Metal
import NitiCore
import NitiDraw
import NitiMetal
import NitiStage
import XCTest

final class MetalTests: XCTestCase {
  static var made: StageRenderer? = nil

  func renderer() throws -> StageRenderer {
    if let r = MetalTests.made { return r }
    guard let d = MTLCreateSystemDefaultDevice() else {
      print("metal: no Metal device here, skipped")
      throw XCTSkip("no Metal device")
    }
    print("metal: device \(d.name)")
    do {
      let r = try StageRenderer(device: d)
      MetalTests.made = r
      return r
    } catch {
      print("metal: the shaders do not compile: \(error)")
      throw error
    }
  }
  func url(_ name: String) -> URL {
    Bundle.module.url(forResource: "Resources", withExtension: nil)!.appendingPathComponent(name)
  }
  /// a picture of the fixtures, as straight RGBA bytes
  func picture(_ name: String) throws -> (rgba: [UInt8], w: Int, h: Int) {
    guard let c = CGCanvas(png: url(name).path) else { throw Missing(name) }
    return (c.rgba(), c.width, c.height)
  }
  struct Missing: Error { let name: String; init(_ n: String) { name = n } }

  /// a Back from what frameshot.js wrote for a frame, with the map of the shadows next to it
  func back(_ name: String) throws -> Back {
    let j = try JSONSerialization.jsonObject(with: Data(contentsOf: url(name + ".json"))) as? [String: Any] ?? [:]
    func n(_ k: String) -> Double { (j[k] as? NSNumber)?.doubleValue ?? 0 }
    func a(_ k: String) -> [Double] { (j[k] as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue ?? 0 } }
    func lights(_ k: String, _ count: String) -> [Double] { Array(a(k).prefix(Int(n(count)) * 4)) }
    var b = Back()
    b.w = Int(n("w")); b.h = Int(n("h")); b.px = n("px")
    b.ox = n("ox"); b.oy = n("oy"); b.cox = n("cox"); b.coy = n("coy"); b.sc = n("sc")
    let shK = a("shK"), shT = a("shT")
    b.shKx = shK[0]; b.shKy = shK[1]; b.shTx = shT[0]; b.shTy = shT[1]
    b.t = n("t"); b.bar = n("bar"); b.topCss = n("topCss")
    b.view = a("view"); b.mood = a("mood"); b.doorCol = a("doorCol"); b.k = a("k")
    b.spots = lights("spot", "ns"); b.doors = lights("door", "nd"); b.doorsB = lights("doorB", "nd"); b.darks = lights("dark", "nk")
    guard let m = CGCanvas(png: url(name + "-mask.png").path) else { throw Missing(name + "-mask.png") }
    b.mask = m; b.maskW = m.width; b.maskH = m.height
    return b
  }

  /// how far Metal's picture is from the web's, in the log and held to limits
  func compare(_ name: String, _ got: [UInt8], _ want: (rgba: [UInt8], w: Int, h: Int), mean: Double, over32: Double,
               file: StaticString = #filePath, line: UInt = #line) {
    guard got.count == want.rgba.count, got.count == want.w * want.h * 4 else {
      XCTFail("\(name): Metal drew \(got.count / 4) pixels, the web's picture has \(want.w)x\(want.h)", file: file, line: line)
      return
    }
    let d = FrameDiff(got, want.rgba, width: want.w, height: want.h, picture: false)
    print("metal: \(name)  \(d.summary)")
    shot(name, got, want.w, want.h)
    XCTAssertLessThan(d.mean, mean, "\(name): \(d.summary)", file: file, line: line)
    XCTAssertLessThan(d.over32, over32, "\(name): \(d.summary)", file: file, line: line)
  }
  /// a picture into the log, as a PNG in base64
  func shot(_ name: String, _ rgba: [UInt8], _ w: Int, _ h: Int) {
    let cv = CGCanvas(width: w, height: h)
    cv.putImageData(rgba, w, h, 0, 0)
    let path = NSTemporaryDirectory() + "metal-" + name + ".png"
    cv.writePNG(path)
    guard let data = FileManager.default.contents(atPath: path) else { return }
    print("SHOT metal-" + name)
    print(data.base64EncodedString(options: [.lineLength76Characters, .endLineWithLineFeed]))
    print("END metal-" + name)
    fflush(stdout)  // or XCTest's own lines land in the middle of the picture
  }

  /// the plan the web's curtain was taken with (frameshot.js: level 12 at 390×844, one pixel per point, seed 3, the
  /// lessons on, the back on the GPU at one pixel per point, the next act called at frame 10), played by the stage
  func playCurtainPlan(_ at: Set<Int>, _ each: (Int, Stage) throws -> Void) rethrows {
    let stage = Stage(makeCanvas: { CGCanvas(width: $0, height: $1) })
    final class Box { var dice = Dice(3) }
    let box = Box()
    stage.random = { box.dice.next() }
    stage.noIntro = true
    stage.bg = true
    stage.fixedBackQ = 1
    stage.resize(width: 390, height: 844, devicePixelRatio: 1)
    stage.load(11)
    stage.noIntro = false
    for k in 0...(at.max() ?? 0) {
      if k == 10 { stage.next() }
      stage.frame(1000 + Double(k) * 1000 / 60)
      if at.contains(k) { try each(k, stage) }
    }
  }

  func testBack() throws {
    let r = try renderer()
    for name in ["back-crowd", "back-door", "back-dark"] {
      let b = try back(name)
      compare(name, r.picture(back: b), try picture(name + ".png"), mean: 0.2, over32: 0.001)
    }
  }

  func testCurtain() throws {
    let r = try renderer()
    try playCurtainPlan([40, 200]) { k, stage in
      let name = String(format: "curtain-%04d", k)
      guard let c = stage.curtain else { XCTFail(name + ": the stage has no curtain on at frame \(k)"); return }
      compare(name, r.picture(curtain: c, over: 128.0 / 255), try picture(name + ".png"), mean: 1, over32: 0.003)
      if k == 40 {
        guard let b = stage.back else { XCTFail("the stage has no back at frame 40"); return }
        compare("back-app-0040", r.picture(back: b), try picture("back-crowd.png"), mean: 0.2, over32: 0.001)
      }
    }
  }
}
#endif
