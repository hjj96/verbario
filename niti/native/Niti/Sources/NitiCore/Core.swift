// Core.swift — the constants and free functions of core.js, in its order.
//
// This package is a line-by-line port of niti/src/core.js. The web build is the reference: every expression keeps
// the order of operations of the JavaScript, numbers are Doubles throughout (as in JS), and the math is V8's own
// (JSMath), so a level plays out to the same bits on the phone as in the browser. When core.js changes, this changes
// with it, and nititrace says where they part.

public let W = 400.0, H = 760.0, BAR_Y = 84.0
public let G = 1100.0, DT = 1.0 / 120.0, DT2 = DT * DT
let ITER = 10
public let PLAT_R = 5.0
let MU = 0.55

// skeleton
public let HEAD = 0, LS = 1, RS = 2, LP = 3, RP = 4, LE = 5, LH = 6, RE = 7, RH = 8, LK = 9, LF = 10, RK = 11, RF = 12, NP = 13
public let PART: [String: Int] = ["head": HEAD, "ls": LS, "rs": RS, "lp": LP, "rp": RP, "le": LE, "lh": LH, "re": RE, "rh": RH, "lk": LK, "lf": LF, "rk": RK, "rf": RF]

public typealias P2 = (x: Double, y: Double)

// poses: origin = torso centre, y down
public let REST: [P2] = [
  (0, -31),
  (-6, -9), (6, -9), (-5, 9), (5, 9),
  (-24, -9), (-42, -9), (24, -9), (42, -9),
  (-6, 30), (-7, 51), (6, 30), (7, 51),
]
public let STAND: [P2] = [
  (0, -31),
  (-6, -9), (6, -9), (-5, 9), (5, 9),
  (-9.5, 8.6), (-11, 26.5), (9.5, 8.6), (11, 26.5),
  (-6, 30), (-7, 51), (6, 30), (7, 51),
]
public let JOY: [P2] = [
  (0, -31),
  (-6, -9), (6, -9), (-5, 9), (5, 9),
  (-14, -26), (-22, -42), (14, -26), (22, -42),
  (-7, 30), (-9, 51), (7, 30), (9, 51),
]
let RAD: [Double] = [8, 6, 6, 6, 6, 4.5, 4, 4.5, 4, 4.5, 4, 4.5, 4]
let MASS: [Double] = [1.3, 1.5, 1.5, 1.5, 1.5, 0.7, 0.45, 0.7, 0.45, 0.8, 0.5, 0.8, 0.5]
public let BONES: [(Int, Int)] = [
  (LS, RS), (LP, RP), (LS, LP), (RS, RP), (LS, RP), (RS, LP),
  (HEAD, LS), (HEAD, RS), (HEAD, LP), (HEAD, RP),
  (LS, LE), (LE, LH), (RS, RE), (RE, RH),
  (LP, LK), (LK, LF), (RP, RK), (RK, RF),
]
let MINS: [(Int, Int, Double)] = [(LP, LF, 26), (RP, RF, 26), (LS, LH, 15), (RS, RH, 15), (LF, RF, 7), (LH, RH, 6)]
let CBONES: [(Int, Int, Double)] = [
  (LS, LP, 6), (RS, RP, 6), (LS, RS, 6), (LP, RP, 6),
  (LS, LE, 4), (LE, LH, 4), (RS, RE, 4), (RE, RH, 4),
  (LP, LK, 4), (LK, LF, 4), (RP, RK, 4), (RK, RF, 4),
]
let HANDS = [LH, RH]
let SNAP_AFTER = 0.32  // a heavy puppet left on a single taut string tears it after this long
// a glass puppet breaks when she hits anything hard faster than this (px/s)
public let BREAK_V = 560.0
// water: how strongly each joint floats, and how much a step in water slows what is in it
let BUOY: [Double] = [1, 3.4, 3.4, 0.95, 0.95, 0.9, 0.9, 0.9, 0.9, 0.5, 0.5, 0.5, 0.5]
let WDRAG = 0.06
public let LIP = 12.0
let ONE_BAND = 18.0  // a one-sided ledge (a gold string) takes back anything up to this far behind it
let SWIM = 42.0, SWIM_TO = 96.0
let LIT = 0.75
let T_STAND = 0.55, T_JOY = 0.8, T_FADE = 0.75, WALK_V = 64.0, QUEUE_GAP = 32.0
let YANK_UP = 0.13, YANK_HOLD = 0.07

// MARK: JavaScript's arithmetic helpers

@inline(__always) func jmin(_ a: Double, _ b: Double) -> Double { JSMath.min(a, b) }
@inline(__always) func jmax(_ a: Double, _ b: Double) -> Double { JSMath.max(a, b) }
/// JS `v || d` for a computed number
@inline(__always) func orNZ(_ v: Double, _ d: Double) -> Double { v != 0 && !v.isNaN ? v : d }
/// JS truthiness of a number
@inline(__always) func truthy(_ v: Double) -> Bool { v != 0 && !v.isNaN }
@inline(__always) func jsqrt(_ v: Double) -> Double { v.squareRoot() }
@inline(__always) func jabs(_ v: Double) -> Double { Swift.abs(v) }
@inline(__always) func jfloor(_ v: Double) -> Double { v.rounded(.down) }
@inline(__always) func jceil(_ v: Double) -> Double { v.rounded(.up) }
@inline(__always) func jsin(_ v: Double) -> Double { JSMath.sin(v) }
@inline(__always) func jcos(_ v: Double) -> Double { JSMath.cos(v) }
@inline(__always) func jhypot(_ a: Double, _ b: Double) -> Double { JSMath.hypot(a, b) }
let PI = JSMath.PI

extension Optional where Wrapped == Double {
  /// JS `x || d`
  @inline(__always) func or(_ d: Double) -> Double { if let v = self, v != 0, !v.isNaN { return v }; return d }
  /// JS `x != null ? x : d`
  @inline(__always) func nn(_ d: Double) -> Double { self ?? d }
  /// the number, NaN for undefined (as JS arithmetic does)
  @inline(__always) var v: Double { self ?? .nan }
}

@inline(__always) public func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { v < a ? a : v > b ? b : v }
@inline(__always) public func ease(_ u: Double) -> Double { u < 0.5 ? 2 * u * u : 1 - JSMath.sq(-2 * u + 2) / 2 }

// returns t along AB (0..1) where AB crosses CD, or -1
func segHit(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ cx: Double, _ cy: Double, _ dx: Double, _ dy: Double) -> Double {
  let rX = bx - ax, rY = by - ay, sX = dx - cx, sY = dy - cy
  let den = rX * sY - rY * sX
  if jabs(den) < 1e-9 { return -1 }
  let qx = cx - ax, qy = cy - ay
  let t = (qx * sY - qy * sX) / den
  let u = (qx * rY - qy * rX) / den
  if t < 0 || t > 1 || u < 0 || u > 1 { return -1 }
  return t
}
// param along CD
func segHitU(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ cx: Double, _ cy: Double, _ dx: Double, _ dy: Double) -> Double {
  let rX = bx - ax, rY = by - ay, sX = dx - cx, sY = dy - cy
  let den = rX * sY - rY * sX
  if jabs(den) < 1e-9 { return -1 }
  let qx = cx - ax, qy = cy - ay
  let t = (qx * sY - qy * sX) / den
  let u = (qx * rY - qy * rX) / den
  if t < 0 || t > 1 || u < 0 || u > 1 { return -1 }
  return u
}

func segDist(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ px: Double, _ py: Double) -> Double {
  let dx = x2 - x1, dy = y2 - y1, L2 = orNZ(dx * dx + dy * dy, 1)
  let t = jmax(0, jmin(1, ((px - x1) * dx + (py - y1) * dy) / L2))
  return jhypot(px - x1 - dx * t, py - y1 - dy * t)
}

// MARK: rigs

// rigs move anchors with time: a carriage sliding along the bar, a carriage driven once across, a turning wheel
@inline(__always) func smooth(_ u: Double) -> Double { u * u * (3 - 2 * u) }

/// where a rig is at time t: [x, y, angle]
public func rigPos(_ rig: Rig, _ t: Double) -> (Double, Double, Double) {
  let x1 = rig.x1 != nil ? rig.x1! : rig.x0.v
  func yAt(_ u: Double) -> Double { rig.y0 != nil ? rig.y0! + (rig.y1.v - rig.y0!) * u : rig.y != nil ? rig.y! : BAR_Y }
  if rig.t == "slide" {
    let u = 0.5 - 0.5 * jcos(2 * PI * (t / rig.T.v + rig.ph.or(0)))
    return (rig.x0.v + (x1 - rig.x0.v) * u, yAt(u), 0)
  }
  if rig.t == "line" {
    let dist = orNZ(jhypot(x1 - rig.x0.v, rig.y0 != nil ? rig.y1.v - rig.y0! : 0), 1)
    let u = clamp((jmax(0, t - rig.wait.or(0)) * rig.v.v) / dist, 0, 1)
    return (rig.x0.v + (x1 - rig.x0.v) * smooth(u), yAt(smooth(u)), 0)
  }
  // the puppeteer's hand: the control bar goes round a figure of eight and tilts as it goes
  if rig.t == "dance" {
    let ph = 2 * PI * (t / rig.T.v + rig.ph.or(0))
    return (rig.cx.v + rig.ax.or(0) * jsin(ph), rig.cy.v + rig.ay.or(0) * jsin(2 * ph + rig.fy.or(0)), ((rig.tilt.or(0) * PI) / 180) * jsin(ph + rig.ft.or(0)))
  }
  // a carriage in the player's hand: it stands where it was last led
  if rig.t == "car" { return (rig.x != nil ? rig.x! : rig.x0.v, rig.y != nil ? rig.y! : BAR_Y, 0) }
  // the vaga jerked from above
  if rig.t == "yank" {
    let s = yankLift(rig, t)
    return (rig.cx.v + rig.jx.or(0) * s, rig.cy.v + (rig.jy != nil ? rig.jy! : -50) * s, 0)
  }
  // scissors: they stand open, then snap shut in T seconds (after 'wait')
  if rig.t == "snip" {
    let u = clamp((t - rig.wait.or(0)) / rig.T.or(0.16), 0, 1)
    return (rig.cx.v, rig.cy.v, ((rig.open.or(34) * PI) / 180) * (1 - smooth(u)))
  }
  // wheel
  return (rig.cx.v, rig.cy.v, 2 * PI * (t / rig.T.v + rig.ph.or(0)))
}
func yankPhase(_ rig: Rig, _ t: Double) -> Double {
  let T = rig.T.or(2.4)
  return (((t / T + rig.ph.or(0)).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)) * T
}
public func yankLift(_ rig: Rig, _ t: Double) -> Double {
  let tau = yankPhase(rig, t), tu = rig.tu.or(YANK_UP), tr = rig.tr.or(0.75)
  if tau < tu { return jsin((PI / 2) * (tau / tu)) }
  if tau < tu + YANK_HOLD { return 1 }
  if tau < tu + YANK_HOLD + tr { return 1 - smooth((tau - tu - YANK_HOLD) / tr) }
  return 0
}
/// the cable of a yank: from the vaga the way it is jerked, until a little above the bar (at most 170 long)
public func yankCable(_ rig: Rig, _ x: Double, _ y: Double) -> P2 {
  let jx = rig.jx.or(0), jy = rig.jy != nil ? rig.jy! : -50, L = orNZ(jhypot(jx, jy), 1), ux = jx / L, uy = jy / L
  let len = jmin(170, (y - 7 - BAR_Y + 30) / jmax(0.3, -uy))
  return (x + ux * len, y - 7 + uy * len)
}
/// the piston that jerks a vaga: [mouthX, mouthY, topX, topY]
public func yankSleeve(_ rig: Rig) -> (Double, Double, Double, Double) {
  let jx = rig.jx.or(0), jy = rig.jy != nil ? rig.jy! : -50, L = orNZ(jhypot(jx, jy), 1), ux = jx / L, uy = jy / L
  let mx = rig.cx.v + jx + ux * 8, my = rig.cy.v - 7 + jy + uy * 8
  let room = uy < -0.2 ? (my - BAR_Y - 1) / -uy : 999, ls = jmax(12, jmin(L + 14, room))
  return (mx, my, mx + ux * ls, my + uy * ls)
}
/// where a string (or hook, or ledge) hangs on a rig: sd's dx, dy, ang as `sd.dx || 0` and so on
public func rigAnchor(_ rig: Rig, _ dx: Double, _ dy: Double, _ ang: Double, _ t: Double) -> P2 {
  let p = rigPos(rig, t)
  if rig.t == "wheel" {
    let a = p.2 + (ang * PI) / 180
    return (rig.cx.v + jcos(a) * rig.r.v, rig.cy.v + jsin(a) * rig.r.v)
  }
  if rig.t == "dance" && truthy(p.2) {
    let c = jcos(p.2), sn = jsin(p.2)
    return (p.0 + dx * c - dy * sn, p.1 + dx * sn + dy * c)
  }
  return (p.0 + dx, p.1 + dy)
}

// MARK: gold strings and ledges

/// where a gold string runs when pulled back by depth: peg, middle, peg (a ledge on springs: its two ends)
public func harpPts(_ h: Harp, _ depth: Double) -> [P2] {
  if h.kind == "ledge" { let ox = -h.nx * depth, oy = -h.ny * depth; return [(h.x1 + ox, h.y1 + oy), (h.x2 + ox, h.y2 + oy)] }
  return [(h.x1, h.y1), ((h.x1 + h.x2) / 2 - h.nx * depth, (h.y1 + h.y2) / 2 - h.ny * depth), (h.x2, h.y2)]
}
// move a ledge segment, keeping its normal on the given side
func setSeg(_ pl: Platform, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ rnx: Double, _ rny: Double) {
  pl.x1 = x1; pl.y1 = y1; pl.x2 = x2; pl.y2 = y2
  let dx = x2 - x1, dy = y2 - y1, L2 = orNZ(dx * dx + dy * dy, 1e-9), L = jsqrt(L2)
  var nx = -dy / L, ny = dx / L
  if nx * rnx + ny * rny < 0 { nx = -nx; ny = -ny }
  pl.dx = dx; pl.dy = dy; pl.invL2 = 1 / L2; pl.L = L; pl.nx = nx; pl.ny = ny
  pl.minx = jmin(x1, x2); pl.maxx = jmax(x1, x2); pl.miny = jmin(y1, y2); pl.maxy = jmax(y1, y2)
}
// how far a point was in front of a one-sided ledge a step ago (the ledge has moved by hv since)
@inline(__always) func prevSd(_ pl: Platform, _ px: Double, _ py: Double) -> Double {
  let hv = pl.hv!
  let u = clamp(((px - pl.x1) * pl.dx + (py - pl.y1) * pl.dy) * pl.invL2, 0, 1)
  let vx = hv[0] + (hv[2] - hv[0]) * u, vy = hv[1] + (hv[3] - hv[1]) * u
  return (px - pl.x1 + vx) * pl.nx + (py - pl.y1 + vy) * pl.ny
}

// MARK: drawing helpers the UI shares

public func sagPath(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ len: Double, _ N: Int) -> [P2] {
  let dx = bx - ax, dy = by - ay, d = jsqrt(dx * dx + dy * dy)
  var pts: [P2] = []
  pts.reserveCapacity(N + 1)
  let n = Double(N)
  if d >= len - 0.5 {
    for k in 0...N { let kk = Double(k); pts.append((ax + (dx * kk) / n, ay + (dy * kk) / n)) }
  } else {
    let sag = (jsqrt(jmax(0, len * len - d * d)) / 2) * 0.85
    let cx = ax + dx / 2, cy = ay + dy / 2 + 2 * sag
    for k in 0...N {
      let u = Double(k) / n, v = 1 - u
      pts.append((v * v * ax + 2 * v * u * cx + u * u * bx, v * v * ay + 2 * v * u * cy + u * u * by))
    }
  }
  return pts
}

/// how far a plate's cap has gone in
public func plateSink(_ pl: Platform, _ t: Double) -> Double {
  let ago = t - pl.pressT
  if pl.pressed {
    let k = clamp(ago / 0.1, 0, 1)
    return 2.6 * (k < 1 ? k * k * (3 - 2 * k) * 1.12 : 1 + 0.12 * JSMath.exp(-(ago - 0.1) * 30) * jcos((ago - 0.1) * 60))
  }
  let k = clamp(ago / 0.16, 0, 1)
  return pl.pressT > -1 ? 2.6 * (1 - k * k * (3 - 2 * k)) : 0
}

// a cannon's aiming handle: a ring standing up from the middle of the barrel (on its upper side)
func aimSide(_ c: Cannon) -> Double {
  let m = c.aim != nil ? (c.aim![0] + c.aim![1]) / 2 : c.ang
  return jcos((m * PI) / 180) >= 0 ? -1 : 1
}
public func aimHandle(_ c: Cannon, _ a: Double) -> P2 {
  let L = c.len * 0.55, b = a + (aimSide(c) * PI) / 2
  return (c.x + jcos(a) * L + jcos(b) * 16, c.y + jsin(a) * L + jsin(b) * 16)
}
/// the barrel angle (degrees) that puts the handle under a finger at (px, py)
public func aimFromPointer(_ c: Cannon, _ px: Double, _ py: Double) -> Double {
  let d = JSMath.atan2(aimSide(c) * 16, c.len * 0.55)
  var a = ((JSMath.atan2(py - c.y, px - c.x) - d) * 180) / PI
  while a - c.ang > 180 { a -= 360 }
  while a - c.ang < -180 { a += 360 }
  return a
}

public func mixPose(_ a: [P2], _ b: [P2], _ k: Double) -> [P2] {
  var out: [P2] = []
  out.reserveCapacity(NP)
  for i in 0..<NP { out.append((a[i].x + (b[i].x - a[i].x) * k, a[i].y + (b[i].y - a[i].y) * k)) }
  return out
}
public func walkPose(_ sw: Double, _ dir: Double, _ cs: Double) -> [P2] {
  var p = STAND
  func lift(_ v: Double) -> Double { jmax(0, v) * 5 }
  p[LF] = (-7 + dir * 8 * sw, 51 - lift(cs))
  p[RF] = (7 - dir * 8 * sw, 51 - lift(-cs))
  p[LK] = ((-5 + p[LF].x) / 2 + dir * 3, 30 - lift(cs) * 0.5)
  p[RK] = ((5 + p[RF].x) / 2 + dir * 3, 30 - lift(-cs) * 0.5)
  p[LH] = (-11 - dir * 6 * sw, 25.5)
  p[RH] = (11 + dir * 6 * sw, 25.5)
  p[LE] = (-9.5 - dir * 2.5 * sw, 8.6)
  p[RE] = (9.5 + dir * 2.5 * sw, 8.6)
  return p
}
