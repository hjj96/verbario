// Events.swift — what happens in the world turned into sound and effects (ui.js: handleEvents, burst, kick, dust,
// ledgeBelow, shards, stepShard, backShard, updateFx), the record of a try and its rewind (snap, markCut, makeGhost,
// startRewind, stepRewind, finishRewind), and the ripples of the water (poolFx, stirWater, stepWater).
//
// Every Math.random of ui.js is a call of `random()` here, in the same order: a frame of the stage draws the same dice
// as the web build's for the same plan.

import Foundation
import NitiCore
import NitiDraw

// ---------- the record of a try ----------
/// a recorded moment (ui.js snap): Float32 as there, so the way back draws from the same numbers
struct Snap {
  let t: Double
  let pos: [Float], meta: [Float]
  let alive: [UInt8], hooks: [UInt8], sparks: [UInt8]
  let wts: [Float], pk: [Float]
  let pls: [Float]?, hd: [Float]?, cn: [Float]?
  let fo: [UInt8]?, hp: [Float]?, cx: [Float]?
  let ho: [UInt8]?, wm: [Float]?
}
/// where a cut was made, or where a hand took hold of something (the hint ghost's finger)
struct Mark {
  let t: Double, x: Double, y: Double, pup: Int, cx: Double, cy: Double, sid: Int
  var tx: Double? = nil, ty: Double? = nil, drag = false, lift = false
}
final class Rec { var frames: [Snap]; var marks: [Mark] = []; init(frames: [Snap]) { self.frames = frames } }

/// enough of a string to redraw it from any recorded frame (ui.js stringInfo)
struct StringInfo {
  let kind: Str.Kind, id: Int, A: End, B: End, K: P2, K2: P2, span: Double, wrap: Double, len: Double
  let handle: Int?, elastic: Bool, cable: Bool, hT: Double?, h0: Double
  let rig: Int?, dx: Double, dy: Double, ang: Double, ax0: Double, ay0: Double, t0: Double
}
/// the last try, or the solution, drawn faintly over the stage
final class Ghost {
  let kind: String  // "try" or "hint"
  let frames: [Snap], marks: [Mark], strings: [StringInfo], paths: [[P2]], T: Double
  init(kind: String, frames: [Snap], marks: [Mark], strings: [StringInfo], paths: [[P2]], T: Double) {
    self.kind = kind; self.frames = frames; self.marks = marks; self.strings = strings; self.paths = paths; self.T = T
  }
}
final class Rewind {
  let frames: [Snap]; var u = 0.0; let dur: Double; var k: Int; var alive: [UInt8]
  init(frames: [Snap], dur: Double) { self.frames = frames; self.dur = dur; k = frames.count - 1; alive = frames[frames.count - 1].alive }
}

let MODE_NUM: [Mode: Float] = [.phys: 0, .save: 1, .gone: 2, .lost: 3, .cannon: 4]
let HOOKST: [HookState: UInt8] = [.ready: 0, .holding: 1, .spent: 2]

/// the glint's memory of a string: was it taut, did it go really slack, when did a glint start up it
final class TautMem { var taut: Bool, deep = false, slackT = -9.0, g = -9.0; init(taut: Bool) { self.taut = taut } }
/// the ripples of a pool: a little height field, for the eye only
final class PoolFx {
  var h: [Float], v: [Float]; let n: Int; var acc = 0.0
  init(n: Int) { self.n = n; h = Array(repeating: 0, count: n); v = Array(repeating: 0, count: n) }
}
/// a finger's cut across the stage, fading at its tail
final class Trail { var pts: [(x: Double, y: Double, t: Double)] = []; var last: (x: Double, y: Double) = (0, 0); var ended = false }

let WCOL = 5.0
let WATER_HI = rgba(226, 236, 244, 0.9)
func WATER_LINE(_ a: Double) -> Paint { rgba(222, 233, 242, a) }
let WINCH_R = 12.0, CRANK = 21.0, VALVE_R = 15.0, MOUTH = 7.0

extension Stage {
  // ---------- the record ----------
  func snap(_ w: World) -> Snap {
    let n = w.puppets.count
    var pos = [Float](repeating: 0, count: n * 26), meta = [Float](repeating: 0, count: n * 2)
    for k in 0..<n {
      let p = w.puppets[k]
      for i in 0..<13 { pos[k * 26 + i * 2] = Float(p.x[i]); pos[k * 26 + i * 2 + 1] = Float(p.y[i]) }
      // a broken puppet is gone from the stage: the way back finds her whole again from the moment before
      meta[k * 2] = Float(p.alpha); meta[k * 2 + 1] = p.broken ? 2 : MODE_NUM[p.mode] ?? 0
    }
    let alive = w.strings.map { $0.alive ? UInt8(1) : 0 }
    let hooks = w.hooks.map { HOOKST[$0.state] ?? 0 }
    let sparks = w.sparks.map { $0.taken ? UInt8(1) : 0 }
    var wts = [Float](repeating: 0, count: w.weights.count * 3)
    for (i, q) in w.weights.enumerated() { wts[i * 3] = Float(q.x); wts[i * 3 + 1] = Float(q.y); wts[i * 3 + 2] = q.gone ? 1 : 0 }
    var pk = [Float](repeating: 0, count: w.planks.count * 4)
    for (i, b) in w.planks.enumerated() { pk[i * 4] = Float(b.ax); pk[i * 4 + 1] = Float(b.ay); pk[i * 4 + 2] = Float(b.bx); pk[i * 4 + 3] = Float(b.by) }
    var pls: [Float]? = nil
    if w.hasPlates || !w.movers.isEmpty {
      var a = [Float](repeating: 0, count: w.platforms.count * 7)
      for (i, q) in w.platforms.enumerated() {
        a[i * 7] = Float(q.x1); a[i * 7 + 1] = Float(q.y1); a[i * 7 + 2] = Float(q.x2); a[i * 7 + 3] = Float(q.y2)
        a[i * 7 + 4] = q.off ? 1 : 0; a[i * 7 + 5] = q.pressed ? 1 : 0; a[i * 7 + 6] = Float(q.openT)
      }
      pls = a
    }
    let hd = w.handles.isEmpty ? nil : w.handles.map { Float($0.pull) }
    let cn = w.cannons.isEmpty ? nil : w.cannons.map { Float($0.ang) }
    let fo = w.fans.isEmpty ? nil : w.fans.map { $0.on ? UInt8(1) : 0 }
    let hp = w.harps.isEmpty ? nil : w.harps.map { Float($0.depth) }
    let cx = w.cars == nil ? nil : w.rigs.map { $0.t == "car" ? Float($0.x ?? .nan) : 0 }
    // the new things: which hoops are lit, what each sandbag weighs
    let ho = w.hoops.isEmpty ? nil : w.hoops.map { $0.done ? UInt8(1) : 0 }
    let wm = w.weights.contains { $0.sand != 0 && !$0.sand.isNaN } ? w.weights.map { Float($0.m) } : nil
    return Snap(t: w.t, pos: pos, meta: meta, alive: alive, hooks: hooks, sparks: sparks, wts: wts, pk: pk, pls: pls,
                hd: hd, cn: cn, fo: fo, hp: hp, cx: cx, ho: ho, wm: wm)
  }
  func stringInfo(_ s: Str, _ w: World?) -> StringInfo {
    StringInfo(kind: s.kind, id: s.id, A: s.A, B: s.B, K: s.K, K2: s.K2, span: s.span, wrap: s.wrap,
               len: s.len0 != 0 ? s.len0 : s.len, handle: s.handle, elastic: s.elastic, cable: s.cable && s.hT == nil,
               hT: s.hT, h0: s.h0, rig: s.rig, dx: s.rdx, dy: s.rdy, ang: s.ang, ax0: s.A.x, ay0: s.A.y,
               t0: s.rig != nil && w != nil ? w!.rigT0[s.rig!] : 0)
  }
  func torsoOf(_ pos: [Float], _ k: Int) -> (Double, Double) {
    let o = k * 26
    let x = Double(pos[o + LS * 2]) + Double(pos[o + RS * 2]) + Double(pos[o + LP * 2]) + Double(pos[o + RP * 2])
    let y = Double(pos[o + LS * 2 + 1]) + Double(pos[o + RS * 2 + 1]) + Double(pos[o + LP * 2 + 1]) + Double(pos[o + RP * 2 + 1])
    return (x / 4, y / 4)
  }
  func markCut(_ r: Rec?, _ w: World, _ s: Str, _ x: Double, _ y: Double) {
    guard let r = r else { return }
    var c = (x, y)
    if s.pup >= 0 {
      let p = w.puppets[s.pup]
      c = ((p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4, (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4)
    }
    r.marks.append(Mark(t: w.t, x: x, y: y, pup: s.pup, cx: c.0, cy: c.1, sid: s.id))
  }
  func makeGhost(_ r: Rec?, _ w: World, _ kind: String) -> Ghost? {
    guard let r = r, r.frames.count >= 3, !r.marks.isEmpty else { return nil }
    let strings = w.strings.map { stringInfo($0, w) }
    let n = r.frames[0].meta.count / 2
    var paths: [[P2]] = []
    for k in 0..<n {
      var pts: [P2] = []
      var lastPt: P2? = nil
      for f in r.frames {
        if f.meta[k * 2 + 1] != 0 { continue }
        let q = torsoOf(f.pos, k)
        if lastPt == nil || M.abs(q.0 - lastPt!.0) + M.abs(q.1 - lastPt!.1) > 2.5 { pts.append(q); lastPt = q }
      }
      paths.append(pts)
    }
    return Ghost(kind: kind, frames: r.frames, marks: r.marks, strings: strings, paths: paths, T: r.frames[r.frames.count - 1].t)
  }

  // ---------- the way back ----------
  func startRewind() {
    if state == .rewind { return }
    guard let r = rec, r.frames.count >= 3, !reduced else { finishRewind(); return }
    let T = r.frames[r.frames.count - 1].t
    let dur = clamp(0.35 + T * 0.1, 0.55, 1.2)
    rewind = Rewind(frames: r.frames, dur: dur)
    for f in fx where f.kind == .shard { f.bx = f.x; f.by = f.y; f.brot = f.rot; f.life = 99; f.max = 99 }
    state = .rewind
    resultShown = false; onUI(.hideResult)
    liftTo = 0
    onUI(.hintButton(hidden: true))
    onSound(Cue("rewind", [dur]))
  }
  func stepRewind(_ dt: Double) {
    guard let rw = rewind else { return }
    rw.u = M.min(1, rw.u + dt / rw.dur)
    let e = rw.u < 0.5 ? 2 * rw.u * rw.u : 1 - M.sq(-2 * rw.u + 2) / 2
    let k = Int(M.round((1 - e) * Double(rw.frames.count - 1)))
    let f = rw.frames[k]
    // strings that come back to life on the way back sing a reversed note
    for i in 0..<f.alive.count where f.alive[i] != 0 && !(i < rw.alive.count && rw.alive[i] == 1) {
      if i < world.strings.count { let s = world.strings[i]; onSound(Cue("unpluckHz", [stringHz(level, s), s.ax ?? W / 2])) }
    }
    rw.alive = f.alive; rw.k = k
    if rw.u >= 1 { finishRewind() }
  }
  func finishRewind() {
    let prev = rec, prevWorld = world
    rewind = nil
    load(idx, again: true)
    // a hint ghost stays until the level is solved; otherwise the try we just watched becomes the ghost
    if !(ghost?.kind == "hint"), let p = prev, !p.marks.isEmpty { ghost = makeGhost(p, prevWorld, "try") }
  }

  // ---------- world events -> sound + effects ----------
  func buzz(_ ms: Int...) { onUI(.buzz(ms)) }
  func ring(_ x: Double, _ y: Double, _ life: Double, _ r0: Double, _ r1: Double, _ color: Paint) {
    let f = Fx(.ring, x: x, y: y, life: life, max: life)
    f.r0 = r0; f.r1 = r1; f.color = color
    fx.append(f)
  }
  func dot(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ life: Double, _ max: Double, _ size: Double, _ color: Paint, _ grav: Double) {
    let f = Fx(.dot, x: x, y: y, life: life, max: max)
    f.vx = vx; f.vy = vy; f.size = size; f.color = color; f.grav = grav
    fx.append(f)
  }
  func string(_ i: Int?) -> Str? { if let i = i, i >= 0, i < world.strings.count { return world.strings[i] }; return nil }

  func handleEvents() {
    if world.events.isEmpty { return }
    var i = 0
    while i < world.events.count {
      let ev = world.events[i]; i += 1
      let x = ev["x"] ?? .nan, y = ev["y"] ?? .nan
      switch ev.type {
      case "cut":
        let s = string(ev.int("id"))
        if let s = s { onSound(Cue("pluckHz", [stringHz(level, s), x])) } else { onSound(Cue("pluck", [ev["len"], x])) }
        burst(x, y, 6, COL.thread, 70, 0.4, 1.5, 0)
        if let s = s { glintSiblings(s) }
        if let s = s { markCut(rec, world, s, x, y) }
        buzz(8)
      case "spark":
        let n = ev.int("n") ?? 0
        onSound(Cue("chime", [Double(n)]))
        buzz(5)
        burst(x, y, 12, COL.ink, 120, 0.6, 1.6, 0)
        ring(x, y, 0.55, 5, 30, COL.ink)
        onUI(.sparks(n, level["sparks"].items.count))
      case "impact":
        let v = ev["v"] ?? .nan
        var hp: Harp? = nil
        if let pl = ev.int("pl"), pl >= 0, pl < world.platforms.count, let hi = world.platforms[pl].harp { hp = world.harps[hi] }
        // landing on a gold string: it gives and sings instead of thudding
        if let hp = hp, hp.kind != "ledge" { onSound(Cue("pluckHz", [harpHz(level, hp) / 2, x, 0.32])); if v > 650 { buzz(8) }; break }
        onSound(Cue("thud", [v, x]))
        // glass rings when she is knocked hard but holds: one more like that and she breaks
        if let id = ev.int("id"), id >= 0, id < world.puppets.count, world.puppets[id].glass && v < BREAK_V { onSound(Cue("clink", [x, v / BREAK_V])) }
        if let wi = ev.int("weight") { kick(ev); squash[wi] = (clock, clamp(v / 2200, 0.08, 0.26)) } else { dust(x, y, v) }
        if v > 650 { buzz(12) }
      case "notch":
        let id = ev.int("id") ?? -1
        onSound(Cue("tick", [id >= 0 && id < world.harps.count ? world.harps[id].x1 : nil]))
        buzz(3)
      case "pluck":
        let h = world.harps[ev.int("id")!]
        onSound(Cue("pluckHz", [harpHz(level, h), (h.x1 + h.x2) / 2]))
      case "loose":
        let h = world.harps[ev.int("id")!]
        onSound(Cue("pluckHz", [harpHz(level, h) * (1 + (ev["d"] ?? .nan) / 120), (h.x1 + h.x2) / 2]))
        buzz(10)
      case "twang":
        ring(x, y, 0.35, 4, 18, COL.gold)
      case "bounce":
        onSound(Cue("boing", [x]))
      case "press":
        onSound(Cue("tink", [x])); onSound(Cue("tick", [x]))
        ring(x, y, 0.4, 6, 24, COL.ink)
        // the click sparks off both ends of the pane, out and away from its face: clear of whatever came down on it
        if let pi = ev.int("pl"), pi >= 0, pi < world.platforms.count {
          let pl = world.platforms[pi]
          let fxn = pl.nx * pl.face, fyn = pl.ny * pl.face, ux = (pl.x2 - pl.x1) / pl.L, uy = (pl.y2 - pl.y1) / pl.L, o = PLAT_R - 1.4
          for k in 0..<8 {
            let s: Double = k % 2 != 0 ? 1 : -1, ex = s > 0 ? pl.x2 : pl.x1, ey = s > 0 ? pl.y2 : pl.y1
            let a = 0.25 + 0.9 * random(), v = 60 + random() * 80
            let dx = ux * s * M.cos(a) + fxn * M.sin(a), dy = uy * s * M.cos(a) + fyn * M.sin(a)
            dot(ex + ux * s * 2 + fxn * o, ey + uy * s * 2 + fyn * o, dx * v, dy * v, 0.45, 0.45, 1 + random() * 0.9, COL.ink, 260)
          }
        }
        buzz(6)
      case "hoop":
        let id = ev.int("id") ?? -1
        onSound(Cue("hoop", [x]))
        if id >= 0 && id < world.hoops.count {
          let h = world.hoops[id]
          ring(h.x, h.y, 0.5, h.r * 0.5, h.r * 1.5, COL.ink)
          burst(h.x, h.y, 10, COL.ink, 110, 0.5, 1.4, 0)
        }
        buzz(8)
      case "grip":
        onSound(Cue("clasp", [x]))
        ring(x, y, 0.35, 3, 14, COL.ink)
        buzz(6)
      case "letgo":
        onSound(Cue("clasp", [x, 0.45]))
      case "wing":
        // out behind one wing, in from behind the other: both hems stir, and her spot goes round with her rather than
        // sweep across the stage
        let side = ev.str("side") ?? "r"
        let xo = side == "l" ? 0 : W, xi = side == "l" ? W : 0, dx = (side == "l" ? 1.0 : -1.0) * (W + 32)
        onSound(Cue("whoosh", [xo, xi]))
        wingRip.append((side: side, y: y, t: clock))
        wingRip.append((side: side == "l" ? "r" : "l", y: y, t: clock + 0.06))
        if case .list(let ids)? = ev.f["ids"] { for id in ids where id >= 0 && id < spots.count { spots[id].x += dx } }
        buzz(4)
      case "leak":
        // the plug drops out of the bag
        onSound(Cue("pop", [x]))
        if let wi = ev.int("weight"), wi >= 0, wi < world.weights.count {
          let w = world.weights[wi]
          dot(w.x, w.y + w.r + 1.5, (random() - 0.5) * 30, 20, 0.5, 0.5, 1.6, COL.light, 600)
        }
      case "emptied":
        onSound(Cue("tick", [x]))
      case "gate":
        onSound(Cue("thud", [260, x]))
      case "master":
        // the last thread: everything lets go at once, and the stage direction leaves the stage to it
        onUI(.hintFade(true))
        onSound(Cue("snap", [x, nil]))
        burst(x, y, 18, COL.thread, 140, 0.7, 1.8, 0)
        ring(x, y, 0.7, 8, 60, COL.ink)
        if !reduced { slowT = 0.8 }
        buzz(24)
      case "clink":
        if world.t - (lastClink != 0 ? lastClink : -9) > 0.3 {
          lastClink = world.t
          onSound(Cue("tink", [x]))
          ring(x, y, 0.3, 3, 11, COL.cable)
          buzz(4)
        }
      case "harden":
        // the grey has reached her: this string is a cable now
        onSound(Cue("tink", [x]))
        ring(x, y, 0.45, 3, 14, COL.cable)
        // nothing red left to cut: in a moment, point at the restart button
        if !world.strings.contains(where: { $0.alive && !$0.cable && world.stringActive($0) }) { greyNudge = 2.5 }
      case "yank":
        onSound(Cue("tug", [x]))
      case "rope", "valve":
        onSound(Cue("creak", [x]))
      case "mark":
        onSound(Cue("tick", [x]))
        buzz(3)
      case "splash":
        let v = ev["v"] ?? .nan
        let q = world.poolAt(x, y + 2)
        if let q = q { stirWater(q, x, clamp(v / 170, 0.8, 5.5), 2) }
        onSound(Cue("splash", [v, x]))
        // drops thrown up, and a few bubbles going up under the surface
        let n = Int(M.round(clamp(v / 80, 3, 12)))
        for _ in 0..<n {
          let a = -PI / 2 + (random() - 0.5) * 1.5, sp = 50 + random() * clamp(v * 0.3, 50, 230)
          let px = x + (random() - 0.5) * 12
          dot(px, y - 1, M.cos(a) * sp, M.sin(a) * sp, 0.5, 0.5, 0.8 + random(), WATER_HI, 900)
        }
        if let q = q {
          for _ in 0..<4 {
            let f = Fx(.bubble, x: x + (random() - 0.5) * 22, y: M.min(q.bottom - 6, y + 16 + random() * 34), life: 0.9, max: 0.9)
            f.vx = (random() - 0.5) * 8; f.vy = -26 - random() * 26; f.size = 1.3 + random() * 1.5; f.color = WATER_HI; f.top = q
            fx.append(f)
          }
        }
        buzz(6)
      case "fan":
        onSound(Cue("tug", [x]))
      case "load":
        onSound(Cue("thud", [220, x]))
      case "boom":
        onSound(Cue("boom", [x]))
        let ux = ev["ux"] ?? .nan, uy = ev["uy"] ?? .nan
        for _ in 0..<16 {
          let a = M.atan2(uy, ux) + (random() - 0.5) * 1.1, v = 60 + random() * 140
          dot(x, y, M.cos(a) * v, M.sin(a) * v, 0.6, 0.6, 1 + random() * 1.6, COL.ink, 0)
        }
        ring(x, y, 0.4, 6, 30, COL.ink)
        buzz(30)
      case "release":
        // a latch lets its cable go
        onSound(Cue("tink", [x]))
        ring(x, y, 0.4, 4, 16, COL.joint)
      case "popped":
        let r = ev["r"] ?? .nan
        onSound(Cue("snap", [x, nil]))
        burst(x, y, 14, COL.ink, 160, 0.45, 1.4, 0)
        ring(x, y, 0.3, r * 0.8, r * 2.2, COL.ink)
        buzz(10)
      case "start":
        // a plate wakes a mechanism
        let p = rigPos(world.rigs[ev.int("rig")!], 0)
        onSound(Cue("thud", [200, p.0]))
        ring(p.0, p.1, 0.45, 6, 24, COL.joint)
      case "hook":
        onSound(Cue("tink", [x]))
        ring(x, y, 0.45, 18, 6, COL.thread)
      case "save":
        onSound(Cue("chord", notes: keyOf(level).triad))
      case "snap":
        let s = string(ev.int("id"))
        onSound(Cue("snap", [x, s.map { stringHz(level, $0) }]))
        burst(x, y, 10, COL.thread, 110, 0.5, 1.6, 0)
        buzz(14)
      case "lastcut":
        if !reduced { slowT = 0.62 }
      case "stuck":
        onUI(.nudge(true))
      case "shatter":
        shards(ev)
        onSound(Cue("shatter", [x]))
        buzz(16, 40, 8)
      case "lost":
        // glass: a moment longer, to see the pieces settle
        let broken = ev.bool("broken")
        state = .lost; lostTimer = broken ? 1.1 : 0.6
        onSound(Cue("fail")); toast(broken ? "The puppet shattered" : "The puppet fell")
        fail()
      case "won":
        state = .won; wonTimer = 0.25; fails = 0
        buzz(6, 50, 6)
        onUI(.hintFade(true))
        onUI(.title(hidden: false, fade: true))
      default: break
      }
    }
    world.events.removeAll()
  }

  // ---------- effects ----------
  func burst(_ x: Double, _ y: Double, _ n: Int, _ color: Paint, _ speed: Double, _ life: Double, _ size: Double, _ grav: Double) {
    for _ in 0..<n {
      let a = random() * PI2, v = speed * (0.35 + random() * 0.65)
      let l = life * (0.6 + random() * 0.4), s = size * (0.6 + random() * 0.6)
      dot(x, y, M.cos(a) * v, M.sin(a) * v, l, life, s, color, grav)
    }
  }
  /// a sandbag or a ball comes down on something: dust squirts out from under it both ways along what it hit, low and
  /// quick, and settles (the harder it came, the more). It starts just outside the ball, so none is drawn over it
  func kick(_ ev: Event) {
    guard let wi = ev.int("weight"), wi >= 0, wi < world.weights.count else { return }
    let w = world.weights[wi], v = ev["v"] ?? .nan
    let nx = ev["nx"] ?? 0, ny = ev["ny"] ?? -1, tx = -ny, ty = nx
    let cx = w.x - nx * w.r, cy = w.y - ny * w.r, half = M.sqrt(2 * w.r * 1.4), k = clamp(v / 900, 0.55, 1.5)
    let n = reduced ? 4 : Int(clamp(M.round(4 + v / 200), 6, 12))
    for i in 0..<n {
      let s: Double = i % 2 != 0 ? 1 : -1, off = half + random() * 2.5, up = 0.5 + random() * 1.3
      let sp = (45 + random() * 115) * k, lift = (6 + random() * 34) * k, life = 0.3 + random() * 0.28
      dot(cx + tx * s * off + nx * up, cy + ty * s * off + ny * up, tx * s * sp + nx * lift, ty * s * sp + ny * lift, life, 0.58,
          0.8 + random() * 1.1, COL.joint, 0)
    }
  }
  func dust(_ x: Double, _ y: Double, _ v: Double) {
    let n = Int(clamp(M.round(v / 260), 2, 7))
    for _ in 0..<n {
      let dir: Double = random() < 0.5 ? -1 : 1
      let vx = dir * (30 + random() * 70), vy = -(15 + random() * 40)
      dot(x, y + 3, vx, vy, 0.5, 0.5, 1.2 + random(), COL.limb, 160)
    }
  }
  /// the top of the ledge under (x, y): where the sand running out of a bag lands, where a sliver of glass comes to rest
  func ledgeBelow(_ x: Double, _ y: Double) -> Floor? {
    var best: Floor? = nil
    for pl in world.platforms {
      if pl.off || pl.harp != nil || pl.pad || M.abs(pl.dx) < 1 { continue }
      if x < M.min(pl.x1, pl.x2) || x > M.max(pl.x1, pl.x2) { continue }
      let top = pl.y1 + ((x - pl.x1) / pl.dx) * pl.dy - pl.r
      if top >= y - 3 && (best == nil || top < best!.y) { best = Floor(y: top, pl: pl) }
    }
    return best
  }
  func onLedge(_ f: Fx) -> Bool { let pl = f.floor!.pl; return f.x >= M.min(pl.x1, pl.x2) && f.x <= M.max(pl.x1, pl.x2) }
  /// glass flies apart: slivers from all over her body spin, fall, skip on the ledge and lie there
  func shards(_ ev: Event) {
    guard let id = ev.int("id"), id >= 0, id < world.puppets.count else { return }
    let p = world.puppets[id], evx = ev["vx"] ?? .nan
    let n = reduced ? 14 : 34
    for k in 0..<n {
      let j = k % 13, x = p.x[j] + (random() - 0.5) * 7, y = p.y[j] + (random() - 0.5) * 7
      let a = -PI * (0.08 + 0.84 * random()), v = 60 + random() * 190, life = 1.6 + random() * 0.9
      let big = j == HEAD || j == LS || j == RS || j == LP || j == RP
      let f = Fx(.shard, x: x, y: y, life: life, max: life)
      f.ox = x; f.oy = y; f.t0 = world.t; f.vx = evx * 0.15 + M.cos(a) * v; f.vy = M.sin(a) * v
      f.size = (big ? 2 : 1.4) + random() * 2.6
      f.rot = random() * PI2
      f.spin = (random() - 0.5) * 22
      f.floor = ledgeBelow(x, y)
      f.form = random()
      fx.append(f)
    }
    ring(x(ev), y(ev), 0.28, 4, 18, COL.ink)
  }
  private func x(_ ev: Event) -> Double { ev["x"] ?? .nan }
  private func y(_ ev: Event) -> Double { ev["y"] ?? .nan }
  func stepShard(_ f: Fx, _ dt: Double) {
    if f.floor != nil && !onLedge(f) { f.floor = ledgeBelow(f.x, f.y); f.rest = false }
    else if f.floor == nil && !f.rest { f.floor = ledgeBelow(f.x, f.y) }
    let fl = f.floor, lift = f.size * 0.3
    if f.rest {
      // lying on the ledge, sliding to a stop along it
      f.vx *= M.exp(-dt * 9); f.x += f.vx * dt
      if let fl = fl { f.y = fl.pl.y1 + ((f.x - fl.pl.x1) / fl.pl.dx) * fl.pl.dy - fl.pl.r - lift }
      return
    }
    f.vy += 1150 * dt; f.x += f.vx * dt; f.y += f.vy * dt; f.rot += f.spin * dt
    guard let g = fl else { return }
    let top = g.pl.y1 + ((f.x - g.pl.x1) / g.pl.dx) * g.pl.dy - g.pl.r - lift
    if f.y >= top {
      f.y = top
      if f.vy < 90 { f.rest = true; f.vy = 0; f.spin = 0 } else { f.vy *= -0.32; f.vx *= 0.6; f.spin *= -0.5 }
    }
  }
  /// on the way back the slivers fly up to where they broke off, and at the moment of the fall she is whole again
  func backShard(_ f: Fx) {
    guard let rw = rewind else { return }
    let fr = rw.frames, ft = fr[rw.k].t, T = fr[fr.count - 1].t
    if ft < f.t0 { f.life = 0; return }
    let u = clamp((ft - f.t0) / M.max(0.05, T - f.t0), 0, 1), e = u * u * (3 - 2 * u)
    f.x = f.ox + (f.bx! - f.ox) * e; f.y = f.oy + (f.by - f.oy) * e; f.rot = f.brot * e
  }
  func updateFx(_ dt: Double) {
    var i = fx.count - 1
    while i >= 0 {
      let f = fx[i]
      f.life -= dt
      if f.life <= 0 { fx.remove(at: i); i -= 1; continue }
      switch f.kind {
      case .shard: if rewind != nil && f.bx != nil { backShard(f) } else { stepShard(f, dt) }
      case .dot, .mote:
        f.x += f.vx * dt; f.y += f.vy * dt; f.vy += f.grav * dt
        f.vx *= 0.97; if f.grav == 0 { f.vy *= 0.97 }
      case .bubble:
        f.x += f.vx * dt; f.y += f.vy * dt
        // a bubble ends at the surface
        if let top = f.top, f.y <= top.y + 1 { fx.remove(at: i); i -= 1; continue }
      case .ring: break
      }
      i -= 1
    }
    // dissolving puppets shed light motes
    for p in world.puppets {
      if p.mode == .save && p.alpha < 1 && p.alpha > 0.05 && random() < 0.7 {
        let j = Int(random() * 13)
        let f = Fx(.mote, x: p.x[j] + (random() - 0.5) * 6, y: p.y[j], life: 0.9, max: 0.9)
        f.vx = (random() - 0.5) * 12; f.vy = -30 - random() * 40; f.size = 1 + random() * 1.2; f.color = COL.ink
        fx.append(f)
      }
    }
    for (_, tr) in trails {
      while let p = tr.pts.first, clock - p.t > 0.22 { tr.pts.removeFirst() }
    }
    trails.removeAll { $0.tr.ended && $0.tr.pts.isEmpty }
  }

  // ---------- water: the ripples are only for the eye ----------
  func poolFx(_ q: Pool) -> PoolFx {
    if let f = poolFxs[q.id] { return f }
    let f = PoolFx(n: Int(M.max(3, M.ceil((q.x2 - q.x1) / WCOL) + 1)))
    poolFxs[q.id] = f
    return f
  }
  func stirWater(_ q: Pool, _ x: Double, _ amp: Double, _ wide: Int) {
    let f = poolFx(q), i = Int(M.round((x - q.x1) / WCOL))
    for j in -wide...wide {
      let k = i + j
      if k >= 0 && k < f.n { f.v[k] = Float(Double(f.v[k]) + amp * (1 - Double(abs(j)) / Double(wide + 1))) }
    }
  }
  func stepWater(_ dt: Double) {
    if world.pools.isEmpty { return }
    for q in world.pools {
      let f = poolFx(q), n = f.n
      f.acc = M.min(f.acc + dt, 0.1)
      while f.acc >= 1.0 / 60 {
        f.acc -= 1.0 / 60
        for i in 0..<n {
          let l = Double(f.h[i > 0 ? i - 1 : i]), r = Double(f.h[i < n - 1 ? i + 1 : i]), hi = Double(f.h[i])
          f.v[i] = Float((Double(f.v[i]) + ((l + r) / 2 - hi) * 0.45 - hi * 0.03) * 0.965)
        }
        for i in 0..<n { f.h[i] = Float(clamp(Double(f.h[i]) + Double(f.v[i]), -7, 7)) }
      }
    }
    // where a valve pours, the water is stirred all the time
    for h in world.handles {
      if h.kind != "valve" || !h.moving || h.target < h.pull { continue }
      guard let pi = h.pool, pi >= 0, pi < world.pools.count, !reduced else { continue }
      let q = world.pools[pi]
      if sideTap(h) {
        // from below: bubbles from the inlet and a swell where they come up
        let ix = inletX(h, q), dir: Double = ix == q.x1 ? 1 : -1
        if random() < dt * 14 && h.y > q.y + 6 {
          let f = Fx(.bubble, x: ix + dir * (3 + random() * 10), y: h.y + (random() - 0.5) * 4, life: 4, max: 4)
          f.vx = dir * (4 + random() * 6); f.vy = -34 - random() * 22; f.size = 1.1 + random() * 1.4; f.color = WATER_HI; f.top = q
          fx.append(f)
        }
        stirWater(q, ix + dir * 14, 0.25 + random() * 0.25, 2)
      } else {
        let sx = spoutX(h) + (random() - 0.5) * 4
        stirWater(q, sx, 0.5 + random() * 0.5, 1)
      }
    }
  }
  func surfAt(_ q: Pool, _ x: Double, _ t: Double) -> Double {
    let f = poolFx(q), u = clamp((x - q.x1) / WCOL, 0, Double(f.n) - 1.001), i = Int(M.floor(u)), k = u - Double(i)
    return q.y + Double(f.h[i]) * (1 - k) + Double(f.h[i + 1]) * k + (reduced ? 0 : 0.45 * M.sin(x * 0.07 + t * 1.7) + 0.25 * M.sin(x * 0.16 - t * 2.4))
  }
  func valveOf(_ q: Pool) -> Handle? { world.handles.first { $0.kind == "valve" && $0.pool == q.id } }
  /// the pipe of a valve runs down from the bar through the wheel; at the height sy it bends over the pool's wall to the
  /// spout at sx (or, with no sx, it goes straight down into the pool), above the highest mark of its water
  func spoutY(_ h: Handle) -> Double {
    if let sy = h.sy { return sy }
    let q = world.pools[h.pool!]
    var top = -Double.infinity
    for n in h.notches { top = M.max(top, n) }
    return M.max(h.y + VALVE_R + 18, q.y0 - top - 16)
  }
  func spoutX(_ h: Handle) -> Double { h.sx ?? h.x }
  /// a valve at the side of the pool, low down: a short pipe goes into the wall, the water comes in from below
  func sideTap(_ h: Handle) -> Bool { h.pipe.str == "side" }
  func inletX(_ h: Handle, _ q: Pool) -> Double { h.x < q.x1 ? q.x1 : q.x2 }

  // ---------- the glint up a string that takes the weight ----------
  /// one string cut: those that held the same body with it take its share, and a glint runs up each
  func glintSiblings(_ cut: Str) {
    if reduced || cut.B.t == .a { return }
    for s in world.strings {
      if s === cut || !s.alive || s.elastic || s.kind == .pulley || s.B.t != cut.B.t || s.B.id != cut.B.id || !world.taut(s) { continue }
      if let m = tautMem[s.id], clock - m.g > 0.7 { m.g = clock + 0.04 }
    }
  }
}
