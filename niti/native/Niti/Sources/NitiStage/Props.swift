// Props.swift — the things of the stage drawn plainly (ui.js: line, poly, the light on the things — lightAt, litRGB,
// litAt, litAlong, bodies — the batten, the pulley wheels, the sandbags, lanterns and balloons, the shears' front half
// and the seesaws).

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  // ---------- drawing ----------
  func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.stroke() }
  func poly(_ pts: [P2]) {
    ctx.beginPath(); ctx.moveTo(pts[0].x, pts[0].y)
    for k in 1..<max(1, pts.count) { ctx.lineTo(pts[k].x, pts[k].y) }
    ctx.stroke()
  }

  // ---------- the light on the things of the stage ----------
  // The follow-spots light the grey things as they light the cloth behind them: inside a pool a thing is lighter, warmed
  // by the colour of the lamp; it is the same pool as on the cloth (124 wide, a little taller, with a short soft edge).
  // And every flat body has a hair of shade under it and a hair of light along its top, so that it stands apart from the
  // folds of the cloth in the dark and in the light
  func lightAt(_ x: Double, _ y: Double) -> Double {
    var k = 0.0
    for i in 0..<min(4, spots.count) {
      let s = spots[i], a = s.a * (0.5 + 0.5 * houseK)
      if a <= 0.01 { continue }
      let dx = (x - s.x) / 124, dy = (y - s.y + 14) / 134, d = M.sqrt(dx * dx + dy * dy)
      if d >= 1 { continue }
      let e = clamp((d - 0.88) / 0.12, 0, 1)
      k = M.max(k, a * (1 - e * e * (3 - 2 * e)) * M.min(1, 0.86 + 0.24 * (1 - d * d)))
    }
    return k
  }
  func litRGB(_ c: [Double], _ k: Double) -> Paint {
    if k <= 0.004 { return rgb(c[0], c[1], c[2]) }
    let m = moodOf(), u = LIT * M.min(1, k)
    return rgb(M.round(c[0] + (m[0] - c[0]) * u), M.round(c[1] + (m[1] - c[1]) * u), M.round(c[2] + (m[2] - c[2]) * u))
  }
  /// the paint of a grey thing standing at (x, y)
  func litAt(_ x: Double, _ y: Double, _ c: [Double]? = nil) -> Paint { litRGB(c ?? THING_RGB, lightAt(x, y)) }
  /// the paint along a line: where a pool falls on part of it, a gradient along it
  func litAlong(_ c: [Double], _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Paint {
    let len = M.hypot(x2 - x1, y2 - y1), N = Int(clamp(M.round(len / 20), 1, 20))
    var ks: [Double] = [], any = false
    for j in 0...N {
      let k = lightAt(x1 + ((x2 - x1) * Double(j)) / Double(N), y1 + ((y2 - y1) * Double(j)) / Double(N))
      ks.append(k); if k > 0.004 { any = true }
    }
    if !any || len < 1 { return litRGB(c, any ? ks[0] : 0) }
    let g = ctx.createLinearGradient(x1, y1, x2, y2)
    for (j, k) in ks.enumerated() { g.addColorStop(Double(j) / Double(N), litRGB(c, k)) }
    return .gradient(g)
  }
  /// flat grey bodies along lines and chains (ledges, walls, slides, gates), drawn in three passes, the shade under them,
  /// the light along their tops and the bodies themselves, so that where two of them meet no edge runs across the join
  func bodies(_ segs: [(Double, Double, Double, Double, Double)], _ chains: [[P2]]) {
    ctx.lineCap = .round; ctx.lineJoin = .round
    for pass in 0...2 {
      let dy = pass == 0 ? EDGE : pass == 1 ? -EDGE : 0, c = pass == 1 ? RIM_RGB : THING_RGB
      for q in segs {
        ctx.lineWidth = q.4
        ctx.strokeStyle = pass == 0 ? COL.void : litAlong(c, q.0, q.1 + dy, q.2, q.3 + dy)
        line(q.0, q.1 + dy, q.2, q.3 + dy)
      }
      for pts in chains {
        let a = pts[0], b = pts[pts.count - 1]
        ctx.lineWidth = 10
        ctx.strokeStyle = pass == 0 ? COL.void : litAlong(c, a.x, a.y, b.x, b.y)
        ctx.save(); ctx.translate(0, dy); smoothChain(pts); ctx.stroke(); ctx.restore()
      }
    }
  }
  func bodyLine(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ w: Double) { bodies([(x1, y1, x2, y2, w)], []) }

  func drawBar(_ wl: Double, _ wr: Double, _ pulling: Bool) {
    guard on("drawBar") else { return }
    // the batten above everything: a dark beam with its lower edge catching the light; while rewinding the edge turns
    // red: the puppeteer pulls everything back
    ctx.fillStyle = COL.faint; ctx.fillRect(wl, BAR_Y - 3.2, wr - wl, 3.2)
    ctx.strokeStyle = pulling ? rgba(RED, 0.7) : COL.bar; ctx.lineWidth = 1 / sc + (pulling ? 0.6 : 0.25)
    line(wl, BAR_Y, wr, BAR_Y)
    // anchors away from the bar are small grey pegs
    ctx.fillStyle = COL.thing
    for s in world.strings {
      if s.kind != .fix || M.abs(s.A.y - BAR_Y) < 1 || s.hook >= 0 || s.rig != nil { continue }
      ctx.beginPath(); ctx.arc(s.A.x, s.A.y, 2.6, 0, PI2); ctx.fill()
    }
    // pulley wheels: a grey wheel on a stalk from the bar; the rope runs over its top
    for s in world.strings where s.kind == .pulley {
      for K in s.span > 1 ? [s.K, s.K2] : [s.K] { drawWheel(K.x, K.y) }
    }
  }
  /// a pulley: a solid grey wheel with a dark axle, on a stalk from the bar when it hangs lower
  func drawWheel(_ x: Double, _ y: Double) {
    let r = WHEEL_R, cy = y + r
    if cy - r > BAR_Y + 2 { ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; ctx.lineCap = .round; line(x, BAR_Y, x, cy) }
    ctx.fillStyle = litAt(x, cy); ctx.beginPath(); ctx.arc(x, cy, r, 0, PI2); ctx.fill()
    ctx.fillStyle = COL.faint; ctx.beginPath(); ctx.arc(x, cy, 2, 0, PI2); ctx.fill()
  }

  /// a counterweight: a plain grey disc, lit where a spot falls on it, a hair of shade under it and of light on its top
  func sandbag(_ x: Double, _ y: Double, _ r: Double, _ sq: Double) {
    // squashed on landing: wider and lower, its bottom kept where it touches
    let sx = sq != 0 ? 1 + sq : 1, sy = sq != 0 ? 1 - sq : 1, cy = y + r * (1 - sy), k = lightAt(x, y)
    func disc(_ dy: Double) { ctx.beginPath(); ctx.ellipse(x, cy + dy, r * sx, r * sy, 0, 0, PI2); ctx.fill() }
    ctx.fillStyle = COL.void; disc(EDGE)
    ctx.fillStyle = litRGB(RIM_RGB, k); disc(-EDGE)
    ctx.fillStyle = litRGB(THING_RGB, k); disc(0)
  }
  /// a landing sandbag squashes and springs back in a couple of quick wobbles
  func squashOf(_ id: Int) -> Double {
    guard let q = squash[id], !reduced else { return 0 }
    let a = clock - q.t
    if a > 0.45 { squash[id] = nil; return 0 }
    return q.k * M.exp(-a * 9) * M.cos(a * 34)
  }
  func drawWeights() {
    guard on("drawWeights") else { return }
    for w in world.weights where !w.gone {
      drawWeightAt(w, w.x, w.y, squashOf(w.id), w.m)
      if w.sand != 0 && !w.sand.isNaN { sandStream(w) }
    }
  }
  /// a sandbag that is a light of the stage ({ weight: k } among the lights) is a lantern: a dark frame round a warm glass
  func isLantern(_ id: Int) -> Bool { world.lightDefs.contains { $0["weight"].num == Double(id) } }
  /// any weight at (x, y): a balloon, a lantern or a sandbag (sq: how squashed; m: what it weighs now, for the sand in it)
  func drawWeightAt(_ w: Weight, _ x: Double, _ y: Double, _ sq: Double, _ m: Double) {
    if w.lift != 0 && !w.lift.isNaN { balloon(x, y, w.r); return }
    if isLantern(w.id) { lantern(x, y, w.r); return }
    sandbag(x, y, w.r, sq)
    if w.sand != 0 && !w.sand.isNaN { sandFill(w, x, y, w.r, sq, m) }
  }
  /// a sandbag with a hole: its sand shows inside it (a lighter grey, down to how much is left), a plug in the hole while
  /// it waits, and a thin run of grains under it while it runs out
  func sandFill(_ w: Weight, _ x: Double, _ y: Double, _ r: Double, _ sq: Double, _ m: Double) {
    sandInside(x, y, r, sq, clamp((m - w.empty) / M.max(1e-6, w.m0 - w.empty), 0, 1), w.leak, lightAt(x, y))
  }
  func sandInside(_ x: Double, _ y: Double, _ r: Double, _ sq: Double, _ frac: Double, _ leak: Bool, _ k: Double) {
    let sx = sq != 0 ? 1 + sq : 1, sy = sq != 0 ? 1 - sq : 1, cy = y + r * (1 - sy), bottom = cy + r * sy
    if frac > 0.01 {
      let top = bottom - 2 * r * sy * (0.08 + 0.74 * frac)
      ctx.save(); ctx.beginPath(); ctx.ellipse(x, cy, M.max(1, r * sx - 1.2), M.max(1, r * sy - 1.2), 0, 0, PI2); ctx.clip()
      ctx.fillStyle = litRGB(LIGHT_RGB, k); ctx.fillRect(x - r * sx, top, 2 * r * sx, bottom - top + 1)
      ctx.fillStyle = litRGB(STEEL_RGB, k); ctx.fillRect(x - r * sx, top, 2 * r * sx, 0.9)
      ctx.restore()
    }
    if !leak && frac > 0.01 { ctx.fillStyle = litRGB(RIM_RGB, k); ctx.fillRect(x - 1.7, bottom - 0.8, 3.4, 3) }
    else { ctx.fillStyle = COL.void; ctx.beginPath(); ctx.arc(x, bottom - 1.6, 1.1, 0, PI2); ctx.fill() }
  }
  func sandStream(_ w: Weight) {
    if !w.leak || w.m <= w.empty + 1e-3 { return }
    let x = w.x, hy = w.y + w.r - 0.4, below = ledgeBelow(x, hy + 2), L = clamp((below?.y ?? hy + 90) - hy, 3, 140)
    ctx.fillStyle = litRGB(LIGHT_RGB, lightAt(x, hy + M.min(L, 40) / 2))
    let ph = reduced ? 0 : (clock * 160).truncatingRemainder(dividingBy: 4)
    var d = ph
    while d < L {
      let wob = reduced ? 0 : M.sin((hy + d) * 0.6 - clock * 11) * 0.45 * M.min(1, d / 30)
      ctx.fillRect(x - 0.6 + wob, hy + d, 1.2, M.min(2.1, L - d))
      d += 4
    }
    // a little puff where it lands
    if let below = below, !reduced, random() < 0.3 {
      let px = x + (random() - 0.5) * 3, vx = (random() - 0.5) * 40, vy = -10 - random() * 25
      dot(px, below.y - 0.5, vx, vy, 0.3, 0.3, 0.7 + random() * 0.6, COL.light, 400)
    }
  }
  func lantern(_ x: Double, _ y: Double, _ r: Double) {
    ctx.fillStyle = COL.thing
    ctx.beginPath(); ctx.moveTo(x - r * 0.55, y - r); ctx.lineTo(x + r * 0.55, y - r); ctx.lineTo(x + r * 0.8, y + r * 0.9); ctx.lineTo(x - r * 0.8, y + r * 0.9); ctx.closePath(); ctx.fill()
    ctx.fillStyle = rgba(WARM, 0.96)
    ctx.beginPath(); ctx.moveTo(x - r * 0.32, y - r * 0.6); ctx.lineTo(x + r * 0.32, y - r * 0.6); ctx.lineTo(x + r * 0.48, y + r * 0.55); ctx.lineTo(x - r * 0.48, y + r * 0.55); ctx.closePath(); ctx.fill()
    ctx.fillStyle = COL.thing; ctx.fillRect(x - r * 0.9, y + r * 0.82, r * 1.8, 2.4)
  }
  /// a balloon: a solid light grey body with a small knot underneath and a thin crescent of shine; never a white ring,
  /// which is what a hand takes and leads
  func balloon(_ x: Double, _ y: Double, _ r: Double) {
    ctx.fillStyle = COL.light
    ctx.beginPath(); ctx.ellipse(x, y, r * 0.92, r, 0, 0, PI2); ctx.fill()
    ctx.beginPath(); ctx.moveTo(x, y + r - 1); ctx.lineTo(x - 3, y + r + 4); ctx.lineTo(x + 3, y + r + 4); ctx.closePath(); ctx.fill()
    ctx.strokeStyle = COL.steel; ctx.lineWidth = 1.6; ctx.lineCap = .round
    ctx.beginPath(); ctx.ellipse(x, y, r * 0.6, r * 0.66, 0, PI * 1.08, PI * 1.42); ctx.stroke()
  }
  /// a sliver from its base (x1, y1) to its point (x2, y2): wa wide to the one side of that line, wb to the other
  func sliver(_ g: Canvas, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ wa: Double, _ wb: Double) {
    let dx = x2 - x1, dy = y2 - y1, L = M.hypot(dx, dy).or1, nx = -dy / L, ny = dx / L
    g.beginPath(); g.moveTo(x1 - nx * wa, y1 - ny * wa); g.lineTo(x2, y2); g.lineTo(x1 + nx * wb, y1 + ny * wb); g.closePath(); g.fill()
  }
  /// the shape of one blade of the shears, filled on g in its current fill: the back straight from the screw to the
  /// point, the edge straight along the inside
  func bladeShape(_ g: Canvas, _ b: Blade) { sliver(g, b.x1, b.y1, b.x2, b.y2, b.side > 0 ? 0.7 : 4.6, b.side > 0 ? 4.6 : 0.7) }
  func snipLen(_ ri: Int) -> Double {
    var s = 0.0, n = 0
    for b in world.blades where b.rig == ri { s += M.hypot(b.x2 - b.x1, b.y2 - b.y1); n += 1 }
    return n > 0 ? s / Double(n) : 76
  }
  /// shears are two halves turning on one screw, one behind the other, as real shears are: what they cut runs between
  /// their blades. Each half, seen from the stalls: a steel blade from the screw out to its point, a steel boss round the
  /// screw, and on the other side a grey shank running into an oval finger loop that sits a little to its own side, so
  /// that shut the two loops lie side by side. The half behind is a shade darker than the one in front
  func snipHalf(_ rig: Rig, _ ri: Int, _ p: (Double, Double, Double), _ side: Double) {
    let cx = rig.cx ?? .nan, cy = rig.cy ?? .nan, a = ((rig.ang ?? 0) * PI) / 180 + side * p.2
    let tone = side > 0 ? (steel: COL.light, grip: COL.thing) : (steel: Paint("#6f6f6f"), grip: Paint("#343434"))
    var L = 0.0
    for b in world.blades where b.rig == ri && b.side == side { L = b.len != 0 && !b.len.isNaN ? b.len : M.hypot(b.x2 - b.x1, b.y2 - b.y1) }
    if L == 0 || L.isNaN { L = snipLen(ri) }
    let Lh = snipLen(ri) * rig.def["grip"].or(1), ux = M.cos(a), uy = M.sin(a), nx = -uy, ny = ux
    ctx.fillStyle = tone.steel
    ctx.beginPath()
    ctx.moveTo(cx + nx * 4.4 * side, cy + ny * 4.4 * side)
    ctx.lineTo(cx + ux * L, cy + uy * L)
    ctx.lineTo(cx - nx * 0.8 * side + ux * 2, cy - ny * 0.8 * side + uy * 2)
    ctx.closePath(); ctx.fill()
    ctx.beginPath(); ctx.arc(cx, cy, 4.6, 0, PI2); ctx.fill()
    let shank = Lh * 0.27, rl = Lh * 0.125, rw = Lh * 0.088, off = (rw - 0.6) * side
    let lx = cx - ux * (shank + rl) + nx * off, ly = cy - uy * (shank + rl) + ny * off
    let ex = lx + ux * (rl - 1.2) - nx * off * 0.2, ey = ly + uy * (rl - 1.2) - ny * off * 0.2
    ctx.fillStyle = tone.grip
    ctx.beginPath()
    ctx.moveTo(cx - ux * 2 + nx * 2.4, cy - uy * 2 + ny * 2.4)
    ctx.lineTo(ex + nx * 1.7, ey + ny * 1.7)
    ctx.lineTo(ex - nx * 1.7, ey - ny * 1.7)
    ctx.lineTo(cx - ux * 2 - nx * 2.4, cy - uy * 2 - ny * 2.4)
    ctx.closePath(); ctx.fill()
    ctx.strokeStyle = tone.grip; ctx.lineWidth = 3.4
    ctx.beginPath(); ctx.ellipse(lx, ly, rl - 1.7, rw - 1.7, a, 0, PI2); ctx.stroke()
  }
  /// the half in front, over the strings, and the screw over both: a grey stud with a light pin, as the joints of a puppet
  func drawSnipsFront(_ t: Double) {
    guard on("drawSnipsFront") else { return }
    for (ri, rig) in world.rigs.enumerated() where rig.t == "snip" {
      let p = rigPos(rig, world.rigT(ri, t))
      snipHalf(rig, ri, p, 1)
      let cx = rig.cx ?? .nan, cy = rig.cy ?? .nan
      ctx.fillStyle = COL.thing; ctx.beginPath(); ctx.arc(cx, cy, 3.3, 0, PI2); ctx.fill()
      ctx.fillStyle = COL.light; ctx.beginPath(); ctx.arc(cx, cy, 1.2, 0, PI2); ctx.fill()
    }
  }
  /// a seesaw: the same grey as every ledge, short lips at the ends, a solid fulcrum, a black pin
  func drawPlank(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ b: Plank) {
    if b.free {
      // a beam hanging on strings: a bar of the same grey as every ledge; light pins where strings hold it
      bodyLine(ax, ay, bx, by, b.r * 2)
      ctx.fillStyle = COL.joint
      for st in world.strings {
        for e in [st.A, st.B] {
          if e.t != .k || e.id != b.id || !st.alive { continue }
          ctx.beginPath(); ctx.arc(ax + (bx - ax) * e.u, ay + (by - ay) * e.u, M.min(2.2, b.r * 0.6), 0, PI2); ctx.fill()
        }
      }
      return
    }
    ctx.fillStyle = litAt(b.cx, b.cy + 14)
    ctx.beginPath(); ctx.moveTo(b.cx, b.cy); ctx.lineTo(b.cx - 13, b.cy + 28); ctx.lineTo(b.cx + 13, b.cy + 28); ctx.closePath(); ctx.fill()
    bodyLine(ax, ay, bx, by, b.r * 2)
    let dx = bx - ax, dy = by - ay, L = M.hypot(dx, dy).or1
    var ux = dy / L, uy = -dx / L
    if uy > 0 { ux = -ux; uy = -uy }
    ctx.lineWidth = 5; ctx.strokeStyle = litAt(b.cx, b.cy)
    if b.lipA { line(ax, ay, ax + ux * LIP, ay + uy * LIP) }
    if b.lipB { line(bx, by, bx + ux * LIP, by + uy * LIP) }
    ctx.fillStyle = COL.void; ctx.beginPath(); ctx.arc(b.cx, b.cy, 1.8, 0, PI2); ctx.fill()
  }
  func drawPlanks() {
    guard on("drawPlanks") else { return }
    for b in world.planks { drawPlank(b.ax, b.ay, b.bx, b.by, b) }
  }
}

let WARM: [Double] = [255, 233, 196]
extension Double {
  /// JS `x || 1` for a length: 0 (or NaN) is taken as 1
  @inline(__always) var or1: Double { self != 0 && !isNaN ? self : 1 }
}
