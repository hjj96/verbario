// NitiStageTests: every level takes the stage and plays without a fault; a won scene says what ui.js says, and the
// progress is kept as ui.js keeps it in localStorage (the same JSON under the same names).

import Foundation
import NitiCore
import NitiDraw
import NitiStage
import XCTest
#if os(Linux)
import NitiCairo
#endif

final class StageTests: XCTestCase {
  func makeStage(_ w: Double = 195, _ h: Double = 422) -> Stage {
    #if os(Linux)
    let s = Stage(makeCanvas: { CairoCanvas(width: $0, height: $1) })
    #else
    let s = Stage(makeCanvas: { CGCanvas(width: $0, height: $1) })
    #endif
    s.noIntro = true
    var seed: UInt64 = 7
    s.random = {
      seed = seed &* 6364136223846793005 &+ 1442695040888963407
      return Double(seed >> 11) / Double(1 << 53)
    }
    s.resize(width: w, height: h, devicePixelRatio: 1)
    return s
  }

  /// each level takes the stage and plays half a second, a swipe across the middle of the stage included
  func testEveryLevelPlays() {
    let s = makeStage()
    var t = 0.0
    for i in 0..<s.levels.count {
      s.load(i)
      XCTAssertEqual(s.idx, i)
      for f in 0..<30 {
        if f == 10 { let p = s.toScreen(20, 300); s.pointerDown(1, p.x, p.y) }
        if f == 12 { let a = s.toScreen(200, 300), b = s.toScreen(380, 300); s.pointerMove(1, [a, b]) }
        if f == 14 { s.pointerUp(1) }
        s.frame(t); t += 1000 / 60
      }
    }
  }

  /// the first level: one cut frees her, and the result says so (with the first page of the diary)
  func testFirstWin() throws {
    let s = makeStage(390, 844)
    let kv = MemoryKeyValues(), p = Saved(kv)
    var shown = false
    s.onUI = { if case .result = $0 { shown = true } }
    s.load(0)
    var t = 0.0
    for f in 0..<900 where !shown {
      if f == 90 { let a = s.toScreen(140, 180); s.pointerDown(1, a.x, a.y) }
      if f == 92 { let a = s.toScreen(200, 180), b = s.toScreen(280, 180); s.pointerMove(1, [a, b]) }
      if f == 94 { s.pointerUp(1) }
      s.frame(t); t += 1000 / 60
    }
    XCTAssertTrue(shown, "the first level is won by one cut across its thread")
    let r = s.resultWords(p)
    let id = try XCTUnwrap(s.level["id"].str), n = s.level["puppets"].items.count
    XCTAssertEqual(r.title, "Free")
    XCTAssertEqual(r.of, s.level["sparks"].items.count)
    XCTAssertTrue(r.meta.hasSuffix(" · One cut") || r.meta.hasSuffix(" · one cut"), r.meta)
    XCTAssertEqual(r.diaryPage, "From the puppeteer’s diary · I")
    XCTAssertEqual(r.diary, CHAPTERS[0].diary)
    XCTAssertEqual(r.next, "Next")
    let total = s.levels.reduce(0) { $0 + $1["puppets"].items.count }
    XCTAssertTrue(r.freed.hasPrefix("\(n) of \(total) set free"), r.freed)
    XCTAssertEqual(kv.all["best"], "{\"\(id)\":\(r.got)}")
    XCTAssertEqual(Saved(kv).best[id], r.got)
  }

  /// the pictures for the store (the app's -NitiDemo solve and -NitiHold): the stage plays a level's own solution, each
  /// action at its time on the world's clock, and frees them; and it holds the world still at a time
  func testScriptAndHold() {
    let s = makeStage()
    var t = 0.0
    let solution = { s.level["solution"].items.map { (t: $0[0].num ?? 0, ids: $0[1].items) } }
    for i in [0, 50, 66, 74, 96, 108, 119] {
      s.load(i)
      s.script = solution()
      var f = 0
      while s.state != .won && f < 60 * 14 { s.frame(t); t += 1000 / 60; f += 1 }
      XCTAssertEqual(s.state, .won, "level \(i): its solution, played by the stage, frees them")
      XCTAssertTrue(s.script.isEmpty)
    }
    s.load(66)
    s.script = solution(); s.holdAt = 1.6
    for _ in 0..<240 { s.frame(t); t += 1000 / 60 }
    XCTAssertGreaterThanOrEqual(s.world.t, 1.6 - 1e-9)
    XCTAssertLessThan(s.world.t, 1.6 + 1.0 / 120 + 1e-9, "the world stops at the step that reaches the hold")
    XCTAssertEqual(s.state, .play)
    s.holdAt = nil
  }

  func testWords() {
    XCTAssertEqual(sparksWords(3, 3), "all sparks")
    XCTAssertEqual(sparksWords(1, 1), "the spark")
    XCTAssertEqual(sparksWords(0, 2), "no sparks")
    XCTAssertEqual(sparksWords(1, 3), "one spark of three")
    XCTAssertEqual(sparksWords(2, 3), "two sparks of three")
    XCTAssertEqual(cutsWords(0), "no cuts")
    XCTAssertEqual(cutsWords(1), "one cut")
    XCTAssertEqual(cutsWords(12), "12 cuts")
  }

  /// the progress reads what ui.js writes, and writes it back the same way
  func testProgressKeepsTheWebsValues() {
    let kv = MemoryKeyValues()
    kv.all = ["best": "{\"t1\":2,\"h03\":0}", "pages": "{\"2\":true,\"5\":true}", "lessons": "{\"aim\":true}",
              "seen": "{\"t1\":true}", "last": "17", "muted": "true", "ghost": "false"]
    let p = Saved(kv)
    XCTAssertEqual(p.best, ["t1": 2, "h03": 0])
    XCTAssertEqual(p.pages, [2, 5])
    XCTAssertEqual(p.lessons, ["aim"])
    XCTAssertEqual(p.seen, ["t1"])
    XCTAssertEqual(p.last, 17)
    XCTAssertTrue(p.muted)
    XCTAssertFalse(p.ghost)
    XCTAssertFalse(p.notes)
    p.won("t1", 1)
    XCTAssertEqual(p.best["t1"], 2, "a worse win keeps the best")
    p.won("t1", 3); p.page(3); p.learned("car"); p.last = 4
    XCTAssertEqual(kv.all["best"], "{\"h03\":0,\"t1\":3}")
    XCTAssertEqual(kv.all["pages"], "{\"2\":true,\"3\":true,\"5\":true}")
    XCTAssertEqual(kv.all["lessons"], "{\"aim\":true,\"car\":true}")
    XCTAssertEqual(kv.all["last"], "4")
    p.reset()
    XCTAssertEqual(kv.all["best"], "{}")
    XCTAssertEqual(Saved(kv).pages, [])
    XCTAssertTrue(Saved(kv).muted, "the settings stay")
  }
}
