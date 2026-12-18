// Input.swift — the hands on the stage, as ui.js takes them: a finger on a white ring, a gold string, a carriage or a
// cannon holds it; anywhere else it cuts whatever it crosses, and leaves a short trail. And the keys of a keyboard.
//
// The host passes its touches in screen points (CSS pixels of the page), as a pointer event gives clientX and clientY:
// pointerDown, pointerMove (with every point the touch went through since the last move, as getCoalescedEvents gives
// them) and pointerUp (also for a cancelled touch).

import Foundation
import NitiCore
import NitiDraw

/// a finger holding something (ui.js grabs): a cannon's ring, a carriage's ring, a gold string, a handle's ring or crank
final class Grab {
  var cannon: Int? = nil, car: Int? = nil, harp: Int? = nil, k: Int? = nil
  var winch = false
  var x0 = 0.0, y0 = 0.0, c0 = 0.0, d0 = 0.0, p0 = 0.0, a = 0.0, acc = 0.0
  /// where the finger is (not a number until it is set, as an unset field is in ui.js)
  var fx = Double.nan, fy = Double.nan
  init(cannon: Int) { self.cannon = cannon }
  init(car: Int, x0: Double, c0: Double, fx: Double, fy: Double) { self.car = car; self.x0 = x0; self.c0 = c0; self.fx = fx; self.fy = fy }
  init(harp: Int, x0: Double, y0: Double, d0: Double, fx: Double, fy: Double) {
    self.harp = harp; self.x0 = x0; self.y0 = y0; self.d0 = d0; self.fx = fx; self.fy = fy
  }
  init(winch k: Int, a: Double, p0: Double) { self.k = k; winch = true; self.a = a; self.p0 = p0 }
  init(ring k: Int, y0: Double, p0: Double) { self.k = k; self.y0 = y0; self.p0 = p0 }
}

// a winch: a quarter turn of its crank for each mark (h.step of rope); at its marks the knob stands on a diagonal, so it
// never rests over the rope coming down to the drum; the knob goes round at CRANK from the drum's middle. A valve is
// turned the same way, by a white ring on the rim of its hand wheel: a quarter turn for each mark of water
@inline(__always) func winchAng(_ h: Handle, _ pull: Double) -> Double { PI / 4 + (pull / h.step) * (PI / 2) }
@inline(__always) func turned(_ h: Handle) -> Bool { h.kind == "winch" || h.kind == "valve" }
func knobOf(_ h: Handle, _ pull: Double) -> P2 {
  let a = winchAng(h, pull), R = h.kind == "valve" ? VALVE_R : CRANK
  return (h.x + M.cos(a) * R, h.y + M.sin(a) * R)
}

extension Stage {
  // ---------- the fingers ----------
  func grabOf(_ id: Int) -> Grab? { grabs.first { $0.id == id }?.g }
  /// a Map's set: a finger that is already there keeps its place
  func setGrab(_ id: Int, _ g: Grab) {
    if let i = grabs.firstIndex(where: { $0.id == id }) { grabs[i].g = g } else { grabs.append((id, g)) }
  }
  func trailOf(_ id: Int) -> Trail? { trails.first { $0.id == id }?.tr }
  func setTrail(_ id: Int, _ tr: Trail) {
    if let i = trails.firstIndex(where: { $0.id == id }) { trails[i].tr = tr } else { trails.append((id, tr)) }
  }
  /// a gesture made once: its lesson is not shown again
  func learned(_ kind: String) {
    if !lessons.contains(kind) { lessons.insert(kind); onUI(.learned(kind)) }
  }

  func cutLine(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
    if state != .play { return }
    let cut = world.cutSegment(x1, y1, x2, y2)
    if !cut.isEmpty { onFirstCut(); handleEvents() }
  }
  /// a finger on the white ring under a carriage in hand holds it
  func carAt(_ x: Double, _ y: Double) -> Int {
    var best = -1, bd = 26.0
    for k in world.cars ?? [] {
      let r = world.rigs[k], p = rigPos(r, 0), d = M.hypot(x - p.0, y - (p.1 + CAR_RING))
      if d < bd { bd = d; best = k }
    }
    return best
  }
  /// a finger near a gold string (or the springs and ledge of a ledge on springs) holds it
  func harpAt(_ x: Double, _ y: Double) -> Int {
    var best = -1, bd = 17.0
    for (k, h) in world.harps.enumerated() {
      if h.snap >= 0 { continue }
      let pts = harpPts(h, h.depth)
      let segs: [(P2, P2)] = h.kind == "ledge" ? [(pts[0], pts[1]), ((h.x1, h.top), pts[0]), ((h.x2, h.top), pts[1])]
        : [(pts[0], pts[1]), (pts[1], pts[2])]
      for (a, b) in segs {
        let dx = b.x - a.x, dy = b.y - a.y, L2 = (dx * dx + dy * dy).or1
        let u = clamp(((x - a.x) * dx + (y - a.y) * dy) / L2, 0, 1)
        let d = M.hypot(x - a.x - dx * u, y - a.y - dy * u)
        if d < bd { bd = d; best = k }
      }
    }
    return best
  }
  func ringAt(_ x: Double, _ y: Double) -> Int {
    var best = -1, bd = 26.0
    for (k, h) in world.handles.enumerated() {
      // a winch is held by its crank: the knob, the arm or the drum
      let d: Double
      if turned(h) {
        let kn = knobOf(h, h.pull)
        d = M.min(M.hypot(x - kn.x, y - kn.y), M.max(0, M.hypot(x - h.x, y - h.y) - (h.kind == "valve" ? VALVE_R : WINCH_R) - 4) + 6)
      } else { d = M.hypot(x - h.x, y - (h.y + h.pull)) }
      if d < bd { bd = d; best = k }
    }
    return best
  }

  /// a finger (or the mouse) goes down at a point of the screen
  public func pointerDown(_ id: Int, _ cx: Double, _ cy: Double) {
    if state == .act { skipAct(); return }
    if state == .intro { endIntro(); return }
    if state == .cameo { endCameo(); return }
    let p = toWorld(cx, cy)
    if state == .play && !world.cannons.isEmpty {
      let k = world.cannons.firstIndex { c in
        if c.aim == nil { return false }
        let h = aimHandle(c, (c.ang * PI) / 180)
        return M.hypot(p.x - h.x, p.y - h.y) < 26
      }
      if let k = k { setGrab(id, Grab(cannon: k)); onFirstCut(); learned("aim"); return }
    }
    if state == .play && world.cars != nil {
      let k = carAt(p.x, p.y)
      if k >= 0 {
        setGrab(id, Grab(car: k, x0: p.x, c0: world.rigs[k].target, fx: p.x, fy: p.y))
        usedRigs.insert(k); onFirstCut(); learned("car")
        return
      }
    }
    if state == .play && !world.harps.isEmpty {
      let k = harpAt(p.x, p.y)
      if k >= 0 {
        setGrab(id, Grab(harp: k, x0: p.x, y0: p.y, d0: world.harps[k].target, fx: p.x, fy: p.y))
        onFirstCut(); learned("harp")
        return
      }
    }
    if state == .play && !world.handles.isEmpty {
      let k = ringAt(p.x, p.y)
      if k >= 0 {
        let h = world.handles[k]
        usedHandles.insert(k)
        if turned(h) {
          setGrab(id, Grab(winch: k, a: M.atan2(p.y - h.y, p.x - h.x), p0: h.target)); onFirstCut(); learned(h.kind); return
        }
        setGrab(id, Grab(ring: k, y0: p.y, p0: h.target))
        onFirstCut(); learned("ring")
        return
      }
    }
    let tr = Trail()
    tr.pts = [(p.x, p.y, clock)]; tr.last = p
    setTrail(id, tr)
  }

  /// a finger moves, through these points of the screen (the last one is where it is now)
  public func pointerMove(_ id: Int, _ points: [(x: Double, y: Double)]) {
    guard let last = points.last else { return }
    if let gb = grabOf(id) {
      let p = toWorld(last.x, last.y)
      if state != .play { return }
      if let k = gb.cannon { let c = world.cannons[k]; world.setAim(k, aimFromPointer(c, p.x, p.y)) }
      else if let k = gb.car { world.setCar(k, gb.c0 + (p.x - gb.x0)); gb.fx = p.x; gb.fy = p.y }
      else if let k = gb.harp {
        let h = world.harps[k]
        world.setHarp(k, gb.d0 - ((p.x - gb.x0) * h.nx + (p.y - gb.y0) * h.ny)); gb.fx = p.x; gb.fy = p.y; handleEvents()
      } else if gb.winch, let k = gb.k {
        // turning the crank: the angle swept around the drum, however many times round, winds or unwinds the rope
        let h = world.handles[k], a = M.atan2(p.y - h.y, p.x - h.x)
        var da = a - gb.a
        while da > PI { da -= PI2 }
        while da < -PI { da += PI2 }
        gb.acc += da; gb.a = a
        world.setHandle(k, gb.p0 + (gb.acc / (PI / 2)) * h.step); handleEvents()
      } else if let k = gb.k { world.setHandle(k, gb.p0 + (p.y - gb.y0)); gb.fy = p.y }
      return
    }
    guard let tr = trailOf(id), !tr.ended else { return }
    for q in points {
      let p = toWorld(q.x, q.y)
      cutLine(tr.last.x, tr.last.y, p.x, p.y)
      tr.pts.append((p.x, p.y, clock))
      tr.last = p
    }
    if tr.pts.count > 48 { tr.pts.removeFirst(tr.pts.count - 48) }
  }

  /// a finger lifts (or its touch is cancelled)
  public func pointerUp(_ id: Int) {
    // a hand that lets go of a gold string lets it snap
    if let gb = grabOf(id), let k = gb.harp, state == .play { world.releaseHarp(k); handleEvents() }
    grabs.removeAll { $0.id == id }
    trailOf(id)?.ended = true
  }

  /// a key of a keyboard, by its name as a keyboard event gives it ("r", "Enter", "1"…); the programme's own keys are the
  /// host's
  public func keyDown(_ k: String) {
    if state == .act { skipAct(); return }
    if state == .cameo && k != "Escape" { endCameo(); return }
    if k == "r" || k == "R" { restart() }
    else if k == "Enter" && state == .won && resultShown { next() }
    else if k == "Escape" { onUI(.menu) }
    else if k.count == 1, let n = Int(k), n >= 1, n <= 9, state == .play {
      let mid = { (s: Str) -> Double in self.world.stringPath(s, 8)[4].x }
      let alive = world.strings.filter { world.stringActive($0) }.sorted { a, b in
        let d = mid(a) - mid(b)
        return d != 0 && !d.isNaN ? d < 0 : a.id < b.id
      }
      if n - 1 < alive.count {
        let s = alive[n - 1]
        world.cutString(s.id, s.hT != nil ? nil : 0.5); onFirstCut(); handleEvents()
      }
    }
  }
}
