// Bodies.swift — the things on the stage, as core.js makes them (makePuppet, makeWeight, makePlank, makePlatform,
// makeHarp and the object literals of the World constructor).
//
// Joint arrays are raw buffers: like a Float64Array they are shared, not copied, when handed around.

public enum Mode: String { case phys, save, gone, lost, cannon }

@inline(__always) func buffer<T>(_ n: Int, _ v: T) -> UnsafeMutablePointer<T> {
  let p = UnsafeMutablePointer<T>.allocate(capacity: n)
  p.initialize(repeating: v, count: n)
  return p
}

public final class Puppet {
  public let id: Int
  public let s: Double
  public let heavy: Bool, small: Bool, glass: Bool
  public var broken = false
  public let x = buffer(NP, 0.0), y = buffer(NP, 0.0), px = buffer(NP, 0.0), py = buffer(NP, 0.0)
  public let im = buffer(NP, 0.0), r = buffer(NP, 0.0)
  public let cn = buffer(NP, UInt8(0)), cnx = buffer(NP, 0.0), cny = buffer(NP, 0.0), cd = buffer(NP, 0.0)
  public let cpl = buffer(NP, 0), vpre = buffer(NP, 0.0), vset = buffer(NP, UInt8(0))
  public let bones: [(Int, Int, Double)]
  public let mins: [(Int, Int, Double)]
  public var mode: Mode = .phys
  public var free = false, restT = 0.0, stuck = false, alpha = 1.0, lastImpact = -1.0, strain = 0.0
  public var saveT = 0.0, standX = 0.0, floorY = 0.0, walkDur = 0.0, dir = 1.0
  public var fromX: [Double]? = nil, fromY: [Double]? = nil
  public var door: Door? = nil
  public var atX = 0.0, walked = 0.0
  public var inT: Double? = nil
  public var doorX0 = 0.0, doorY0 = 0.0
  // set as the world runs
  public var vcx = 0.0, vcy = 0.0
  public var padT = 0.0  // undefined until the first bounce; `p.padT || -9`
  public var strainS = -1
  public var hp: P2? = nil
  public var inW = false

  init(_ d: J, _ id: Int) {
    self.id = id
    let s = d["scale"].or(d["heavy"].truthy ? 1.22 : d["small"].truthy ? 0.74 : 1)
    self.s = s
    heavy = d["heavy"].truthy
    small = d["small"].truthy || s < 0.9
    glass = d["glass"].truthy
    bones = BONES.map { ($0.0, $0.1, jhypot(REST[$0.0].x - REST[$0.1].x, REST[$0.0].y - REST[$0.1].y) * s) }
    mins = MINS.map { ($0.0, $0.1, $0.2 * s) }
    let mScale = d["heavy"].truthy ? s * s * 1.6 : s * s
    let ang = (d["angle"].or(0) * PI) / 180, c = jcos(ang), sn = jsin(ang)
    let dx = d["x"].num.v, dy = d["y"].num.v
    for i in 0..<NP {
      let lx = REST[i].x * s, ly = REST[i].y * s
      x[i] = dx + lx * c - ly * sn; px[i] = x[i]
      y[i] = dy + lx * sn + ly * c; py[i] = y[i]
      im[i] = 1 / (MASS[i] * mScale)
      r[i] = RAD[i] * s
    }
  }
  deinit {
    for b in [x, y, px, py, im, r, cnx, cny, cd, vpre] { b.deallocate() }
    cn.deallocate(); vset.deallocate(); cpl.deallocate()
  }
  /// the middle of her torso
  public var torso: P2 { ((x[LS] + x[RS] + x[LP] + x[RP]) / 4, (y[LS] + y[RS] + y[LP] + y[RP]) / 4) }
}

// a sandbag: one heavy round point
public final class Weight {
  public let id: Int
  public var x: Double, y: Double, px: Double, py: Double
  public let r: Double
  public var im: Double
  public let lift: Double
  public var cn = 0, cnx = 0.0, cny = 0.0, cd = 0.0, cpl = 0, vpre = 0.0, vset = 0
  public var lastImpact = -1.0, gone = false
  // a sandbag with a hole: sand runs out of it at sand per second until only empty is left
  public let sand: Double
  public var m: Double
  public let m0: Double, empty: Double
  public var leak: Bool, leakT: Double
  public var popT: Double? = nil
  public var freed = false
  public var inW = false

  init(_ d: J, _ id: Int) {
    self.id = id
    x = d["x"].num.v; y = d["y"].num.v; px = x; py = y
    r = d["r"].or(12); im = 1 / d["m"].or(18); lift = d["lift"].or(0)
    sand = d["sand"].or(0); m = d["m"].or(18); m0 = d["m"].or(18); empty = d["empty"].nn(3)
    leak = d["sand"].truthy && !d["sandWait"].truthy
    leakT = d["sand"].truthy && !d["sandWait"].truthy ? 0 : -9
  }
}

// a seesaw: a rigid plank turning around a pivot, limited to +-max degrees; or a beam: a free rigid bar that hangs on
// strings (a trapeze, a hanging ledge, a balance)
public final class Plank {
  public let id: Int
  public let free: Bool
  public let cx: Double, cy: Double, hl: Double, f: Double, len: Double, max: Double, r: Double, im: Double
  public let lipA: Bool, lipB: Bool, mu: Double
  public let kind: String?
  public var ax: Double, ay: Double, bx: Double, by: Double, pax: Double, pay: Double, pbx: Double, pby: Double
  public var hitT = -9.0
  public var ground = 0
  public var atLimit = false

  init(_ d: J, _ id: Int) {
    self.id = id
    if d["beam"].truthy {
      let x1 = d["x1"].num.v, y1 = d["y1"].num.v, x2 = d["x2"].num.v, y2 = d["y2"].num.v
      let len = jhypot(x2 - x1, y2 - y1)
      free = true; cx = (x1 + x2) / 2; cy = (y1 + y2) / 2; hl = len / 2; f = 0.5; self.len = len; max = 9
      r = d["r"].or(PLAT_R); im = 1 / d["m"].or(4)
      let lips = d["lips"].or("")
      lipA = lips.contains("l"); lipB = lips.contains("r"); mu = d["mu"].nn(0.6); kind = d["kind"].or("ledge")
      ax = x1; ay = y1; bx = x2; by = y2; pax = x1; pay = y1; pbx = x2; pby = y2
      return
    }
    let dl = d["len"].num.v
    let hl = dl / 2, a = (d["angle"].or(0) * PI) / 180, f = d["pivot"].nn(0.5)
    let x = d["x"].num.v, y = d["y"].num.v
    let ax = x - jcos(a) * dl * f, ay = y - jsin(a) * dl * f
    let bx = x + jcos(a) * dl * (1 - f), by = y + jsin(a) * dl * (1 - f)
    free = false; cx = x; cy = y; self.hl = hl; self.f = f; len = dl; max = (d["max"].or(24) * PI) / 180; r = PLAT_R; im = 1 / d["m"].or(3)
    let lips = d["lips"].or("lr")
    lipA = lips.contains("l"); lipB = lips.contains("r"); mu = d["mu"].nn(0.6); kind = nil
    self.ax = ax; self.ay = ay; self.bx = bx; self.by = by; pax = ax; pay = ay; pbx = bx; pby = by
  }
}

public final class Platform {
  public let idx: Int
  public var x1: Double, y1: Double, x2: Double, y2: Double, dx: Double, dy: Double, invL2: Double, L: Double, nx: Double, ny: Double
  public var r = PLAT_R
  public let door: Bool, pad: Bool, slide: Bool, bounce: Double
  public let plate: Bool, hold: Bool, gate: Bool, inv: Bool, and: Bool
  public var off = false, openT = -9.0, pressed = false, pressT = -9.0, load = 0, lastLoad = -9.0
  public var gates: [Int] = [], plates: [Int] = [], rel: [Int] = [], runs: [Int] = []
  public var base = -1, face = 1.0, vx = 0.0, vy = 0.0, mover = false
  public var mu: Double
  public var minx: Double, maxx: Double, miny: Double, maxy: Double
  public var hitT = -9.0
  public var fans: [Int]? = nil, bags: [Int]? = nil
  // a gold string's segment: one-sided, and how its ends moved in the last step
  public var harp: Int? = nil
  public var one = false
  public var hv: [Double]? = nil
  // a knob of a hoop's rim
  public var rim: Int? = nil

  init(_ idx: Int, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ f: String = "", _ bounce: Double = 0) {
    self.idx = idx
    self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2
    let dx = x2 - x1, dy = y2 - y1, L2 = dx * dx + dy * dy, L = jsqrt(L2)
    var nx = -dy / L, ny = dx / L
    if ny > 0 || (ny == 0 && nx > 0) { nx = -nx; ny = -ny }
    self.dx = dx; self.dy = dy; invL2 = 1 / L2; self.L = L; self.nx = nx; self.ny = ny
    door = f.contains("door"); pad = f.contains("pad"); slide = f.contains("slide"); self.bounce = orNZ(bounce, 0.92)
    plate = f.contains("plate"); hold = f.contains("hold"); gate = f.contains("gate"); inv = f.contains("inv"); and = f.contains("and")
    mu = f.contains("slide") ? 0.1 : MU
    minx = jmin(x1, x2); maxx = jmax(x1, x2); miny = jmin(y1, y2); maxy = jmax(y1, y2)
  }
  /// a level's ledge: [x1, y1, x2, y2, flags?, bounce?]
  convenience init(_ d: J, _ idx: Int) {
    self.init(idx, d[0].num.v, d[1].num.v, d[2].num.v, d[3].num.v, d[4].or(""), d[5].or(0))
  }
}

// a gold string: taut between two pegs, it carries whatever lands on it like a ledge; pulled back and let go, it snaps
// straight and throws what lies on it. kind 'ledge': a grey ledge hung on two gold springs
public final class Harp {
  public let id: Int
  public let kind: String
  public let x1: Double, y1: Double, x2: Double, y2: Double, nx: Double, ny: Double, L: Double, top: Double
  public let d: [Double]
  public let v: Double, tau: Double, pow: Double
  public var depth = 0.0, target = 0.0, rel = false, snap = -1.0, from = 0.0
  public var segs: [Int] = []
  public var hitT = -9.0, moving = false

  init(_ dd: J, _ i: Int) {
    id = i
    x1 = dd["x1"].num.v; y1 = dd["y1"].num.v; x2 = dd["x2"].num.v; y2 = dd["y2"].num.v
    let dx = x2 - x1, dy = y2 - y1, L = orNZ(jhypot(dx, dy), 1)
    var nx = -dy / L, ny = dx / L
    if ny > 0 || (ny == 0 && nx > 0) { nx = -nx; ny = -ny }
    if dd["flip"].truthy { nx = -nx; ny = -ny }
    self.nx = nx; self.ny = ny; self.L = L
    kind = dd["kind"].or("string")
    top = dd["top"].nn(BAR_Y)
    d = (dd["d"].truthy ? dd["d"].numbers : [20, 40, 60]).sorted()
    v = dd["v"].or(170); tau = dd["tau"].or(0.1); pow = dd["pow"].or(14)
  }
}

// a circus hoop: a ring standing across the stage, seen edge on; a puppet that flies through between its knobs lights it
public final class Hoop {
  public let id: Int
  public let x: Double, y: Double, r: Double, ux: Double, uy: Double, ax: Double, ay: Double, bx: Double, by: Double
  public var done = false, doneT = -9.0, hitT = -9.0
  public var rims: [Int] = []
  init(id: Int, x: Double, y: Double, r: Double, ux: Double, uy: Double) {
    self.id = id; self.x = x; self.y = y; self.r = r; self.ux = ux; self.uy = uy
    ax = x - ux * r; ay = y - uy * r; bx = x + ux * r; by = y + uy * r
  }
}

// a rig: a carriage, a wheel, a dance of the hand, a yank, scissors. Its def as the level gives it; a carriage in the
// player's hand keeps its live x, the mark it is led to and whether it is running in the world's copy of it
public final class Rig {
  public let def: J
  public let t: String?
  public let x0: Double?, x1: Double?, y0: Double?, y1: Double?, y: Double?
  public let T: Double?, ph: Double?, v: Double?, wait: Double?
  public let cx: Double?, cy: Double?, ax: Double?, ay: Double?, fy: Double?, tilt: Double?, ft: Double?
  public let jx: Double?, jy: Double?, tu: Double?, tr: Double?, open: Double?, r: Double?, ang: Double?
  public let notches: [Double]?
  public var x: Double? = nil
  public var target = 0.0
  public var moving = false
  public var plat = false

  init(_ d: J) {
    def = d
    t = d["t"].str
    x0 = d["x0"].num; x1 = d["x1"].num; y0 = d["y0"].num; y1 = d["y1"].num; y = d["y"].num
    T = d["T"].num; ph = d["ph"].num; v = d["v"].num; wait = d["wait"].num
    cx = d["cx"].num; cy = d["cy"].num; ax = d["ax"].num; ay = d["ay"].num; fy = d["fy"].num; tilt = d["tilt"].num; ft = d["ft"].num
    jx = d["jx"].num; jy = d["jy"].num; tu = d["tu"].num; tr = d["tr"].num; open = d["open"].num; r = d["r"].num; ang = d["ang"].num
    notches = d["notches"].truthy ? d["notches"].numbers : nil
    if t == "car" { x = x0.v; target = x0.v; moving = false }
  }
}

// a ledge carried by a rig: a lift, a shuttle, a seat on a wheel
public final class Mover {
  public let pl: Int, rig: Int, ang: Double, x1: Double, y1: Double, x2: Double, y2: Double
  public let a0: P2
  init(pl: Int, rig: Int, ang: Double, x1: Double, y1: Double, x2: Double, y2: Double, a0: P2) {
    self.pl = pl; self.rig = rig; self.ang = ang; self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2; self.a0 = a0
  }
}

// one half of a pair of shears (a 'snip' rig); shut, it cuts any string that runs into it
public final class Blade {
  public let id: Int, rig: Int
  public let side: Double, len: Double
  public var x1 = 0.0, y1 = 0.0, x2 = 0.0, y2 = 0.0, off = true
  init(id: Int, rig: Int, side: Double, len: Double) { self.id = id; self.rig = rig; self.side = side; self.len = len }
}

// the puppeteer's own thread: it holds the hand (a rig)
public final class Master {
  public let rig: Int
  public var alive = true, t = -9.0
  init(rig: Int) { self.rig = rig }
}

public enum HookState: String { case ready, holding, spent }

// a red hook: on its own string from the bar, under a beam, or riding a carriage
public final class Hook {
  public let id: Int
  public var beam: Int? = nil, bu = 0.0
  public var rig: Int? = nil, dx = 0.0, ang = 0.0
  public var x: Double, y: Double
  public let r = 18.0
  public var ax: Double, ay: Double
  public let len: Double
  public var k = 0.0, rest = 0.0
  public var state: HookState = .ready
  public var sid = -1, t = -9.0
  init(id: Int, x: Double, y: Double, ax: Double, ay: Double, len: Double) {
    self.id = id; self.x = x; self.y = y; self.ax = ax; self.ay = ay; self.len = len
  }
}

public final class Spark {
  public let id: Int
  public let x: Double, y: Double, r = 13.0
  public var taken = false, t = -9.0
  init(id: Int, x: Double, y: Double) { self.id = id; self.x = x; self.y = y }
}

/// a string's end: a fixed anchor (a), a puppet joint (p), a sandbag (w) or a point on a beam (k)
public final class End {
  public enum Kind: String { case a, p, w, k }
  public let t: Kind
  public var x = 0.0, y = 0.0
  public let id: Int, part: Int
  public let u: Double
  init(anchor x: Double, _ y: Double) { t = .a; self.x = x; self.y = y; id = -1; part = 0; u = 0 }
  init(puppet id: Int, _ part: Int) { t = .p; self.id = id; self.part = part; u = 0 }
  init(weight id: Int) { t = .w; self.id = id; part = 0; u = 0 }
  init(beam id: Int, _ u: Double) { t = .k; self.id = id; part = 0; self.u = u }
}

/// a string: fixed to an anchor (fix), a link between two bodies (link), or a rope over a pulley
public final class Str {
  public enum Kind: String { case fix, link, pulley }
  public let kind: Kind
  public let A: End, B: End
  public var K: P2 = (0, 0), K2: P2 = (0, 0)
  public var span = 0.0
  public var len: Double
  public var wrap = 0.0
  public var rig: Int? = nil
  public var rdx = 0.0, rdy = 0.0, ang = 0.0
  public var cable = false
  public var hT: Double? = nil, h0 = 0.0
  public var elastic = false, k = 0.0
  public var id = 0, alive = true, t = 0.0, hook = -1
  public var pup = -1, part = 0
  public var ax: Double? = nil, ay: Double? = nil
  public var latch: Int? = nil
  public var len0 = 0.0
  public var handle: Int? = nil
  public var hand = false
  public var palm: Int? = nil
  init(_ kind: Kind, _ A: End, _ B: End, _ len: Double) { self.kind = kind; self.A = A; self.B = B; self.len = len }
}

// an open palm: a small white ring on a puppet's hand; a free puppet who flies past takes it
public final class Palm {
  public let id: Int, pid: Int, part: Int
  public var state = "open", sid = -1, t = -9.0
  init(id: Int, pid: Int, part: Int) { self.id = id; self.pid = pid; self.part = part }
}

public struct Wings { public let y1: Double, y2: Double, m: Double }

// a wind machine: it blows along ang over a strip len long and w wide, weaker far away
public final class Fan {
  public let id: Int
  public let x: Double, y: Double, ux: Double, uy: Double, len: Double, w: Double, f: Double
  public var on = true, onT = 0.0
  init(id: Int, x: Double, y: Double, ux: Double, uy: Double, len: Double, w: Double, f: Double) {
    self.id = id; self.x = x; self.y = y; self.ux = ux; self.uy = uy; self.len = len; self.w = w; self.f = f
  }
}

// a circus cannon: a free puppet that drops into its muzzle is loaded, and a moment later fired along the barrel
public final class Cannon {
  public let id: Int
  public let x: Double, y: Double
  public var ang: Double, target: Double
  public let len: Double, power: Double, delay: Double
  public let aim: [Double]?
  public var load = -1, loadT = -9.0, fired = 0, cool = -9.0
  init(_ c: J, _ i: Int) {
    id = i; x = c["x"].num.v; y = c["y"].num.v; ang = c["ang"].num.v; target = ang
    len = c["len"].or(52); power = c["power"].or(720); delay = c["delay"].nn(0.45)
    aim = c["aim"].truthy ? c["aim"].numbers : nil
  }
}

// water: a pool between two walls of the level
public final class Pool {
  public let id: Int
  public let x1: Double, x2: Double, y0: Double, bottom: Double
  public var y: Double
  public var ctl = false
  init(_ q: J, _ i: Int) { id = i; x1 = q["x1"].num.v; x2 = q["x2"].num.v; y0 = q["y"].num.v; y = y0; bottom = q["bottom"].num.v }
}

// a fly line: a white ring on a rope over wheels (or a winch, or a valve)
public final class Handle {
  public let id: Int
  public let kind: String
  public let x: Double, y: Double
  public let sx: Double?, sy: Double?
  public let pipe: J
  public let strings: [Int]
  public let pool: Int?
  public let max: Double
  public let notches: [Double]
  public let step: Double
  public var pull = 0.0, target = 0.0
  public let v: Double
  public var moving = false
  init(_ h: J, _ i: Int) {
    id = i
    let max0 = h["max"].or(110)
    let notches = h["notches"].truthy ? h["notches"].numbers : [0, max0]
    var gaps: [Double] = []
    for k in 1..<Swift.max(1, notches.count) { let d = jabs(notches[k] - notches[k - 1]); if d > 0 { gaps.append(d) } }
    kind = h["kind"].or("ring"); x = h["x"].num.v; y = h["y"].num.v; sx = h["sx"].num; sy = h["sy"].num; pipe = h["pipe"]
    strings = h["strings"].items.map { $0.int ?? -1 }
    pool = h["pool"].int
    max = max0
    self.notches = notches
    var mn = Double.infinity
    for g in gaps { mn = jmin(mn, g) }
    step = h["step"].or(gaps.count > 0 ? mn : 25)
    v = h["v"].or(h["kind"].str == "valve" ? 46 : 150)
  }
}

public final class Door {
  public let id: Int
  public var x: Double, y: Double
  public let w = 38.0, h = 66.0
  public let plat: Int
  init(id: Int, x: Double, y: Double, plat: Int) { self.id = id; self.x = x; self.y = y; self.plat = plat }
}

/// a cosmetic dangling thread; pinA holds its first point, pinB its last
public final class Chain {
  public let n: Int
  public let x: UnsafeMutablePointer<Double>, y: UnsafeMutablePointer<Double>, px: UnsafeMutablePointer<Double>, py: UnsafeMutablePointer<Double>
  public var seg = 0.0
  public var pinA: End?, pinB: End?
  public var alpha = 1.0, fade = false
  public let cable: Bool, elastic: Bool
  public let tail: Bool, born: Double
  public var quick = false
  init(n: Int, pinA: End?, pinB: End?, cable: Bool, elastic: Bool, born: Double) {
    self.n = n
    x = buffer(n, 0.0); y = buffer(n, 0.0); px = buffer(n, 0.0); py = buffer(n, 0.0)
    self.pinA = pinA; self.pinB = pinB; self.cable = cable; self.elastic = elastic
    // a loose end that trails from a body fades away after a moment; ends hanging from the bar stay
    tail = !(pinA != nil && pinA!.t == .a)
    self.born = born
  }
  deinit { x.deallocate(); y.deallocate(); px.deallocate(); py.deallocate() }
}

/// a light of a dark stage
public struct Light {
  public let x: Double, y: Double, r: Double
  public let kind: String
  public var fx = 0.0, fy = 0.0, on = 1.0
}

/// a contact of a point with a seesaw or a beam
struct Contact { var nx: Double, ny: Double, pen: Double, fa: Double, fb: Double, t: Double }
