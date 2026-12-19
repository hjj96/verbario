// ProgrammeTests.swift — the programme's pictures held to the web's (Resources: `node native/tools/programmeshot.js
// PLAN.json DIR`, Chromium at 390×844, two pixels a point). The same progress is read here (five acts begun: one done
// since the programme was last looked at, one partly played since, one done and seen, two partly played): the ten doors
// as the programme opens, 34 frames of 50 ms into their showing (the first one's thread just snipped) and at its end,
// and the 26 tiles of the cast and the props. Each comparison is a line `programme: …`; the pictures drawn here go to
// the temporary directory.

import Foundation
import NitiCore
import NitiDraw
import NitiStage
import XCTest
#if os(Linux)
import NitiCairo
#endif

final class ProgrammeTests: XCTestCase {
  struct Missing: Error { let name: String }
  func url(_ name: String) throws -> URL {
    let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
    guard let u = Bundle.module.url(forResource: base, withExtension: ext, subdirectory: "Resources")
            ?? Bundle.module.url(forResource: base, withExtension: ext) else { throw Missing(name: name) }
    return u
  }
  func canvas(_ w: Int, _ h: Int) -> Canvas {
    #if os(Linux)
    return CairoCanvas(width: w, height: h)
    #else
    return CGCanvas(width: w, height: h)
    #endif
  }
  func pixels(_ c: Canvas) -> [UInt8] {
    #if os(Linux)
    return (c as! CairoCanvas).rgba()
    #else
    return (c as! CGCanvas).rgba()
    #endif
  }
  /// a web picture: its pixels and size
  func picture(_ name: String) throws -> (rgba: [UInt8], w: Int, h: Int) {
    let path = try url(name).path
    #if os(Linux)
    guard let c = CairoCanvas(png: path) else { throw Missing(name: name) }
    #else
    guard let c = CGCanvas(png: path) else { throw Missing(name: name) }
    #endif
    return (pixels(c), c.width, c.height)
  }
  /// a piece of a picture
  func crop(_ p: (rgba: [UInt8], w: Int, h: Int), _ x: Int, _ y: Int, _ w: Int, _ h: Int) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: w * h * 4)
    for r in 0..<h {
      let src = ((y + r) * p.w + x) * 4
      out.replaceSubrange(r * w * 4..<(r + 1) * w * 4, with: p.rgba[src..<src + w * 4])
    }
    return out
  }
  func write(_ name: String, _ tiles: [Canvas], _ cols: Int) {
    guard let t = tiles.first else { return }
    let rows = (tiles.count + cols - 1) / cols
    let sheet = canvas(t.width * cols, t.height * rows)
    sheet.fillStyle = "#000"; sheet.fillRect(0, 0, Double(sheet.width), Double(sheet.height))
    for (i, c) in tiles.enumerated() { sheet.drawImage(c, Double((i % cols) * t.width), Double((i / cols) * t.height)) }
    let path = NSTemporaryDirectory() + "programme-" + name + ".png"
    #if os(Linux)
    (sheet as! CairoCanvas).writePNG(path)
    #else
    (sheet as! CGCanvas).writePNG(path)
    #endif
    print("programme: " + name + " drawn here: " + path)
  }

  /// what the web's picture was taken with
  func plan() throws -> J {
    let data = try Data(contentsOf: url("programme.json"))
    return try J.parse(String(decoding: data, as: UTF8.self))
  }
  func stage(_ plan: J) -> (Stage, Saved) {
    #if os(Linux)
    let s = Stage(makeCanvas: { CairoCanvas(width: $0, height: $1) })
    #else
    let s = Stage(makeCanvas: { CGCanvas(width: $0, height: $1) })
    #endif
    s.noIntro = true
    s.random = { 0.5 }
    s.resize(width: 390, height: 844, devicePixelRatio: 2)
    s.load(plan["plan"]["last"].int ?? 0)
    let kv = MemoryKeyValues()
    func json(_ j: J) -> String {
      guard case .obj(let o) = j else { return "{}" }
      return "{" + o.keys.sorted().map { k -> String in
        let v = o[k]!
        let val: String = v.num.map { String(Int($0)) } ?? (v.truthy ? "true" : "false")
        return "\"\(k)\":" + val
      }.joined(separator: ",") + "}"
    }
    kv.set("best", json(plan["plan"]["best"]))
    kv.set("seen", json(plan["plan"]["seen"]))
    return (s, Saved(kv))
  }

  func compare(_ name: String, _ got: [UInt8], _ want: [UInt8], _ w: Int, _ h: Int, mean: Double, over32: Double,
               file: StaticString = #filePath, line: UInt = #line) -> Double {
    let d = FrameDiff(got, want, width: w, height: h, picture: false)
    print("programme: \(name)  \(d.summary)")
    XCTAssertLessThan(d.mean, mean, "\(name): \(d.summary)", file: file, line: line)
    XCTAssertLessThan(d.over32, over32, "\(name): \(d.summary)", file: file, line: line)
    return d.mean
  }

  func testDoors() throws {
    let plan = try plan()
    let (s, saved) = stage(plan)
    let doors = s.doorArts(saved, reduced: false)
    XCTAssertEqual(doors.count, 10)
    let w = plan["doors"]["w"].num ?? 173, px = plan["doors"]["px"].items.compactMap { $0.int }
    XCTAssertEqual(px, [346, 192])
    func moment(_ name: String) throws {
      let web = try picture("doors-" + name + ".png")
      let counts = plan["doors"]["counts"][name].items.compactMap { $0.str }
      var tiles: [Canvas] = [], worst = 0.0
      for (i, a) in doors.enumerated() {
        let c = canvas(px[0], px[1])
        a.draw(c, w, 2)
        tiles.append(c)
        let want = crop(web, (i % 2) * px[0], (i / 2) * px[1], px[0], px[1])
        worst = max(worst, compare("door \(i + 1) at the \(name)", pixels(c), want, px[0], px[1], mean: 0.5, over32: 0.004))
        XCTAssertEqual(a.countText, i < counts.count ? counts[i] : "?", "the count under door \(i + 1) at the \(name)")
      }
      write("doors-" + name, tiles, 2)
      print("programme: doors at the \(name): the worst mean \(worst)")
    }
    try moment("start")
    // the doors with news play at once, each 0.18 s after the one before; the first frame takes no time
    var k = 0
    for a in doors where a.t == nil { a.play(k); k += 1 }
    let mid = plan["plan"]["mid"].int ?? 34, end = plan["plan"]["end"].int ?? 120
    var snips = 0
    for f in 0..<mid { for a in doors { if a.advance(f == 0 ? 0 : 0.05) { snips += 1 } } }
    XCTAssertEqual(snips, 1, "one thread is snipped by the middle")
    try moment("mid")
    for _ in mid..<end { for a in doors { _ = a.advance(0.05) } }
    XCTAssertFalse(doors.contains { $0.playing })
    try moment("end")
  }

  func testLegend() throws {
    let plan = try plan()
    let (s, _) = stage(plan)
    s.reduced = true
    // the legend's puppets are drawn plainer below a scale: the stage here must have the web's
    let sc = s.toScreen(1, 0).x - s.toScreen(0, 0).x
    XCTAssertEqual(sc, plan["sc"].num ?? 0, accuracy: 1e-9)
    let names = plan["legend"]["names"].items.compactMap { $0.str }
    XCTAssertEqual(names, Stage.legend.map { $0.name + " / " + $0.what })
    let web = try picture("legend.png")
    var tiles: [Canvas] = [], worst = 0.0
    for i in Stage.legend.indices {
      let c = s.legendTile(i, 2)
      XCTAssertEqual(c.width, 168)
      tiles.append(c)
      let want = crop(web, (i % 7) * 168, (i / 7) * 168, 168, 168)
      worst = max(worst, compare("tile \(Stage.legend[i].name)", pixels(c), want, 168, 168, mean: 1.5, over32: 0.02))
    }
    write("legend", tiles, 7)
    print("programme: legend: the worst mean \(worst)")
  }
}
