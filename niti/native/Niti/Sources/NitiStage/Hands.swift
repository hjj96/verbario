// Hands.swift — what the bar carries (ui.js carriage … drawYank: wheels, carriages, shears, the carriage in hand, the
// tracks of moving ledges, the vaga that is jerked) and the puppeteer's glove (G3 … drawPullHand).

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  // a carriage: a grey block with round corners, in the current fill
  func carriage(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    ctx.beginPath(); ctx.moveTo(x + 3, y); ctx.lineTo(x + w - 3, y); ctx.quadraticCurveTo(x + w, y, x + w, y + 3); ctx.lineTo(x + w, y + h - 3)
    ctx.quadraticCurveTo(x + w, y + h, x + w - 3, y + h); ctx.lineTo(x + 3, y + h); ctx.quadraticCurveTo(x, y + h, x, y + h - 3); ctx.lineTo(x, y + 3)
    ctx.quadraticCurveTo(x, y, x + 3, y); ctx.fill()
  }
  // the puppeteer's machinery: carriages riding the bar, wheels turning
  func drawRigs(_ t: Double) {
    guard on("drawRigs") else { return }
    let rigs = world.rigs
    if rigs.isEmpty { return }
    for (ri, rig) in rigs.enumerated() {
      let p = rigPos(rig, world.rigT(ri, t))
      if rig.def["hand"].truthy { drawHand(rig, ri, p, t, false); continue }
      if rig.t == "car" { drawCar(rig, ri, p); continue }
      if rig.t == "yank" { drawYank(rig, ri, p, t); continue }
      let cx = rig.cx ?? .nan, cy = rig.cy ?? .nan, r = rig.r ?? .nan
      if rig.t == "snip" {
        // shears: they hang on a thin rod from the bar, as everything hung from it does; the half behind is drawn here,
        // under the strings, and the half in front over them (drawSnipsFront), so the thread runs between the blades
        ctx.lineCap = .round; ctx.lineJoin = .round
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(cx, BAR_Y, cx, cy - 3.6)
        snipHalf(rig, ri, p, -1)
        continue
      }
      if rig.plat {
        // a seat on a wheel: the faint circle it goes round (rails and posts of other moving ledges are drawn under them)
        if rig.t == "wheel" { ctx.strokeStyle = COL.faint; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(cx, cy, r, 0, PI2); ctx.stroke() }
        continue
      }
      if rig.t == "wheel" {
        // a wheel on a post from the bar: a thick grey rim on three spokes, a lighter hub with a dark axle
        ctx.lineCap = .round
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(cx, BAR_Y, cx, cy)
        ctx.strokeStyle = litAt(cx, cy); ctx.lineWidth = 5
        ctx.beginPath(); ctx.arc(cx, cy, r, 0, PI2); ctx.stroke()
        ctx.lineWidth = 3.5
        for k in 0..<3 { let a = p.2 + (Double(k) * PI2) / 3; line(cx, cy, cx + M.cos(a) * r, cy + M.sin(a) * r) }
        ctx.fillStyle = COL.cable; ctx.beginPath(); ctx.arc(cx, cy, 5.5, 0, PI2); ctx.fill()
        ctx.fillStyle = COL.faint; ctx.beginPath(); ctx.arc(cx, cy, 1.8, 0, PI2); ctx.fill()
      } else {
        // a carriage: a grey block riding its track, the stretch of bar it travels
        let w = 26.0, h = 8.0, x = p.0 - w / 2, y = p.1 - h / 2
        let x0 = rig.x0 ?? .nan, x1 = rig.x1 ?? .nan
        ctx.lineCap = .round; ctx.strokeStyle = COL.bar; ctx.lineWidth = 3
        line(M.min(x0, x1) - w / 2, p.1, M.max(x0, x1) + w / 2, p.1)
        ctx.fillStyle = litAt(p.0, p.1); carriage(x, y, w, h)
      }
    }
  }
  // a carriage in hand: a grey carriage on its stretch of bar, the marks it clicks into under the bar, and a white ring
  // hanging from it on a short cord: lead the ring and the carriage follows at its own pace
  func drawCar(_ rig: Rig, _ ri: Int, _ p: (Double, Double, Double)) {
    ctx.lineCap = .round
    let marks = rig.notches ?? [rig.x0 ?? .nan], lo = jsMin(marks), hi = jsMax(marks), y = p.1
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(lo - 13, y, hi + 13, y)
    // the marks it clicks into: grey studs on its track; it covers the one it stands at
    ctx.fillStyle = COL.thing
    for n in marks { ctx.beginPath(); ctx.arc(n, y, 2.4, 0, PI2); ctx.fill() }
    let w = 26.0, h = 8.0
    ctx.fillStyle = litAt(p.0, y); carriage(p.0 - w / 2, y - h / 2, w, h)
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(p.0, y + 4, p.0, y + CAR_RING - 6.5)
    let gb = grabs.first { $0.g.car == ri }?.g
    if let gb = gb {
      ctx.fillStyle = rgba(242, 238, 236, 0.14); ctx.beginPath(); ctx.arc(p.0, y + CAR_RING, 13, 0, PI2); ctx.fill()
      ctx.save(); ctx.setLineDash([2, 4]); ctx.strokeStyle = rgba(242, 238, 236, 0.35); ctx.lineWidth = 1.1; line(p.0, y + CAR_RING, gb.fx, y + CAR_RING); ctx.restore()
    }
    if gb == nil { ringPing(p.0, y + CAR_RING, usedRigs.contains(ri), Double(ri) * 1.1 + 0.8) }
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(p.0, y + CAR_RING, 6.5, 0, PI2); ctx.stroke()
  }
  // what carries a moving ledge, drawn under it: a rail a door rolls along, a post that lifts a lift, a slot a wall
  // slides in
  func drawMoverTracks() {
    guard on("drawMoverTracks") else { return }
    for m in world.movers {
      let rig = world.rigs[m.rig]
      if rig.t != "slide" && rig.t != "line" { continue }
      let yA = rig.y0 ?? rig.y ?? BAR_Y, yB = rig.y1 ?? yA
      let E0 = (rig.x0 ?? .nan, yA), E1 = (rig.x1 ?? rig.x0 ?? .nan, yB), pl = world.platforms[m.pl]
      func at(_ E: (Double, Double)) -> [Double] { [m.x1 + E.0 - m.a0.x, m.y1 + E.1 - m.a0.y, m.x2 + E.0 - m.a0.x, m.y2 + E.1 - m.a0.y] }
      let A = at(E0), B = at(E1), flat = M.abs(pl.x2 - pl.x1) >= M.abs(pl.y2 - pl.y1), across = M.abs(E1.0 - E0.0) >= M.abs(E1.1 - E0.1)
      ctx.lineCap = .round
      if flat && across {
        // a rail under the ledge, its whole way long, and two short legs from the ledge down onto it
        let yr = M.max(A[1], A[3]) + 10, xl = jsMin([A[0], A[2], B[0], B[2]]), xr = jsMax([A[0], A[2], B[0], B[2]])
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(xl, yr, xr, yr)
        ctx.lineWidth = 2; line(xl, yr - 3.5, xl, yr + 3.5); line(xr, yr - 3.5, xr, yr + 3.5)
        ctx.strokeStyle = COL.thing; ctx.lineWidth = 3
        for f in [0.18, 0.82] { let x = pl.x1 + (pl.x2 - pl.x1) * f, y = pl.y1 + (pl.y2 - pl.y1) * f; line(x, y + 4, x, yr - 1) }
      } else if flat {
        // a lift: a post under it that slides out of a sleeve standing below its lowest place
        let cx = (pl.x1 + pl.x2) / 2, cy = (pl.y1 + pl.y2) / 2, base = jsMax([A[1], A[3], B[1], B[3]]) + 34
        ctx.strokeStyle = COL.thing; ctx.lineWidth = 3; line(cx, cy + 4, cx, base - 24)
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 8; line(cx, base - 24, cx, base)
        ctx.lineWidth = 3; line(cx - 13, base, cx + 13, base)
      } else {
        // a wall that slides: the dark slot it runs in, behind it
        let xs = (pl.x1 + pl.x2) / 2, top = jsMin([A[1], A[3], B[1], B[3]]), bot = jsMax([A[1], A[3], B[1], B[3]])
        ctx.strokeStyle = COL.faint; ctx.lineWidth = 3; line(xs, top, xs, bot)
      }
    }
  }
  // a vaga that is jerked from above: a grey control bar on a grey cable that runs the way it is jerked and fades into
  // the dark, like the puppeteer's forearm; a moment before each jerk the cable tightens and the vaga shivers
  func drawYank(_ rig: Rig, _ ri: Int, _ p: (Double, Double, Double), _ t: Double) {
    var half = 16.0
    for s in world.strings where s.rig == ri { half = M.max(half, M.abs(s.rdx.or(0)) + 7) }
    let T = rig.T.or(2.4), rt = world.rigT(ri, t), tau = fmod(fmod(rt / T + rig.ph.or(0), 1) + 1, 1) * T
    // the last moment before a jerk: the lamp on the sleeve brightens and the vaga shivers
    let t0 = ri < world.rigT0.count ? world.rigT0[ri] : .nan
    let pre = t0 == .infinity ? 0 : clamp((tau - (T - 0.6)) / 0.6, 0, 1), jerk = tau < 0.2 ? 1 - tau / 0.2 : 0
    let x = p.0 + (pre > 0.4 && !reduced ? M.sin(t * 95) * 0.9 * (pre - 0.4) / 0.6 : 0), y = p.1
    let sl = yankSleeve(rig), ux = sl.2 - sl.0, uy = sl.3 - sl.1, ls = M.hypot(ux, uy).or1
    ctx.lineCap = .round
    // the bracket that hangs the sleeve from the bar
    if sl.3 > BAR_Y + 3 { ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(sl.2, BAR_Y, sl.2, sl.3) }
    // the rod from the vaga up into the sleeve, then the sleeve over it, a lighter collar at its mouth
    ctx.strokeStyle = COL.light; ctx.lineWidth = 2.6; line(x, y - 7, sl.0 + (ux / ls) * 6, sl.1 + (uy / ls) * 6)
    ctx.strokeStyle = litAt((sl.0 + sl.2) / 2, (sl.1 + sl.3) / 2); ctx.lineWidth = 10; line(sl.0, sl.1, sl.2, sl.3)
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 3; line(sl.0 - (uy / ls) * 5, sl.1 + (ux / ls) * 5, sl.0 + (uy / ls) * 5, sl.1 - (ux / ls) * 5)
    // the lamp: dark between jerks, brightening as the next one comes, white at the jerk
    let lx = sl.0 + (ux / ls) * M.min(ls - 4, 10), ly = sl.1 + (uy / ls) * M.min(ls - 4, 10), lv = M.max(pre * pre, jerk)
    ctx.fillStyle = rgba(255, 255, 255, fixed(0.12 + 0.85 * lv, 3)); ctx.beginPath(); ctx.arc(lx, ly, 2.4, 0, PI2); ctx.fill()
    if lv > 0.5 { ctx.fillStyle = rgba(255, 255, 255, fixed(0.25 * (lv - 0.5) * 2, 3)); ctx.beginPath(); ctx.arc(lx, ly, 6, 0, PI2); ctx.fill() }
    // the bar and a short cross-piece, like a puppeteer's control
    ctx.strokeStyle = litAt(x, y); ctx.lineWidth = 5; line(x - half, y, x + half, y)
    ctx.lineWidth = 4; line(x, y - 7, x, y + 7)
  }
}

/// Math.min / Math.max of a list, as JS has them: a NaN anywhere makes NaN, nothing at all is ±Infinity
func jsMin(_ v: [Double]) -> Double { var m = Double.infinity; for x in v { m = M.min(m, x) }; return m }
func jsMax(_ v: [Double]) -> Double { var m = -Double.infinity; for x in v { m = M.max(m, x) }; return m }

// ---------- the puppeteer's glove ----------
// One glove wherever the puppeteer is seen: an ivory dress glove on a black sleeve, as in a black theatre. It is a small
// skeleton in three dimensions drawn flat: every phalanx a tapered capsule whose outline is its shadow on the screen,
// toned by how far its back turns to the light, with a darker crescent on its far side. The fingers bend at their three
// joints in depth, so a closing hand foreshortens and darkens as a real one does, and they grow out of the row of
// knuckles that ends the back of the hand. The thumb is all of a piece from the wrist, behind the back of the hand.
// Hand space: x right, y down, z towards us. A right hand seen from its back: the fingers point +y, the thumb is on the
// +x side, the palm faces -z.
typealias V3 = [Double]

/// V8's Math.hypot of three numbers: normalised by the largest, the squares Kahan-summed
func hypot3(_ a: Double, _ b: Double, _ c: Double) -> Double {
  let v = [a, b, c]
  var nan = false, mx = 0.0, ab = [0.0, 0.0, 0.0]
  for i in 0..<3 { if v[i].isNaN { nan = true } else { let x = Swift.abs(v[i]); ab[i] = x; if x > mx { mx = x } } }
  if mx == .infinity { return .infinity }
  if nan { return .nan }
  if mx == 0 { return 0 }
  var sum = 0.0, comp = 0.0
  for i in 0..<3 { let n = ab[i] / mx, summand = n * n - comp, pre = sum + summand; comp = (pre - sum) - summand; sum = pre }
  return sum.squareRoot() * mx
}

enum G3 {
  static func add(_ a: V3, _ b: V3) -> V3 { [a[0] + b[0], a[1] + b[1], a[2] + b[2]] }
  static func sub(_ a: V3, _ b: V3) -> V3 { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
  static func mul(_ a: V3, _ k: Double) -> V3 { [a[0] * k, a[1] * k, a[2] * k] }
  static func dot(_ a: V3, _ b: V3) -> Double { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
  static func norm(_ a: V3) -> V3 { let l = hypot3(a[0], a[1], a[2]).or1; return [a[0] / l, a[1] / l, a[2] / l] }
  static func rx(_ p: V3, _ a: Double) -> V3 { let c = M.cos(a), s = M.sin(a); return [p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c] }
  static func rz(_ p: V3, _ a: Double) -> V3 { let c = M.cos(a), s = M.sin(a); return [p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2]] }
  static let D = PI / 180
  // the four fingers, index to little: the knuckle, the three phalanges, the radii from the knuckle to the tip, and how far
  // each fans out from the middle of the hand when the hand opens
  struct Finger { let at: V3, len: [Double], r: [Double], sp: Double }
  static let FING = [
    Finger(at: [5.5, 16.2, 0.7], len: [7.6, 4.6, 3.6], r: [2.25, 2.05, 1.9, 1.66], sp: -11),
    Finger(at: [1.85, 17.0, 1.1], len: [8.3, 5.2, 3.9], r: [2.35, 2.15, 2.0, 1.76], sp: -3),
    Finger(at: [-1.85, 16.5, 0.9], len: [7.8, 4.9, 3.7], r: [2.2, 2.0, 1.86, 1.64], sp: 5),
    Finger(at: [-5.2, 15.0, 0.3], len: [6.2, 3.9, 3.3], r: [1.95, 1.8, 1.68, 1.5], sp: 13),
  ]
  // the thumb: its root by the wrist, under the edge of the back of the hand, its long bone and its two short broad ones
  // with a round end; the radii from the root to the tip
  static let THUMB = (at: [3.8, 2.6, -1.6] as V3, len: [8.0, 5.6, 4.4], r: [2.5, 2.65, 2.4, 2.05])
  // the directions of its three bones, open (out from the index finger and a little in front of the palm, the end bent
  // in a little) and shut (its knuckle out at the side of the fist, round the bar and under it towards the fingers)
  static let TH_OPEN = [[0.62, 0.74, -0.25], [0.42, 0.85, -0.3], [0.12, 0.95, -0.3]].map(norm)
  static let TH_SHUT = [[0.5, 0.8, -0.33], [0.05, 0.72, -0.69], [-0.35, 0.86, 0.36]].map(norm)
  // the side of the thumb that we see: its nail side turns out from the hand as much as towards us
  static let TH_OUT: V3 = [0.8, -0.1, 0.6]
  // the angles of the knuckle, middle and end joints of a finger closed in a fist
  static let CURL = [66.0, 92, 56]
  struct Chain { var pts: [V3]; var backs: [V3] }
  static func finger(_ f: Finger, _ c: Double, _ spread: Double) -> Chain {
    let u = norm(rz([0, 1, 0], f.sp * D * (0.3 + 0.7 * spread)))
    let n: V3 = [0, 0, -1]
    // a closing finger: the middle joint leads, the knuckle and the end joint follow; a relaxed one is never quite straight
    let th = [CURL[0] * D * M.min(1, c * 1.04) + 7 * D * (1 - c), CURL[1] * D * c + 13 * D * (1 - c), CURL[2] * D * pow(c, 1.3) + 8 * D * (1 - c)]
    var pts = [f.at], backs: [V3] = []
    var T = 0.0
    for k in 0..<3 {
      T += th[k]
      let d = add(mul(u, M.cos(T)), mul(n, M.sin(T)))
      pts.append(add(pts[k], mul(d, f.len[k])))
      backs.append(add(mul(n, -M.cos(T)), mul(u, M.sin(T))))
    }
    return Chain(pts: pts, backs: backs)
  }
  // the thumb from open (t = 0) to shut (1): each bone turns from the one pose to the other, the end ones a little later
  static func thumbFree(_ t: Double) -> Chain {
    let ds = (0..<3).map { k -> V3 in
      let u = M.max(0, M.min(1, t * 1.15 - Double(k) * 0.075))
      return norm(add(mul(TH_OPEN[k], 1 - u), mul(TH_SHUT[k], u)))
    }
    var pts = [THUMB.at]
    for k in 0..<3 { pts.append(add(pts[k], mul(ds[k], THUMB.len[k]))) }
    return Chain(pts: pts, backs: ds.map { d in norm(sub(TH_OUT, mul(d, dot(TH_OUT, d)))) })
  }
  // where a bar of radius rb lies in the closed middle finger: on the bisector of its middle joint, touching both phalanges
  static func gripCentre(_ fingers: [Chain], _ rb: Double) -> V3 {
    let P = fingers[1].pts, r = FING[1].r[1]
    let a = norm(sub(P[0], P[1])), b = norm(sub(P[2], P[1]))
    let bis = norm(add(a, b)), half = acos(M.max(-1, M.min(1, dot(a, b)))) / 2
    return add(P[1], mul(bis, (rb + r) / M.sin(half)))
  }
  struct Hand { var fingers: [Chain]; var thumb: Chain; var pivot: V3 }
  struct Opts { var c: [Double]; var spread = 0.0; var bar: Double? = nil; var lift = 0.0; var thumb = 0.0; var tilt = 0.0 }
  // a hand: the curl of each finger (index to little), how far they fan out, and the thumb. On a bar (o.bar = its radius)
  // the thumb goes round the bar (lift 0) or lets go of it and comes open (1); otherwise it comes in with o.thumb (0 out
  // to the side .. 1 shut)
  static func hand(_ o: Opts) -> Hand {
    let fingers = FING.enumerated().map { i, f in finger(f, o.c[i], o.spread.or(0)) }
    var out = Hand(fingers: fingers, thumb: Chain(pts: [], backs: []), pivot: [0, 0, 0])
    let tilt = o.tilt.or(0)
    if let bar = o.bar {
      // the bar lies where the closed middle finger would hold it, whatever the fingers are doing just now
      var C = gripCentre(FING.map { f in finger(f, 1, o.spread.or(0)) }, bar)
      C[0] = 0.6
      out.pivot = rx(C, tilt)
      // the thumb goes round the bar, down the side of the fist; lifted (o.lift up to 1) it lets go and comes open
      out.thumb = thumbFree(1 - o.lift.or(0))
    } else { out.thumb = thumbFree(o.thumb.or(0)) }
    return out
  }
}

let GLOVE_LIT: [Double] = [236, 231, 222], GLOVE_DARK: [Double] = [100, 95, 88]
func gloveTone(_ k: Double) -> Paint {
  let u = clamp(k, 0, 1)
  return rgb(M.round(GLOVE_DARK[0] + (GLOVE_LIT[0] - GLOVE_DARK[0]) * u), M.round(GLOVE_DARK[1] + (GLOVE_LIT[1] - GLOVE_DARK[1]) * u),
             M.round(GLOVE_DARK[2] + (GLOVE_LIT[2] - GLOVE_DARK[2]) * u))
}
// the light on the stage comes from above, a little from the left and from the front; in the screen, the side of a limb
// that faces it lies up and to the left
let GLOVE_LIGHT = G3.norm([-0.25, -0.62, 0.74])
// game units to a unit of the glove's skeleton, on the stage
let GS = 1.32
let DEG = PI / 180
// how much light the front of a forearm takes: it leans away from us by lean and is turned by fa in the screen
func armTone(_ fa: Double, _ lean: Double) -> Double { 0.5 + 0.6 * G3.dot(G3.rz([0, M.sin(lean), M.cos(lean)], fa), GLOVE_LIGHT) }

/// a glove laid out on the screen: its parts with depth and tone, the back of the hand, the thumb, the wrist
struct GPart { let kind: String, fi: Int, k: Int, a: V3, b: V3, ra: Double, rb: Double, z: Double, tone: Double }
struct GKnuckle { let c: V3, r: Double }
struct GWeb { let m: V3, w: V3, k: V3, kc: V3 }
struct GBack { let kn: [GKnuckle], axis: [Double], tone: Double, s: Double, web: GWeb, wrist: [V3], sides: [V3], stitches: [[V3]] }
struct GThumb { let pts: [V3], r: [Double], tone: Double }
struct GLayout { let parts: [GPart], back: GBack, thumb: GThumb, wrist: V3, s: Double }
struct GPlace { var x: Double, y: Double, s: Double, tilt = 0.0, ang = 0.0, mirror = false }
/// how a glove holds a bar: the curl of each finger, the tilt of the hand towards us, the thumb, the forearm's turn fa in
/// the screen and its lean away from us, how far the fingers fan out
struct GPose { var c: [Double], tilt: Double, thumb: Double, lean: Double? = nil, fa = 0.0, spread: Double? = nil }
/// the cuff of the glove and the black sleeve that goes into it (ui.js gloveArm)
struct GloveArm {
  let w: V3, f: [Double], s: Double, e: Double, tone: Double
  let n: [Double], rot: Double, R0: Double, R1: Double, Lc: Double, top: [Double], end: [Double], Rs: Double, Rt: Double
  var tie: [Double] { [w[0] + f[0] * Lc * 0.5, w[1] + f[1] * Lc * 0.5] }
}
/// the hand on the stage as it is at some time: where its bar is, and the glove laid out round it
struct StageHand { let x: Double, y: Double, a: Double, m: Master?, dt: Double, L: GLayout, arm: GloveArm }

extension Stage {
  // a tapered capsule from (x1, y1), r1 thick, to (x2, y2), r2 thick: its outline runs along the common tangents
  func gloveCapsule(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ r1: Double, _ r2: Double) {
    let dx = x2 - x1, dy = y2 - y1, L = M.hypot(dx, dy)
    ctx.beginPath()
    if L < M.abs(r1 - r2) + 0.01 { let big = r1 > r2; ctx.arc(big ? x1 : x2, big ? y1 : y2, M.max(r1, r2), 0, PI2); ctx.fill(); return }
    let a = M.atan2(dy, dx), h = PI / 2 + asin(clamp((r1 - r2) / L, -1, 1))
    ctx.arc(x1, y1, r1, a + h, a - h); ctx.arc(x2, y2, r2, a - h, a + h); ctx.closePath(); ctx.fill()
  }
  // lay a hand out on the screen: tilted towards us by o.tilt, mirrored into a left hand if o.mirror, then turned about its
  // pivot (the bar it holds) by o.ang in the screen, at (o.x, o.y), o.s to a unit. Its parts come out with depth and tone
  func gloveLayout(_ m: G3.Hand, _ o: GPlace) -> GLayout {
    let mx: Double = o.mirror ? -1 : 1, tilt = o.tilt.or(0), ang = o.ang.or(0)
    func T(_ p: V3) -> V3 { var q = G3.sub(G3.rx(p, tilt), m.pivot); q[0] *= mx; return G3.rz(q, ang) }
    func place(_ p: V3) -> V3 { let q = T(p); return [o.x + q[0] * o.s, o.y + q[1] * o.s, q[2] * o.s] }
    func dirOf(_ d: V3) -> V3 { var q = G3.rx(d, tilt); q[0] *= mx; return G3.rz(q, ang) }
    func shade(_ n: V3) -> Double { 0.5 + 0.6 * G3.dot(dirOf(n), GLOVE_LIGHT) }
    var parts: [GPart] = []
    for (i, f) in m.fingers.enumerated() {
      let radii = G3.FING[i].r
      for k in 0..<3 {
        let a = place(f.pts[k]), b = place(f.pts[k + 1])
        parts.append(GPart(kind: "finger", fi: i, k: k, a: a, b: b, ra: radii[k] * o.s, rb: radii[k + 1] * o.s, z: (a[2] + b[2]) / 2, tone: shade(f.backs[k])))
      }
    }
    // the thumb is one piece from its root by the wrist to its end, behind the back of the hand and the fingers: we see
    // the side of it that comes out from under the edge of the back of the hand
    let th = m.thumb, TR = G3.THUMB.r
    let thumb = GThumb(pts: th.pts.map(place), r: TR.map { $0 * o.s }, tone: shade(th.backs[1]))
    let kn = G3.FING.map { f in GKnuckle(c: place(f.at), r: (f.r[0] + 0.3) * o.s) }
    let w0 = place([0, 0, 0]), w1 = place([0, 16, 0]), al = M.hypot(w1[0] - w0[0], w1[1] - w0[1]).or1
    func lerp3(_ p: V3, _ q: V3, _ k: Double) -> V3 { G3.add(p, G3.mul(G3.sub(q, p), k)) }
    let f0 = m.fingers[0].pts
    let web = GWeb(m: place(th.pts[1]), w: place(lerp3(th.pts[1], th.pts[2], 0.42)), k: place(lerp3(f0[0], f0[1], 0.22)), kc: place(G3.FING[0].at))
    let back = GBack(kn: kn, axis: [(w1[0] - w0[0]) / al, (w1[1] - w0[1]) / al], tone: shade([0, 0, 1]), s: o.s, web: web,
                     wrist: [place([4.6, 0.4, -0.4]), place([-4.6, 0.4, -0.4])],
                     sides: [place([6.2, 9.4, -0.5]), place([-6.4, 10.4, -0.2])],
                     stitches: [-1.0, 0, 1].map { k in [place([k * 1.9, 3.4, 0.75]), place([k * 2.8, 11.0, 1.05])] })
    return GLayout(parts: parts, back: back, thumb: thumb, wrist: w0, s: o.s)
  }
  // the lower one of the two points where knuckles a and b cross (the valley between them)
  func gloveValley(_ a: GKnuckle, _ b: GKnuckle, _ down: [Double]) -> [Double] {
    let dx = b.c[0] - a.c[0], dy = b.c[1] - a.c[1], d = M.hypot(dx, dy).or1
    let x = (d * d + a.r * a.r - b.r * b.r) / (2 * d), h = M.sqrt(M.max(0, a.r * a.r - x * x))
    let mx = a.c[0] + (dx * x) / d, my = a.c[1] + (dy * x) / d, nx = -dy / d, ny = dx / d
    let p1 = [mx + nx * h, my + ny * h], p2 = [mx - nx * h, my - ny * h]
    return (p1[0] - p2[0]) * down[0] + (p1[1] - p2[1]) * down[1] > 0 ? p1 : p2
  }
  // round a knuckle from angle a0 to a1 the way that passes over its finger's side
  func gloveArcCw(_ a0: Double, _ a1: Double, _ ax: [Double]) -> Bool {
    var d = a1 - a0
    while d <= -PI { d += PI2 }
    while d > PI { d -= PI2 }
    func mid(_ s: Double) -> Double { let m = a0 + s / 2; return M.cos(m) * ax[0] + M.sin(m) * ax[1] }
    return mid(d > 0 ? d : d + PI2) > mid(d > 0 ? d - PI2 : d)
  }
  // the back of the hand: from the wrist down its two edges to the row of knuckles, and round the knuckles valley to valley
  func gloveBackPath(_ B: GBack) {
    let kn = B.kn, ax = B.axis
    func ang(_ c: [Double], _ p: [Double]) -> Double { M.atan2(p[1] - c[1], p[0] - c[0]) }
    let row = [kn[0].c[0] - kn[3].c[0], kn[0].c[1] - kn[3].c[1]], rl = M.hypot(row[0], row[1]).or1
    let lf = [kn[3].c[0] - (row[0] / rl) * kn[3].r, kn[3].c[1] - (row[1] / rl) * kn[3].r]
    let rf = [kn[0].c[0] + (row[0] / rl) * kn[0].r, kn[0].c[1] + (row[1] / rl) * kn[0].r]
    ctx.beginPath()
    ctx.moveTo(B.wrist[1][0], B.wrist[1][1])
    ctx.quadraticCurveTo(B.sides[1][0], B.sides[1][1], lf[0], lf[1])
    var from = ang(kn[3].c, lf)
    for i in stride(from: 3, through: 0, by: -1) {
      let K = kn[i], v = i > 0 ? gloveValley(K, kn[i - 1], ax) : rf, to = ang(K.c, v)
      ctx.arc(K.c[0], K.c[1], K.r, from, to, !gloveArcCw(from, to, ax))
      if i > 0 { from = ang(kn[i - 1].c, v) }
    }
    ctx.quadraticCurveTo(B.sides[0][0], B.sides[0][1], B.wrist[0][0], B.wrist[0][1])
    ctx.closePath()
  }
  // the back of the hand
  func gloveBackFill(_ B: GBack) { gloveBackPath(B); ctx.fill() }
  // the thumb, all of a piece: its three bones as capsules in one fill, so that it bends without seams
  func gloveThumbFill(_ T: GThumb, _ dx: Double, _ dy: Double, _ k: Double) {
    let P = T.pts, r = T.r
    for i in 0..<3 { gloveCapsule(P[i][0] + dx, P[i][1] + dy, P[i + 1][0] + dx, P[i + 1][1] + dy, r[i] * k, r[i + 1] * k) }
  }
  func gloveThumb(_ L: GLayout) {
    let T = L.thumb, d = T.r[3] * 0.2
    ctx.fillStyle = gloveTone(T.tone - 0.3); gloveThumbFill(T, 0, 0, 1)
    ctx.fillStyle = gloveTone(T.tone); gloveThumbFill(T, GLX * d, GLY * d, 0.92)
  }
  // the web between the thumb and the index finger, in the shadow between them: it is drawn first, under them both and
  // the back of the hand, and its edge hangs in a curve from the one to the other
  func gloveWebPath(_ B: GBack) {
    let W = B.web, mid = [(W.w[0] + W.k[0]) / 2, (W.w[1] + W.k[1]) / 2]
    let q = [mid[0] + (W.m[0] - mid[0]) * 0.45, mid[1] + (W.m[1] - mid[1]) * 0.45]
    ctx.beginPath(); ctx.moveTo(W.m[0], W.m[1]); ctx.lineTo(W.w[0], W.w[1]); ctx.quadraticCurveTo(q[0], q[1], W.k[0], W.k[1]); ctx.lineTo(W.kc[0], W.kc[1]); ctx.closePath()
  }
  func gloveWeb(_ L: GLayout) {
    let B = L.back, u = 0.22 * B.s, k = L.thumb.tone - 0.14
    ctx.fillStyle = gloveTone(k - 0.3); gloveWebPath(B); ctx.fill()
    ctx.save(); ctx.translate(GLX * u, GLY * u); ctx.fillStyle = gloveTone(k); gloveWebPath(B); ctx.fill(); ctx.restore()
  }
  func gloveBack(_ B: GBack) {
    let u = 0.22 * B.s
    ctx.fillStyle = gloveTone(B.tone - 0.3); gloveBackFill(B)
    ctx.save(); ctx.translate(GLX * u, GLY * u); ctx.fillStyle = gloveTone(B.tone); gloveBackFill(B); ctx.restore()
    // the three stitched points of a dress glove
    ctx.strokeStyle = gloveTone(B.tone - 0.17); ctx.lineWidth = 0.25 + 0.09 * B.s; ctx.lineCap = .round
    for st in B.stitches { let a = st[0], b = st[1]; ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]); ctx.stroke() }
  }
  func glovePart(_ p: GPart) {
    ctx.fillStyle = gloveTone(p.tone - 0.3)
    gloveCapsule(p.a[0], p.a[1], p.b[0], p.b[1], p.ra, p.rb)
    let d = M.min(p.ra, p.rb) * 0.2
    ctx.fillStyle = gloveTone(p.tone)
    gloveCapsule(p.a[0] + GLX * d, p.a[1] + GLY * d, p.b[0] + GLX * d, p.b[1] + GLY * d, p.ra - d, p.rb - d)
  }
  func gloveParts(_ L: GLayout, _ keep: ((GPart) -> Bool)?) {
    // nearest last; a sort that keeps the order of equals, as JS's does
    let ps = L.parts.enumerated().filter { keep?($0.element) ?? true }
      .sorted { $0.element.z < $1.element.z || ($0.element.z == $1.element.z && $0.offset < $1.offset) }
    for p in ps { glovePart(p.element) }
  }
  // the cuff of the glove and the black sleeve that goes into it. The forearm comes down the screen against f (a unit
  // vector up the arm) to the wrist w; its round sections show as ellipses e as deep as they are wide. The cuff is a band
  // a little flared at its open end, where the sleeve goes into it: the sleeve comes out of the far side of its rim
  func gloveArm(_ w: V3, _ f: [Double], _ s: Double, _ e: Double, _ len: Double, _ tone: Double) -> GloveArm {
    let n = [-f[1], f[0]], rot = M.atan2(n[1], n[0])
    let R0 = 4.8 * s, R1 = 5.3 * s, Lc = 2.6 * s, top = [w[0] + f[0] * Lc, w[1] + f[1] * Lc]
    let end = [w[0] + f[0] * len, w[1] + f[1] * len], Rs = 4.6 * s, Rt = 6.2 * s
    return GloveArm(w: w, f: f, s: s, e: e, tone: tone, n: n, rot: rot, R0: R0, R1: R1, Lc: Lc, top: top, end: end, Rs: Rs, Rt: Rt)
  }
  // the band between the near halves of the rim at the wrist and of the open end
  func cuffPath(_ A: GloveArm, _ dx: Double, _ dy: Double, _ k: Double) {
    ctx.beginPath()
    ctx.ellipse(A.w[0] + dx, A.w[1] + dy, A.R0 * k, A.R0 * A.e * k, A.rot, 0, PI, false)
    ctx.ellipse(A.top[0] + dx, A.top[1] + dy, A.R1 * k, A.R1 * A.e * k, A.rot, PI, 0, true)
    ctx.closePath()
  }
  func sleevePath(_ A: GloveArm) {
    let w = A.w, n = A.n, end = A.end
    ctx.beginPath()
    ctx.moveTo(w[0] - n[0] * A.Rs, w[1] - n[1] * A.Rs); ctx.lineTo(end[0] - n[0] * A.Rt, end[1] - n[1] * A.Rt)
    ctx.lineTo(end[0] + n[0] * A.Rt, end[1] + n[1] * A.Rt); ctx.lineTo(w[0] + n[0] * A.Rs, w[1] + n[1] * A.Rs)
    ctx.closePath()
  }
  func rimPath(_ A: GloveArm) { ctx.beginPath(); ctx.ellipse(A.top[0], A.top[1], A.R1, A.R1 * A.e, A.rot, 0, PI2) }
  // the inside of the cuff's far rim, and the sleeve going into it
  func armSleeve(_ A: GloveArm) {
    ctx.fillStyle = gloveTone(A.tone - 0.42); rimPath(A); ctx.fill()
    ctx.fillStyle = COL.faint; sleevePath(A); ctx.fill()
  }
  func armCuff(_ A: GloveArm) {
    let u = 0.2 * A.s
    ctx.fillStyle = gloveTone(A.tone - 0.3); cuffPath(A, 0, 0, 1); ctx.fill()
    ctx.fillStyle = gloveTone(A.tone); cuffPath(A, GLX * u, GLY * u, 0.97); ctx.fill()
  }
  // the outline alone, in the current fill (for shadows)
  func armShape(_ A: GloveArm) { sleevePath(A); ctx.fill(); rimPath(A); ctx.fill(); cuffPath(A, 0, 0, 1); ctx.fill() }
  // the whole glove's outline in the current fill of ctx, for its shadow
  func gloveShape(_ L: GLayout, _ arm: GloveArm) {
    gloveWebPath(L.back); ctx.fill()
    gloveThumbFill(L.thumb, 0, 0, 1)
    for p in L.parts { gloveCapsule(p.a[0], p.a[1], p.b[0], p.b[1], p.ra, p.rb) }
    gloveBackFill(L.back)
    armShape(arm)
  }
  // with two hands on the stage, the one on the right is his left hand
  func handMirror(_ rig: Rig, _ ri: Int) -> Bool {
    world.rigs.enumerated().contains { k, r in k != ri && r.def["hand"].truthy && (r.cx ?? .nan) < (rig.cx ?? .nan) }
  }
  // the glove closed on a bar at (x, y), turned with it by a. The sleeve goes up armLen, or into the flies
  func barGlove(_ x: Double, _ y: Double, _ a: Double, _ pose: GPose, _ s: Double, _ armLen: Double?, _ mirror: Bool) -> (L: GLayout, arm: GloveArm) {
    let tilt = pose.tilt
    let m = G3.hand(G3.Opts(c: pose.c, spread: pose.spread ?? 0.15, bar: 2.5 / GS, lift: pose.thumb, tilt: tilt))
    let L = gloveLayout(m, GPlace(x: x, y: y, s: s, tilt: tilt, ang: a, mirror: mirror))
    let fa = pose.fa, f = [M.sin(fa), -M.cos(fa)], lean = pose.lean ?? 0.3
    let len = armLen ?? M.max(10 * s, (L.wrist[1] - (BAR_Y - 26)) / M.max(0.35, M.cos(fa)))
    return (L, gloveArm(L.wrist, f, s, M.sin(lean), len, armTone(fa, lean)))
  }
  // how the hand on the stage holds its bar at time t (p: where the bar is). A rising hand hangs a little from its wrist,
  // a sinking one leans over the bar and its thumb presses; the forearm swings about an elbow high in the flies, above
  // the middle of the dance. Asleep, it lies loose on the bar, breathing; woken, it closes on the bar and takes it up
  func handPose(_ rig: Rig, _ ri: Int, _ p: (Double, Double, Double), _ t: Double) -> GPose {
    let t0 = ri < world.rigT0.count ? world.rigT0[ri] : .nan, rt = world.rigT(ri, t)
    let q = rigPos(rig, M.max(0, rt - 0.12))
    let k = rt > 0.12 ? clamp((q.1 - p.1) / 0.12 / 90, -1, 1) : 0
    var pose = GPose(c: [0.93, 1, 1, 1], tilt: (42 - 6 * k) * DEG, thumb: 0.08 + 0.3 * M.max(0, k), lean: 0.3)
    pose.fa = M.atan2((rig.cx ?? p.0) - p.0, p.1 + 160) + 0.22 * (rig.t == "dance" ? p.2 : 0)
    // once a round of the dance the hand settles its grip: the fingers ease off the bar one after another, from the index
    // to the little finger, and close on it again, and the thumb with them
    if rig.t == "dance" && rt > 0 {
      let fr = fmod(fmod(rt / (rig.T ?? .nan) + rig.ph.or(0), 1) + 1, 1)
      func bump(_ u: Double) -> Double { u > 0 && u < 1 ? pow(M.sin(PI * u), 2) : 0 }
      pose.c = pose.c.enumerated().map { i, c in c - 0.15 * bump((fr - 0.2 - 0.06 * Double(i)) / 0.2) }
      pose.thumb += 0.35 * bump((fr - 0.16) / 0.3)
    }
    let sleep = GPose(c: [0.76, 0.82, 0.86, 0.9], tilt: (54 + 2 * M.sin(t * 1.3)) * DEG, thumb: 0.22)
    if t0 == .infinity { pose.c = sleep.c; pose.tilt = sleep.tilt; pose.thumb = sleep.thumb; return pose }
    let w = t0 > 0 ? t - t0 : .infinity
    if w < 0.7 {
      // woken: a squeeze, a little too hard at first
      let u = smooth01(w / 0.3), o = M.sin(clamp(w / 0.7, 0, 1) * PI) * 0.05
      pose.c = pose.c.enumerated().map { i, c in M.min(1, sleep.c[i] + (c - sleep.c[i]) * u + o) }
      pose.tilt = sleep.tilt + (pose.tilt - sleep.tilt) * smooth01(w / 0.55)
      pose.thumb = sleep.thumb + (pose.thumb - sleep.thumb) * u
    }
    return pose
  }
  // the hand on the stage as it is at time t: where its bar is, and the glove laid out round it; nil once it is gone
  func stageHand(_ rig: Rig, _ ri: Int, _ p: (Double, Double, Double), _ t: Double) -> StageHand? {
    var y = p.1, a = rig.t == "dance" ? p.2 : 0, armLen: Double? = nil, dt = 0.0
    let x = p.0
    let m = world.master != nil && world.master!.rig == ri ? world.master : nil
    // at the start of the last chapter the hand comes down from above, open, and closes on its bar
    let lift = state == .cameo && cameo != nil && cameo!.hand == ri ? cameo!.lift : 0
    var pose = handPose(rig, ri, p, t)
    if lift > 0 {
      let u = smooth01(1 - lift / 46)
      pose.c = pose.c.enumerated().map { i, c in 0.18 + 0.05 * Double(i) + (c - 0.18 - 0.05 * Double(i)) * u }
      pose.thumb = 1 - (1 - pose.thumb) * u; pose.spread = 0.55 - 0.4 * u; pose.tilt = (26 + 16 * u) * DEG
    }
    if let m = m, !m.alive {
      // cut loose: the hand drops away... and before it is gone, a thread from above catches it and someone pulls it up
      dt = M.max(0, (state == .rewind && rewind != nil ? rewind!.frames[rewind!.k].t : world.t) - m.t)
      // the arm above it was only ever hanging on that thread: it shrinks to a stump
      armLen = M.max(18, (y - 22 - (BAR_Y - 26)) * (1 - clamp(dt / 0.3, 0, 1)))
      let top = -oy / sc
      if dt < CATCH_T { y += 0.5 * 900 * dt * dt; a += dt * 1.2 }
      else {
        let u = dt - CATCH_T
        y += 0.5 * 900 * CATCH_T * CATCH_T + M.exp(-u * 4.5) * M.sin(u * 13) * 11
        a += CATCH_T * 1.2 * M.exp(-u * 2.4) * M.cos(u * 7)
        let pu = clamp((u - 0.75) / 1.1, 0, 1), pe = pu * pu * (3 - 2 * pu)
        y += (top - 150 - y) * pe
        if pu >= 1 { return nil }
      }
      // falling, the fingers give a little and the thumb comes off the bar; caught, they clench on it again
      let loose = dt < CATCH_T ? smooth01(dt / 0.2) : M.exp(-(dt - CATCH_T) * 8) * M.cos((dt - CATCH_T) * 9)
      pose.c = pose.c.enumerated().map { i, c in clamp(c - (0.14 + 0.04 * Double(i)) * loose, 0, 1) }
      pose.thumb = clamp(pose.thumb + loose, 0, 1)
      pose.fa = a * 0.7
    }
    let hx = x + lift * M.sin(a), hy = y - lift * M.cos(a)
    let G = barGlove(hx, hy, a, pose, GS, armLen, handMirror(rig, ri))
    return StageHand(x: x, y: y, a: a, m: m, dt: dt, L: G.L, arm: G.arm)
  }
  // the puppeteer's hand on its control bar is drawn in two passes: what of the glove lies behind the bar (the thumb going
  // round it, the ends of the fingers), and the bar, behind the strings that hang from it; then, over the tops of those
  // strings, the pins they are tied to, the sleeve, the fingers over the front of the bar, the back of the hand and the
  // cuff, and the thread tied round the wrist
  func drawHand(_ rig: Rig, _ ri: Int, _ p: (Double, Double, Double), _ t: Double, _ front: Bool) {
    guard let h = stageHand(rig, ri, p, t) else { return }
    var half = 22.0
    for s in world.strings where s.rig == ri { half = M.max(half, M.abs(s.rdx.or(0)) + 8) }
    if !front {
      gloveWeb(h.L); gloveThumb(h.L)
      gloveParts(h.L) { $0.z < 0 }
      ctx.save(); ctx.translate(h.x, h.y); ctx.rotate(h.a)
      ctx.strokeStyle = litAt(h.x, h.y); ctx.lineWidth = 5; ctx.lineCap = .round
      line(-half, 0, half, 0)
      ctx.restore()
      return
    }
    // a light pin on the bar where each string is tied, as on a beam hanging on strings
    ctx.save(); ctx.translate(h.x, h.y); ctx.rotate(h.a)
    ctx.fillStyle = COL.joint
    for s in world.strings where s.rig == ri { ctx.beginPath(); ctx.arc(s.rdx.or(0), s.rdy.or(0), 1.9, 0, PI2); ctx.fill() }
    ctx.restore()
    armSleeve(h.arm)
    gloveParts(h.L) { $0.z >= 0 }
    gloveBack(h.L.back)
    armCuff(h.arm)
    let w = h.arm.tie
    if let m = h.m, !m.alive {
      // the other thread: thin and bright, from beyond the top of the screen down to the wrist, tied there
      if h.dt > CATCH_T - 0.12 {
        let k = clamp((h.dt - (CATCH_T - 0.12)) / 0.12, 0, 1), top = -oy / sc, x0 = p.0
        ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5; ctx.lineCap = .round
        line(x0, top - 20, x0 + (w[0] - x0) * k, top - 20 + (w[1] - top + 20) * k)
        if k >= 1 { ctx.fillStyle = COL.thread; ctx.beginPath(); ctx.arc(w[0], w[1], 1.9, 0, PI2); ctx.fill() }
      }
    } else if h.m != nil {
      // its own thread, thicker and darker than the others, coming down from above the stage and tied round the wrist
      let g = ctx.createLinearGradient(0, BAR_Y - 60, 0, BAR_Y - 8)
      g.addColorStop(0, rgba(143, 29, 24, 0)); g.addColorStop(1, rgba(143, 29, 24, 1))
      ctx.strokeStyle = .gradient(g); ctx.lineWidth = 3; ctx.lineCap = .round
      line(h.x, BAR_Y - 60, w[0], w[1])
      ctx.fillStyle = rgb(143, 29, 24); ctx.beginPath(); ctx.arc(w[0], w[1], 2.6, 0, PI2); ctx.fill()
    }
  }
  func drawHandsFront(_ t: Double) {
    guard on("drawHandsFront") else { return }
    for (ri, rig) in world.rigs.enumerated() where rig.def["hand"].truthy { drawHand(rig, ri, rigPos(rig, world.rigT(ri, t)), t, true) }
  }
  // his open hand reaching down into the stage at the start of an act (curl 0..1): the fingers hang a little apart, each
  // bent a little more than the one before it; as the hand closes the little finger leads, the others follow, and the
  // thumb comes in last. It is a little larger than the hand on the stage: it is nearer to us
  func drawReach(_ x: Double, _ y: Double, _ curl: Double, _ t: Double) {
    guard on("drawReach") else { return }
    let s = GS * 1.3, rest = [0.07, 0.11, 0.16, 0.23]
    let c = rest.enumerated().map { i, r in r + (1 - r) * smooth01(curl * 1.35 - Double(3 - i) * 0.12) }
    let thumb = 0.08 + 0.84 * smooth01((curl - 0.4) / 0.6)
    let tilt = (10 + 14 * curl) * DEG, ang = M.sin(t * 1.3) * 0.05
    var m = G3.hand(G3.Opts(c: c, spread: 0.8 * (1 - curl), thumb: thumb, tilt: tilt))
    // it is held by the knuckle of the middle finger
    m.pivot = G3.rx([0.6, 16.6, 0.9], tilt)
    let L = gloveLayout(m, GPlace(x: x, y: y - 6, s: s, tilt: tilt, ang: ang))
    let fa = ang * 0.5, lean = 12 * DEG
    let arm = gloveArm(L.wrist, [M.sin(fa), -M.cos(fa)], s, M.sin(lean), M.max(125, L.wrist[1] - (BAR_Y - 40)) / M.cos(fa), armTone(fa, lean))
    armSleeve(arm); gloveWeb(L); gloveThumb(L); gloveParts(L, nil); gloveBack(L.back); armCuff(arm)
  }
  // while time runs back, the same glove, big and faint, grips the bar and pulls everything up to where it was. It is
  // drawn whole on a layer of its own and laid on at once, so that its parts do not show through one another
  func drawPullHand(_ u: Double, _ x: Double) {
    guard on("drawPullHand") else { return }
    let a = M.sin(PI * clamp(u, 0, 1))
    if a <= 0.02 { return }
    if layerCv == nil || layerCv!.width != canvas.width || layerCv!.height != canvas.height { layerCv = canvas.makeCanvas(canvas.width, canvas.height) }
    let lc = layerCv!, keep = ctx
    lc.setTransform(1, 0, 0, 1, 0, 0); lc.clearRect(0, 0, Double(lc.width), Double(lc.height))
    lc.setTransform(keep.getTransform())
    // it reaches down from behind the batten: the whole hand under it, the sleeve going up into the dark of the flies;
    // as it pulls, the hand rocks back on its wrist
    ctx = lc
    let G = barGlove(x, BAR_Y + 74 - 10 * a, 0, GPose(c: [1, 1, 1, 1], tilt: (40 - 8 * a) * DEG, thumb: 0.35, lean: 0.3, fa: 0), GS * 2.3, 260, false)
    armSleeve(G.arm); gloveWeb(G.L); gloveThumb(G.L); gloveParts(G.L, nil); gloveBack(G.L.back); armCuff(G.arm)
    ctx = keep
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 0.28 * a; ctx.drawImage(lc, 0, 0); ctx.restore()
  }
}
