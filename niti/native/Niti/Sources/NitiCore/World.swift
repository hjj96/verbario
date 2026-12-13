// World.swift — the World constructor of core.js, string ends, string defs and settling.

public enum Status: String { case play, won, lost }

public final class World {
  public let level: J
  public let W: Double, H: Double
  public let cosmetic: Bool
  public var t = 0.0
  public var n = 0
  public var events: [Event] = []
  public var status: Status = .play
  public var cuts = 0
  public var puppets: [Puppet] = []
  public var weights: [Weight] = []
  public var planks: [Plank] = []
  public var platforms: [Platform] = []
  public var doors: [Door] = []
  public var door: Door? = nil
  public var hasPlates = false
  public var harps: [Harp] = []
  public var hoops: [Hoop] = []
  public var rigs: [Rig] = []
  public var cars: [Int]? = nil
  public var rigT0: [Double] = []
  public var movers: [Mover] = []
  public var blades: [Blade] = []
  public var master: Master? = nil
  public var hooks: [Hook] = []
  public var sparks: [Spark] = []
  public var strings: [Str] = []
  public var palms: [Palm] = []
  public var wings: Wings? = nil
  public var hardening = false
  public var fans: [Fan] = []
  public var cannons: [Cannon] = []
  public var pools: [Pool] = []
  public var handles: [Handle] = []
  public var lightDefs: [J] = []
  public var lanternW: Set<Int> = []
  public var lightRule = false
  public var yanks: [Int]? = nil
  public var yankC: [Int: Double] = [:]
  public var chains: [Chain] = []
  public var beamHooks = false
  var hits: [Contact] = []

  public init(_ level: J, cosmetic: Bool = true) {
    self.level = level
    // a level may be larger than one screen: taller (a long way down or up) or wider (a long way across)
    W = level["size"].truthy ? level["size"]["w"].num.v : NitiCore.W
    H = level["size"].truthy ? level["size"]["h"].num.v : NitiCore.H
    self.cosmetic = cosmetic
    hits.reserveCapacity(4)
    for (i, d) in level["puppets"].items.enumerated() { puppets.append(Puppet(d, i)) }
    for (i, d) in level["weights"].items.enumerated() { weights.append(Weight(d, i)) }
    for (i, d) in level["planks"].items.enumerated() { planks.append(Plank(d, i)) }
    for (i, d) in level["platforms"].items.enumerated() { platforms.append(Platform(d, i)) }
    // doors stand on platforms flagged 'door'; a level may have several
    let defs: [J] = level["doors"].truthy ? level["doors"].items : (level["door"].truthy ? [level["door"]] : [])
    for (i, dd) in defs.enumerated() {
      let ddx = dd["x"].num.v
      let cands = platforms.filter { $0.door && ddx >= $0.minx - 1 && ddx <= $0.maxx + 1 }
      let pl: Platform = dd["pl"].exists ? platforms[dd["pl"].int!] : (cands.first ?? platforms.first(where: { $0.door })!)
      let y = pl.y1 + ((ddx - pl.x1) / orNZ(pl.dx, 1)) * pl.dy - PLAT_R
      doors.append(Door(id: i, x: ddx, y: y, plat: pl.idx))
    }
    door = doors.first
    // wires from a pressure plate: [plate, gate], [plate, 's3'] (a latch), [plate, 'r0'] (a rig waits), [plate, 'f0']
    for wv in level["wires"].items {
      guard let a = plat(wv[0]) else { continue }
      if let w1 = wv[1].str {
        let k = jsIndex(w1.dropFirst())
        if w1.hasPrefix("s") { a.rel.append(k) } else if w1.hasPrefix("r") { a.runs.append(k) } else if w1.hasPrefix("f") { a.fans = (a.fans ?? []) + [k] }
        continue
      }
      if let b = plat(wv[1]) { a.gates.append(b.idx); b.plates.append(a.idx) }
    }
    for pl in platforms {
      if pl.gate && pl.inv { pl.off = true }
      if !pl.plate { continue }
      // the ledge a plate lies on: resting on the plate counts as resting on that ledge (a door ledge too)
      let mx = (pl.x1 + pl.x2) / 2, my = (pl.y1 + pl.y2) / 2
      var bd = 1e9, up = 1e9
      for q in platforms {
        if q === pl || q.plate || mx < q.minx - 2 || mx > q.maxx + 2 { continue }
        let yq = q.y1 + ((mx - q.x1) / orNZ(q.dx, 1)) * q.dy, d = yq - my
        if d >= 0 && d < 16 && d < bd { bd = d; pl.base = q.idx }
        if d < 0 && d > -16 { up = jmin(up, -d) }
      }
      // a plate under a ledge, with nothing under it, is pressed from below (a balloon pushes it up)
      if pl.base < 0 && up < 16 { pl.face = -1 }
    }
    hasPlates = platforms.contains { $0.plate }
    // a plate can open the hole of a sandbag: [plate, 'b0']
    for wv in level["wires"].items {
      if let w1 = wv[1].str, w1.hasPrefix("b"), let a = plat(wv[0]) {
        a.bags = (a.bags ?? []) + [jsIndex(w1.dropFirst())]
      }
    }
    // gold strings lie among the ledges as one-sided segments, after the level's own ledges
    for (i, d) in level["harps"].items.enumerated() { harps.append(Harp(d, i)) }
    for h in harps {
      for _ in 0..<(h.kind == "ledge" ? 1 : 2) {
        let pl = Platform(platforms.count, h.x1, h.y1, h.x2, h.y2)
        pl.harp = h.id; pl.one = true; pl.r = h.kind == "ledge" ? PLAT_R : 3; pl.mu = 0.9; pl.hv = [0, 0, 0, 0]
        platforms.append(pl); h.segs.append(pl.idx)
      }
      placeHarp(h)
      for k in h.segs { platforms[k].hv = [0, 0, 0, 0] }
    }
    // a circus hoop: a ring standing across the stage, seen edge on; its rim is two hard knobs
    for (i, d) in level["hoops"].items.enumerated() {
      let a = (d["ang"].nn(90) * PI) / 180, ux = jcos(a), uy = jsin(a), r = d["r"].or(30)
      let h = Hoop(id: i, x: d["x"].num.v, y: d["y"].num.v, r: r, ux: ux, uy: uy)
      for e in [(h.ax, h.ay), (h.bx, h.by)] {
        let pl = Platform(platforms.count, e.0 + uy * 0.8, e.1 - ux * 0.8, e.0 - uy * 0.8, e.1 + ux * 0.8)
        pl.rim = i; pl.r = 3.5; pl.mu = 0.35; platforms.append(pl); h.rims.append(pl.idx)
      }
      hoops.append(h)
    }
    // a carriage the player leads by its white ring has a state of its own: each world keeps its own copy of it
    rigs = level["rigs"].items.map { Rig($0) }
    var cs: [Int] = []
    for (k, r) in rigs.enumerated() where r.t == "car" { cs.append(k) }
    cars = cs.isEmpty ? nil : cs
    // a rig wired to a plate waits; its clock starts when the plate goes down
    rigT0 = rigs.map { _ in 0 }
    for pl in platforms { for k in pl.runs where k < rigT0.count { rigT0[k] = .infinity } }
    // ledges carried by rigs: a lift, a shuttle, a seat on a wheel
    for m in level["movers"].items {
      let pl = platforms[m["pl"].int!], r = rigs[m["rig"].int!]
      pl.mover = true; r.plat = true
      movers.append(Mover(pl: m["pl"].int!, rig: m["rig"].int!, ang: m["ang"].or(0), x1: pl.x1, y1: pl.y1, x2: pl.x2, y2: pl.y2,
                          a0: rigAnchor(r, m["dx"].or(0), m["dy"].or(0), m["ang"].or(0), 0)))
    }
    // blades: the two halves of a pair of shears (a 'snip' rig); shut, they cut any string that runs into them
    for b in level["blades"].items where !b.isArray && b["rig"].exists && !b["w"].exists {
      blades.append(Blade(id: blades.count, rig: b["rig"].int!, side: b["side"].or(1), len: b["len"].or(26)))
    }
    // the puppeteer's own thread: it holds the hand (a rig); cut it and every string on that hand lets go at once
    if level["master"].truthy { master = Master(rig: level["master"]["rig"].int ?? -1) }
    for (i, h) in level["hooks"].items.enumerated() {
      if !h.isArray && h["k"].exists {
        let bk = h["k"].int!, b = planks[bk], u = h["u"].nn(0.5), ax = b.ax + (b.bx - b.ax) * u, ay = b.ay + (b.by - b.ay) * u
        let len = h["len"].num.v
        let hk = Hook(id: i, x: ax, y: ay + len, ax: ax, ay: ay, len: len)
        hk.beam = bk; hk.bu = u
        hooks.append(hk)
        continue
      }
      if !h.isArray {
        // a hook riding a carriage: it hangs straight down from the moving anchor
        let rk = h["rig"].int!, len = h["len"].num.v
        let a = rigAnchor(rigs[rk], h["dx"].or(0), h["dy"].or(0), h["ang"].or(0), 0)
        let hk = Hook(id: i, x: a.x, y: a.y + len, ax: a.x, ay: a.y, len: len)
        hk.rig = rk; hk.dx = h["dx"].or(0); hk.ang = h["ang"].or(0)
        hooks.append(hk)
        continue
      }
      // [x, y, anchorX, anchorY, k, rest]: with k the hook hangs on rubber and bounces whoever it catches
      let hx = h[0].num.v, hy = h[1].num.v
      let ax = h[2].exists ? h[2].num.v : hx, ay = h[3].exists ? h[3].num.v : (h[2].exists ? BAR_Y : hy)
      let hk = Hook(id: i, x: hx, y: hy, ax: ax, ay: ay, len: jhypot(hx - ax, hy - ay))
      hk.k = h[4].or(0); hk.rest = h[5].or(1)
      hooks.append(hk)
    }
    for (i, s) in level["sparks"].items.enumerated() { sparks.append(Spark(id: i, x: s[0].num.v, y: s[1].num.v)) }
    for sd in level["strings"].items { addStringDef(sd) }
    for pl in platforms { for k in pl.rel where k >= 0 && k < strings.count { strings[k].latch = pl.idx } }
    // an open palm (puppet 'palm': 'lh' or 'rh'): a free puppet who flies past takes it
    for (i, d) in level["puppets"].items.enumerated() where d["palm"].truthy {
      palms.append(Palm(id: palms.count, pid: i, part: PART[d["palm"].str ?? ""] ?? 0))
    }
    // the wings: whatever flies free off one side of the stage comes back in from behind the other
    if level["wings"].truthy { wings = Wings(y1: level["wings"]["y1"].nn(BAR_Y), y2: level["wings"]["y2"].nn(H), m: 16) }
    hardening = strings.contains { $0.hT != nil }
    // a wind machine; a fan wired to a plate waits for it
    for (i, f) in level["fans"].items.enumerated() {
      let a = (f["ang"].or(0) * PI) / 180
      fans.append(Fan(id: i, x: f["x"].num.v, y: f["y"].num.v, ux: jcos(a), uy: jsin(a), len: f["len"].or(240), w: f["w"].or(90), f: f["f"].or(900)))
    }
    for pl in platforms { for k in pl.fans ?? [] where k >= 0 && k < fans.count { fans[k].on = false } }
    // a circus cannon
    for (i, c) in level["cannons"].items.enumerated() { cannons.append(Cannon(c, i)) }
    // water
    for (i, q) in level["pools"].items.enumerated() { pools.append(Pool(q, i)) }
    // a fly line, a winch or a valve
    for (i, h) in level["handles"].items.enumerated() { handles.append(Handle(h, i)) }
    for h in handles { for k in h.strings where k >= 0 && k < strings.count { let st = strings[k]; st.len0 = st.len; st.handle = h.id } }
    // a pool with a valve can still rise or fall: a puppet waiting in it waits for the water, she is not stuck
    for q in pools { q.ctl = handles.contains { $0.pool == q.id } }
    // darkness: the lights of a dark stage (see lights()); with lightRule a hook catches only while it is lit
    if level["dark"].truthy { lightDefs = level["dark"].isArray ? level["dark"].items : [level["dark"]] }
    lanternW = Set(lightDefs.filter { $0["weight"].exists }.map { $0["weight"].int ?? -1 })
    lightRule = level["lightRule"].truthy
    var ys: [Int] = []
    for (k, r) in rigs.enumerated() where r.t == "yank" { ys.append(k) }
    yanks = ys.isEmpty ? nil : ys
    beamHooks = hooks.contains { $0.beam != nil }
    settle()
    if beamHooks { moveBeamHooks() }
    placeBlades(0)
    // a plate that something already rests on at the start is pressed from the start, quietly
    if hasPlates {
      checkPlates()
      for pl in platforms {
        if pl.plate && pl.pressed { pl.pressT = -9 }
        if pl.plate { pl.r = PLAT_R - plateSink(pl, t) }
        if pl.gate { pl.openT = -9 }
      }
      events.removeAll()
    }
  }

  /// a level's platform index, or nil (JS: this.platforms[k] is undefined)
  private func plat(_ v: J) -> Platform? {
    guard let d = v.num, d >= 0, d < Double(platforms.count), d == d.rounded(.down) else { return nil }
    return platforms[Int(d)]
  }

  // MARK: string ends: a fixed anchor, a puppet joint, a sandbag or a point on a beam

  func endOf(_ d: J) -> End {
    if d["k"].exists { return End(beam: d["k"].int!, d["u"].nn(0.5)) }
    if d["w"].exists { return End(weight: d["w"].int!) }
    return End(puppet: d["p"].int ?? 0, PART[d["at"].str ?? ""] ?? 0)
  }
  @inline(__always) public func ex(_ e: End) -> Double {
    switch e.t {
    case .k: let b = planks[e.id]; return b.ax + (b.bx - b.ax) * e.u
    case .a: return e.x
    case .p: return puppets[e.id].x[e.part]
    case .w: return weights[e.id].x
    }
  }
  @inline(__always) public func ey(_ e: End) -> Double {
    switch e.t {
    case .k: let b = planks[e.id]; return b.ay + (b.by - b.ay) * e.u
    case .a: return e.y
    case .p: return puppets[e.id].y[e.part]
    case .w: return weights[e.id].y
    }
  }
  @inline(__always) func ew(_ e: End) -> Double {
    switch e.t {
    case .a: return 0
    // a point on a beam: the inverse mass it has there (both ends share the push)
    case .k: let b = planks[e.id], fa = 1 - e.u; return b.im * (fa * fa + e.u * e.u)
    case .p: let p = puppets[e.id]; return p.mode == .phys ? p.im[e.part] : 0
    case .w: let w = weights[e.id]; return w.gone ? 0 : w.im
    }
  }
  @inline(__always) func emove(_ e: End, _ dx: Double, _ dy: Double) {
    switch e.t {
    case .k:
      // move that point of the beam by (dx, dy): its two ends share it
      let b = planks[e.id], fa = 1 - e.u, fb = e.u, q = 1 / (fa * fa + fb * fb)
      b.ax += dx * fa * q; b.ay += dy * fa * q; b.bx += dx * fb * q; b.by += dy * fb * q
    case .p: let p = puppets[e.id]; p.x[e.part] += dx; p.y[e.part] += dy
    case .w: let w = weights[e.id]; w.x += dx; w.y += dy
    case .a: break
    }
  }
  @inline(__always) func touches(_ s: Str, _ pid: Int) -> Bool {
    (s.A.t == .p && s.A.id == pid) || (s.B.t == .p && s.B.id == pid)
  }

  // level string forms:
  //   { p, at, x, y? }                 a puppet joint hangs from the bar (or from x, y)
  //   { w, x, y? }                     a sandbag hangs from the bar
  //   { p, at, p2, at2 } / { w, p2 }   a link between two bodies
  //   { pul: [kx, ky], a: end, b: end } a rope over a pulley wheel
  func addStringDef(_ sd: J) {
    let s: Str
    if sd["pul"].truthy {
      // a rope from body A up over wheel K, along to wheel K2 and down to body B
      let A = endOf(sd["a"]), B = endOf(sd["b"]), kx = sd["pul"][0].num.v, ky = sd["pul"][1].num.v
      let k2x = sd["pul"][2].exists ? sd["pul"][2].num.v : kx, k2y = sd["pul"][3].exists ? sd["pul"][3].num.v : ky
      let span = jhypot(k2x - kx, k2y - ky)
      let len = jhypot(ex(A) - kx, ey(A) - ky) + span + jhypot(ex(B) - k2x, ey(B) - k2y) + sd["slack"].or(0)
      s = Str(.pulley, A, B, len)
      s.K = (kx, ky); s.K2 = (k2x, k2y); s.span = span
      // which way it lies over the top (for drawing): +1 from left to right; over two wheels, toward the second one
      let ax0 = ex(A), bx0 = ex(B)
      s.wrap = span > 1 ? (k2x >= kx ? 1 : -1) : ax0 < kx || (ax0 == kx && bx0 > kx) ? 1 : -1
    } else if sd["p2"].exists || sd["w2"].exists {
      let A = sd["w"].exists ? End(weight: sd["w"].int!) : endOf(sd)
      let B = sd["w2"].exists ? End(weight: sd["w2"].int!) : End(puppet: sd["p2"].int!, PART[sd["at2"].str ?? ""] ?? 0)
      let len = jhypot(ex(A) - ex(B), ey(A) - ey(B)) + sd["slack"].or(0)
      s = Str(.link, A, B, len)
    } else {
      var ax = sd["x"].num.v, ay = sd["y"].nn(BAR_Y)
      if sd["rig"].exists { let a = rigAnchor(rigs[sd["rig"].int!], sd["dx"].or(0), sd["dy"].or(0), sd["ang"].or(0), 0); ax = a.x; ay = a.y }
      let A = End(anchor: ax, ay), B = endOf(sd)
      let len = jhypot(ex(B) - A.x, ey(B) - A.y) + sd["slack"].or(0)
      s = Str(.fix, A, B, len)
      if sd["rig"].exists { s.rig = sd["rig"].int!; s.rdx = sd["dx"].or(0); s.rdy = sd["dy"].or(0); s.ang = sd["ang"].or(0) }
    }
    // a cable: grey, the player's swipe passes through it; only its latch (or a blade) lets go
    if sd["cable"].truthy { s.cable = true }
    // a string that hardens: grey creeps down it from its fixed end, from time hfrom to time harden
    if sd["harden"].exists { s.hT = sd["harden"].num.v; s.h0 = sd["hfrom"].or(0) }
    // rubber: rests at a fraction of the drawn length and pulls back like a spring
    if sd["elastic"].truthy {
      s.elastic = true
      s.k = sd["elastic"].isNum ? sd["elastic"].num! : 160
      s.len = s.len * sd["rest"].nn(1)
    }
    pushString(s)
  }
  @discardableResult func pushString(_ s: Str) -> Str {
    s.id = strings.count; s.alive = true; s.t = orNZ(s.t, 0)
    // legacy aliases used by the renderer and tests
    let body: End? = s.B.t == .p ? s.B : s.A.t == .p ? s.A : nil
    s.pup = body != nil ? body!.id : -1; s.part = body != nil ? body!.part : 0
    s.ax = s.kind == .pulley ? s.K.x : s.A.t == .a ? s.A.x : nil
    s.ay = s.kind == .pulley ? s.K.y : s.A.t == .a ? s.A.y : nil
    strings.append(s)
    return s
  }

  func settle() {
    for _ in 0..<300 { physics(0.9) }
    for k in 0..<2400 {
      physics(k < 1600 ? 0.975 : 0.9)
      if k % 20 == 0 {
        var m = 0.0
        for p in puppets { for i in 0..<NP { m = jmax(m, jabs(p.x[i] - p.px[i]) + jabs(p.y[i] - p.py[i])) } }
        for w in weights { m = jmax(m, jabs(w.x - w.px) + jabs(w.y - w.py)) }
        for b in planks { m = jmax(m, jabs(b.ax - b.pax) + jabs(b.ay - b.pay)) }
        if m < 2e-5 { break }
      }
    }
    for p in puppets { p.px.update(from: p.x, count: NP); p.py.update(from: p.y, count: NP) }
    for w in weights { w.px = w.x; w.py = w.y }
    for b in planks { b.pax = b.ax; b.pay = b.ay; b.pbx = b.bx; b.pby = b.by }
  }
}
