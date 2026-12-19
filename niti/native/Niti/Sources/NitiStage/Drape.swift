// Drape.swift — the house curtain: heavy red velvet over the stage (ui.js drape, drapeDims, makeHalf, placeHalf, fanHalf,
// pleatPush, stepHalf, stepDrape, drapeMesh, drawDrape2D, drawCurtain).
// Each half hangs from a row of carriers on a track, one at every turn of its pleats. Only the carrier at the leading
// edge is hauled. Going off, it runs into the next carrier and pushes it along, then the two push the third: the
// pleats gather into a tight pack at the edge that sweeps aside, taking up more cloth as it goes, while the rest of
// the half still hangs as it did. Coming on, the leading carrier drags the others out one by one by the cloth between
// them. Below every carrier the cloth hangs as a chain does, so the hem comes after the top and swings when it stops,
// and at the foot of the pack the pleats fan out a little, as heavy cloth does. The cloth between two carriers keeps
// its length: the closer they come, the deeper it folds.
// With the back on the GPU (bg) the host draws the cloth from `curtain` (ui.js DRAPE_VS/FS); without, it is drawn here
// on the stage's canvas, as ui.js does without WebGL. ui.js keeps the cloth in Float32Arrays: so does F32 here, so the
// same numbers come out.

import Foundation
import NitiCore
import NitiDraw

let DR_N = 24

/// a Float32Array: floats kept, doubles read and written (each write rounds to a float, as in JS)
final class F32 {
  var a: [Float]
  init(_ n: Int) { a = [Float](repeating: 0, count: n) }
  init(_ v: [Double]) { a = v.map { Float($0) } }
  @inline(__always) subscript(i: Int) -> Double {
    get { Double(a[i]) }
    set { a[i] = Float(newValue) }
  }
  var count: Int { a.count }
}

struct DrapeDims { let cw: Double, mid: Double, ov: Double, wd: Double, gm: Double, fab: Double }

/// a half of the curtain, in its own frame (the left one's): the carriers on the track and, below each, its pleat line
final class Half {
  let D: DrapeDims, n: Int
  let ph: F32, rest: F32, g: F32, lo: F32, cx: F32, cv: F32, x: F32, v: F32
  var end = 0.0
  init(D: DrapeDims, ph: [Double], rest: [Double]) {
    self.D = D; n = ph.count
    self.ph = F32(ph); self.rest = F32(rest)
    g = F32(n); lo = F32(n); cx = F32(n); cv = F32(n); x = F32(n * DR_N); v = F32(n * DR_N)
  }
}

/// the curtain as ui.js keeps it between frames
final class DrapeState {
  var L: Half? = nil, R: Half? = nil
  var last = -9.0, on = false
  var pe: Double? = nil
}

/// the curtain for one frame, for the host's GPU (ui.js drawDrapeGL: the uniforms of DRAPE_VS/FS and the two meshes)
public struct Curtain {
  /// its pixels, and pixels per CSS px (uPx)
  public var w = 1, h = 1, px = 1.0
  /// the screen in CSS px (uView)
  public var viewW = 1.0, viewH = 1.0
  /// the time (uT) and how lit the cloth is (uLit)
  public var t = 0.0, lit = 1.0
  /// the left half, then the right one
  public var halves: [CurtainHalf] = []
  public init() {}
}
public struct CurtainHalf {
  /// mirrored (the right half: uMir), its seed (uSeed), how many pleats it has (uWaves)
  public var mir = 0.0, seed = 0.0, waves = 0.0
  /// triangles, six floats a corner: x, y (CSS px, the half's own frame), where on the cloth (in pleats), how wide the
  /// pleat is there, where the leading edge is on this row, how much cloth the pleat holds (attributes a and b)
  public var verts: [Float] = []
}

extension Stage {
  /// a half for this screen. Its pleats are uneven, a broad one here and a run of narrow ones there; how much cloth a
  /// pleat holds is the same everywhere, so the narrow ones fold deeper and the broadest hang almost flat
  func drapeDims() -> DrapeDims {
    let mid = cw / 2, ov = 5.0, wd = mid + ov + 6, gm = 3.6
    return DrapeDims(cw: cw, mid: mid, ov: ov, wd: wd, gm: gm, fab: (wd / 6.8) * 0.675)
  }
  func makeHalf(_ seed: Double) -> Half {
    let D = drapeDims()
    // where on the cloth (in pleats) a point s of the closed half is: 0 just past the screen's edge, 1 the leading edge
    func at(_ s: Double) -> Double { s * 6.8 + 0.3 * M.sin(PI2 * (s * 1.3 + seed)) + 0.14 * M.sin(PI2 * (s * 3.1 + seed * 1.7)) }
    func sOf(_ p: Double) -> Double {
      var lo = -3.0, hi = 1.01
      for _ in 0..<40 { let m = (lo + hi) / 2; if at(m) < p { lo = m } else { hi = m } }
      return (lo + hi) / 2
    }
    // a carrier at every half pleat, counted back from the leading edge until well past the screen's edge
    let top = at(1), top2 = M.round(top * 2) / 2
    var ph: [Double] = [], rest: [Double] = []
    var j = 0
    while true {
      let x = -6 + sOf(top - Double(j) * 0.5) * D.wd
      ph.append(top2 - Double(j) * 0.5); rest.append(x)
      if x < -70 { break }
      j += 1
    }
    ph.reverse(); rest.reverse()
    let h = Half(D: D, ph: ph, rest: rest), n = h.n
    for j in 0..<(n - 1) {
      h.g[j] = rest[j + 1] - rest[j]
      // gathered tight, the front of a fold stays round and its back closes to a slit
      let front = (ph[j].truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) < 0.25
      h.lo[j] = M.min(h.g[j], D.gm * (front ? 1.45 : 0.55))
    }
    var pack = 0.0
    for j in 0..<(n - 1) { pack += h.lo[j] }
    h.end = -pack - 70
    return h
  }
  /// at rest for where its leading carrier is: closed, each carrier where it hangs; drawn aside, the pack holds the rest
  func placeHalf(_ h: Half, _ top: Double) {
    let n = h.n, N = DR_N
    var pk = top
    for j in stride(from: n - 1, through: 0, by: -1) {
      let c = M.min(h.rest[j], pk)
      h.cx[j] = c; h.cv[j] = 0
      for i in 0..<N { h.x[j * N + i] = c; h.v[j * N + i] = 0 }
      if j != 0 { pk = c - h.lo[j - 1] }
    }
    fanHalf(h)
  }
  /// across a row the cloth between two pleat lines can neither be squeezed thinner than a fold of velvet nor drawn out
  /// flatter than it is; toward the hem the pack spreads a little, as heavy cloth does
  func fanHalf(_ h: Half) {
    let n = h.n, N = DR_N, X = h.x, V = h.v
    for i in 1..<N {
      let yn = Double(i) / Double(N - 1), fan = 0.22 * pow(yn, 1.5)
      for j in stride(from: n - 2, through: 0, by: -1) {
        let a = j * N + i, b = a + N, g = h.g[j], lo = h.lo[j] + M.min(g - h.lo[j], 14) * fan, hi = g * (1.12 + 0.1 * yn)
        let d = X[b] - X[a]
        if d < lo { X[a] = X[b] - lo; if V[a] > V[b] { V[a] = V[b] } }
        else if d > hi { X[a] = X[b] - hi; if V[a] < V[b] { V[a] = V[b] } }
      }
    }
  }
  /// what a pleat does to its two carriers: gathered tight it pushes them apart (> 0), drawn out flat it pulls them
  /// together
  func pleatPush(_ d: Double, _ g: Double, _ lo: Double) -> Double {
    let c = 0.6 * g
    if d < c { let u = (c - d) / M.max(1, c - lo); return 2600 * u * u }
    if d > 0.97 * g { return -900 * (d - 0.97 * g) }
    return 0
  }
  /// settle: how much the carriers are drawn back to their places, as the stagehands even the cloth out once it is in
  func stepHalf(_ h: Half, _ top: Double, _ dt: Double, _ w2: Double, _ settle: Double) {
    let n = h.n, D = h.D, N = DR_N, X = h.x, V = h.v, lim = D.mid + D.ov, L = n - 1
    let sub = max(1, Int(M.ceil(dt / 0.004))), hs = dt / Double(sub)
    for k in 0..<sub {
      // the leading carrier goes where the line hauls it
      let nx = h.cx[L] + (top - h.cx[L]) / Double(sub - k)
      h.cv[L] = hs > 0 ? (nx - h.cx[L]) / hs : 0; h.cx[L] = nx
      // the others roll on the track and slow by themselves; their pleats push and pull them
      for j in stride(from: L - 1, through: 0, by: -1) {
        var a = -6 * h.cv[j] - pleatPush(h.cx[j + 1] - h.cx[j], h.g[j], h.lo[j])
        if j != 0 { a += pleatPush(h.cx[j] - h.cx[j - 1], h.g[j - 1], h.lo[j - 1]) }
        if settle > 0 {
          a += settle * 70 * (h.cx[j + 1] - h.cx[j] - h.g[j])
          if j != 0 { a -= settle * 70 * (h.cx[j] - h.cx[j - 1] - h.g[j - 1]) }
        }
        h.cv[j] += a * hs
      }
      for j in stride(from: L - 1, through: 0, by: -1) {
        h.cx[j] += h.cv[j] * hs
        let d = h.cx[j + 1] - h.cx[j], g = h.g[j]
        if d < h.lo[j] { h.cx[j] = h.cx[j + 1] - h.lo[j]; if h.cv[j] > h.cv[j + 1] { h.cv[j] = h.cv[j + 1] } }
        else if d > g * 1.1 { h.cx[j] = h.cx[j + 1] - g * 1.1; if h.cv[j] < h.cv[j + 1] { h.cv[j] = h.cv[j + 1] } }
      }
      // below its carrier each pleat line hangs as a chain: each bit pulled toward its neighbours by the weight it
      // carries, the air damps it; the halves meet in the middle and cannot pass each other
      for j in 0..<n {
        let o = j * N
        X[o] = h.cx[j]; V[o] = h.cv[j]
        for i in 1..<N {
          let p = o + i, up = Double(N - i), dn = N - i - 1, dd = Double(dn)
          let a = w2 * Double(N - 1) * (up * (X[p - 1] - X[p]) - (dn != 0 ? dd * (X[p] - X[p + 1]) : 0)) - 2.4 * V[p]
            + 26 * (V[p - 1] - V[p] + (dn != 0 ? V[p + 1] - V[p] : 0))
          V[p] += a * hs
        }
        for i in 1..<N {
          let p = o + i
          X[p] += V[p] * hs
          if X[p] > lim { X[p] = lim; if V[p] > 0 { V[p] *= -0.15 } }
        }
      }
      fanHalf(h)
    }
  }
  /// e: 0 closed, 1 open. Returns false once the curtain has left the stage
  func stepDrape(_ e: Double, _ t: Double) -> Bool {
    let dt = clamp(t - drape.last, 0, 0.05), D = drapeDims()
    // the line is hauled hand over hand: the cloth goes in a few long pulls, not at one even speed
    func haul(_ k: Double) -> Double { k - 0.2 * M.sin(PI2 * 3 * k) / (PI2 * 3) }
    func at(_ h: Half, _ k: Double) -> Double { D.mid + D.ov + (h.end - (D.mid + D.ov)) * haul(clamp(k, 0, 1)) }
    let k = e * e * (3 - 2 * e)
    if drape.L == nil || t - drape.last > 0.15 || drape.L!.D.cw != cw {
      drape.L = makeHalf(0.11); drape.R = makeHalf(0.37); drape.pe = nil
      placeHalf(drape.L!, at(drape.L!, k)); placeHalf(drape.R!, at(drape.R!, k - 0.012))
    }
    drape.last = t
    // closed or closing in, the cloth is evened out; drawn aside, it stays as it gathered
    let pe = drape.pe ?? e
    drape.pe = e
    let settle = e <= 0.001 ? 1 : e < pe - 1e-6 ? 1 - clamp(e / 0.25, 0, 1) : 0
    stepHalf(drape.L!, at(drape.L!, k), dt, 15, settle)
    // the other half is a little heavier and a moment late: the two never move as one
    stepHalf(drape.R!, at(drape.R!, k - 0.012), dt, 13, settle)
    for h in [drape.L!, drape.R!] { for p in 0..<h.x.count where h.x[p] > -30 { return true } }
    return false
  }
  /// the cloth of a half as triangles: a band for each pleat, one more for the cloth past the outermost carrier, and
  /// the shadow past the leading edge
  func drapeMesh(_ h: Half) -> [Float] {
    let n = h.n, D = h.D, N = DR_N, X = h.x, lead = (n - 1) * N
    var d: [Float] = []
    d.reserveCapacity((n + 1) * (N - 1) * 36)
    let fab = Float(D.fab), ph = h.ph, g0 = D.wd / 13.6, out0 = ph[0] - 30 / g0
    // one corner of band k on row r, on its outer side or its leading side
    func corner(_ k: Int, _ r: Int, _ right: Int) {
      let lx = X[lead + r]
      var x: Double, p: Double, g: Double
      if k < 0 { x = right != 0 ? X[r] : X[r] - 60; p = right != 0 ? ph[0] : out0; g = g0 }
      else if k < n - 1 { let xa = X[k * N + r], xb = X[(k + 1) * N + r]; x = right != 0 ? xb : xa; p = ph[k + right]; g = xb - xa }
      else { x = right != 0 ? lx + 26 : lx; p = ph[k]; g = g0 }
      d.append(Float(x)); d.append(Float(-4 + (Double(r) / Double(N - 1)) * (ch + 8))); d.append(Float(p))
      d.append(Float(g)); d.append(Float(lx)); d.append(fab)
    }
    for k in -1..<n {
      for i in 0..<(N - 1) {
        corner(k, i, 0); corner(k, i, 1); corner(k, i + 1, 0)
        corner(k, i + 1, 0); corner(k, i, 1); corner(k, i + 1, 1)
      }
    }
    return d
  }
  /// ui.js drawDrapeGL: the curtain for the host to draw (kept in `curtain`)
  func drawDrapeGL(_ lit: Double) {
    let q = M.min(2, dpr)
    var c = Curtain()
    c.w = max(1, Int(M.round(cw * q))); c.h = max(1, Int(M.round(ch * q)))
    c.viewW = cw; c.viewH = ch; c.px = Double(c.w) / cw; c.t = reduced ? 0 : clock
    c.lit = lit
    for (side, h) in [drape.L!, drape.R!].enumerated() {
      c.halves.append(CurtainHalf(mir: Double(side), seed: side != 0 ? 0.37 : 0.11, waves: h.ph[h.n - 1], verts: drapeMesh(h)))
    }
    curtain = c
  }
  /// without the GPU: the same cloth on the stage's canvas, each pleat a band shaded from its back fold to its front
  func drawDrape2D(_ lit: Double) {
    let N = DR_N
    func yAt(_ i: Int) -> Double { -4 + (Double(i) / Double(N - 1)) * (ch + 8) }
    ctx.save(); ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = .sourceOver
    func red(_ l: Double) -> Paint { rgb(M.round(clamp(196 * l, 0, 255)), M.round(clamp(18 * l, 0, 255)), M.round(clamp(16 * l, 0, 255))) }
    for (side, h) in [drape.L!, drape.R!].enumerated() {
      let X = h.x, n = h.n, lead = (n - 1) * N
      func sx(_ x: Double) -> Double { side != 0 ? cw - x : x }
      // the shadow past the leading edge
      let mi = Int(Double(N) * 0.6), le = X[lead + mi]
      let sh = ctx.createLinearGradient(sx(le), 0, sx(le + 26), 0)
      sh.addColorStop(0, rgba(0, 0, 0, fixed(0.5 * lit, 3))); sh.addColorStop(1, rgba(0, 0, 0, 0))
      ctx.fillStyle = .gradient(sh); ctx.beginPath()
      for i in 0..<N { ctx.lineTo(sx(X[lead + i]), yAt(i)) }
      for i in stride(from: N - 1, through: 0, by: -1) { ctx.lineTo(sx(X[lead + i] + 26), yAt(i)) }
      ctx.fill()
      for k in -1..<(n - 1) {
        ctx.beginPath()
        for i in 0..<N { let x = k < 0 ? X[i] - 60 : X[k * N + i]; ctx.lineTo(sx(x), yAt(i)) }
        for i in stride(from: N - 1, through: 0, by: -1) { ctx.lineTo(sx(X[(k + 1) * N + i]), yAt(i)) }
        ctx.closePath()
        let x0 = k < 0 ? X[mi] - 60 : X[k * N + mi], x1 = X[(k + 1) * N + mi]
        let tight = k < 0 ? 0 : clamp(1 - (x1 - x0) / h.g[k], 0, 1)
        let hi = (0.62 + 0.2 * tight) * lit, lo = (0.2 - 0.12 * tight) * lit, front = (k & 1) == 0
        let gr = ctx.createLinearGradient(sx(x0), 0, sx(x1), 0)
        gr.addColorStop(0, red(front ? lo : hi)); gr.addColorStop(0.5, red(front ? hi * 0.95 : hi * 0.75)); gr.addColorStop(1, red(front ? hi : lo))
        ctx.fillStyle = .gradient(gr); ctx.fill()
      }
      // dark up in the flies, warm footlight at the hem, and the dark line of the leading edge
      ctx.beginPath()
      for i in 0..<N { ctx.lineTo(sx(X[i] - 60), yAt(i)) }
      for i in stride(from: N - 1, through: 0, by: -1) { ctx.lineTo(sx(X[lead + i]), yAt(i)) }
      ctx.closePath()
      let v = ctx.createLinearGradient(0, 0, 0, ch)
      v.addColorStop(0, "rgba(0,0,0,0.66)"); v.addColorStop(0.35, "rgba(0,0,0,0.2)"); v.addColorStop(0.8, "rgba(0,0,0,0)")
      v.addColorStop(1, "rgba(40,6,4,0)")
      ctx.fillStyle = .gradient(v); ctx.fill()
      ctx.strokeStyle = "rgba(0,0,0,0.55)"; ctx.lineWidth = 1.2; ctx.beginPath()
      for i in 0..<N { ctx.lineTo(sx(X[lead + i]), yAt(i)) }
      ctx.stroke()
    }
    ctx.restore()
  }
  /// what the curtain is asked for this frame (0 closed, 1 open), and how lit it is; nobody asking: it opens and leaves
  func drawCurtain(_ t: Double) {
    curtain = nil
    guard on("drawCurtain") else { return }
    let want = drapeWant, lit = drapeLit
    drapeWant = nil
    if want == nil && !drape.on { return }
    drape.on = stepDrape(want ?? 1, t) || want != nil
    if !drape.on { drape.L = nil; return }
    if bg { drawDrapeGL(lit) } else { drawDrape2D(lit) }
  }
}
