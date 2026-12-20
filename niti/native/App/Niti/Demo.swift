// Demo.swift — launch arguments for checks and pictures of the app, as `xcrun simctl launch <device> <app> -NitiLevel 12`
// passes them (UserDefaults reads `-Name value` from the arguments):
//   -NitiLevel N      open level N (from 0) instead of the last one played
//   -NitiFresh YES    forget the progress first
//   -NitiNoIntro YES  no intro, no curtain call, no lessons (the stage's noIntro)
//   -NitiMenu YES     open the programme
//   -NitiMenuPage P   and turn to a page of it: an act (from 0), "props" or "notices" (the acknowledgements)
//   -NitiNotes YES    the director's notes on
//   -NitiUnfold YES   the licences of the acknowledgements open
//   -NitiSeed YES     a progress to show (act one done since the programme was last looked at, two partly played
//                     since, three done and seen, four and five partly played)
//   -NitiDemo cut     a finger cuts across the stage 1.5 s in (on the first level: the cut that frees her)
//   -NitiDemo next    the next scene is called 1.5 s in, the curtain call on even with -NitiNoIntro (from the last
//                     scene of an act: the curtain closes and opens again)
//   -NitiDemo solve   the level's own solution is played, each action at its time on the world's clock
//   -NitiHold T       the world stops at T s of its clock (with -NitiDemo solve: a moment of the solution, for the
//                     pictures of the store; storeshots.sh takes them)
//   -NitiStats YES    how long a frame takes, every 2 s, on stderr
//   -NitiFlat YES     no back of the stage on the GPU: the stage draws its own (flat) light and curtain on its canvas

import Foundation
import NitiCore

final class Demo {
  let level: Int?
  let fresh: Bool
  let noIntro: Bool
  let menu: Bool
  let menuPage: String?
  let notes: Bool
  let unfold: Bool
  let seed: Bool
  let act: String?
  let hold: Double?
  let stats: Bool
  let flat: Bool
  private var t0 = -1.0
  private var step = 0
  // the frames since the last line of stats: how many, how long they took in all, the longest
  private var n = 0, busy = 0.0, worst = 0.0, since = -1.0

  init() {
    let d = UserDefaults.standard
    level = d.object(forKey: "NitiLevel") != nil ? d.integer(forKey: "NitiLevel") : nil
    fresh = d.bool(forKey: "NitiFresh")
    noIntro = d.bool(forKey: "NitiNoIntro")
    menu = d.bool(forKey: "NitiMenu")
    menuPage = d.string(forKey: "NitiMenuPage")
    notes = d.bool(forKey: "NitiNotes")
    unfold = d.bool(forKey: "NitiUnfold")
    seed = d.bool(forKey: "NitiSeed")
    act = d.string(forKey: "NitiDemo")
    hold = d.object(forKey: "NitiHold") != nil ? d.double(forKey: "NitiHold") : nil
    stats = d.bool(forKey: "NitiStats")
    flat = d.bool(forKey: "NitiFlat")
  }

  /// the progress of -NitiSeed, written where the app keeps it (the web's names, niti.best and niti.seen)
  static func seedProgress(_ levels: [J]) {
    var by: [Int: [String]] = [:]
    for lv in levels { by[lv["ch"].int ?? 1, default: []].append(lv["id"].str ?? "") }
    // act: how many passed, how many of those the doors have shown
    let want: [Int: (Int, Int)] = [1: (99, 0), 2: (5, 2), 3: (99, 99), 4: (3, 3), 5: (1, 0)]
    var best: [String: Int] = [:], seen: [String: Bool] = [:]
    for (ch, (won, shown)) in want {
      for (i, id) in (by[ch] ?? []).prefix(won).enumerated() {
        best[id] = i % 3 + 1
        if i < shown { seen[id] = true }
      }
    }
    func json(_ o: [String: Any]) -> String {
      (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
    UserDefaults.standard.set(json(best), forKey: "niti.best")
    UserDefaults.standard.set(json(seen), forKey: "niti.seen")
  }

  /// before each frame of the play (its time in ms)
  func tick(_ ms: Double, _ game: Game) {
    if t0 < 0 {
      t0 = ms
      // before the first frame, while the world's clock is at naught
      game.stage.holdAt = hold
      if act == "solve" { game.stage.script = game.stage.level["solution"].items.map { (t: $0[0].num ?? 0, ids: $0[1].items) } }
    }
    let t = (ms - t0) / 1000
    if act == "cut" {
      // a swipe across the thread of the first level, from left to right, over three frames
      let s = game.stage
      if step == 0 && t > 1.5 {
        let p = s.toScreen(140, 180)
        s.pointerDown(9001, p.x, p.y); step = 1
      } else if step == 1 && t > 1.55 {
        let a = s.toScreen(200, 180), b = s.toScreen(280, 180)
        s.pointerMove(9001, [a, b]); step = 2
      } else if step == 2 && t > 1.6 {
        s.pointerUp(9001); step = 3
      }
    } else if act == "next" && step == 0 && t > 1.5 {
      game.stage.noIntro = false
      game.next(); step = 1
    }
  }

  /// after each frame: how long the play and its picture took (seconds), at its time (ms)
  func measured(_ dt: Double, _ ms: Double) {
    guard stats else { return }
    if since < 0 { since = ms }
    n += 1; busy += dt; worst = max(worst, dt)
    if ms - since >= 2000 {
      let fps = Double(n) * 1000 / (ms - since), mean = busy / Double(n) * 1000
      let line = "NitiStats fps=\(fixed(fps)) frame=\(fixed(mean))ms worst=\(fixed(worst * 1000))ms\n"
      FileHandle.standardError.write(Data(line.utf8))
      n = 0; busy = 0; worst = 0; since = ms
    }
  }
  private func fixed(_ x: Double) -> String { String(Double(Int(x * 100 + 0.5)) / 100) }
}
