// NitiCoreTests: the native engine held to the web build it was ported from (src/core.js under Node).
//   swift test -c release    every run; a debug build is about ten times slower and checks the solutions and one
//                            random player per level only

import Foundation
import NitiCore
import XCTest

final class EngineTests: XCTestCase {
  let levels = Levels.all

  /// all the levels are there, each once
  func testLevelsLoad() {
    XCTAssertEqual(levels.count, 120)
    XCTAssertEqual(Set(levels.map { $0["id"].str ?? "" }).count, levels.count, "level ids repeat")
  }

  /// every level's own solution wins with every spark, and every wrong try it keeps fails (as lab/regress.js)
  func testSolutionsWinWrongTriesFail() {
    for lv in levels {
      let id = lv["id"].str ?? "?"
      let r = simulate(lv, lv["solution"], maxT: 16)
      XCTAssertEqual(r.status, "safe", id)
      XCTAssertEqual(r.sparks, r.of, "\(id): sparks")
      for (k, f) in lv["fails"].items.enumerated() {
        XCTAssertNotEqual(simulate(lv, f, maxT: 16).status, "safe", "\(id): wrong try \(k) wins")
      }
    }
  }

  /// step for step the same as the web build: the hash of the whole state and of the events at every step, for each
  /// level's solution, wrong tries, idle run and four random players, with and without the loose ends of cut strings.
  /// Resources/web-traces.txt: `node native/tools/jstrace.js --all --digests <file> --fuzz 4` (from niti/)
  func testRunsMatchTheWebBuild() throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "web-traces", withExtension: "txt"))
    let text = try String(contentsOf: url, encoding: .utf8)
    var runs = 0
    for line in text.split(separator: "\n") {
      let f = line.split(separator: " ", maxSplits: 4).map(String.init)
      guard f.count >= 4, let i = Int(f[0]), i < levels.count, let run = TraceRun(f[1]) else {
        XCTFail("bad line: \(line)"); continue
      }
      #if DEBUG
      if f[1] != "sol" && f[1] != "fuzz:0" { continue }
      #endif
      runs += 1
      let lines = traceLevel(levels[i], run, cosmetic: f[2] == "cosm")
      XCTAssertEqual(traceDigest(lines), f[3],
                     "\(levels[i]["id"].str ?? "?") \(f[1]) \(f[2]): web \(f.count > 4 ? f[4] : "-"), native \(lines.last ?? "-")")
    }
    XCTAssertGreaterThan(runs, 0)
  }

  /// the math the engine leans on gives V8's results to the last bit (V8 12.4 / Node 22), where libm may not
  func testMathIsV8s() {
    let cases: [(String, UInt64, UInt64, UInt64)] = [
      ("sin", 0x3fb999999999999a, 0, 0x3fb98eaecb8bcb2c),
      ("sin", 0x3fe0000000000000, 0, 0x3fdeaee8744b05f0),
      ("sin", 0x3ff0000000000000, 0, 0x3feaed548f090cee),
      ("sin", 0x4004000000000000, 0, 0x3fe326af0dcfcab0),
      ("sin", 0x3ff0c152382d7365, 0, 0x3febb67ae8584caa),
      ("sin", 0x4059100000000000, 0, 0xbfd1bf00980dc35c),
      ("sin", 0x40f86a0000000000, 0, 0x3fa24daa9c527e96),
      ("sin", 0xc01d333333333333, 0, 0xbfeb36c6dc1d7445),
      ("sin", 0x3e112e0be826d695, 0, 0x3e112e0be826d695),
      ("sin", 0x3fe921fb54442d18, 0, 0x3fe6a09e667f3bcc),
      ("sin", 0x3ff921fb54442d18, 0, 0x3ff0000000000000),
      ("sin", 0x4012d97c7f332638, 0, 0xbff0000000000000),
      ("sin", 0xc08f3f04189374bc, 0, 0xbfe80d631109c7ae),
      ("cos", 0x3fb999999999999a, 0, 0x3fefd712f9a817c0),
      ("cos", 0x3fe0000000000000, 0, 0x3fec1528065b7d50),
      ("cos", 0x3ff0000000000000, 0, 0x3fe14a280fb5068c),
      ("cos", 0x4004000000000000, 0, 0xbfe9a2f7ef858b7d),
      ("cos", 0x3ff0c152382d7365, 0, 0x3fe0000000000001),
      ("cos", 0x4059100000000000, 0, 0x3feebec72ba6b0ec),
      ("cos", 0x40f86a0000000000, 0, 0xbfeffac3841b3da7),
      ("cos", 0xc01d333333333333, 0, 0x3fe0d5a0848a01cb),
      ("cos", 0x3e112e0be826d695, 0, 0x3ff0000000000000),
      ("cos", 0x3fe921fb54442d18, 0, 0x3fe6a09e667f3bcd),
      ("cos", 0x3ff921fb54442d18, 0, 0x3c91a62633145c07),
      ("cos", 0x4012d97c7f332638, 0, 0x3d71972c36359b0c),
      ("cos", 0xc08f3f04189374bc, 0, 0x3fe51b48080d00af),
      ("atan", 0x3fb999999999999a, 0, 0x3fb983e282e2cc4d),
      ("atan", 0x3fe0000000000000, 0, 0x3fddac670561bb4f),
      ("atan", 0x3ff0000000000000, 0, 0x3fe921fb54442d18),
      ("atan", 0x4004000000000000, 0, 0x3ff30b6d796a4da8),
      ("atan", 0x3ff0c152382d7365, 0, 0x3fe9ded0009ac5ad),
      ("atan", 0x4059100000000000, 0, 0x3ff8f92010a9ab6d),
      ("atan", 0x40f86a0000000000, 0, 0x3ff921f0d7e968a8),
      ("atan", 0xc01d333333333333, 0, 0xbff6f45b483af72d),
      ("atan", 0x3e112e0be826d695, 0, 0x3e112e0be826d695),
      ("atan", 0x3fe921fb54442d18, 0, 0x3fe54e04c05d06a0),
      ("atan", 0x3ff921fb54442d18, 0, 0x3ff00fe987ed02ff),
      ("atan", 0x4012d97c7f332638, 0, 0x3ff5c97d37d98b66),
      ("atan", 0xc08f3f04189374bc, 0, 0xbff91de29fe0d1d5),
      ("exp", 0x3f7999999999999a, 0, 0x3ff019ae1f6b750b),
      ("exp", 0x3fa0000000000000, 0, 0x3ff08205601127ed),
      ("exp", 0x3fb0000000000000, 0, 0x3ff1082b577d34ee),
      ("exp", 0x3fc4000000000000, 0, 0x3ff2b4b58b372c79),
      ("exp", 0x3fb0c152382d7365, 0, 0x3ff1150cd4f97bdf),
      ("exp", 0x4019100000000000, 0, 0x4080715cdb0c37eb),
      ("exp", 0x40b86a0000000000, 0, 0x7ff0000000000000),
      ("exp", 0xbfdd333333333333, 0, 0x3fe446e7b257436f),
      ("exp", 0x3dd12e0be826d695, 0, 0x3ff0000000044b83),
      ("exp", 0x3fa921fb54442d18, 0, 0x3ff0ce1417268161),
      ("exp", 0x3fb921fb54442d18, 0, 0x3ff1a68673ba5c47),
      ("exp", 0x3fd2d97c7f332638, 0, 0x3ff57ad4473ad97e),
      ("exp", 0xc04f3f04189374bc, 0, 0x3a4cb18767aba53f),
      ("atan2", 0x3ff0000000000000, 0x4008000000000000, 0x3fd4978fa3269ee1),
      ("hypot", 0x3ff0000000000000, 0x4008000000000000, 0x40094c583ada5b53),
      ("atan2", 0xc000000000000000, 0x3fe0000000000000, 0xbff5368c951e9cfd),
      ("hypot", 0xc000000000000000, 0x3fe0000000000000, 0x40007e0f66afed07),
      ("atan2", 0x3fd3333333333333, 0xbfe6666666666666, 0x4005e4c36ca0118a),
      ("hypot", 0x3fd3333333333333, 0xbfe6666666666666, 0x3fe85ed7614b038c),
      ("atan2", 0xbf50624dd2f1a9fc, 0xc014000000000000, 0xc009219278b8981c),
      ("hypot", 0xbf50624dd2f1a9fc, 0xc014000000000000, 0x4014000006b5fca6),
      ("atan2", 0x4014000000000000, 0x3e7ad7f29abcaf48, 0x3ff921fb4ee5c960),
      ("hypot", 0x4014000000000000, 0x3e7ad7f29abcaf48, 0x4014000000000001),
      ("atan2", 0x0000000000000000, 0xbff0000000000000, 0x400921fb54442d18),
      ("hypot", 0x0000000000000000, 0xbff0000000000000, 0x3ff0000000000000),
      ("round", 0x4004000000000000, 0, 0x4008000000000000),
      ("round", 0xc004000000000000, 0, 0xc000000000000000),
      ("round", 0x3fdfffffffffffff, 0, 0x0000000000000000),
      ("round", 0xbfe0000000000000, 0, 0x8000000000000000),
      ("round", 0x430c6bf526340004, 0, 0x430c6bf526340008),
      ("round", 0xc00c000000000000, 0, 0xc008000000000000),
    ]
    for (fn, a, b, want) in cases {
      let x = Double(bitPattern: a), y = Double(bitPattern: b)
      let got: Double
      switch fn {
      case "sin": got = JSMath.sin(x)
      case "cos": got = JSMath.cos(x)
      case "atan": got = JSMath.atan(x)
      case "exp": got = JSMath.exp(x)
      case "atan2": got = JSMath.atan2(x, y)
      case "hypot": got = JSMath.hypot(x, y)
      default: got = JSMath.round(x)
      }
      XCTAssertEqual(got.bitPattern, want, "\(fn)(\(x)\(fn == "atan2" || fn == "hypot" ? ", \(y)" : "")) = \(got), V8: \(Double(bitPattern: want))")
    }
  }
}
