// Play.swift — strings under the player's hand (core.js: stringPath, heldUp, cutSegment, cutMaster, cutAction,
// cutString, cut, addChain, stepChains, taut, stretch).

/// a player's action in a scripted solution, as the levels write it
public enum Action: Equatable {
  case string(Int)
  case master
  case handle(Int, Double)
  case aim(Int, Double)
  case car(Int, Double)
  case harp(Int, Double)
  case harpRelease(Int)
  case hook(Int)
  case none

  /// a level's action id: a string number, 'm', 'r0=40', 'a0=-30', 'c0=250', 'g0=40', 'g0!', 'h3'
  public init(_ id: J) {
    if let s = id.str {
      let u = Array(s.utf8)
      if s == "m" { self = .master; return }
      func idNum() -> (Int, Double)? {
        // ^X(\d+)=(-?[\d.]+)$
        var i = 1, k = 0, digits = 0
        while i < u.count, u[i] >= 0x30, u[i] <= 0x39 { k = k * 10 + Int(u[i] - 0x30); i += 1; digits += 1 }
        guard digits > 0, i < u.count, u[i] == UInt8(ascii: "=") else { return nil }
        i += 1
        let rest = u[i...]
        var j = rest.startIndex
        if j < rest.endIndex, rest[j] == UInt8(ascii: "-") { j += 1 }
        guard j < rest.endIndex, rest[j...].allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || $0 == UInt8(ascii: ".") }) else { return nil }
        return (k, Double(String(decoding: rest, as: UTF8.self)) ?? .nan)
      }
      switch u.first {
      case UInt8(ascii: "r"): if let (k, v) = idNum() { self = .handle(k, v) } else { self = .none }; return
      case UInt8(ascii: "a"): if let (k, v) = idNum() { self = .aim(k, v) } else { self = .none }; return
      case UInt8(ascii: "c"): if let (k, v) = idNum() { self = .car(k, v) } else { self = .none }; return
      case UInt8(ascii: "g"):
        if s.hasSuffix("!"), s.count > 2, let k = Int(s.dropFirst().dropLast()), s.dropFirst().dropLast().allSatisfy({ $0.isASCII && $0.isNumber }) { self = .harpRelease(k); return }
        if let (k, v) = idNum() { self = .harp(k, v) } else { self = .none }
        return
      default:
        let rest = s.dropFirst()
        if rest.isEmpty { self = .hook(0); return }
        if let k = Int(rest) { self = .hook(k) } else { self = .none }
        return
      }
    }
    if let d = id.num { self = .string(Int(d)); return }
    self = .none
  }
}

extension World {
  public func stringPath(_ s: Str, _ N0: Int = 14) -> [P2] {
    let N = N0 != 0 ? N0 : 14
    let ax = s.kind == .pulley ? ex(s.A) : s.A.t == .a ? s.A.x : ex(s.A)
    let ay = s.kind == .pulley ? ey(s.A) : s.A.t == .a ? s.A.y : ey(s.A)
    let bx = ex(s.B), by = ey(s.B)
    if s.kind == .pulley {
      // straight runs: up to the first wheel, across to the second, down to the other body
      var pts: [P2] = []
      let h = Swift.max(2, N >> 1), hd = Double(h)
      for k in 0...h { let kk = Double(k); pts.append((ax + ((s.K.x - ax) * kk) / hd, ay + ((s.K.y - ay) * kk) / hd)) }
      if s.span > 1 { for k in 1...h { let kk = Double(k); pts.append((s.K.x + ((s.K2.x - s.K.x) * kk) / hd, s.K.y + ((s.K2.y - s.K.y) * kk) / hd)) } }
      for k in 1...h { let kk = Double(k); pts.append((s.K2.x + ((bx - s.K2.x) * kk) / hd, s.K2.y + ((by - s.K2.y) * kk) / hd)) }
      return pts
    }
    return sagPath(ax, ay, bx, by, s.len, N)
  }

  // for the hooks a puppet is free when nothing holds her up: a lantern she carries does not
  public func heldUp(_ pid: Int, _ noGrip: Bool = false) -> Bool {
    for s in strings {
      if !s.alive || !touches(s, pid) { continue }
      let o = s.A.t == .p && s.A.id == pid ? s.B : s.A
      if o.t == .w && lanternW.contains(o.id) { continue }
      // holding hands with someone: held up only if she is (one step: a chain of hands is not followed further)
      if s.hand { if !noGrip && heldUp(o.id, true) { return true }; continue }
      return true
    }
    return false
  }
  public func hasStrings(_ pid: Int) -> Bool {
    for s in strings where s.alive && !s.hand && touches(s, pid) { return true }
    return false
  }
  // the puppets holding hands with p (alive grips)
  func handsOf(_ pid: Int) -> [Int] {
    var out: [Int] = []
    for s in strings where s.alive && s.hand && touches(s, pid) { out.append(s.A.t == .p && s.A.id == pid ? s.B.id : s.A.id) }
    return out
  }
  // how much of a hardening string is grey at time t: the fraction of its length from the fixed end
  public func grey(_ s: Str, _ t0: Double? = nil) -> Double {
    if s.cable { return 1 }
    guard let hT = s.hT else { return 0 }
    return clamp(((t0 ?? t) - s.h0) / jmax(1e-6, hT - s.h0), 0, 1)
  }
  public func stringActive(_ s: Str) -> Bool {
    // two hands holding each other are not a string to cut
    if !s.alive || s.hand { return false }
    if s.A.t == .p && puppets[s.A.id].mode != .phys { return false }
    if s.B.t == .p && puppets[s.B.id].mode != .phys { return false }
    return true
  }

  // swipe from (x1,y1) to (x2,y2): cuts every string it crosses
  @discardableResult public func cutSegment(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> [Str] {
    var cut: [Str] = []
    if status != .play { return cut }
    if let m = master, m.alive {
      let ln = masterLine()
      if segHitU(x1, y1, x2, y2, ln.0, ln.1, ln.2, ln.3) >= 0 { cutMaster() }
    }
    for s in strings {
      if !stringActive(s) || s.hand { continue }
      if s.cable {
        // a cable shrugs the blade off: just a clink where the swipe crossed it
        let cp = stringPath(s, 12)
        for k in 0..<(cp.count - 1) {
          let u = segHitU(x1, y1, x2, y2, cp[k].x, cp[k].y, cp[k + 1].x, cp[k + 1].y)
          if u >= 0 { emit("clink", ["x": .n(cp[k].x + (cp[k + 1].x - cp[k].x) * u), "y": .n(cp[k].y + (cp[k + 1].y - cp[k].y) * u), "id": .i(s.id)]); break }
        }
        continue
      }
      let pts = stringPath(s, 18)
      var total = 0.0
      var segL: [Double] = []
      for k in 0..<(pts.count - 1) {
        let l = jhypot(pts[k + 1].x - pts[k].x, pts[k + 1].y - pts[k].y)
        segL.append(l); total += l
      }
      var acc = 0.0
      let gr = s.hT != nil ? grey(s) : 0
      for k in 0..<(pts.count - 1) {
        let u = segHitU(x1, y1, x2, y2, pts[k].x, pts[k].y, pts[k + 1].x, pts[k + 1].y)
        if u >= 0 {
          let hx = pts[k].x + (pts[k + 1].x - pts[k].x) * u, hy = pts[k].y + (pts[k + 1].y - pts[k].y) * u
          let at = (acc + segL[k] * u) / orNZ(total, 1)
          // the grey part of a hardening string is already cable
          if at < gr { emit("clink", ["x": .n(hx), "y": .n(hy), "id": .i(s.id)]); break }
          self.cut(s, at, pts, hx, hy)
          cut.append(s)
          break
        }
        acc += segL[k]
      }
    }
    if !cut.isEmpty { afterCut() }
    return cut
  }

  // where the master thread runs: from above the screen down to the wrist of the hand
  public func masterLine() -> (Double, Double, Double, Double) {
    let p = rigPos(rigs[master!.rig], rigT(master!.rig, t))
    return (p.0, -60, p.0, p.1 - 34)
  }
  @discardableResult public func cutMaster() -> Bool {
    guard let m = master, m.alive, status == .play else { return false }
    m.alive = false; m.t = t; cuts += 1
    let ln = masterLine()
    emit("master", ["x": .n(ln.0), "y": .n(ln.3)])
    for s in strings where s.alive && s.rig == m.rig { cutString(s.id, 0.02, "release") }
    for hk in hooks where hk.rig == m.rig && hk.state == .ready { hk.state = .spent }
    afterCut()
    return true
  }
  /// a player's action: a string id, 'h<k>' for the string a hook holds, 'm' for the master thread, and the rings
  @discardableResult public func cutAction(_ a: Action) -> Bool {
    switch a {
    case .master: return cutMaster()
    case .handle(let k, let v): return setHandle(k, v)
    case .aim(let k, let v): return setAim(k, v)
    case .car(let k, let v): return setCar(k, v)
    case .harp(let k, let v): return setHarp(k, v)
    case .harpRelease(let k): return releaseHarp(k)
    case .hook(let k):
      guard k >= 0, k < hooks.count else { return false }
      let hk = hooks[k]
      return hk.sid >= 0 && cutString(hk.sid)
    case .string(let id): return cutString(id)
    case .none: return false
    }
  }
  @discardableResult public func cutAction(_ id: J) -> Bool { cutAction(Action(id)) }

  // for tests: cut string by id at a fraction along it
  @discardableResult public func cutString(_ id: Int, _ frac: Double? = nil, _ why: String? = nil) -> Bool {
    guard id >= 0, id < strings.count else { return false }
    let s = strings[id]
    if !s.alive || (s.cable && why != "release") { return false }
    let pts = stringPath(s, 18)
    // a hardening string is cut low, below its grey; where it is already grey, the cut does nothing
    let f = frac == nil ? (s.hT != nil ? 0.9 : 0.5) : frac!
    if s.hT != nil && why != "release" && f < grey(s) { emit("clink", ["x": .n(pts[9].x), "y": .n(pts[9].y), "id": .i(s.id)]); return false }
    let k = Int(jmin(Double(pts.count - 2), jfloor(f * Double(pts.count - 1))))
    cut(s, f, pts, pts[k].x, pts[k].y, why)
    afterCut()
    return true
  }

  func afterCut() {
    var any = false
    for p in puppets where p.mode == .phys && hasStrings(p.id) { any = true; break }
    if !any { emit("lastcut") }
  }

  func cut(_ s: Str, _ frac: Double, _ pts: [P2], _ hx: Double, _ hy: Double, _ why: String? = nil) {
    s.alive = false; s.t = t
    let quiet = why == "snap" || why == "release" || why == "pop"
    if !quiet { cuts += 1 }
    if s.hook >= 0 { hooks[s.hook].state = .spent }
    emit(quiet ? why! : "cut", ["len": .n(s.len), "x": .n(hx), "y": .n(hy), "id": .i(s.id)])
    if !cosmetic { return }
    // resample the path into two dangling pieces
    var cum: [Double] = [0]
    for k in 1..<pts.count { cum.append(cum[k - 1] + jhypot(pts[k].x - pts[k - 1].x, pts[k].y - pts[k - 1].y)) }
    let total = orNZ(cum[cum.count - 1], 1)
    func at(_ dist: Double) -> P2 {
      var k = 1
      while k < cum.count - 1 && cum[k] < dist { k += 1 }
      let u = (dist - cum[k - 1]) / orNZ(cum[k] - cum[k - 1], 1)
      return (pts[k - 1].x + (pts[k].x - pts[k - 1].x) * u, pts[k - 1].y + (pts[k].y - pts[k - 1].y) * u)
    }
    let cutD = frac * total
    func mk(_ d0: Double, _ d1: Double) -> [P2] {
      let L = jmax(d1 - d0, 1), n = jmax(2, JSMath.round(L / 9) + 1)
      var out: [P2] = []
      var k = 0.0
      while k < n { out.append(at(d0 + (L * k) / (n - 1))); k += 1 }
      return out
    }
    // first piece hangs from end A (an anchor, a body, or for a pulley the body on side A), second from end B
    let A = s.A, B = s.B
    if cutD > 4 { addChain(mk(0, cutD), A, nil, (pts[0].x - hx, pts[0].y - hy), s.cable, s.elastic) }
    if total - cutD > 4 {
      let last = pts[pts.count - 1]
      addChain(mk(cutD, total), nil, B, (last.x - hx, last.y - hy), s.cable, s.elastic)
    }
  }

  // cosmetic dangling thread; pinA holds its first point, pinB its last
  func addChain(_ pts: [P2], _ pinA: End?, _ pinB: End?, _ recoil: P2, _ cable: Bool, _ elastic: Bool) {
    let n = pts.count
    let c = Chain(n: n, pinA: pinA, pinB: pinB, cable: cable, elastic: elastic, born: t)
    var L = 0.0
    for k in 0..<n {
      c.x[k] = pts[k].x; c.px[k] = pts[k].x; c.y[k] = pts[k].y; c.py[k] = pts[k].y
      if k != 0 { L += jhypot(pts[k].x - pts[k - 1].x, pts[k].y - pts[k - 1].y) }
    }
    c.seg = L / Double(n - 1)
    let rl = orNZ(jhypot(recoil.x, recoil.y), 1), rx = recoil.x / rl, ry = recoil.y / rl
    for k in 0..<n {
      let w = pinA != nil ? Double(k) / Double(n - 1) : 1 - Double(k) / Double(n - 1)
      c.px[k] -= rx * 3.2 * w; c.py[k] -= ry * 3.2 * w
    }
    chains.append(c)
  }

  func pinLive(_ e: End?) -> Bool {
    guard let e = e else { return false }
    if e.t == .a || e.t == .k { return true }
    if e.t == .p { return puppets[e.id].mode == .phys || puppets[e.id].mode == .lost }
    return !weights[e.id].gone
  }

  func chainOnLedges(_ c: Chain) {
    var x0 = Double.infinity, x1 = -Double.infinity, y0 = Double.infinity, y1 = -Double.infinity
    for k in 0..<c.n { if c.x[k] < x0 { x0 = c.x[k] }; if c.x[k] > x1 { x1 = c.x[k] }; if c.y[k] < y0 { y0 = c.y[k] }; if c.y[k] > y1 { y1 = c.y[k] } }
    let R = 1.4
    for pl in platforms {
      if pl.off || pl.rim != nil { continue }
      let m = pl.r + R
      if jmax(pl.x1, pl.x2) + m < x0 || jmin(pl.x1, pl.x2) - m > x1 || jmax(pl.y1, pl.y2) + m < y0 || jmin(pl.y1, pl.y2) - m > y1 { continue }
      let vx = pl.x2 - pl.x1, vy = pl.y2 - pl.y1, L2 = orNZ(vx * vx + vy * vy, 1e-9)
      for k in 0..<c.n {
        if (k == 0 && c.pinA != nil) || (k == c.n - 1 && c.pinB != nil) { continue }
        var t = ((c.x[k] - pl.x1) * vx + (c.y[k] - pl.y1) * vy) / L2
        t = t < 0 ? 0 : t > 1 ? 1 : t
        let qx = pl.x1 + vx * t, qy = pl.y1 + vy * t
        var dx = c.x[k] - qx, dy = c.y[k] - qy, d = jsqrt(dx * dx + dy * dy)
        if d >= m { continue }
        if d < 1e-6 { dx = pl.nx; dy = pl.ny; d = 1 }
        c.x[k] = qx + (dx / d) * m; c.y[k] = qy + (dy / d) * m
        // it drags a little along the ledge instead of sliding off at once
        c.px[k] += (c.x[k] - c.px[k]) * 0.35
      }
    }
  }
  func stepChains() {
    let g = G * 0.75 * DT2
    for c in chains {
      for k in 0..<c.n {
        let vx = (c.x[k] - c.px[k]) * 0.986, vy = (c.y[k] - c.py[k]) * 0.986
        c.px[k] = c.x[k]; c.py[k] = c.y[k]
        c.x[k] += vx; c.y[k] += vy + g
      }
      if c.pinA != nil && !pinLive(c.pinA) { c.pinA = nil; c.fade = true }
      if c.pinB != nil && !pinLive(c.pinB) { c.pinB = nil; c.fade = true }
      for it in 0..<6 {
        if let a = c.pinA { c.x[0] = ex(a); c.y[0] = ey(a) }
        if let b = c.pinB { c.x[c.n - 1] = ex(b); c.y[c.n - 1] = ey(b) }
        for k in 0..<(c.n - 1) {
          let dx = c.x[k + 1] - c.x[k], dy = c.y[k + 1] - c.y[k]
          let d = orNZ(jsqrt(dx * dx + dy * dy), 1e-9), df = (d - c.seg) / d
          let wa = (k == 0 && c.pinA != nil) ? 0.0 : 0.5, wb = (k + 1 == c.n - 1 && c.pinB != nil) ? 0.0 : 0.5
          let sum = orNZ(wa + wb, 1)
          c.x[k] += dx * df * (wa / sum); c.y[k] += dy * df * (wa / sum)
          c.x[k + 1] -= dx * df * (wb / sum); c.y[k + 1] -= dy * df * (wb / sum)
        }
        // a loose thread lies on the ledges it falls onto, it does not pass through them
        if it >= 3 { chainOnLedges(c) }
      }
      if c.fade || (c.tail && t - c.born > 0.9) { c.alpha -= DT / (c.quick ? 0.35 : 0.8) }
    }
    chains = chains.filter { $0.alpha > 0 && $0.y[0] < H + 400 }
  }

  public func taut(_ s: Str) -> Bool {
    if s.kind == .pulley {
      return jhypot(ex(s.A) - s.K.x, ey(s.A) - s.K.y) + s.span + jhypot(ex(s.B) - s.K2.x, ey(s.B) - s.K2.y) >= s.len - 0.8
    }
    let ax = s.A.t == .a ? s.A.x : ex(s.A), ay = s.A.t == .a ? s.A.y : ey(s.A)
    return jhypot(ex(s.B) - ax, ey(s.B) - ay) >= s.len - 0.8
  }
  // how far a string is stretched past its rest length (1 = resting)
  public func stretch(_ s: Str) -> Double {
    if s.kind == .pulley { return 1 }
    let ax = s.A.t == .a ? s.A.x : ex(s.A), ay = s.A.t == .a ? s.A.y : ey(s.A)
    return jhypot(ex(s.B) - ax, ey(s.B) - ay) / s.len
  }
}
