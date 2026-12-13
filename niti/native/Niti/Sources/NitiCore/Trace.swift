// Trace.swift — the whole state of a world as a list of numbers, hashed step by step, to hold this engine to the
// web build's. native/tools/jstrace.js writes the same list from core.js, field for field; where the two hashes part,
// a dump of both says which field went first.

public struct TraceHash: Equatable {
  public var h1: UInt32 = 2_166_136_261, h2: UInt32 = 0x9747_b28c
  public init() {}
  @inline(__always) public mutating func mix(_ v0: Double) {
    let v = v0 == 0 ? 0 : v0  // -0 is 0
    let bits: UInt64 = v.isNaN ? 0x7FF8_0000_0000_0000 : v.bitPattern
    let lo = UInt32(truncatingIfNeeded: bits), hi = UInt32(truncatingIfNeeded: bits >> 32)
    h1 = (h1 ^ lo) &* 16_777_619
    h1 = (h1 ^ hi) &* 16_777_619
    var x = (h2 ^ hi) &* 0x5bd1_e995
    x ^= x >> 15
    x = (x ^ lo) &* 0x5bd1_e995
    h2 = x ^ (x >> 13)
  }
  public mutating func mix(_ s: String) { for c in s.utf16 { mix(Double(c)) } }
  public var hex: String { hex8(h1) + hex8(h2) }
}

@inline(__always) func hex8(_ v: UInt32) -> String {
  let s = String(v, radix: 16)
  return String(repeating: "0", count: 8 - s.count) + s
}

/// a value core.js leaves undefined or null
public let TRACE_NULL = -12345.678

public final class TraceSink {
  public var hash = TraceHash()
  public var names: [String]? = nil
  public var values: [Double]? = nil
  var pre = ""
  public init(named: Bool) { if named { names = []; values = [] } }
  @inline(__always) func put(_ lab: String, _ v: Double) {
    hash.mix(v)
    if names != nil { names!.append(pre + lab); values!.append(v) }
  }
  @inline(__always) func put(_ lab: String, _ v: Bool) { put(lab, v ? 1.0 : 0.0) }
  @inline(__always) func put(_ lab: String, _ v: Int) { put(lab, Double(v)) }
  @inline(__always) func put(_ lab: String, _ v: Double?) { put(lab, v ?? TRACE_NULL) }
  func arr(_ lab: String, _ a: UnsafeMutablePointer<Double>, _ n: Int) {
    for i in 0..<n { hash.mix(a[i]); if names != nil { names!.append(pre + lab + String(i)); values!.append(a[i]) } }
  }
}

extension World {
  /// every field that makes the next step, in the order jstrace.js writes them
  public func traceState(_ f: TraceSink) {
    f.pre = ""
    f.put("t", t); f.put("n", n); f.put("status", status == .play ? 0 : status == .won ? 1 : 2); f.put("cuts", cuts)
    let modes: [Mode: Double] = [.phys: 0, .save: 1, .gone: 2, .lost: 3, .cannon: 4]
    for (k, p) in puppets.enumerated() {
      f.pre = "p\(k)."
      f.put("mode", modes[p.mode]!)
      f.arr("x", p.x, NP); f.arr("y", p.y, NP); f.arr("px", p.px, NP); f.arr("py", p.py, NP)
      f.put("free", p.free); f.put("restT", p.restT); f.put("stuck", p.stuck); f.put("alpha", p.alpha); f.put("strain", p.strain)
      f.put("lastImpact", p.lastImpact); f.put("broken", p.broken); f.put("standX", p.standX); f.put("floorY", p.floorY)
      f.put("atX", p.atX); f.put("walked", p.walked); f.put("inT", p.inT); f.put("dir", p.dir); f.put("padT", p.padT)
      f.put("vcx", p.vcx); f.put("vcy", p.vcy); f.put("strainS", p.strainS); f.put("hpx", p.hp?.x); f.put("hpy", p.hp?.y); f.put("inW", p.inW)
      for i in 0..<NP { f.put("cn\(i)", Int(p.cn[i])); f.put("cpl\(i)", p.cpl[i]) }
    }
    for (k, w) in weights.enumerated() {
      f.pre = "w\(k)."
      f.put("x", w.x); f.put("y", w.y); f.put("px", w.px); f.put("py", w.py); f.put("gone", w.gone); f.put("m", w.m); f.put("im", w.im)
      f.put("leak", w.leak); f.put("leakT", w.leakT); f.put("cn", w.cn); f.put("cpl", w.cpl); f.put("lastImpact", w.lastImpact); f.put("freed", w.freed); f.put("inW", w.inW)
    }
    for (k, b) in planks.enumerated() {
      f.pre = "b\(k)."
      f.put("ax", b.ax); f.put("ay", b.ay); f.put("bx", b.bx); f.put("by", b.by); f.put("pax", b.pax); f.put("pay", b.pay); f.put("pbx", b.pbx); f.put("pby", b.pby)
      f.put("ground", b.ground); f.put("atLimit", b.atLimit); f.put("hitT", b.hitT)
    }
    for (k, pl) in platforms.enumerated() {
      f.pre = "pl\(k)."
      f.put("x1", pl.x1); f.put("y1", pl.y1); f.put("x2", pl.x2); f.put("y2", pl.y2); f.put("off", pl.off); f.put("pressed", pl.pressed)
      f.put("pressT", pl.pressT); f.put("r", pl.r); f.put("vx", pl.vx); f.put("vy", pl.vy); f.put("load", pl.load); f.put("lastLoad", pl.lastLoad)
      f.put("openT", pl.openT); f.put("hitT", pl.hitT)
      if let hv = pl.hv { for i in 0..<4 { f.put("hv\(i)", hv[i]) } } else { f.put("hv", TRACE_NULL) }
    }
    for (k, s) in strings.enumerated() {
      f.pre = "s\(k)."
      f.put("alive", s.alive); f.put("len", s.len); f.put("Ax", s.A.t == .a ? s.A.x : TRACE_NULL); f.put("Ay", s.A.t == .a ? s.A.y : TRACE_NULL)
      f.put("t", s.t); f.put("cable", s.cable); f.put("hook", s.hook)
    }
    let hst: [HookState: Double] = [.ready: 0, .holding: 1, .spent: 2]
    for (k, h) in hooks.enumerated() {
      f.pre = "h\(k)."
      f.put("state", hst[h.state]!); f.put("sid", h.sid); f.put("x", h.x); f.put("y", h.y); f.put("ax", h.ax); f.put("ay", h.ay); f.put("t", h.t)
    }
    for (k, h) in harps.enumerated() {
      f.pre = "g\(k)."
      f.put("depth", h.depth); f.put("target", h.target); f.put("snap", h.snap); f.put("from", h.from); f.put("rel", h.rel); f.put("moving", h.moving); f.put("hitT", h.hitT)
    }
    for (k, h) in handles.enumerated() { f.pre = "r\(k)."; f.put("pull", h.pull); f.put("target", h.target); f.put("moving", h.moving) }
    for (k, r) in rigs.enumerated() {
      f.pre = "rig\(k)."
      let car = r.t == "car"
      f.put("x", car ? r.x : nil); f.put("target", car ? r.target : TRACE_NULL); f.put("moving", car ? (r.moving ? 1 : 0) : TRACE_NULL)
    }
    for (k, c) in cannons.enumerated() {
      f.pre = "c\(k)."
      f.put("ang", c.ang); f.put("target", c.target); f.put("load", c.load); f.put("loadT", c.loadT); f.put("fired", c.fired); f.put("cool", c.cool)
    }
    for (k, q) in pools.enumerated() { f.pre = "q\(k)."; f.put("y", q.y) }
    for (k, s) in sparks.enumerated() { f.pre = "sp\(k)."; f.put("taken", s.taken); f.put("t", s.t) }
    for (k, q) in palms.enumerated() { f.pre = "pm\(k)."; f.put("state", q.state == "open" ? 0 : 1); f.put("sid", q.sid); f.put("t", q.t) }
    for (k, h) in hoops.enumerated() { f.pre = "o\(k)."; f.put("done", h.done); f.put("doneT", h.doneT) }
    for (k, fn) in fans.enumerated() { f.pre = "f\(k)."; f.put("on", fn.on); f.put("onT", fn.onT) }
    for (k, d) in doors.enumerated() { f.pre = "d\(k)."; f.put("x", d.x); f.put("y", d.y) }
    for (k, b) in blades.enumerated() { f.pre = "bl\(k)."; f.put("x1", b.x1); f.put("y1", b.y1); f.put("x2", b.x2); f.put("y2", b.y2); f.put("off", b.off) }
    f.pre = ""
    if let m = master { f.put("master.alive", m.alive); f.put("master.t", m.t) }
    for (k, v) in rigT0.enumerated() { f.put("rigT0.\(k)", v) }
    for k in yanks ?? [] { f.put("yankC.\(k)", yankC[k]) }
    if cosmetic {
      f.put("chains", chains.count)
      for (k, c) in chains.enumerated() {
        f.pre = "ch\(k)."
        f.put("n", c.n); f.put("alpha", c.alpha); f.put("fade", c.fade); f.put("pinA", c.pinA != nil); f.put("pinB", c.pinB != nil)
        f.arr("x", c.x, c.n); f.arr("y", c.y, c.n); f.arr("px", c.px, c.n); f.arr("py", c.py, c.n)
      }
    }
    f.pre = ""
  }

  /// the events since the last call, hashed: type, then each field by name
  public func traceEvents(_ f: TraceSink) {
    for e in events {
      f.hash.mix(e.type)
      if f.names != nil { f.names!.append("event " + e.type); f.values!.append(0) }
      for k in e.f.keys.sorted() {
        f.hash.mix(k)
        switch e.f[k]! {
        case .n(let v): f.put("  ." + k, v)
        case .b(let v): f.put("  ." + k, v)
        case .s(let v): f.hash.mix(v); if f.names != nil { f.names!.append("  ." + k + "=" + v); f.values!.append(0) }
        case .list(let a): for (i, v) in a.enumerated() { f.put("  ." + k + String(i), v) }
        }
      }
    }
  }
}

/// how a level is played for a trace: its solution, one of its wrong tries, nothing at all, or a random player
/// (fuzz: odd seeds play the solution too)
public enum TraceRun {
  case solution, fail(Int), idle, fuzz(Int)

  /// from the name jstrace.js gives it: sol, idle, fail:K, fuzz:S
  public init?(_ name: String) {
    if name == "sol" { self = .solution } else if name == "idle" { self = .idle }
    else if name.hasPrefix("fail:"), let k = Int(name.dropFirst(5)) { self = .fail(k) }
    else if name.hasPrefix("fuzz:"), let k = Int(name.dropFirst(5)) { self = .fuzz(k) }
    else { return nil }
  }

  /// the actions of this run, as the level writes them
  public func actions(_ lv: J) -> J {
    switch self {
    case .solution: return lv["solution"]
    case .fail(let k): return lv["fails"][k]
    case .idle: return .arr([])
    case .fuzz(let s): return s % 2 == 1 ? lv["solution"] : .arr([])
    }
  }
}

/// the dice of the random player: mulberry32, the same numbers as Dice in jstrace.js
public struct Dice {
  var a: UInt32
  public init(_ seed: UInt32) { a = seed }
  public mutating func next() -> Double {
    a = a &+ 0x6d2b79f5
    var t = a
    t = (t ^ (t >> 15)) &* (t | 1)
    t = t ^ (t &+ ((t ^ (t >> 7)) &* (t | 61)))
    return Double(t ^ (t >> 14)) / 4294967296
  }
  public mutating func int(_ n: Int) -> Int { Int((next() * Double(n)).rounded(.down)) }
}

func seedOf(_ fz: Int, _ id: String) -> UInt32 {
  var h: UInt32 = 2166136261 ^ UInt32(truncatingIfNeeded: fz)
  for c in id.utf16 { h = (h ^ UInt32(c)) &* 16777619 }
  return h
}

/// every action the level itself knows (its solution and its wrong tries), in order
func vocabOf(_ lv: J) -> [J] {
  var v: [J] = []
  for a in lv["solution"].items { v += a[1].items }
  for f in lv["fails"].items { for a in f.items { v += a[1].items } }
  return v
}

/// one random hand on the scene, as a player might: a swipe anywhere or across a live string, a tap on a string,
/// one of the level's own actions, or a hand on a cannon, a carriage, a gold string or a ring
func fuzzAct(_ w: World, _ d: inout Dice, _ vocab: [J]) {
  var kinds = ["swipe", "across", "tap"]
  if !vocab.isEmpty { kinds.append("act") }
  if !w.cannons.isEmpty { kinds.append("aim") }
  if w.cars != nil { kinds.append("car") }
  if !w.harps.isEmpty { kinds += ["harp", "let"] }
  if !w.handles.isEmpty { kinds.append("ring") }
  switch kinds[d.int(kinds.count)] {
  case "swipe":
    let x = d.next() * w.W, y = d.next() * w.H, dx = (d.next() - 0.5) * 400, dy = (d.next() - 0.5) * 400
    w.cutSegment(x, y, x + dx, y + dy)
  case "across":
    let live = w.strings.filter { w.stringActive($0) }
    if live.isEmpty { return }
    let pts = w.stringPath(live[d.int(live.count)], 18)
    let k = d.int(pts.count - 1), u = d.next()
    let x = pts[k].x + (pts[k + 1].x - pts[k].x) * u, y = pts[k].y + (pts[k + 1].y - pts[k].y) * u
    let dx = (d.next() - 0.5) * 120, dy = (d.next() - 0.5) * 120
    w.cutSegment(x - dx, y - dy, x + dx, y + dy)
  case "tap":
    let id = d.int(w.strings.count + 1)
    let frac: Double? = d.next() < 0.5 ? nil : d.next()
    w.cutString(id, frac)
  case "act":
    w.cutAction(vocab[d.int(vocab.count)])
  case "aim":
    let k = d.int(w.cannons.count), c = w.cannons[k]
    let px = c.x + (d.next() - 0.5) * 300, py = c.y + (d.next() - 0.5) * 300
    w.setAim(k, aimFromPointer(c, px, py))
  case "car":
    let cars = w.cars!
    let k = cars[d.int(cars.count)]
    w.setCar(k, d.next() * w.W)
  case "harp":
    let k = d.int(w.harps.count)
    w.setHarp(k, d.next() * 90)
  case "let":
    w.releaseHarp(d.int(w.harps.count))
  default:
    let k = d.int(w.handles.count)
    w.setHandle(k, d.next() * 160 - 20)
  }
}

/// play a level step by step and hash every step: state, then the events of that step. Returns one line per step
/// ("n state events") and a last line with the outcome. With dumpAt, the named fields of that step instead.
public func traceLevel(_ lv: J, _ run: TraceRun, cosmetic: Bool, maxT: Double = 20, dumpAt: Int? = nil) -> [String] {
  let w = World(lv, cosmetic: cosmetic)
  var lines: [String] = []
  final class Act { let t: Double; let ids: [J]; var done = false; init(_ t: Double, _ ids: [J]) { self.t = t; self.ids = ids } }
  let acts = run.actions(lv).items.map { Act($0[0].num.v, $0[1].items) }
  var dice: Dice? = nil, P = 0.0, vocab: [J] = []
  if case .fuzz(let s) = run { dice = Dice(seedOf(s, lv["id"].str ?? "")); P = s % 2 == 1 ? 0.0025 : 0.005; vocab = vocabOf(lv) }
  func record(_ step: Int) {
    let named = dumpAt == step
    let s = TraceSink(named: named)
    w.traceState(s)
    let e = TraceSink(named: named)
    w.traceEvents(e)
    w.events.removeAll()
    if named {
      for (k, nm) in s.names!.enumerated() { lines.append(nm + " " + fmt(s.values![k])) }
      for (k, nm) in e.names!.enumerated() { lines.append(nm + " " + fmt(e.values![k])) }
    } else if dumpAt == nil {
      lines.append("\(step) \(s.hash.hex) \(e.hash.hex)")
    }
  }
  record(0)
  var lostAt: Double? = nil
  while w.t < maxT {
    for a in acts where !a.done && w.t >= a.t {
      a.done = true
      for id in a.ids { w.cutAction(id) }
    }
    if dice != nil && dice!.next() < P { fuzzAct(w, &dice!, vocab) }
    w.step()
    record(w.n)
    if w.status == .won { break }
    if w.status == .lost { if lostAt == nil { lostAt = w.t } else if w.t - lostAt! > 1 { break } }
  }
  if dumpAt == nil { lines.append("end \(w.status.rawValue) \(w.n) sparks \(w.sparks.filter { $0.taken }.count)/\(w.sparks.count)") }
  return lines
}

/// one hash of a whole trace, line by line (digest() in jstrace.js)
public func traceDigest(_ lines: [String]) -> String {
  var h = TraceHash()
  for l in lines { h.mix(l); h.mix(10.0) }
  return h.hex
}

/// a number as JS prints it closely enough to compare dumps (17 significant digits, -0 as 0)
public func fmt(_ v: Double) -> String {
  if v.isNaN { return "NaN" }
  if v == 0 { return "0" }
  if v.isInfinite { return v > 0 ? "Infinity" : "-Infinity" }
  return "\(v)"
}
