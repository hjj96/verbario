// Mechanisms.swift — rigs, blades, cannons, rings, carriages, gold strings, the wings, and the step itself
// (core.js: rigT ... shiftChains, step, simulate).

extension World {
  // a rig's own clock: world time, or the time since its plate started it
  public func rigT(_ k: Int, _ t: Double) -> Double {
    let t0 = k >= 0 && k < rigT0.count ? rigT0[k] : 0
    return truthy(t0) ? jmax(0, t - t0) : t
  }
  public func placeBlades(_ t: Double) {
    for b in blades {
      guard b.rig >= 0, b.rig < rigs.count, rigs[b.rig].t == "snip" else { b.off = true; continue }
      let rig = rigs[b.rig]
      // open scissors only show where the cut will be; they bite when they shut
      let p = rigPos(rig, rigT(b.rig, t)), a = (rig.ang.or(0) * PI) / 180 + b.side * p.2
      b.x1 = rig.cx.v; b.y1 = rig.cy.v; b.x2 = rig.cx.v + jcos(a) * b.len; b.y2 = rig.cy.v + jsin(a) * b.len
      b.off = p.2 > 0.02
    }
  }
  public func moveRigs(_ t: Double) {
    if rigs.isEmpty { return }
    for m in movers {
      let pl = platforms[m.pl], a = rigAnchor(rigs[m.rig], 0, 0, m.ang, rigT(m.rig, t))
      let ddx = a.x - m.a0.x, ddy = a.y - m.a0.y
      pl.vx = m.x1 + ddx - pl.x1; pl.vy = m.y1 + ddy - pl.y1
      pl.x1 = m.x1 + ddx; pl.y1 = m.y1 + ddy; pl.x2 = m.x2 + ddx; pl.y2 = m.y2 + ddy
      pl.minx = jmin(pl.x1, pl.x2); pl.maxx = jmax(pl.x1, pl.x2); pl.miny = jmin(pl.y1, pl.y2); pl.maxy = jmax(pl.y1, pl.y2)
    }
    if !movers.isEmpty { for d in doors { let pl = platforms[d.plat]; if pl.mover { d.x += pl.vx; d.y += pl.vy } } }
    placeBlades(t)
    for s in strings {
      guard let r = s.rig else { continue }
      let a = rigAnchor(rigs[r], orNZ(s.rdx, 0), orNZ(s.rdy, 0), orNZ(s.ang, 0), rigT(r, t))
      s.A.x = a.x; s.A.y = a.y; s.ax = a.x; s.ay = a.y
    }
    for hk in hooks {
      guard let r = hk.rig else { continue }
      let a = rigAnchor(rigs[r], orNZ(hk.dx, 0), 0, orNZ(hk.ang, 0), rigT(r, t))
      hk.ax = a.x; hk.ay = a.y; hk.x = a.x; hk.y = a.y + hk.len
    }
  }

  // where a cannon's muzzle is, and which way it points
  public func muzzle(_ c: Cannon) -> (Double, Double, Double, Double) {
    let a = (c.ang * PI) / 180
    return (c.x + jcos(a) * c.len, c.y + jsin(a) * c.len, jcos(a), jsin(a))
  }
  // a player's hand on a cannon's ring: turn it toward this angle; the barrel clicks into marks every 10 degrees
  @discardableResult public func setAim(_ k: Int, _ ang: Double) -> Bool {
    guard k >= 0, k < cannons.count, let aim = cannons[k].aim, status == .play else { return false }
    let c = cannons[k]
    let lo = jceil(jmin(aim[0], aim[1]) / 10) * 10, hi = jfloor(jmax(aim[0], aim[1]) / 10) * 10
    c.target = clamp(JSMath.round(ang / 10) * 10, lo, hi)
    return true
  }
  func moveCannons() {
    for c in cannons {
      if c.target != c.ang { c.ang += clamp(c.target - c.ang, -100 * DT, 100 * DT) }
      if c.load >= 0 {
        if t - c.loadT < c.delay { continue }
        // fire: she comes out of the muzzle, tucked, at full speed along the barrel
        let p = puppets[c.load], m = muzzle(c), vx = m.2 * c.power * DT, vy = m.3 * c.power * DT
        let cx = m.0 + m.2 * 14, cy = m.1 + m.3 * 14, a = JSMath.atan2(m.3, m.2) + PI / 2, cs = jcos(a), sn = jsin(a)
        for i in 0..<NP {
          let q = REST[i], qx = q.x * 0.55, qy = q.y * 0.55
          p.x[i] = cx + qx * cs - qy * sn; p.y[i] = cy + qx * sn + qy * cs; p.px[i] = p.x[i] - vx; p.py[i] = p.y[i] - vy
        }
        p.mode = .phys
        c.load = -1; c.fired += 1; c.cool = t + 0.5
        emit("boom", ["id": .i(c.id), "x": .n(m.0), "y": .n(m.1), "ux": .n(m.2), "uy": .n(m.3)])
        continue
      }
      if t < c.cool { continue }
      let m = muzzle(c)
      for p in puppets {
        if p.mode != .phys || hasStrings(p.id) { continue }
        let tp = p.torso
        if jhypot(tp.x - m.0, tp.y - m.1) > 24 { continue }
        p.mode = .cannon; c.load = p.id; c.loadT = t
        emit("load", ["id": .i(c.id), "x": .n(m.0), "y": .n(m.1)])
        break
      }
    }
  }
  // hooks hanging under a beam follow it
  func moveBeamHooks() {
    for hk in hooks {
      guard let bk = hk.beam else { continue }
      let b = planks[bk]
      hk.ax = b.ax + (b.bx - b.ax) * hk.bu; hk.ay = b.ay + (b.by - b.ay) * hk.bu; hk.x = hk.ax; hk.y = hk.ay + hk.len
    }
  }
  // fly lines follow their rings at a hand's pace
  func moveHandles() {
    for h in handles {
      let d = clamp(h.target - h.pull, -h.v * DT, h.v * DT)
      let was = h.moving
      h.moving = jabs(d) > 1e-6
      if !h.moving { continue }
      if !was { emit(h.pool != nil ? "valve" : "rope", ["id": .i(h.id), "x": .n(h.x), "y": .n(h.y + h.pull)]) }
      let p0 = h.pull
      h.pull += d
      // a valve: the water follows it; a click at every mark the surface passes
      if let pk = h.pool, pk >= 0, pk < pools.count {
        pools[pk].y = pools[pk].y0 - h.pull
        for n in h.notches where (p0 < n && h.pull >= n) || (p0 > n && h.pull <= n) { emit("mark", ["id": .i(h.id), "n": .n(n), "x": .n(h.x), "y": .n(h.y)]) }
      }
      // a string may be tied to more than one ring: it is shortened by all of them
      for k in h.strings {
        guard k >= 0, k < strings.count else { continue }
        let st = strings[k]
        if !st.alive { continue }
        var sum = 0.0
        for q in handles where q.strings.contains(k) { sum += q.pull }
        st.len = jmax(12, st.len0 - sum)
      }
    }
  }
  // a player's hand on a ring: pull it to this depth (0 .. max)
  @discardableResult public func setHandle(_ k: Int, _ pull: Double) -> Bool {
    guard k >= 0, k < handles.count, status == .play else { return false }
    let h = handles[k]
    var best = h.notches[0]
    for n in h.notches where jabs(n - pull) < jabs(best - pull) { best = n }
    h.target = best
    return true
  }
  // carriages in hand run along the bar to their mark at a hand's pace, whatever the hand does
  func moveCars() {
    for k in cars ?? [] {
      let r = rigs[k], d = clamp(r.target - r.x.v, -r.v.or(150) * DT, r.v.or(150) * DT), was = r.moving
      r.moving = jabs(d) > 1e-6
      if !r.moving { continue }
      if !was { emit("rope", ["id": .i(k), "x": .n(r.x.v), "y": .n(r.y != nil ? r.y! : BAR_Y)]) }
      let x0 = r.x.v
      r.x = x0 + d
      let x1 = r.x!
      for n in r.notches ?? [r.x0.v] where (x0 < n && x1 >= n) || (x0 > n && x1 <= n) { emit("notch", ["car": .i(k), "x": .n(n)]) }
    }
  }
  // a player's hand on a carriage's ring: lead it toward x (it clicks into the nearest of its marks)
  @discardableResult public func setCar(_ k: Int, _ x: Double) -> Bool {
    guard k >= 0, k < rigs.count, rigs[k].t == "car", status == .play else { return false }
    let r = rigs[k]
    let marks = r.notches ?? [r.x0.v]
    var best = marks[0]
    for n in marks where jabs(n - x) < jabs(best - x) { best = n }
    r.target = best
    return true
  }
  // gold strings: the hand pulls one back at its own pace, mark by mark; let go, it snaps straight
  func placeHarp(_ h: Harp) {
    let P = platforms, pts = harpPts(h, h.depth)
    if h.kind == "ledge" {
      let pl = P[h.segs[0]]
      pl.hv = [pts[0].x - pl.x1, pts[0].y - pl.y1, pts[1].x - pl.x2, pts[1].y - pl.y2]
      setSeg(pl, pts[0].x, pts[0].y, pts[1].x, pts[1].y, h.nx, h.ny)
      return
    }
    let a = P[h.segs[0]], b = P[h.segs[1]], vx = pts[1].x - a.x2, vy = pts[1].y - a.y2
    a.hv = [0, 0, vx, vy]; b.hv = [vx, vy, 0, 0]
    setSeg(a, pts[0].x, pts[0].y, pts[1].x, pts[1].y, h.nx, h.ny)
    setSeg(b, pts[1].x, pts[1].y, pts[2].x, pts[2].y, h.nx, h.ny)
  }
  func moveHarps() {
    for h in harps {
      let was = h.depth
      if h.snap >= 0 {
        let u = (t - h.snap) / h.tau
        if u >= 1 {
          h.depth = 0; h.snap = -1; h.hitT = t
          let m = harpPts(h, 0)[h.kind == "ledge" ? 0 : 1]
          emit("twang", ["id": .i(h.id), "x": .n(m.x), "y": .n(m.y)])
          throwFrom(h)
        } else { h.depth = h.from * jcos((PI / 2) * u) }
      } else {
        let d = clamp(h.target - h.depth, -h.v * DT, h.v * DT)
        h.moving = jabs(d) > 1e-6
        h.depth += d
        // a click at every mark it reaches
        if h.moving { for n in h.d where (was < n && h.depth >= n) || (was > n && h.depth <= n) { emit("notch", ["id": .i(h.id), "n": .n(n)]) } }
        if h.rel && !h.moving {
          h.rel = false
          if h.depth > 0.5 { h.snap = t; h.from = h.depth; h.target = 0; emit("loose", ["id": .i(h.id), "d": .n(h.depth)]) }
        }
      }
      placeHarp(h)
    }
  }
  // the string straightens and throws the whole of whatever lies on it, square to itself, as fast as it came back
  func throwFrom(_ h: Harp) {
    let v = h.from * h.pow * DT
    func on(_ k: Int) -> Bool { h.segs.contains(k) }
    for p in puppets {
      if p.mode != .phys { continue }
      var touch = false
      var i = 0
      while i < NP && !touch { if p.cn[i] != 0 && on(p.cpl[i]) { touch = true }; i += 1 }
      if !touch { continue }
      var mx = 0.0, my = 0.0, ms = 0.0
      for i in 0..<NP { let m = 1 / p.im[i]; mx += (p.x[i] - p.px[i]) * m; my += (p.y[i] - p.py[i]) * m; ms += m }
      mx /= ms; my /= ms
      // she goes square to the string at its speed, and hardly turns
      let bx = h.nx * v, by = h.ny * v
      for i in 0..<NP {
        let rx = (p.x[i] - p.px[i]) - mx, ry = (p.y[i] - p.py[i]) - my
        p.px[i] = p.x[i] - (bx + rx * 0.25); p.py[i] = p.y[i] - (by + ry * 0.25)
      }
      p.restT = 0
      emit("thrown", ["id": .i(p.id), "harp": .i(h.id)])
    }
    for w in weights {
      if w.gone || w.cn == 0 || !on(w.cpl) { continue }
      w.px = w.x - h.nx * v; w.py = w.y - h.ny * v
    }
  }
  // a player's hand on a gold string: pull it back toward this depth (it clicks into the nearest mark, or straight)
  @discardableResult public func setHarp(_ k: Int, _ depth: Double) -> Bool {
    guard k >= 0, k < harps.count, status == .play, harps[k].snap < 0 else { return false }
    let h = harps[k]
    var best = 0.0
    for n in h.d where jabs(n - depth) < jabs(best - depth) { best = n }
    h.target = best; h.rel = false
    return true
  }
  // the hand lets go: it snaps once it has come to its mark; let go unpulled, it only sounds (a pluck)
  @discardableResult public func releaseHarp(_ k: Int) -> Bool {
    guard k >= 0, k < harps.count, status == .play, harps[k].snap < 0 else { return false }
    let h = harps[k]
    if h.target <= 0 && h.depth <= 0.5 { h.hitT = t; emit("pluck", ["id": .i(h.id)]); return true }
    h.rel = true
    return true
  }

  // a glass puppet hit too hard: she breaks; whatever held her lets go, and the scene is lost
  func shatter(_ p: Puppet, _ i: Int) {
    var vx = 0.0, vy = 0.0
    for k in 0..<NP { vx += p.x[k] - p.px[k]; vy += p.y[k] - p.py[k] }
    for s in strings where s.alive && touches(s, p.id) { cutString(s.id, 0.5, "release") }
    p.mode = .lost; p.broken = true
    emit("shatter", ["id": .i(p.id), "x": .n(p.x[i]), "y": .n(p.y[i]), "vx": .n(vx / Double(NP) / DT), "vy": .n(vy / Double(NP) / DT)])
    if status == .play { status = .lost; emit("lost", ["id": .i(p.id), "broken": .b(true)]) }
  }
  // a hoop flown through: it lights up and stays lit
  func hoopDone(_ h: Hoop, _ p: Puppet?) {
    h.done = true; h.doneT = t
    emit("hoop", ["id": .i(h.id), "x": .n(h.x), "y": .n(h.y), "pid": .i(p != nil ? p!.id : -1)])
  }
  // a sandbag's hole opens: the sand starts to run
  func openBag(_ k: Int) {
    guard k >= 0, k < weights.count else { return }
    let w = weights[k]
    if !truthy(w.sand) || w.leak { return }
    w.leak = true; w.leakT = t
    emit("leak", ["weight": .i(k), "x": .n(w.x), "y": .n(w.y)])
  }
  // the wings: a free puppet (with whoever holds her hand) or a free sandbag that has gone off one side is put back in
  // behind the other side, as fast as it went
  func wingsWrap() {
    let wg = wings!, m = wg.m, Wd = W, span = Wd + 2 * m
    var moved = Set<Int>()
    for p in puppets {
      if p.mode != .phys || moved.contains(p.id) || hasStrings(p.id) || heldUp(p.id) { continue }
      let c = p.torso
      if c.y < wg.y1 || c.y > wg.y2 { continue }
      let dx = c.x < -m ? span : c.x > Wd + m ? -span : 0
      if !truthy(dx) { continue }
      let group = [p.id] + handsOf(p.id)
      for id in group {
        if moved.contains(id) { continue }
        moved.insert(id)
        let q = puppets[id]
        for i in 0..<NP { q.x[i] += dx; q.px[i] += dx }
        q.hp = nil
        shiftChains(.p, id, dx)
      }
      emit("wing", ["side": .s(dx > 0 ? "l" : "r"), "y": .n(c.y), "id": .i(p.id), "ids": .list(group)])
    }
    for w in weights {
      if w.gone || w.y < wg.y1 || w.y > wg.y2 { continue }
      var tied = false
      for s in strings where s.alive && ((s.A.t == .w && s.A.id == w.id) || (s.B.t == .w && s.B.id == w.id)) { tied = true; break }
      if tied { continue }
      let dx = w.x < -m ? span : w.x > Wd + m ? -span : 0
      if !truthy(dx) { continue }
      w.x += dx; w.px += dx
      shiftChains(.w, w.id, dx)
      emit("wing", ["side": .s(dx > 0 ? "l" : "r"), "y": .n(w.y), "weight": .i(w.id)])
    }
  }
  // the loose ends of cut strings that trail from a body go round with it
  func shiftChains(_ kind: End.Kind, _ id: Int, _ dx: Double) {
    func on(_ e: End?) -> Bool { e != nil && e!.t == kind && e!.id == id }
    for c in chains {
      if !on(c.pinA) && !on(c.pinB) { continue }
      for k in 0..<c.n { c.x[k] += dx; c.px[k] += dx }
    }
  }

  public func step() {
    if status == .won { return }
    if !handles.isEmpty { moveHandles() }
    if !harps.isEmpty { moveHarps() }
    if cars != nil { moveCars() }
    moveRigs(t + DT)
    physics(0.9993)
    if beamHooks { moveBeamHooks() }
    if !cannons.isEmpty { moveCannons() }
    t += DT; n += 1
    if !pools.isEmpty { splashes() }
    if status != .lost { checks() }
    animate()
    if cosmetic { stepChains() }
  }
}

/// the outcome of a scripted run
public struct SimResult {
  public let status: String
  public let t: Double
  public let sparks: Int, of: Int
  public let world: World
}

/// play a scripted solution: [[timeSeconds, [ids...]], ...]; ids index strings in creation order (hook strings later)
public func simulate(_ level: J, _ actions: J, maxT: Double = 16) -> SimResult {
  let w = World(level, cosmetic: false)
  final class Act { let t: Double; let ids: [J]; var done = false; init(_ t: Double, _ ids: [J]) { self.t = t; self.ids = ids } }
  let acts = actions.items.map { Act($0[0].num.v, $0[1].items) }
  while w.t < maxT {
    for a in acts where !a.done && w.t >= a.t {
      a.done = true
      for id in a.ids { w.cutAction(id) }
    }
    w.step()
    if w.status == .lost || w.status == .won { break }
    if w.allSafe() && acts.allSatisfy({ $0.done }) { break }
  }
  return SimResult(status: w.allSafe() ? "safe" : w.status.rawValue, t: (w.t * 100).rounded() / 100,
                   sparks: w.sparks.filter { $0.taken }.count, of: w.sparks.count, world: w)
}
