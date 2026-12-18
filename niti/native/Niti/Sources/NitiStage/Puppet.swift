// Puppet.swift — the puppets, as ui.js draws them: "a puppet: made in the same light as the glove", "a glass puppet",
// drawBody, and the two helpers that draw her and her strings from a recorded frame (pathFrom, fromSnap).
//
// She is drawn as the glove is drawn: matte, in flat tones with clean edges, lit from one lamp up and to the left. Every
// part of her is all in its shadow tone first, then its lit side over that, a little smaller and moved towards the
// light; her torso and head are round, so they have one tone more between. A marionette twists on her strings as she
// goes: turned, the side of her that comes towards the eye is in front of her torso. None of this changes how she moves.

import Foundation
import NitiCore
import NitiDraw

let LIMBS: [[Int]] = [[LP, LK, LF], [RP, RK, RF], [LS, LE, LH], [RS, RE, RH]]

/// a puppet's joints as an array (ui.js hands p.x and p.y to what draws her)
@inline(__always) func joints(_ v: UnsafeMutablePointer<Double>) -> [Double] { Array(UnsafeBufferPointer(start: v, count: NP)) }

/// how a puppet moves, for her turn (ui.js pupMo)
final class PupMo {
  var x: Double, y: Double, t: Double, dt = 0.0, vx = 0.0, vy = 0.0, T = 0.0
  var fw: [Double] = [0, 0, 0, 0]
  init(x: Double, y: Double, t: Double) { self.x = x; self.y = y; self.t = t }
}

enum PUP {
  static let dark = 0.74                     // the shadow tone of a thing, against its lit tone
  static let rim = 0.2                       // how far the lit side is moved and shrunk, against the radius of the thing
  static let contact = [0.34, 3.4, 2.1]      // the torso's shadow on the limbs under it: how dark; how far out on the
                                             // side away from the light, and how far on either side
  static let socket = [0.24, 0.42, 0.3]      // the socket round each ball: how dark, how far out, how far from the light
  static let near = [0.3, 2.6]               // a near limb's shadow on her torso: how dark, how far it falls
  static let chin: [Double] = [0.2, 5.5, 1.5, 1]  // the head's shadow on her chest
  static let torso: [Double] = [-9, 9, 10.8, 9.8] // along her, from the shoulders to the hips; its radius at each end
  static let head = [7.5, 8.5]               // the head across her and along her
  static let arm = [4.2, 3.7, 3.7, 3.2, 3.8], leg = [4.5, 4.0, 4.0, 3.5, 4.0]  // upper piece, lower piece, ball
  static let hand = [0.8, 3.9, 3.4], foot = [1.2, 2.9, 4.0]  // past the wrist or the ankle; half its length; half its width
  static let turn = [0.14, 0.55, 0.06, 0.12, 0.07, 0.1, 0.22]
  static let round: [[Double]] = [[0.74, 0, 0], [0.9, 0.11, 0.11], [1, 0.28, 0.28]]
  static let side = 0.75                     // a long thing is lit across it: its side towards the lamp at least this much
  static let limb: [[Double]] = [[0.72, 0, 0], [1, 0.25, 0.25]]
}
enum BODY { static let ink = 255.0, joint = 189.0, limb = 130.0 }
/// a warm white and warm greys, as the glove's ivory is, its shade a little warmer still
let PUP_TINT: [[Double]] = [[1, 0.992, 0.975], [1, 0.98, 0.95]]
func pupGrey(_ v: Double, _ shade: Bool) -> Paint {
  let t = PUP_TINT[shade ? 1 : 0]
  return rgb(M.round(clamp(v * t[0], 0, 255)), M.round(clamp(v * t[1], 0, 255)), M.round(clamp(v * t[2], 0, 255)))
}

/// a part of her as a plain shape: a capsule c [x1, y1, x2, y2, r1, r2] that tapers from one end to the other, or an
/// ellipse e [x, y, rx, ry, turn]; long: an ellipse lit across it (a hand, a foot)
struct PShape {
  var c: [Double]? = nil, e: [Double]? = nil, long = false
  static func cap(_ c: [Double]) -> PShape { PShape(c: c) }
  static func ell(_ e: [Double], long: Bool = false) -> PShape { PShape(e: e, long: long) }
}
/// a limb: its upper and lower pieces, the hand or foot, the ball at its middle joint; z how near the eye it is (+1 all
/// the way round towards it); across, how far it goes across the torso; w, how far it is in front of her
final class PLimb {
  let up: PShape, low: PShape, end: PShape, ball: PShape, z: Double
  var across = 0.0, w = 0.0
  init(up: PShape, low: PShape, end: PShape, ball: PShape, z: Double) {
    self.up = up; self.low = low; self.end = end; self.ball = ball; self.z = z
  }
}
struct PParts {
  let limbs: [PLimb], torso: PShape, head: PShape
  let sx: Double, sy: Double, hx: Double, hy: Double, dx: Double, dy: Double, T: Double
}

@inline(__always) func pupR(_ q: PShape) -> Double {
  if let c = q.c { return M.min(c[4], c[5]) }
  let e = q.e!
  return M.min(e[2], e[3])
}
/// where the lit side of a thing goes: towards the lamp; a long thing is lit across it
let LIT0 = [GLX, GLY]
func pupLit(_ q: PShape) -> [Double] {
  var ax: Double, ay: Double
  if let c = q.c {
    ax = c[2] - c[0]; ay = c[3] - c[1]
    let L = M.hypot(ax, ay)
    if L < 1e-3 { return LIT0 }
    ax /= L; ay /= L
  } else if q.long, let e = q.e { ax = M.cos(e[4]); ay = M.sin(e[4]) } else { return LIT0 }
  let al = GLX * ax + GLY * ay, px = GLX - al * ax, py = GLY - al * ay, pl = M.hypot(px, py)
  if pl < 1e-4 { return LIT0 }
  let k = M.min(PUP.side, pl * 3) / pl, lx = al * ax + px * k, ly = al * ay + py * k, n = M.hypot(lx, ly)
  return [lx / n, ly / n]
}
/// the shapes of one tone: the shadow tone over all of them, then the lit side
let TWO: [[Double]] = [[PUP.dark, 0, 0], [1, PUP.rim, PUP.rim]]

// ---------- a glass puppet ----------
enum GLASS {
  static let tint = rgba(200, 224, 236, 0.1), edge = rgba(8, 12, 16, 0.5), wall = rgba(234, 244, 250, 0.66)
  static let caustic = rgba(228, 242, 248, 0.3), hi = rgba(255, 255, 255, 0.92)
  static let bead = [rgba(178, 198, 210, 0.94), rgba(236, 244, 248, 0.97)], shard = rgba(210, 230, 240, 0.42)
  static let glint: [Double] = [244, 250, 253]
}

/// the same curve the core draws for a string, but from recorded positions
func pathFrom(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ len: Double) -> [P2] {
  let dx = bx - ax, dy = by - ay, d = M.sqrt(dx * dx + dy * dy)
  var pts: [P2] = []
  if d >= len - 0.5 { pts.append((ax, ay)); pts.append((bx, by)); return pts }
  let sag = (M.sqrt(M.max(0, len * len - d * d)) / 2) * 0.85, cx = ax + dx / 2, cy = ay + dy / 2 + 2 * sag
  for k in 0...12 {
    let u = Double(k) / 12, v = 1 - u
    pts.append((v * v * ax + 2 * v * u * cx + u * u * bx, v * v * ay + 2 * v * u * cy + u * u * by))
  }
  return pts
}
/// puppet k's joints in a recorded frame (ui.js fills GX and GY)
func fromSnap(_ f: Snap, _ k: Int) -> (X: [Double], Y: [Double]) {
  let o = k * 26
  var X = [Double](repeating: 0, count: 13), Y = X
  for i in 0..<13 { X[i] = Double(f.pos[o + i * 2]); Y[i] = Double(f.pos[o + i * 2 + 1]) }
  return (X, Y)
}

extension Stage {
  func drawPuppet(_ p: Puppet, _ t: Double) {
    guard on("drawPuppet") else { return }
    if p.mode == .gone || p.mode == .cannon || p.alpha <= 0 { return }
    if p.broken || (p.mode == .lost && p.y[HEAD] > H + 200) { return }
    let s = p.s
    var still = 0.0
    if p.mode == .phys && !reduced {
      var v = 0.0
      for i in 0..<13 { v += M.abs(p.x[i] - p.px[i]) + M.abs(p.y[i] - p.py[i]) }
      still = clamp(1 - v / 4, 0, 1)
    }
    var PX = joints(p.x), PY = joints(p.y)
    if still > 0 {
      // a little life while hanging: legs drift, head breathes (drawing only, physics untouched)
      let ph = Double(p.id) * 2.1
      let free = { (j: Int) -> Bool in !self.world.strings.contains { $0.alive && $0.pup == p.id && $0.part == j } }
      if free(LF) { PX[LF] += M.sin(t * 1.15 + ph) * 2.2 * still; PX[LK] += M.sin(t * 1.15 + ph) * 1.0 * still }
      if free(RF) { PX[RF] += M.sin(t * 1.05 + ph + 1.3) * 2.2 * still; PX[RK] += M.sin(t * 1.05 + ph + 1.3) * 1.0 * still }
      PY[HEAD] += M.sin(t * 1.7 + ph) * 0.6 * still
    }
    if state == .cameo, let cm = cameo, cm.fear > 0, !reduced, p.mode == .phys {
      // they tremble while his hand is near
      let f = cm.fear, id = Double(p.id)
      for i in 0..<13 {
        PX[i] += M.sin(t * 53 + Double(i) * 1.9 + id * 3.1) * 0.75 * f
        PY[i] += M.cos(t * 47 + Double(i) * 2.3 + id) * 0.5 * f
      }
    }
    drawBody(PX, PY, s, clamp(p.alpha, 0, 1), false, pupMotion(p, joints(p.x), joints(p.y), t), p.glass)
  }

  /// how she goes, for the drawing only: where her torso was, how fast it goes, and how far round she is turned (+1
  /// when she goes to our right: the limbs on our left come towards the eye)
  func pupMotion(_ p: Puppet, _ X: [Double], _ Y: [Double], _ t: Double) -> PupMo {
    let cx = (X[LS] + X[RS] + X[LP] + X[RP]) / 4, cy = (Y[LS] + Y[RS] + Y[LP] + Y[RP]) / 4
    let key = ObjectIdentifier(p)
    let m: PupMo
    if let had = pupMo[key] { m = had } else { m = PupMo(x: cx, y: cy, t: t); pupMo[key] = m }
    let dt = t - m.t
    // a jump (a new try, the rewind taking hold): she starts again from where she is
    m.dt = 0
    if dt > 0.25 || dt < 0 || M.hypot(cx - m.x, cy - m.y) > 60 { m.x = cx; m.y = cy; m.t = t; m.vx = 0; m.vy = 0; return m }
    if dt < 1e-4 { return m }
    m.dt = dt
    let k = 1 - M.exp(-dt / 0.08)
    m.vx += ((cx - m.x) / dt - m.vx) * k; m.vy += ((cy - m.y) / dt - m.vy) * k
    m.x = cx; m.y = cy; m.t = t
    // she turns towards where she goes, and back to face us when she slows
    let want = reduced ? 0 : clamp(m.vx / 120, -1, 1)
    m.T += (want - m.T) * (1 - M.exp(-dt / (M.abs(want) > M.abs(m.T) ? 0.16 : 0.55)))
    return m
  }

  /// her parts as plain shapes, the torso and the head laid out in her torso's frame; T, how far round she is turned
  func pupParts(_ X: [Double], _ Y: [Double], _ s: Double, _ T0: Double) -> PParts {
    let T = T0.isNaN ? 0 : T0
    let sx = (X[LS] + X[RS]) / 2, sy = (Y[LS] + Y[RS]) / 2, hx = (X[LP] + X[RP]) / 2, hy = (Y[LP] + Y[RP]) / 2
    var dx = hx - sx, dy = hy - sy
    let Lb = M.hypot(dx, dy).or1
    dx /= Lb; dy /= Lb
    // down her body (dx, dy), across it (dy, -dx): to our right in the rest pose
    let cx = (sx + hx) / 2, cy = (sy + hy) / 2, turn = M.atan2(-dx, dy)
    let at = { (u: Double) -> [Double] in [cx + dx * u * s, cy + dy * u * s] }
    let tw = 1 - PUP.turn[2] * M.abs(T)
    // z: how near the eye a limb is (+1 all the way round towards it, -1 away)
    func limb(_ L: [Int], _ R: [Double], _ E: [Double], _ z: Double) -> PLimb {
      let a = L[0], b = L[1], c = L[2], g = s * (1 + PUP.turn[4] * z)
      var ux = X[c] - X[b], uy = Y[c] - Y[b]
      let ul = M.hypot(ux, uy).or1
      ux /= ul; uy /= ul
      return PLimb(up: .cap([X[a], Y[a], X[b], Y[b], R[0] * g, R[1] * g]),
                   low: .cap([X[b], Y[b], X[c], Y[c], R[2] * g, R[3] * g]),
                   end: .ell([X[c] + ux * E[0] * g, Y[c] + uy * E[0] * g, E[1] * g, E[2] * g, M.atan2(uy, ux)], long: true),
                   ball: .ell([X[b], Y[b], R[4] * g, R[4] * g, 0]), z: z)
    }
    let t0 = at(PUP.torso[0]), t1 = at(PUP.torso[1])
    // how far a limb goes across the torso (0: it hangs at her side, 1: well inside the torso's outline): only a limb
    // that goes across her can be seen in front of her
    let r0 = PUP.torso[2] * s * tw, r1 = PUP.torso[3] * s * tw, sl = M.hypot(t1[0] - t0[0], t1[1] - t0[1]).or1
    let inside = { (x: Double, y: Double) -> Double in
      let u = clamp(((x - t0[0]) * (t1[0] - t0[0]) + (y - t0[1]) * (t1[1] - t0[1])) / (sl * sl), 0, 1)
      let r = r0 + (r1 - r0) * u, d = M.hypot(x - t0[0] - (t1[0] - t0[0]) * u, y - t0[1] - (t1[1] - t0[1]) * u)
      return clamp((r - d) / (0.45 * r), 0, 1)
    }
    let across = { (L: [Int]) -> Double in
      smooth01(M.max(inside(X[L[1]], Y[L[1]]), inside(X[L[2]], Y[L[2]]), inside((X[L[1]] + X[L[2]]) / 2, (Y[L[1]] + Y[L[2]]) / 2)))
    }
    let ls = [limb(LIMBS[0], PUP.leg, PUP.foot, T), limb(LIMBS[1], PUP.leg, PUP.foot, -T),
              limb(LIMBS[2], PUP.arm, PUP.hand, T), limb(LIMBS[3], PUP.arm, PUP.hand, -T)]
    for (k, l) in ls.enumerated() { l.across = across(LIMBS[k]) }
    return PParts(limbs: ls,
                  torso: .cap([t0[0], t0[1], t1[0], t1[1], PUP.torso[2] * s * tw, PUP.torso[3] * s * tw]),
                  head: .ell([X[HEAD], Y[HEAD], PUP.head[0] * s, PUP.head[1] * s, turn]),
                  sx: sx, sy: sy, hx: hx, hy: hy, dx: dx, dy: dy, T: T)
  }

  /// add a shape to the path being built, moved by (ox, oy) and shrunk by k all round; each one goes round the same
  /// way, so that a fill of several is their union
  func pupShape(_ q: PShape, _ ox: Double, _ oy: Double, _ k: Double) {
    if let c = q.c {
      let x1 = c[0] + ox, y1 = c[1] + oy, x2 = c[2] + ox, y2 = c[3] + oy, r1 = M.max(0.1, c[4] - k), r2 = M.max(0.1, c[5] - k)
      let L = M.hypot(x2 - x1, y2 - y1)
      if L < M.abs(r1 - r2) + 0.01 {
        let big = r1 > r2, x = big ? x1 : x2, y = big ? y1 : y2, r = M.max(r1, r2)
        ctx.moveTo(x + r, y); ctx.arc(x, y, r, 0, PI2)
        return
      }
      let a = M.atan2(y2 - y1, x2 - x1), h = PI / 2 + asin(clamp((r1 - r2) / L, -1, 1))
      ctx.moveTo(x1 + M.cos(a + h) * r1, y1 + M.sin(a + h) * r1)
      ctx.arc(x1, y1, r1, a + h, a - h + PI2)
      ctx.arc(x2, y2, r2, a - h, a + h)
      ctx.closePath()
    } else if let e = q.e {
      let x = e[0] + ox, y = e[1] + oy, rx = M.max(0.1, e[2] - k), ry = M.max(0.1, e[3] - k), t = e[4]
      ctx.moveTo(x + M.cos(t) * rx, y + M.sin(t) * rx)
      ctx.ellipse(x, y, rx, ry, t, 0, PI2)
    }
  }

  /// (mx, my) moves the lit side further (a torso turned), g shrinks it further
  func pupTones(_ qs: [PShape], _ v: Double, _ mx: Double, _ my: Double, _ g: Double, _ bands: [[Double]]? = nil) {
    let B = bands ?? TWO
    ctx.fillStyle = pupGrey(v * B[0][0], true)
    ctx.beginPath(); for q in qs { pupShape(q, 0, 0, 0) }; ctx.fill()
    for b in 1..<B.count {
      let tn = B[b][0], mv = B[b][1], sh = B[b][2], kk = mv / B[B.count - 1][1]
      ctx.fillStyle = pupGrey(v * tn, tn < 0.999)
      ctx.beginPath()
      for q in qs {
        let r = pupR(q), d = pupLit(q)
        pupShape(q, d[0] * r * mv + mx * r * kk, d[1] * r * mv + my * r * kk, r * sh + r * g * kk)
      }
      ctx.fill()
    }
  }
  /// a piece of a limb (c, as a capsule) from its end at the ball (j: where that end is in c, 0 or 2) as far along it
  /// as t, less far on the side towards the light
  func pupSocket(_ c: [Double], _ j: Int, _ t: Double, _ o: Double) {
    let f = 2 - j, x = c[j], y = c[j + 1], L = M.hypot(c[f] - x, c[f + 1] - y)
    if L < 1e-3 { return }
    let ux = (c[f] - x) / L, uy = (c[f + 1] - y) / L, d = M.min(L, t - (GLX * ux + GLY * uy) * o)
    let r = c[4 + j / 2], rf = c[5 - j / 2]
    pupShape(.cap([x, y, x + ux * d, y + uy * d, r, r + (rf - r) * d / L]), 0, 0, 0)
  }
  /// a limb: its two pieces and the hand or the foot in one fill for each tone, and the ball over them
  func pupLimb(_ l: PLimb, _ deep: Bool) {
    let z = l.z, tone = z >= 0 ? 1 + PUP.turn[5] * z : 1 + PUP.turn[6] * z
    pupTones([l.up, l.low, l.end], BODY.limb * tone, 0, 0, 0, PUP.limb)
    if deep {
      // the shade of the socket round the ball, on the two pieces where they go into it
      let R = l.ball.e![2], S = PUP.socket
      ctx.fillStyle = rgba(30, 22, 14, S[0])
      ctx.beginPath(); pupSocket(l.up.c!, 2, R * (1 + S[1]), R * S[2]); pupSocket(l.low.c!, 0, R * (1 + S[1]), R * S[2]); ctx.fill()
    }
    pupTones([l.ball], BODY.joint * tone, 0, 0, 0)
  }
  /// the shadow of the shapes `from`, moved by (ox, oy) and shrunk by k, on the shapes `onto` only
  func pupCast(_ onto: [PShape], _ from: [PShape], _ ox: Double, _ oy: Double, _ k: Double, _ a: Double) {
    ctx.save()
    ctx.beginPath(); for q in onto { pupShape(q, 0, 0, 0) }
    ctx.clip()
    ctx.fillStyle = rgba(30, 22, 14, a)
    ctx.beginPath(); for q in from { pupShape(q, ox, oy, k) }; ctx.fill()
    ctx.restore()
  }
  /// a near limb that goes across her torso comes out in front of it once she is far enough round, and goes back
  /// behind once she has come back round or it no longer crosses her
  func pupOrder(_ P: PParts, _ mo: PupMo?) -> (near: [PLimb], far: [PLimb]) {
    var near: [PLimb] = [], far: [PLimb] = []
    for (k, l) in P.limbs.enumerated() {
      if let mo = mo {
        let on = l.z > PUP.turn[1] && l.across > 0.5, off = l.z < PUP.turn[0] || l.across < 0.15
        let want = on ? true : off ? false : mo.fw[k] > 0.5
        mo.fw[k] = mo.dt > 0 ? clamp(mo.fw[k] + (want ? 1 : -1) * mo.dt / 0.09, 0, 1) : mo.fw[k]
        l.w = smooth01(mo.fw[k])
      } else { l.w = 0 }
      if l.w > 0.004 { near.append(l) } else { far.append(l) }
    }
    return (near, far)
  }
  /// mo: how she goes (pupMotion), or nothing for a puppet that is not moving on the stage
  func pupDraw(_ X: [Double], _ Y: [Double], _ s: Double, _ mo: PupMo?) {
    let T = mo?.T ?? 0, P = pupParts(X, Y, s, T), small = s * sc < 0.42
    let (near, far) = pupOrder(P, mo)
    for l in far { pupLimb(l, !small) }
    // while a near limb is still coming round, it is drawn behind her too
    for l in near where l.w < 0.996 { pupLimb(l, !small) }
    if !small {
      // only the pieces next to the torso can be in its shadow
      var under: [PShape] = []
      for l in far { under.append(l.up); under.append(l.ball) }
      for l in near where l.w < 0.5 { under.append(l.up); under.append(l.ball) }
      // the torso grown by as much as the shadow reaches on either side, and moved away from the light by the rest
      let a = PUP.contact[2] * s, o = PUP.contact[1] * s - a, c = P.torso.c!, ox = -GLX * o, oy = -GLY * o
      pupCast([.cap([c[0] + ox, c[1] + oy, c[2] + ox, c[3] + oy, c[4] + a, c[5] + a])], under, 0, 0, 0, PUP.contact[0])
    }
    // turned, the lit side of her torso moves to the near side and its shade grows on the far one
    let ax = P.dy, ay = -P.dx, tm = -PUP.turn[3] * T
    let ink = BODY.ink
    pupTones([P.torso], ink, ax * tm, ay * tm, M.abs(T) * 0.06, PUP.round)
    if !small {
      // the shadows on her torso, cut out by it in one go: her head's under the chin, and a near limb's
      let C = PUP.chin, dn = C[1] * s, o = C[2] * s, nf = PUP.near[1] * s
      ctx.save()
      ctx.beginPath(); pupShape(P.torso, 0, 0, 0); ctx.clip()
      ctx.fillStyle = rgba(30, 22, 14, C[0])
      ctx.beginPath(); pupShape(P.head, P.dx * dn - GLX * o, P.dy * dn - GLY * o, C[3] * s); ctx.fill()
      for l in near {
        ctx.fillStyle = rgba(30, 22, 14, fixed(PUP.near[0] * l.w, 3))
        ctx.beginPath(); for q in [l.up, l.low, l.end] { pupShape(q, -GLX * nf, -GLY * nf, 0) }; ctx.fill()
      }
      ctx.restore()
    }
    for l in near { ctx.globalAlpha = l.w; pupLimb(l, !small) }
    ctx.globalAlpha = 1
    pupTones([P.head], ink, ax * tm * 0.6, ay * tm * 0.6, 0, PUP.round)
  }
  /// her outline in one fill: a ghost, a shadow on the cloth
  func pupOutline(_ X: [Double], _ Y: [Double], _ s: Double) {
    let P = pupParts(X, Y, s, 0)
    ctx.beginPath()
    for l in P.limbs { pupShape(l.up, 0, 0, 0); pupShape(l.low, 0, 0, 0); pupShape(l.end, 0, 0, 0) }
    pupShape(P.torso, 0, 0, 0); pupShape(P.head, 0, 0, 0)
    ctx.fill()
  }
  /// a puppet that is fading is drawn whole on a layer of her own and laid down faint, so that her parts do not show
  /// through one another
  func pupFaint(_ X: [Double], _ Y: [Double], _ s: Double, _ alpha: Double, _ mo: PupMo?, _ glass: Bool) {
    var x0 = Double.infinity, y0 = Double.infinity, x1 = -Double.infinity, y1 = -Double.infinity
    for i in 0..<13 { x0 = M.min(x0, X[i]); x1 = M.max(x1, X[i]); y0 = M.min(y0, Y[i]); y1 = M.max(y1, Y[i]) }
    let pad = 13 * s, T = ctx.getTransform()
    let xs = [x0 - pad, x1 + pad], ys = [y0 - pad, y1 + pad]
    var bx = Double.infinity, by = Double.infinity, ex = -Double.infinity, ey = -Double.infinity
    for x in xs {
      for y in ys {
        let u = T.a * x + T.c * y + T.e, v = T.b * x + T.d * y + T.f
        bx = M.min(bx, u); ex = M.max(ex, u); by = M.min(by, v); ey = M.max(ey, v)
      }
    }
    bx = M.floor(bx); by = M.floor(by)
    let w = M.ceil(ex) - bx, h = M.ceil(ey) - by
    // (not a number: a canvas would draw nothing)
    guard w > 0, h > 0, w <= 4096, h <= 4096 else { return }
    let iw = Int(w), ih = Int(h)
    var cv = pupCv ?? ctx.makeCanvas(300, 150)  // a new canvas is 300 by 150
    if cv.width < iw || cv.height < ih { cv = ctx.makeCanvas(max(cv.width, iw), max(cv.height, ih)) }
    pupCv = cv
    cv.setTransform(1, 0, 0, 1, 0, 0); cv.clearRect(0, 0, w, h)
    cv.setTransform(T.a, T.b, T.c, T.d, T.e - bx, T.f - by)
    let keep = ctx
    ctx = cv
    if glass { glassDraw(X, Y, s, mo) } else { pupDraw(X, Y, s, mo) }
    ctx = keep
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = alpha
    ctx.drawImage(cv, 0, 0, w, h, bx, by, w, h)
    ctx.restore()
  }

  // ---------- a glass puppet ----------
  // She is the same puppet blown in clear glass: a breath of cool tint over each part; its wall, seen edge on all
  // round it, a bright line with a hair of dark outside it; the lamp as a flat streak; the light that goes through her
  // gathered in a crescent inside her far side. Her joints, hands and feet are beads of frosted glass.

  /// a ring between q shrunk by k0 and q shrunk by k1 and moved by (mx, my)
  func glassRing(_ q: PShape, _ k0: Double, _ k1: Double, _ mx: Double, _ my: Double) {
    ctx.beginPath(); pupShape(q, 0, 0, k0); pupShape(q, mx, my, k1); ctx.fill(.evenodd)
  }
  /// what of q shrunk by k is not under the same moved by (mx, my): a crescent inside it
  func glassCrescent(_ q: PShape, _ k: Double, _ mx: Double, _ my: Double) {
    ctx.save(); ctx.beginPath(); pupShape(q, 0, 0, k); ctx.clip()
    ctx.beginPath(); ctx.rect(-1e4, -1e4, 2e4, 2e4); pupShape(q, mx, my, k); ctx.fill(.evenodd)
    ctx.restore()
  }
  /// the lamp in a part: a flat streak along the lit side of a long one, a small oval on the lit side of a round one
  func glassStreak(_ q: PShape, _ r: Double, _ d: [Double], _ round: Bool) {
    ctx.beginPath()
    if let c = q.c {
      let u0 = round ? 0.08 : 0.14, u1 = round ? 0.5 : 0.62, o = r * (round ? 0.52 : 0.46), w = r * (round ? 0.12 : 0.16)
      let x = { (u: Double) -> Double in c[0] + (c[2] - c[0]) * u + d[0] * o }
      let y = { (u: Double) -> Double in c[1] + (c[3] - c[1]) * u + d[1] * o }
      pupShape(.cap([x(u0), y(u0), x(u1), y(u1), w, w * 0.7]), 0, 0, 0)
    } else if let e = q.e {
      let R = M.min(e[2], e[3]), x = e[0] + d[0] * R * 0.5, y = e[1] + d[1] * R * 0.5, a = M.atan2(d[1], d[0]) + PI / 2
      ctx.moveTo(x + M.cos(a) * R * 0.28, y + M.sin(a) * R * 0.28); ctx.ellipse(x, y, R * 0.28, R * 0.13, a, 0, PI2)
    }
    ctx.fill()
  }
  /// a bead of frosted glass: the hair of dark round it, its shade tone, then its lit side
  func glassBead(_ q: PShape, _ s: Double) {
    let r = pupR(q), d = pupLit(q), e = 0.32 * s, m = r * 0.26
    ctx.fillStyle = GLASS.edge; ctx.beginPath(); pupShape(q, 0, 0, 0); ctx.fill()
    ctx.fillStyle = GLASS.bead[0]; ctx.beginPath(); pupShape(q, 0, 0, e); ctx.fill()
    ctx.fillStyle = GLASS.bead[1]; ctx.beginPath(); pupShape(q, d[0] * m, d[1] * m, e + m); ctx.fill()
  }
  /// one part of her in glass; round: her torso or her head
  func glassPart(_ q: PShape, _ s: Double, _ small: Bool, _ round: Bool = false) {
    let r = pupR(q), d = pupLit(q), e = 0.32 * s, w = (round ? 0.7 : 0.5) * s, m = (round ? 0.36 : 0.26) * s
    ctx.fillStyle = GLASS.tint; ctx.beginPath(); pupShape(q, 0, 0, 0); ctx.fill()
    if !small { ctx.fillStyle = GLASS.caustic; glassCrescent(q, e + w + 0.3 * s, d[0] * r * 0.32, d[1] * r * 0.32) }
    ctx.fillStyle = GLASS.edge; glassRing(q, 0, e, 0, 0)
    ctx.fillStyle = GLASS.wall; glassRing(q, e, e + w, -d[0] * m, -d[1] * m)
    if !small { ctx.fillStyle = GLASS.hi; glassStreak(q, r, d, round) }
  }
  func glassDraw(_ X: [Double], _ Y: [Double], _ s: Double, _ mo: PupMo?) {
    let T = mo?.T ?? 0, P = pupParts(X, Y, s, T), small = s * sc < 0.42
    let (near, far) = pupOrder(P, mo)
    let limb = { (l: PLimb) in
      self.glassPart(l.up, s, small); self.glassPart(l.low, s, small); self.glassBead(l.end, s); self.glassBead(l.ball, s)
    }
    let outside = { (q: PShape) in
      self.ctx.beginPath(); self.ctx.rect(-1e4, -1e4, 2e4, 2e4); self.pupShape(q, 0, 0, 0); self.ctx.clip(.evenodd)
    }
    ctx.save(); outside(P.head); outside(P.torso)
    for l in far { limb(l) }
    for l in near where l.w < 0.996 { limb(l) }
    ctx.restore()
    ctx.save(); outside(P.head)
    glassPart(P.torso, s, small, true)
    for l in near { ctx.globalAlpha = l.w; limb(l) }
    ctx.restore()
    glassPart(P.head, s, small, true)
  }

  /// one puppet from position arrays; a ghost is the same outline, flat and faint; glass: a puppet of glass
  func drawBody(_ X: [Double], _ Y: [Double], _ s: Double, _ alpha: Double, _ flat: Bool, _ mo: PupMo? = nil,
                _ glass: Bool = false) {
    if alpha <= 0.003 { return }
    if flat { ctx.globalAlpha = alpha; ctx.fillStyle = COL.ink; pupOutline(X, Y, s); ctx.globalAlpha = 1; return }
    if alpha < 0.995 { pupFaint(X, Y, s, alpha, mo, glass); return }
    if glass { glassDraw(X, Y, s, mo) } else { pupDraw(X, Y, s, mo) }
  }
}
