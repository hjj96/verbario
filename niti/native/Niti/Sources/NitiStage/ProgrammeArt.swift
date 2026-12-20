// ProgrammeArt.swift — the pictures of the programme (ui.js): its doors, one for each act, lit as far as the act is
// played, with a red thread before it until the act is done; the tiles of the cast and the props, drawn the way the
// stage draws them; and the tune of a solution, for the director's notes. The pages themselves are the app's.

import NitiCore
import NitiDraw

// ---------- the director's notes ----------

/// the tune of a level's solution: the notes of the threads each step cuts, joined with + within a step and → between
/// steps (ui.js phraseOf)
public func phraseOf(_ lv: J) -> String {
  guard lv["notes"].truthy else { return "" }
  func nm(_ n: String) -> String {
    let c = Array(n)
    return String(c[0]) + (c.count > 1 && c[1] == "#" ? "♯" : "")
  }
  let steps = lv["solution"].items.map { a -> String in
    a[1].items.compactMap { id -> String? in
      let key = id.str ?? id.int.map { String($0) } ?? (id.num.map { "\($0)" } ?? "")
      guard let n = lv["notes"][key].str, !n.isEmpty else { return nil }
      return nm(n)
    }.joined(separator: "+")
  }
  return steps.filter { !$0.isEmpty }.joined(separator: " → ")
}

// ---------- the doors of the acts ----------
// each door is lit from its threshold as far as its act is played, and a red thread hangs before it until the act is
// done; then the thread is cut. What has changed since the programme was last looked at is shown as it comes into
// view: the light rises to where it now stands, and the thread of an act just finished is snipped

public let DOOR_H = 96.0
let DOOR_LIGHT_T = 1.1, SNIP_T = 1.3, FALL_T = 0.7
@inline(__always) func hash01(_ k: Double) -> Double { let s = M.sin(k * 127.1 + 311.7) * 43758.5453; return s - M.floor(s) }

/// "3 of 12", "12 levels", "to come"
public func doneText(_ done: Int, _ n: Int) -> String {
  n == 0 ? "to come" : done != 0 ? "\(done) of \(n)" : "\(n) " + plural(n, "level", "levels")
}

/// a door of the programme and its showing (ui.js buildDoors' `a`)
public final class DoorArt {
  public let ci: Int
  /// its act's levels, how many are passed, how many of those the door had shown when the programme was last closed
  public let n: Int, c0: Int, c1: Int
  public let from: Double, to: Double
  /// the thread hangs whole (the act is not done); it is snipped in this showing (the act was finished since)
  public let whole: Bool, snip: Bool
  /// the act on the stage; every level passed
  public let cur: Bool, done: Bool
  /// where its showing is, in seconds (nil: not begun; it waits to come into view), and where it ends
  public var t: Double?
  public let end: Double

  init(ci: Int, info: ActInfo, reduced: Bool) {
    self.ci = ci
    n = info.n; c0 = info.shown; c1 = info.done
    let all = info.n > 0 && info.done == info.n
    from = info.n > 0 ? Double(info.shown) / Double(info.n) : 0
    to = info.n > 0 ? Double(info.done) / Double(info.n) : 0
    whole = !all
    snip = all && info.shown < info.n
    cur = info.cur; done = all
    end = snip ? SNIP_T + FALL_T : DOOR_LIGHT_T
    t = info.done == info.shown || reduced ? end : nil
  }

  /// has it more to show?
  public var playing: Bool { if let t = t { return t < end }; return false }
  /// how far the light has risen, 0…1
  var k: Double { smooth01(clamp(Swift.max(0, t ?? 0) / DOOR_LIGHT_T, 0, 1)) }
  /// the count under it keeps up with the light
  public var count: Int { Int(M.round(Double(c0) + Double(c1 - c0) * k)) }
  public var countText: String { doneText(count, n) }
  /// what a voice reads for it
  public var label: String {
    "Act " + ACT_WORDS[ci] + ", " + CHAPTERS[ci].name + ": " + (c1 != 0 ? "\(c1) of \(n) levels done" : doneText(0, n))
  }

  /// it comes into view: its news begins a moment later; doors that come in together take turns (ui.js playDoor)
  public func play(_ k: Int) {
    if t != nil { return }
    t = -0.25 - 0.18 * Double(k)
  }
  /// time goes on; true when its thread is cut in this step (the thread sings, as on the stage)
  public func advance(_ dt: Double) -> Bool {
    guard let was = t, was < end else { return false }
    let now = Swift.min(end, was + dt)
    t = now
    return snip && was < SNIP_T && now >= SNIP_T
  }
  /// the note the cut thread sings: the top note of the act's own chord
  public var snipHz: Double { hz((KEYS[ci + 1] ?? KEYS[1]!).arp[3]) }
  /// the page is left before the showing ends: it shows the end of it when you come back
  public func finish() { if let t = t, t < end { self.t = end } }

  /// the door at the moment of its showing, `w` points wide (and DOOR_H high), `d` pixels per point (ui.js drawMenuDoor)
  public func draw(_ g: Canvas, _ w: Double, _ d: Double) {
    let h = DOOR_H
    if w == 0 { return }
    let t = Swift.max(0, self.t ?? 0), k = self.k
    g.setTransform(d, 0, 0, d, 0, 0)
    g.fillStyle = "#000"; g.fillRect(0, 0, w, h)
    let floor = h - 14, dx = w / 2
    doorPic(g, dx, floor, 34, 56, from + (to - from) * k, Double(g.width) / d, Double(g.height) / d)
    g.strokeStyle = COL.thing; g.lineWidth = 5; g.lineCap = .round
    g.beginPath(); g.moveTo(dx - 30, floor + 2.5); g.lineTo(dx + 30, floor + 2.5); g.stroke()
    // the thread before the door: whole while the act is still to pass, cut short once it is done
    let tx = M.round(dx + (hash01(Double(ci + 3)) - 0.5) * 10) + 0.5, stub = 7 + 4 * hash01(Double(ci)), low = floor - 8
    let cut = !whole && (!snip || t >= SNIP_T)
    g.strokeStyle = COL.thread; g.lineWidth = 1.4; g.lineCap = .butt
    g.beginPath(); g.moveTo(tx, 0); g.lineTo(tx, cut ? stub : low); g.stroke()
    if snip && t >= SNIP_T {
      // the snip: a spark where it parts, and the rest of the thread falling away
      let s = t - SNIP_T
      if s < FALL_T {
        let y = 450 * s * s
        g.globalAlpha = 1 - s / FALL_T
        g.beginPath(); g.moveTo(tx, stub + 1.5 + y); g.lineTo(tx, low + y); g.stroke()
        g.globalAlpha = 1
      }
      if s < 0.22 { g.fillStyle = rgba(255, 255, 255, fixed(1 - s / 0.22, 3)); g.beginPath(); g.arc(tx, stub, 1.8, 0, PI2); g.fill() }
    }
  }
}

/// a door of the theatre, as on the stage: an arch, dark until its act is begun, then lit from the threshold up; W2, H2:
/// the picture's size in points, which its glow keeps inside (ui.js doorPic)
func doorPic(_ g: Canvas, _ dx: Double, _ floor: Double, _ dw: Double, _ dh: Double, _ lit: Double, _ W2: Double, _ H2: Double) {
  let x0 = dx - dw / 2, top = floor - dh, r = dw / 2
  func path() { g.beginPath(); g.moveTo(x0, floor); g.lineTo(x0, top + r); g.arc(dx, top + r, r, M.PI, 0); g.lineTo(x0 + dw, floor); g.closePath() }
  if lit > 0 {
    // its light spills round it: an oval glow that dies out inside the picture, whatever its size
    let cy = floor - dh * 0.42, rx = Swift.min(dh * 1.9, dx - 2, W2 - dx - 2), ry = Swift.min(dh * 1.25, cy - 2, H2 - cy - 2)
    if rx > 4 && ry > 4 {
      g.save(); g.translate(dx, cy); g.scale(1, ry / rx)
      let halo = g.createRadialGradient(0, 0, 0, 0, 0, rx)
      halo.addColorStop(0, rgba(255, 255, 255, fixed(0.13 * lit, 3))); halo.addColorStop(0.55, rgba(255, 255, 255, fixed(0.05 * lit, 3)))
      halo.addColorStop(1, "rgba(255,255,255,0)")
      g.fillStyle = Paint(halo); g.fillRect(-rx, -rx, rx * 2, rx * 2)
      g.restore()
    }
  }
  g.fillStyle = "#0c0c0c"; path(); g.fill()
  if lit > 0 {
    g.save(); path(); g.clip()
    let lg = g.createLinearGradient(0, top, 0, floor)
    lg.addColorStop(0, "#dedee2"); lg.addColorStop(0.55, "#f4f4f6"); lg.addColorStop(1, "#ffffff")
    g.fillStyle = Paint(lg); g.fillRect(x0 - 1, floor - (dh + 1) * lit, dw + 2, (dh + 1) * lit)
    g.restore()
  }
  g.strokeStyle = lit >= 1 ? COL.ink : lit > 0 ? "#9a9a9a" : "#4a4a4a"; g.lineWidth = 1.4; g.lineJoin = .round; path(); g.stroke()
}

extension Stage {
  /// the doors of the ten acts as the programme opens (ui.js buildDoors); reduced: no showing, every door as it stands
  public func doorArts(_ p: Saved, reduced: Bool) -> [DoorArt] {
    CHAPTERS.indices.map { DoorArt(ci: $0, info: actInfo($0, p), reduced: reduced) }
  }
  /// what the doors have shown is not news any more (ui.js markSeen)
  public func markSeen(_ doors: [DoorArt], _ p: Saved) {
    var ids: [String] = []
    for a in doors where a.t != nil {
      for li in actInfo(a.ci, p).mine { if let id = levels[li]["id"].str, p.best[id] != nil { ids.append(id) } }
    }
    p.saw(ids)
  }
}

// ---------- the legend: every kind of thing on the stage, drawn the way the stage draws it ----------

/// what a tile is drawn with (ui.js drawLegendTile's api), on its own canvas, 84 points square
public final class LegendPen {
  let g: Canvas, stage: Stage
  init(_ g: Canvas, _ stage: Stage) { self.g = g; self.stage = stage }
  func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ col: Paint, _ w: Double) {
    g.strokeStyle = col; g.lineWidth = w; g.beginPath(); g.moveTo(x1, y1); g.lineTo(x2, y2); g.stroke()
  }
  func spring(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ w: Double) {
    let q = stage.springPts([(x1, y1), (x2, y2)], M.hypot(x2 - x1, y2 - y1) * 0.8, 1.25)
    g.strokeStyle = COL.thread; g.lineWidth = w; g.lineCap = .round; g.lineJoin = .round
    g.beginPath(); g.moveTo(q[0].x, q[0].y); for r in q { g.lineTo(r.x, r.y) }; g.stroke()
  }
  func dash(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ col: Paint, _ w: Double) {
    g.save(); g.setLineDash([4, 4]); line(x1, y1, x2, y2, col, w); g.restore()
  }
  func curve(_ x1: Double, _ y1: Double, _ cx: Double, _ cy: Double, _ x2: Double, _ y2: Double, _ col: Paint, _ w: Double) {
    g.strokeStyle = col; g.lineWidth = w; g.beginPath(); g.moveTo(x1, y1); g.quadraticCurveTo(cx, cy, x2, y2); g.stroke()
  }
  func dot(_ x: Double, _ y: Double, _ r: Double, _ col: Paint) { g.fillStyle = col; g.beginPath(); g.arc(x, y, r, 0, PI2); g.fill() }
  func poly(_ pts: [[Double]], _ col: Paint) {
    g.fillStyle = col; g.beginPath()
    for (k, q) in pts.enumerated() { if k > 0 { g.lineTo(q[0], q[1]) } else { g.moveTo(q[0], q[1]) } }
    g.closePath(); g.fill()
  }
  func ring(_ x: Double, _ y: Double, _ r: Double, _ col: Paint, _ w: Double) {
    g.strokeStyle = col; g.lineWidth = w; g.beginPath(); g.arc(x, y, r, 0, PI2); g.stroke()
  }
  func fan(_ x: Double, _ y: Double, _ ux: Double, _ uy: Double) { stage.fanShape(g, x, y, ux, uy, true, 0.5) }
  /// draw with the stage's own painters on this tile (in plain light: the spots of the stage do not fall on it)
  func use(_ fn: (Stage) -> Void) {
    let keep = stage.ctx, sp = stage.spots
    stage.spots = []
    stage.ctx = g
    defer { stage.ctx = keep; stage.spots = sp }
    fn(stage)
  }
  /// a small puppet hanging by both hands from (x, y)
  func pup(_ x: Double, _ y: Double, _ glass: Bool = false) {
    let LX = LEG_POSE.map { x + $0[0] }, LY = LEG_POSE.map { y + $0[1] }
    let keep = stage.ctx
    stage.ctx = g
    defer { stage.ctx = keep }
    stage.drawBody(LX, LY, 0.4, 1, false, nil, glass)
  }
  func door(_ x: Double, _ y: Double, _ a: Double) {
    let w = 22.0, h = 34.0, x0 = x - w / 2, top = y - h, r = w / 2
    g.save(); g.globalAlpha = a
    func p() { g.beginPath(); g.moveTo(x0, y); g.lineTo(x0, top + r); g.arc(x, top + r, r, M.PI, 0); g.lineTo(x0 + w, y); g.closePath() }
    let lg = g.createLinearGradient(0, top, 0, y); lg.addColorStop(0, "rgba(255,255,255,0)"); lg.addColorStop(1, "rgba(255,255,255,0.3)")
    g.fillStyle = Paint(lg); p(); g.fill(); g.strokeStyle = COL.ink; g.lineWidth = 1.4; p(); g.stroke(); g.restore()
  }
}

// the legend's puppet hangs by both hands from one point, at four tenths of her size
let LEG_POSE: [[Double]] = [[0, 5.2], [-2.4, 14], [2.4, 14], [-2, 21.2], [2, 21.2], [-5, 7], [-6, 0], [5, 7], [6, 0], [-2.6, 29.6],
                            [-3, 38], [2.6, 29.6], [3, 38]]

let LEGEND: [(name: String, what: String, draw: (LegendPen) -> Void)] = [
  ("Thread", "cut it", { c in c.line(42, 0, 42, 44, COL.thread, 1.6); c.pup(42, 44); }),
  ("Elastic", "pulls back", { c in c.spring(42, 0, 42, 44, 1.4); c.pup(42, 44); }),
  ("Cable", "can’t be cut", { c in c.line(42, 0, 42, 44, COL.cable, 2.2); c.pup(42, 44); }),
  ("Greying", "be quick", { c in c.line(42, 0, 42, 22, COL.cable, 2.2); c.line(42, 22, 42, 44, COL.thread, 1.6); c.dot(42, 22, 2.4, COL.joint); c.pup(42, 44); }),
  ("String", "pluck it", { c in c.dot(12, 40, 2.6, COL.thing); c.dot(72, 40, 2.6, COL.thing); c.line(12, 40, 42, 62, COL.gold, 1.7); c.line(42, 62, 72, 40, COL.gold, 1.7); for y: Double in [50, 58, 66] { c.line(38, y, 46, y, COL.thing, 1.6) }; c.ring(42, 62, 9, "rgba(242,238,236,0.5)", 1.1); c.line(42, 30, 42, 18, "rgba(242,238,236,0.45)", 1.1); c.line(38, 22, 42, 16, "rgba(242,238,236,0.45)", 1.1); c.line(46, 22, 42, 16, "rgba(242,238,236,0.45)", 1.1); }),
  ("Hook", "catches", { c in c.line(42, 0, 42, 36, COL.thread, 1.6); c.ring(42, 41, 5, COL.thread, 1.6); }),
  ("Hook asleep", "wakes in light", { c in
      // in the dark: a grey ring on a dim thread; in the light: the red ring with a gold halo
      c.line(24, 0, 24, 40, "rgba(236,47,38,0.45)", 1.3); c.ring(24, 45, 5, COL.cable, 1.6);
      c.poly([[54, 0], [66, 0], [80, 62], [40, 62]], "rgba(255,233,196,0.13)");
      c.line(60, 0, 60, 40, COL.thread, 1.6); c.ring(60, 45, 5, COL.thread, 1.6); c.ring(60, 45, 9, "rgba(227,176,75,0.6)", 1);
    }),
  ("Lamp", "a button lights it", { c in
      c.line(8, 4, 76, 4, COL.bar, 3);
      c.poly([[36, 7], [48, 7], [51, 18], [33, 18]], COL.thing);
      c.poly([[38, 19], [46, 19], [70, 74], [14, 74]], "rgba(255,233,196,0.16)");
      c.dot(42, 19, 4.2, "rgba(255,233,196,0.96)");
    }),
  ("Lantern", "carry it or drop it", { c in
      c.line(42, 0, 42, 30, COL.thread, 1.4);
      c.poly([[34, 31], [50, 31], [55, 57], [29, 57]], COL.thing);
      c.poly([[37, 36], [47, 36], [50, 53], [34, 53]], "rgba(255,233,196,0.96)");
      c.line(26, 58, 58, 58, COL.thing, 2.4);
    }),
  ("Carriage", "lead it", { c in c.line(8, 14, 76, 14, COL.bar, 3); for x: Double in [16, 68] { c.dot(x, 14, 2.4, COL.thing) }; c.poly([[29, 10], [55, 10], [55, 18], [29, 18]], COL.thing); c.line(42, 18, 42, 33, COL.cable, 2); c.ring(42, 40, 6.5, COL.ink, 1.8); c.line(34, 18, 34, 58, COL.thread, 1.4); c.line(50, 18, 50, 58, COL.thread, 1.4); c.line(54, 40, 66, 40, "rgba(242,238,236,0.45)", 1.1); c.line(62, 36, 66, 40, "rgba(242,238,236,0.45)", 1.1); c.line(62, 44, 66, 40, "rgba(242,238,236,0.45)", 1.1); }),
  ("Winch", "crank it", { c in
      // the thread it winds hangs from the bar; the rope runs along the bar and down onto the coil on the drum
      c.line(20, 8, 20, 64, COL.thread, 1.4); c.line(20, 8, 44.5, 8, COL.cable, 2);
      for q: [Double] in [[37.6, 29.6], [37.6, 58.4], [66.4, 58.4]] { let x = q[0], y = q[1]; c.dot(x, y, 2, COL.thing) }
      c.dot(52, 44, 13, COL.thing); c.ring(52, 44, 7.5, COL.cable, 3); c.line(44.5, 8, 44.5, 44, COL.cable, 2);
      c.line(52, 44, 66.4, 29.6, COL.light, 4.6); c.dot(52, 44, 3.8, COL.light);
      c.dot(66.4, 29.6, 6.5, COL.void); c.ring(66.4, 29.6, 6.5, COL.ink, 1.8);
    }),
  ("Ring", "pull down", { c in c.line(14, 6, 60, 6, COL.cable, 2); c.line(60, 6, 60, 46, COL.cable, 2); c.ring(60, 53, 7, COL.ink, 2); c.line(20, 6, 20, 58, COL.thread, 1.4); c.line(10, 58, 34, 58, COL.thing, 6); }),
  ("Slide", "downhill", { c in
      // a ramp that curves out at the bottom, and the way she goes along it
      c.curve(10, 22, 44, 62, 74, 52, COL.thing, 9);
      c.curve(16, 12, 44, 48, 66, 40, "rgba(242,238,236,0.45)", 1.1);
      c.line(66, 40, 60, 37.5, "rgba(242,238,236,0.45)", 1.1); c.line(66, 40, 61.5, 44, "rgba(242,238,236,0.45)", 1.1);
    }),
  ("Gate", "on a button", { c in c.line(42, 10, 42, 74, COL.thing, 9); c.line(42, 20, 42, 66, COL.light, 1.6); c.dot(42, 10, 3, COL.joint); }),
  ("Floor-to-be", "on a button", { c in c.dash(10, 60, 74, 60, COL.cable, 1.6); c.door(42, 58, 0.3); }),
  ("Button", "weigh down", { c in c.line(10, 56, 74, 56, COL.thing, 9); c.line(24, 51.2, 60, 51.2, COL.bar, 7); c.line(26, 49, 58, 49, COL.light, 5); }),
  ("Trampoline", "bounces up", { c in c.line(14, 56, 14, 44, COL.thing, 6); c.line(70, 56, 70, 44, COL.thing, 6); c.curve(14, 44, 42, 54, 70, 44, COL.light, 3); }),
  ("Glass", "breaks if dropped", { c in
      // a glass puppet; on the ledge below, the slivers of one that fell
      c.line(42, 0, 42, 22, COL.thread, 1.6); c.pup(42, 22, true);
      c.line(10, 76, 74, 76, COL.thing, 6);
      for q: [Double] in [[20, 71.4, 0.4], [27, 71.8, 2.2], [56, 71.5, 1.2], [63, 71.8, 2.8], [34, 72, 4.1]] { let x = q[0], y = q[1], r = q[2];
        let a = 2.8, k = M.cos(r), n = M.sin(r)
        let P: [[Double]] = [[x + a * k, y + a * n], [x - a * 0.6 * k - a * 0.45 * n, y - a * 0.6 * n + a * 0.45 * k],
                             [x - a * 0.8 * k + a * 0.35 * n, y - a * 0.8 * n - a * 0.35 * k]]
        c.poly(P, GLASS.shard); c.line(P[0][0], P[0][1], P[1][0], P[1][1], "rgba(244,250,253,0.9)", 0.6);
      }
    }),
  ("Trapeze", "loop grabs", { c in c.line(28, 0, 28, 40, COL.thread, 1.4); c.line(56, 0, 56, 40, COL.thread, 1.4); c.line(24, 40, 60, 40, COL.thing, 6); c.line(42, 43, 42, 50, COL.thread, 1.4); c.ring(42, 54, 4.5, COL.thread, 1.5); }),
  ("Balance", "tips over", { c in c.line(42, 0, 30, 28, COL.thread, 1.3); c.line(42, 0, 54, 28, COL.thread, 1.3); c.line(10, 28, 74, 28, COL.thing, 5); c.line(12, 28, 12, 50, COL.thread, 1.3); c.dot(12, 58, 8, COL.thing); c.line(72, 28, 72, 40, COL.thread, 1.3); c.pup(72, 40); }),
  ("Wind", "blows ahead", { c in
      // the bellows on their rod, and streaks of wind coming from the nozzle
      let hg = fanHang(27, 38, 1, 0)
      c.line(hg.x, 0, hg.x, hg.y, COL.bar, 3);
      c.fan(27, 38, 1, 0);
      for q: [Double] in [[42, 30], [56, 40], [46, 46], [64, 32], [70, 48]] { let x = q[0], y = q[1]; c.line(x, y, x + 10, y, "rgba(242,238,236,0.45)", 1.1) }
    }),
  ("Water & tap", "they float", { c in
      // a tank: a puppet afloat in it, the pipe of the valve over its wall and the stream from it
      c.line(56, 45, 56, 58, COL.ink, 9); c.dot(56, 39, 4, COL.ink);
      c.poly([[22, 46], [78, 46], [78, 72], [22, 72]], "rgba(26,31,38,0.72)");
      c.line(28, 50.5, 72, 50.5, "rgba(222,233,242,0.13)", 1);
      c.line(22, 46, 78, 46, "rgba(222,233,242,0.92)", 1.2);
      for y: Double in [58, 66] { c.line(23, y, 27, y, COL.thing, 1.2); c.line(73, y, 77, y, COL.thing, 1.2); }
      c.line(11, 0, 11, 28, COL.bar, 4); c.line(11, 28, 32, 28, COL.bar, 4); c.line(32, 28, 32, 33, COL.bar, 4);
      c.line(32, 35, 32, 46, "rgba(222,233,242,0.75)", 1.2);
      c.ring(11, 15, 7.5, COL.thing, 3.2); c.line(3.5, 15, 18.5, 15, COL.thing, 2.2); c.line(11, 7.5, 11, 22.5, COL.thing, 2.2); c.dot(11, 15, 2.4, COL.light);
      c.dot(16.3, 20.3, 3.6, COL.void); c.ring(16.3, 20.3, 3.6, COL.ink, 1.4);
      c.line(19, 34, 19, 75, COL.thing, 4); c.line(81, 34, 81, 75, COL.thing, 4); c.line(19, 75, 81, 75, COL.thing, 4);
    }),
  ("Hoop", "fly through it", { c in
      c.use { s in s.hoopRing(48, 42, 24, 0, 1, false, 0, 0, 0) }
      c.line(8, 47, 74, 38, "rgba(242,238,236,0.45)", 1.1); c.line(74, 38, 67.6, 35.6, "rgba(242,238,236,0.45)", 1.1); c.line(74, 38, 68.6, 42.2, "rgba(242,238,236,0.45)", 1.1);
      c.use { s in s.hoopRing(48, 42, 24, 0, 1, true, 0, 0, 0) }
    }),
  ("Wings", "off one side, on the other", { c in
      c.use { s in s.wingCloth(16, -1, 2, 82, -2, { y in 16 + 0.8 * M.sin(y * 0.1) }); s.wingCloth(68, 1, 2, 82, 86, { y in 68 - 0.8 * M.sin(y * 0.1 + 1) }); }
      c.line(42, 32, 6, 32, "rgba(242,238,236,0.45)", 1.1); c.line(6, 32, 11.5, 28.5, "rgba(242,238,236,0.45)", 1.1); c.line(6, 32, 11.5, 35.5, "rgba(242,238,236,0.45)", 1.1);
      c.line(80, 52, 44, 52, "rgba(242,238,236,0.45)", 1.1); c.line(44, 52, 49.5, 48.5, "rgba(242,238,236,0.45)", 1.1); c.line(44, 52, 49.5, 55.5, "rgba(242,238,236,0.45)", 1.1);
    }),
  ("Sandbag", "gets lighter", { c in
      c.line(34, 0, 34, 22, COL.cable, 2);
      c.use { s in s.sandbag(34, 34, 12, 0); s.sandInside(34, 34, 12, 0, 0.45, true, 0); }
      for y in stride(from: 48.0, to: 69, by: 4) { c.dot(34, y, 0.7, COL.light) }
      c.line(10, 72, 74, 72, COL.thing, 6);
    }),
  ("Door", "the way out", { c in c.door(42, 66, 1); c.line(16, 68, 68, 68, COL.thing, 7); }),
]

extension Stage {
  /// the tiles of the cast and the props: each one's name and what it does
  public static var legend: [(name: String, what: String)] { LEGEND.map { ($0.name, $0.what) } }
  /// one tile, `d` pixels per point (ui.js drawLegendTile: 84 points square, on the void)
  public func legendTile(_ i: Int, _ d: Double) -> Canvas {
    let S = 84.0
    let g = makeCanvas(Int(S * d), Int(S * d))
    g.setTransform(d, 0, 0, d, 0, 0); g.fillStyle = COL.void; g.fillRect(0, 0, S, S); g.lineCap = .round; g.lineJoin = .round
    LEGEND[i].draw(LegendPen(g, self))
    return g
  }
}
