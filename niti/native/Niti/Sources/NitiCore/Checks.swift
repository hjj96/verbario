// Checks.swift — what the world notices after each step (core.js: updateGates, checkPlates, checks, lights, dockFor,
// splashes, beginSave, doorAhead, waitSpot, animate).

extension World {
  func updateGates() {
    for g in platforms {
      if !g.gate { continue }
      var on = false
      if g.and { on = !g.plates.isEmpty; for k in g.plates where !platforms[k].pressed { on = false } }
      else { for k in g.plates where platforms[k].pressed { on = true } }
      let off = g.inv ? !on : on
      if off != g.off {
        g.off = off; g.openT = t
        emit("gate", ["x": .n((g.x1 + g.x2) / 2), "y": .n((g.y1 + g.y2) / 2), "open": .b(off)])
      }
    }
  }
  // pressure plates: anything resting on one presses it; a plain plate stays pressed, a 'hold' plate only while loaded
  func checkPlates() {
    for pl in platforms where pl.plate { pl.load = 0 }
    for p in puppets {
      if p.mode != .phys { continue }
      for i in 0..<NP where p.cn[i] != 0 && p.cpl[i] >= 0 && platforms[p.cpl[i]].plate { platforms[p.cpl[i]].load = 1 }
    }
    for w in weights where !w.gone && w.cn != 0 && w.cpl >= 0 && platforms[w.cpl].plate { platforms[w.cpl].load = 1 }
    var changed = false
    for pl in platforms {
      if !pl.plate { continue }
      if pl.load != 0 {
        pl.lastLoad = t
        if !pl.pressed {
          pl.pressed = true; pl.pressT = t; changed = true
          emit("press", ["x": .n((pl.x1 + pl.x2) / 2), "y": .n((pl.y1 + pl.y2) / 2), "pl": .i(pl.idx)])
          for k in pl.runs where k >= 0 && k < rigT0.count && rigT0[k] == .infinity { rigT0[k] = t; emit("start", ["rig": .i(k)]) }
          for k in pl.fans ?? [] where k >= 0 && k < fans.count {
            let fn = fans[k]
            if !fn.on { fn.on = true; fn.onT = t; emit("fan", ["id": .i(k), "x": .n(fn.x), "y": .n(fn.y)]) }
          }
          for k in pl.rel { cutString(k, 0.02, "release") }
          for k in pl.bags ?? [] { openBag(k) }
        }
      } else if pl.hold && pl.pressed && t - pl.lastLoad > 0.12 { pl.pressed = false; pl.pressT = t; changed = true }
      pl.r = PLAT_R - plateSink(pl, t)
    }
    if changed { updateGates() }
  }

  func checks() {
    if hasPlates { checkPlates() }
    if hardening {
      for s in strings {
        if !s.alive || s.cable || s.hT == nil || t < s.hT! { continue }
        s.cable = true
        emit("harden", ["id": .i(s.id), "x": .n(ex(s.B)), "y": .n(ey(s.B))])
      }
    }
    if let ys = yanks {
      for k in ys {
        let rig = rigs[k], rt = rigT(k, t), c = jfloor(rt / rig.T.or(2.4) + rig.ph.or(0))
        if let c0 = yankC[k], c > c0 && rt > 0 { let p = rigPos(rig, rt); emit("yank", ["rig": .i(k), "x": .n(p.0), "y": .n(p.1)]) }
        yankC[k] = c
      }
    }
    // blades cut every string that touches them
    if !blades.isEmpty {
      for b in blades {
        if b.off { continue }
        for s in strings {
          if !stringActive(s) || s.hand { continue }
          let pts = stringPath(s, 10)
          for k in 0..<(pts.count - 1) {
            let u = segHitU(b.x1, b.y1, b.x2, b.y2, pts[k].x, pts[k].y, pts[k + 1].x, pts[k + 1].y)
            if u < 0 { continue }
            let hx = pts[k].x + (pts[k + 1].x - pts[k].x) * u, hy = pts[k].y + (pts[k + 1].y - pts[k].y) * u
            emit("blade", ["x": .n(hx), "y": .n(hy), "id": .i(s.id)])
            cut(s, (Double(k) + u) / Double(pts.count - 1), pts, hx, hy, "blade")
            afterCut()
            break
          }
        }
      }
    }
    // a balloon that touches a blade bursts; whatever hung on it falls
    if !blades.isEmpty {
      for w in weights {
        if w.gone || !truthy(w.lift) { continue }
        var hit = false
        for b in blades where !b.off && segDist(b.x1, b.y1, b.x2, b.y2, w.x, w.y) < w.r + 1 { hit = true; break }
        if !hit { continue }
        w.gone = true; w.popT = t; w.freed = true
        emit("popped", ["x": .n(w.x), "y": .n(w.y), "r": .n(w.r), "weight": .i(w.id)])
        for s in strings {
          if !s.alive || !((s.A.t == .w && s.A.id == w.id) || (s.B.t == .w && s.B.id == w.id)) { continue }
          let pts = stringPath(s, 18), atA = s.A.t == .w && s.A.id == w.id
          cut(s, atA ? 0.02 : 0.98, pts, w.x, w.y, "pop")
        }
        afterCut()
      }
    }
    // a sandbag or balloon that has left the scene lets go of whatever it was tied to
    for w in weights {
      if !w.gone || w.freed { continue }
      w.freed = true
      var any = false
      for s in strings {
        if !s.alive || !((s.A.t == .w && s.A.id == w.id) || (s.B.t == .w && s.B.id == w.id)) { continue }
        cut(s, s.A.t == .w && s.A.id == w.id ? 0.02 : 0.98, stringPath(s, 18), w.x, w.y, "pop")
        any = true
      }
      if any { afterCut() }
    }
    // hooks catch hands of free puppets (on a stage where light is the rule, only a hook in the light is awake)
    for hk in hooks {
      if hk.state != .ready { continue }
      if lightRule && !lit(hk.x, hk.y) { continue }
      for p in puppets {
        if p.mode != .phys || heldUp(p.id) { continue }
        var caught = false
        for j in HANDS {
          let d = jhypot(p.x[j] - hk.x, p.y[j] - hk.y)
          if d < hk.r {
            let len = hk.len > 1 ? hk.len : jmin(d, 9)
            let sd: Str = hk.beam != nil
              ? Str(.link, End(beam: hk.beam!, hk.bu), End(puppet: p.id, j), len)
              : Str(.fix, End(anchor: hk.ax, hk.ay), End(puppet: p.id, j), len)
            sd.hook = hk.id; sd.t = t
            if let r = hk.rig { sd.rig = r; sd.rdx = hk.dx; sd.rdy = 0; sd.ang = orNZ(hk.ang, 0) }
            if truthy(hk.k) { sd.elastic = true; sd.k = hk.k; sd.len = len * hk.rest }
            let s = pushString(sd)
            hk.state = .holding; hk.sid = s.id; hk.t = t
            p.restT = 0; p.stuck = false
            emit("hook", ["x": .n(hk.x), "y": .n(hk.y)])
            caught = true
            break
          }
        }
        if caught { break }
      }
    }
    // an open palm: a free puppet whose hand comes past it takes it
    for q in palms {
      if q.state != "open" { continue }
      let P = puppets[q.pid]
      if P.mode != .phys { continue }
      let qx = P.x[q.part], qy = P.y[q.part]
      for p in puppets {
        if p === P || p.mode != .phys || heldUp(p.id) { continue }
        var j0 = -1, best = 16.0
        for j in HANDS { let d = jhypot(p.x[j] - qx, p.y[j] - qy); if d < best { best = d; j0 = j } }
        if j0 < 0 { continue }
        let sd = Str(.link, End(puppet: P.id, q.part), End(puppet: p.id, j0), jmax(3, jmin(best, 6)))
        sd.hand = true; sd.palm = q.id; sd.t = t
        let s = pushString(sd)
        q.state = "held"; q.sid = s.id; q.t = t; p.restT = 0; p.stuck = false
        emit("grip", ["id": .i(q.id), "x": .n((qx + p.x[j0]) / 2), "y": .n((qy + p.y[j0]) / 2)])
        break
      }
    }
    // a hoop: a free puppet whose middle passes between the knobs of its rim lights it
    if !hoops.isEmpty {
      for p in puppets {
        if p.mode != .phys { p.hp = nil; continue }
        let c = p.torso, o = p.hp ?? c
        p.hp = c
        if heldUp(p.id) { continue }
        for h in hoops {
          if h.done { continue }
          let u = segHitU(o.x, o.y, c.x, c.y, h.ax, h.ay, h.bx, h.by)
          if u > 0.04 && u < 0.96 { hoopDone(h, p) }
        }
      }
    }
    // sand runs out of a bag with a hole
    for w in weights {
      if !w.leak || w.gone || w.m <= w.empty { continue }
      w.m = jmax(w.empty, w.m - w.sand * DT); w.im = 1 / w.m
      if w.m <= w.empty { emit("emptied", ["weight": .i(w.id), "x": .n(w.x), "y": .n(w.y)]) }
    }
    // heavy puppets tear a string they hang on alone
    for p in puppets {
      if !p.heavy || p.mode != .phys { continue }
      var only: Str? = nil
      var count = 0
      for s in strings where s.alive && touches(s, p.id) { count += 1; only = s }
      if count == 1, let o = only, !o.elastic, !o.cable, taut(o) {
        p.strain += DT
        p.strainS = o.id
        if p.strain >= SNAP_AFTER { p.strain = 0; cutString(o.id, 0.5, "snap") }
      } else { p.strain = 0; p.strainS = -1 }
    }
    // sparks
    for sp in sparks {
      if sp.taken { continue }
      for p in puppets {
        if p.mode != .phys { continue }
        var hit = false
        for i in 0..<NP {
          let R = sp.r + p.r[i], dx = p.x[i] - sp.x, dy = p.y[i] - sp.y
          if dx * dx + dy * dy < R * R { hit = true; break }
        }
        if hit {
          sp.taken = true; sp.t = t
          emit("spark", ["x": .n(sp.x), "y": .n(sp.y), "n": .i(sparks.filter { $0.taken }.count)])
          break
        }
      }
    }
    // the wings: what flies free off one side of the stage comes back in from behind the other
    if wings != nil { wingsWrap() }
    // puppets: saved, lost, stuck
    for p in puppets {
      if p.mode != .phys { continue }
      p.free = !hasStrings(p.id) && !heldUp(p.id)
      let cx = (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4, cy = (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4
      if !p.free { p.restT = 0; continue }
      if cy > H + 90 || cx < -320 || cx > W + 320 {
        p.mode = .lost
        if status == .play { status = .lost; emit("lost", ["id": .i(p.id)]) }
        continue
      }
      var entered: Door? = nil
      for d in doors where !platforms[d.plat].off && jabs(cx - d.x) < d.w / 2 + 4 && cy > d.y - d.h - 6 && cy < d.y + 6 && !(!pools.isEmpty && flooded(d)) { entered = d; break }
      // glass dropping too fast does not get through the door: she meets its threshold
      if entered != nil && p.glass {
        var vy = 0.0
        for k in [LS, RS, LP, RP] { vy += p.y[k] - p.py[k] }
        if vy / 4 / DT > BREAK_V { entered = nil }
      }
      if let e = entered { beginSave(p, e.x, e); continue }
      var vs = 0.0
      for i in 0..<NP { vs += jabs(p.x[i] - p.px[i]) + jabs(p.y[i] - p.py[i]) }
      vs /= Double(NP)
      p.restT = vs < 0.35 ? p.restT + DT : 0
      // afloat: where the water has come up to the top of a door's ledge and she is beside it, she climbs out
      if !pools.isEmpty && wet(cx, cy, 12) > 0 {
        let dk = dockFor(cx, cy)
        if let dk = dk, dk.off <= 24 { beginSave(p, dk.at, dk.door); continue }
        // a ledge of a door at the waterline a little way off: she swims to it
        if let dk = dk { let s = dk.dir * SWIM * DT; for i in 0..<NP { p.x[i] += s; p.px[i] += s } }
        // pinned under a ledge in still water with no door in reach, she is stuck like anywhere else
        let pq = poolAt(cx, cy)
        if dk != nil || pq == nil || pq!.ctl { p.restT = 0 }
      }
      var onDoor: Door? = nil
      var i = 0
      while i < NP && onDoor == nil {
        defer { i += 1 }
        if p.cn[i] == 0 || p.cpl[i] < 0 || p.cny[i] >= -0.5 { continue }
        var cp = p.cpl[i]
        if platforms[cp].plate && platforms[cp].base >= 0 { cp = platforms[cp].base }
        var bestD = 1e9
        for d in doors where d.plat == cp && jabs(d.x - cx) < bestD && !(!pools.isEmpty && flooded(d)) { bestD = jabs(d.x - cx); onDoor = d }
      }
      if let od = onDoor, p.restT > 0.22 { beginSave(p, cx, od); continue }
      // resting on a seesaw is waiting for a launch, not being stuck
      var onPlank = false
      for i in 0..<NP {
        if p.cn[i] == 0 { continue }
        let q: Platform? = p.cpl[i] < 0 ? nil : platforms[p.cpl[i]]
        if q == nil || q!.gate || q!.mover || q!.harp != nil { onPlank = true; break }
      }
      if onDoor == nil && !onPlank && p.restT > 1.5 && !p.stuck && cuts > 0 { p.stuck = true; emit("stuck", ["id": .i(p.id)]) }
    }
    if status == .play && puppets.allSatisfy({ $0.mode == .gone }) {
      status = .won
      emit("won")
    }
  }

  public func poolAt(_ x: Double, _ y: Double) -> Pool? {
    for q in pools where x >= q.x1 && x <= q.x2 && y <= q.bottom + 20 { return q }
    return nil
  }
  // a door under water is dark: nobody goes in until the water is let out again
  public func flooded(_ d: Door) -> Bool {
    for q in pools where d.x > q.x1 && d.x < q.x2 && q.y < d.y - 3 && d.y < q.bottom + 2 { return true }
    return false
  }

  // the lights of a dark stage: a spot that follows a puppet, a spot that wanders, a spot on a carriage, a lantern on a
  // sandbag, a lamp at a place (lit by a plate for a while)
  public func lights() -> [Light] {
    var out: [Light] = []
    for L in lightDefs {
      if L["follow"].exists {
        guard let k = L["follow"].int, k >= 0, k < puppets.count else { continue }
        let p = puppets[k]
        if p.mode == .gone { continue }
        out.append(Light(x: (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4, y: (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4, r: L["r"].or(110), kind: "spot"))
      } else if L["path"].truthy {
        let u = 0.5 - 0.5 * jcos(2 * PI * (t / L["T"].or(4) + L["ph"].or(0)))
        let a = L["path"][0], b = L["path"][1]
        out.append(Light(x: a[0].num.v + (b[0].num.v - a[0].num.v) * u, y: a[1].num.v + (b[1].num.v - a[1].num.v) * u, r: L["r"].or(95), kind: "spot"))
      } else if L["rig"].exists {
        // a spotlight on a carriage: its beam falls straight down, and its pool lies at depth y
        guard let k = L["rig"].int, k >= 0, k < rigs.count else { continue }
        let p = rigPos(rigs[k], rigT(k, t))
        out.append(Light(x: p.0 + L["dx"].or(0), y: L["y"].num.v, r: L["r"].or(100), kind: "beam", fx: p.0 + L["dx"].or(0), fy: p.1))
      } else if L["weight"].exists {
        guard let k = L["weight"].int, k >= 0, k < weights.count else { continue }
        let w = weights[k]
        if w.gone { continue }
        out.append(Light(x: w.x, y: w.y, r: L["r"].or(90), kind: "lantern"))
      } else if L["at"].truthy {
        var on = 1.0
        if L["plate"].exists {
          let k = L["plate"].int ?? -1
          let pl: Platform? = k >= 0 && k < platforms.count ? platforms[k] : nil
          on = pl != nil && pl!.pressed ? (L["dur"].truthy ? clamp((L["dur"].num.v - (t - pl!.pressT)) / 0.25, 0, 1) : 1) : 0
        }
        if on > 0 { out.append(Light(x: L["at"][0].num.v, y: L["at"][1].num.v, r: L["r"].or(100) * (0.6 + 0.4 * on), kind: "lamp", on: on)) }
      }
    }
    return out
  }
  public func lit(_ x: Double, _ y: Double) -> Bool {
    for L in lights() where jhypot(x - L.x, y - L.y) <= L.r * LIT { return true }
    return false
  }
  // a door whose ledge she can climb out onto from the water: [door, where she stands on the ledge, how far off its
  // end she is, which way to swim]
  func dockFor(_ cx: Double, _ cy: Double) -> (door: Door, at: Double, off: Double, dir: Double)? {
    guard let q = poolAt(cx, cy) else { return nil }
    var best: (door: Door, at: Double, off: Double, dir: Double)? = nil
    for d in doors {
      let pl = platforms[d.plat]
      if pl.off || flooded(d) || jabs(q.y - d.y) > 8 || cy > q.y + 30 { continue }
      let off = cx < pl.minx ? pl.minx - cx : cx > pl.maxx ? cx - pl.maxx : 0
      if off > SWIM_TO || (best != nil && off >= best!.off) { continue }
      best = (d, clamp(cx, pl.minx + 14, pl.maxx - 14), off, cx < pl.minx ? 1 : -1)
    }
    return best
  }
  // splashes: something comes down into the water fast
  func splashes() {
    for p in puppets {
      if p.mode != .phys { p.inW = false; continue }
      // the first of her to touch the water: the lowest joint
      var lo = 0
      for i in 1..<NP where p.y[i] > p.y[lo] { lo = i }
      let q = poolAt(p.x[lo], p.y[lo]), inW = q != nil && p.y[lo] > q!.y
      if inW && !p.inW {
        let vy = (p.y[lo] - p.py[lo]) / DT
        if vy > 90 { emit("splash", ["x": .n(p.x[lo]), "y": .n(q!.y), "v": .n(vy), "id": .i(p.id)]) }
      }
      p.inW = inW
    }
    for w in weights {
      if w.gone { continue }
      let q = poolAt(w.x, w.y), inW = q != nil && w.y > q!.y
      if inW && !w.inW && (w.y - w.py) / DT > 90 { emit("splash", ["x": .n(w.x), "y": .n(q!.y), "v": .n((w.y - w.py) / DT), "weight": .i(w.id)]) }
      w.inW = inW
    }
  }
  public func allSafe() -> Bool { puppets.allSatisfy { $0.mode == .save || $0.mode == .gone } }

  func beginSave(_ p: Puppet, _ x: Double, _ d0: Door?) {
    let d = d0 ?? door!
    let pl = platforms[d.plat]
    p.mode = .save; p.saveT = t; p.door = d; p.doorX0 = d.x; p.doorY0 = d.y
    p.fromX = Array(UnsafeBufferPointer(start: p.x, count: NP)); p.fromY = Array(UnsafeBufferPointer(start: p.y, count: NP))
    p.standX = clamp(x, pl.minx + 14, pl.maxx - 14)
    // the door is taken: she gets to her feet where she will wait her turn, on the side she came from
    let k = doorAhead(p)
    if k != 0 { p.standX = waitSpot(p, d, k, (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4) }
    p.floorY = pl.y1 + ((p.standX - pl.x1) / orNZ(pl.dx, 1)) * pl.dy - PLAT_R
    p.walkDur = jabs(d.x - p.standX) / 64
    p.dir = d.x >= p.standX ? 1 : -1
    emit("save", ["id": .i(p.id), "x": .n(p.standX), "y": .n(p.floorY), "safe": .b(allSafe())])
    for s in strings where s.alive && s.hand && touches(s, p.id) { s.alive = false; s.t = t; emit("letgo", ["x": .n(ex(s.A)), "y": .n(ey(s.A)), "id": .i(s.id)]) }
    for c in chains {
      // what still hung from her drops away and is gone at once, so no loose ends scrawl across the stage after her
      if let a = c.pinA, a.t == .p, a.id == p.id { c.pinA = nil; c.fade = true; c.quick = true }
      if let b = c.pinB, b.t == .p, b.id == p.id { c.pinB = nil; c.fade = true; c.quick = true }
    }
  }

  // two at one door go in one after the other: how many are still ahead of p at its door (0: the way is clear)
  func doorAhead(_ p: Puppet) -> Int {
    var k = 0, busy = false
    for q in puppets {
      if q === p || q.mode != .save || q.door !== p.door { continue }
      if q.saveT > p.saveT || (q.saveT == p.saveT && q.id > p.id) { continue }
      k += 1
      if q.inT == nil || t - q.inT! < T_JOY + 0.4 * T_FADE { busy = true }
    }
    return busy ? k : 0
  }
  // where she waits her turn: k places from the door on the side she came from, or on the other side if her own side
  // of the ledge is too short
  func waitSpot(_ p: Puppet, _ d: Door, _ k: Int, _ fromX: Double? = nil) -> Double {
    let pl = platforms[d.plat], gap = QUEUE_GAP * p.s * Double(k), lo = pl.minx + 12, hi = pl.maxx - 12, x0 = fromX == nil ? p.standX : fromX!
    let side: Double = x0 < d.x - 0.5 ? -1 : x0 > d.x + 0.5 ? 1 : (hi - d.x >= d.x - lo ? 1 : -1)
    for sd in [side, -side] { let x = d.x + sd * gap; if x >= lo && x <= hi { return x } }
    return clamp(d.x + side * gap, lo, hi)
  }

  func animate() {
    for p in puppets {
      if p.mode != .save { continue }
      let d = p.door ?? door!
      let tt = t - p.saveT, s = p.s
      // a door on a moving ledge carries her with it: she stands and walks on the ledge, wherever it has gone since
      let carX = d.x - p.doorX0, carY = d.y - p.doorY0
      let base = p.floorY - 55 * s + carY
      var cx = p.standX + carX, cy = base, pose = STAND, from = false, u = 1.0, alpha = 1.0
      if tt < T_STAND {
        u = ease(tt / T_STAND); from = true; p.atX = p.standX
      } else if p.inT == nil {
        // on her feet: she walks to the door, or to where she waits her turn, and goes in once she is there and free
        let k = doorAhead(p), goal = (k != 0 ? waitSpot(p, d, k) : d.x) - carX, dx = goal - p.atX
        if jabs(dx) > 1e-6 {
          let mv = JSMath.sign(dx) * jmin(jabs(dx), WALK_V * DT)
          p.atX += mv; p.walked += jabs(mv); p.dir = JSMath.sign(dx)
          let ph = (p.walked / (21 * s)) * PI
          cy = base - 1.6 * s * jabs(jcos(ph))
          pose = walkPose(jsin(ph), p.dir, jcos(ph))
        } else if k == 0 { p.inT = t }
        cx = p.atX + carX
      }
      if let inT = p.inT {
        cx = d.x
        let tj = t - inT
        let k = clamp(tj / 0.22, 0, 1)
        pose = mixPose(STAND, JOY, ease(k))
        let hop = clamp((tj - 0.12) / 0.42, 0, 1)
        cy = base - 13 * s * jsin(PI * hop)
        if tj > T_JOY {
          let f = clamp((tj - T_JOY) / T_FADE, 0, 1)
          alpha = 1 - f
          cy -= 22 * ease(f)
          if f >= 1 { p.mode = .gone; alpha = 0 }
        }
      }
      for i in 0..<NP {
        var x = cx + pose[i].x * s, y = cy + pose[i].y * s
        if from, let fx = p.fromX, let fy = p.fromY { x = fx[i] + (x - fx[i]) * u; y = fy[i] + (y - fy[i]) * u }
        p.x[i] = x; p.px[i] = x; p.y[i] = y; p.py[i] = y
      }
      p.alpha = alpha
    }
  }
}
