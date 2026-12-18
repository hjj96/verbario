// Strings.swift — the strings and what hangs on them (ui.js: ropeOver, starPath, haloSprite, drawSparks, hookLoop,
// drawHooks, drawStrings, catchGlint, springPts, strokeRubber, chainPts, polyLen, strokeHardening, drawLatches,
// drawChains).

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  /// a rope over one wheel or two, drawn the way a real one lies: up to the wheel along a tangent, round the top of it
  /// (and across to the second wheel), down along a tangent to the other end. dir: +1 when it runs over the top from left
  /// to right. It never flips from one side of a wheel to the other as the ends swing about.
  func ropeOver(_ a: P2, _ b: P2, _ K: P2, _ K2: P2?, _ dir0: Double) -> [P2] {
    let r = WHEEL_R, c1: P2 = (K.x, K.y + r)
    let two = K2 != nil && (M.abs(K2!.x - K.x) > 0.5 || M.abs(K2!.y - K.y) > 0.5)
    let c2: P2 = two ? (K2!.x, K2!.y + r) : c1
    var dir = dir0
    if dir == 0 || dir.isNaN { dir = two ? (K2!.x >= K.x ? 1 : -1) : a.x <= K.x ? 1 : -1 }
    var pts: [P2] = [a]
    // the tangent point where a rope from p meets circle c and then runs round it in direction dir (or, for an exit,
    // leaves it running toward p)
    func tangent(_ c: P2, _ p: P2, _ exit: Bool) -> Double {
      let dx = p.x - c.x, dy = p.y - c.y, d = M.hypot(dx, dy), th = M.atan2(dy, dx)
      if d <= r + 0.01 { return th }
      let al = acos(r / d)
      for cand in [th + al, th - al] {
        let tx = c.x + M.cos(cand) * r, ty = c.y + M.sin(cand) * r, rx = -M.sin(cand) * dir, ry = M.cos(cand) * dir
        let vx = exit ? p.x - tx : tx - p.x, vy = exit ? p.y - ty : ty - p.y
        if vx * rx + vy * ry > 0 { return cand }
      }
      return th
    }
    func arc(_ c: P2, _ from: Double, _ to0: Double) {
      var to = to0
      if dir > 0 { while to < from { to += PI2 }; while to - from > PI2 { to -= PI2 } }
      else { while to > from { to -= PI2 }; while from - to > PI2 { to += PI2 } }
      let n = Int(M.max(2, M.ceil(M.abs(to - from) / 0.25)))
      for k in 0...n { let t = from + ((to - from) * Double(k)) / Double(n); pts.append((c.x + M.cos(t) * r, c.y + M.sin(t) * r)) }
    }
    if !two { arc(c1, tangent(c1, a, false), tangent(c1, b, true)) }
    else {
      // the straight run between the wheels touches both on the side the rope goes over
      let ux = c2.x - c1.x, uy = c2.y - c1.y, L = M.hypot(ux, uy).or1, tn = M.atan2((-dir * ux) / L, (dir * uy) / L)
      arc(c1, tangent(c1, a, false), tn)
      arc(c2, tn, tangent(c2, b, true))
    }
    pts.append(b)
    return pts
  }

  func starPath(_ x: Double, _ y: Double, _ r: Double, _ rot: Double) {
    let c = M.cos(rot), sn = M.sin(rot)
    func P(_ px: Double, _ py: Double) -> P2 { (x + px * c - py * sn, y + px * sn + py * c) }
    let pts: [P2] = [(0, -r), (r, 0), (0, r), (-r, 0)]
    ctx.beginPath()
    let a0 = P(0, -r)
    ctx.moveTo(a0.x, a0.y)
    for k in 1...4 {
      let prev = pts[k - 1], b = pts[k % 4]
      let cc = P((prev.x + b.x) * 0.16, (prev.y + b.y) * 0.16), e = P(b.x, b.y)
      ctx.quadraticCurveTo(cc.x, cc.y, e.x, e.y)
    }
    ctx.closePath()
  }
  func haloSprite() -> Canvas {
    if let h = haloCv { return h }
    let S = 64.0, c = ctx.makeCanvas(64, 64)
    let gr = c.createRadialGradient(S / 2, S / 2, 0, S / 2, S / 2, S / 2)
    gr.addColorStop(0, rgba(255, 250, 240, 0.85)); gr.addColorStop(0.22, rgba(255, 250, 240, 0.3)); gr.addColorStop(1, rgba(255, 250, 240, 0))
    c.fillStyle = .gradient(gr); c.fillRect(0, 0, S, S)
    haloCv = c
    return c
  }
  func drawSparks(_ t: Double) {
    guard on("drawSparks") else { return }
    // a spark is a crisp white star that breathes a little, with only a breath of light around it
    let hs = haloSprite(), base = ctx.globalAlpha
    for sp in world.sparks where !sp.taken {
      let ph = Double(sp.id) * 2.1, tw = reduced ? 1 : 0.92 + 0.08 * M.sin(t * 2.4 + ph)
      ctx.globalAlpha = base * 0.16
      ctx.drawImage(hs, sp.x - 11, sp.y - 11, 22, 22)
      ctx.globalAlpha = base
      ctx.fillStyle = COL.ink
      starPath(sp.x, sp.y, 6 * tw, 0)
      ctx.fill()
    }
  }

  /// a puppeteer's hook is a red string ending in a small open loop; when it catches a hand it is simply a string
  func hookLoop(_ x: Double, _ y: Double, _ nail: Bool) {
    // a nail: a grey pin with the red loop around it
    if nail { ctx.fillStyle = COL.thing; ctx.beginPath(); ctx.arc(x, y, 2.4, 0, PI2); ctx.fill() }
    ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5
    ctx.beginPath(); ctx.arc(x, y, 4.5, 0, PI2); ctx.stroke()
  }
  func drawHooks(_ t: Double) {
    guard on("drawHooks") else { return }
    ctx.lineCap = .round
    for hk in world.hooks where hk.state == .ready {
      // where light is the rule, a hook out of the light sleeps, and the night draws it so (drawNight)
      if world.lightRule && !world.lit(hk.x, hk.y) { continue }
      // a hook on an elastic hangs on a red spring, coiled as the elastic it will become
      ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5
      if hk.len > 1 {
        if hk.k != 0 && !hk.k.isNaN { strokeRubber([(hk.ax, hk.ay), (hk.x, hk.y - 4.5)], 1 / hk.rest.or1, hk.len * hk.rest.or1) }
        else { line(hk.ax, hk.ay, hk.x, hk.y - 4.5) }
      }
      hookLoop(hk.x, hk.y, hk.len <= 1)
    }
  }

  func drawStrings(_ t: Double) {
    guard on("drawStrings") else { return }
    ctx.lineCap = .round; ctx.lineJoin = .round
    for s in world.strings {
      if !s.alive || s.hand { continue }
      var pts = s.kind == .pulley ? ropeOver((world.ex(s.A), world.ey(s.A)), (world.ex(s.B), world.ey(s.B)), s.K, s.span > 1 ? s.K2 : nil, s.wrap)
        : world.stringPath(s, 16)
      var strain = 0.0
      for p in world.puppets where p.heavy && p.strain > 0 && p.strainS == s.id { strain = clamp(p.strain / 0.32, 0, 1) }
      if strain > 0 {
        // the last string of a heavy puppet shivers before it tears
        let a = pts[0], b = pts[pts.count - 1], L = M.hypot(b.x - a.x, b.y - a.y).or1, nx = -(b.y - a.y) / L, ny = (b.x - a.x) / L
        let n = Double(pts.count - 1)
        pts = pts.enumerated().map { k, q in
          let w = M.sin((Double(k) / n) * PI) * M.sin(t * 90 + Double(k)) * 1.8 * strain
          return (q.x + nx * w, q.y + ny * w)
        }
      }
      var wdt = 1.5 + strain * 0.6
      if s.elastic { strokeRubber(pts, world.stretch(s), s.len); continue }
      if s.hT != nil && !s.cable { strokeHardening(pts, world.grey(s), 1.5, 2, true); catchGlint(s, pts, t); continue }
      if s.cable { wdt = 2 }
      ctx.strokeStyle = s.cable ? COL.cable : COL.thread; ctx.lineWidth = wdt; poly(pts)
      catchGlint(s, pts, t)
    }
    drawLatches { self.world.strings[$0].alive }
  }
  /// a string that takes the weight: a short glint runs up it, from the load to where it hangs. One thin bright stroke,
  /// no glow; it shows where the weight went when a string catches a fall, or when the string beside it is cut
  func catchGlint(_ s: Str, _ pts: [P2], _ t: Double) {
    if reduced || s.kind == .pulley { return }
    let tt = world.taut(s)
    let m: TautMem
    if let had = tautMem[s.id] {
      m = had
      if !tt {
        if m.taut { m.slackT = t }
        m.taut = false
        // a real slack, not the tremble of a string at its full length
        if world.stretch(s) < 1 - 5 / s.len { m.deep = true }
      } else {
        if !m.taut && m.deep && t - m.slackT > 0.1 && t - m.g > 0.7 { m.g = t }
        m.taut = true; m.deep = false
      }
    } else { m = TautMem(taut: tt); tautMem[s.id] = m }
    let u = (t - m.g) / GLINT_T
    if u < 0 || u >= 1 { return }
    var cum = [0.0]
    for k in 1..<max(1, pts.count) { cum.append(cum[k - 1] + M.hypot(pts[k].x - pts[k - 1].x, pts[k].y - pts[k - 1].y)) }
    let total = cum[cum.count - 1]
    if total < 30 { return }
    let e = 1 - (1 - u) * (1 - u), c = (1 - e) * total, half = 9.0
    func at(_ d0: Double) -> P2 {
      let d = clamp(d0, 0, total)
      var k = 1
      while k < pts.count - 1 && cum[k] < d { k += 1 }
      let v = (d - cum[k - 1]) / (cum[k] - cum[k - 1]).or1z
      return (pts[k - 1].x + (pts[k].x - pts[k - 1].x) * v, pts[k - 1].y + (pts[k].y - pts[k - 1].y) * v)
    }
    let a = 0.85 * (1 - u * u), grey = s.cable || (s.hT != nil && c < world.grey(s) * total)
    ctx.strokeStyle = grey ? rgba(240, 240, 240, fixed(a, 3)) : rgba(255, 206, 198, fixed(a, 3))
    ctx.lineWidth = 1.1; ctx.lineCap = .round
    ctx.beginPath()
    for j in 0...4 {
      let q = at(c - half + (Double(j) / 4) * 2 * half)
      if j > 0 { ctx.lineTo(q.x, q.y) } else { ctx.moveTo(q.x, q.y) }
    }
    ctx.stroke()
  }
  /// an elastic is a red thread wound into a spring: as many coils as its rest length gives, whatever it is pulled to,
  /// packed close when it is slack, drawn out and a little narrower as it stretches. A coil seen a little from the side:
  /// its front strokes lean, its back turns round
  func springPts(_ pts: [P2], _ rest: Double, _ st: Double) -> [P2] {
    var cum = [0.0]
    for k in 1..<max(1, pts.count) { cum.append(cum[k - 1] + M.hypot(pts[k].x - pts[k - 1].x, pts[k].y - pts[k - 1].y)) }
    let L = cum[cum.count - 1]
    if !(L > 8) { return pts }
    let lead = M.min(4, L * 0.1), Lc = L - 2 * lead, n = M.max(3, M.round(rest / 10))
    let A = clamp(3.2 - (st - 1) * 1.4, 1.8, 3.2), B = M.min((Lc / n) * 0.2, 1.6), MM = Int(n) * 12
    var out: [P2] = [pts[0]]
    var k = 1
    for j in 0...MM {
      let th = (Double(j) / Double(MM)) * n * PI2, d = clamp(lead + (Double(j) / Double(MM)) * Lc + B * (M.cos(th) - 1), 0, L), w = A * M.sin(th)
      while k < pts.count - 1 && cum[k] < d { k += 1 }
      while k > 1 && cum[k - 1] > d { k -= 1 }
      let a = pts[k - 1], b = pts[k], seg = (cum[k] - cum[k - 1]).or1z, u = clamp((d - cum[k - 1]) / seg, 0, 1)
      let ux = (b.x - a.x) / seg, uy = (b.y - a.y) / seg
      out.append((a.x + (b.x - a.x) * u - uy * w, a.y + (b.y - a.y) * u + ux * w))
    }
    out.append(pts[pts.count - 1])
    return out
  }
  func strokeRubber(_ pts: [P2], _ st: Double, _ rest: Double, _ w: Double? = nil) {
    ctx.strokeStyle = COL.thread; ctx.lineWidth = (w ?? 0).or(1.4); ctx.lineCap = .round; ctx.lineJoin = .round
    poly(springPts(pts, rest, st))
  }
  func chainPts(_ c: Chain) -> [P2] { (0..<c.n).map { (c.x[$0], c.y[$0]) } }
  func polyLen(_ q: [P2]) -> Double {
    var L = 0.0
    for k in 1..<max(1, q.count) { L += M.hypot(q[k].x - q[k - 1].x, q[k].y - q[k - 1].y) }
    return L
  }
  /// a string turning to cable: grey from its fixed end to the front, red below it, a grey bead at the front
  func strokeHardening(_ pts: [P2], _ g: Double, _ wr: Double, _ wg: Double, _ bead: Bool) {
    var cum = [0.0]
    for k in 1..<max(1, pts.count) { cum.append(cum[k - 1] + M.hypot(pts[k].x - pts[k - 1].x, pts[k].y - pts[k - 1].y)) }
    let total = cum[cum.count - 1].or1z, at = g * total
    var k = 1
    while k < pts.count - 1 && cum[k] < at { k += 1 }
    let u = clamp((at - cum[k - 1]) / (cum[k] - cum[k - 1]).or1z, 0, 1)
    let m: P2 = (pts[k - 1].x + (pts[k].x - pts[k - 1].x) * u, pts[k - 1].y + (pts[k].y - pts[k - 1].y) * u)
    let grey = Array(pts[0..<k]) + [m], red = [m] + Array(pts[k...])
    ctx.lineCap = .round
    if g > 0.001 { ctx.strokeStyle = COL.cable; ctx.lineWidth = wg; poly(grey) }
    if g < 0.999 { ctx.strokeStyle = COL.thread; ctx.lineWidth = wr; poly(red) }
    if bead && g > 0.001 && g < 0.999 { ctx.fillStyle = COL.joint; ctx.beginPath(); ctx.arc(m.x, m.y, 2.3, 0, PI2); ctx.fill() }
  }
  /// a latch: a small grey ring where a cable is fastened; it opens when its plate is pressed
  func drawLatches(_ alive: (Int) -> Bool) {
    ctx.lineCap = .round
    for s in world.strings where s.latch != nil {
      let x = s.A.x, y = s.A.y, open = !alive(s.id)
      ctx.strokeStyle = COL.cable; ctx.lineWidth = 1.6
      ctx.beginPath()
      if open { ctx.arc(x, y, 4.2, -PI / 2 + 0.9, -PI / 2 + PI2 - 0.9) } else { ctx.arc(x, y, 4.2, 0, PI2) }
      ctx.stroke()
    }
  }
  func drawChains() {
    guard on("drawChains") else { return }
    ctx.lineCap = .round; ctx.lineJoin = .round
    for c in world.chains {
      ctx.globalAlpha = clamp(c.alpha, 0, 1)
      // a cut elastic recoils still wound
      if c.elastic { let q = chainPts(c); strokeRubber(q, 1, polyLen(q)); continue }
      ctx.strokeStyle = c.cable ? COL.cable : COL.thread; ctx.lineWidth = c.cable ? 2 : 1.5
      ctx.beginPath(); ctx.moveTo(c.x[0], c.y[0])
      for k in 1..<max(1, c.n) { ctx.lineTo(c.x[k], c.y[k]) }
      ctx.stroke()
    }
    ctx.globalAlpha = 1
  }
}

extension Double {
  /// JS `x || 1` for a difference that may be exactly 0
  @inline(__always) var or1z: Double { self != 0 && !isNaN ? self : 1 }
  /// JS `x || d` for a number
  @inline(__always) func or(_ d: Double) -> Double { self != 0 && !isNaN ? self : d }
}
