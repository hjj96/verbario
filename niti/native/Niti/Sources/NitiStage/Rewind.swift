// Rewind.swift — the stage drawn from a recording, as ui.js draws it: the scene while time runs backwards
// (drawRewindScene), the last try or the hint replayed faintly over the play (drawGhost), and where each string ran at a
// recorded moment (anchorAt, endAt, snapPath).

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  /// where a string's fixed end was at a recorded moment (anchors on a rig move with time)
  func anchorAt(_ si: StringInfo, _ t: Double, _ f: Snap?) -> P2 {
    let cr: Rig? = si.rig.flatMap { $0 >= 0 && $0 < world.rigs.count ? world.rigs[$0] : nil }
    // a carriage in hand was wherever the hand had led it at that moment
    if let cr = cr, cr.t == "car" {
      let x = f?.cx.map { Double($0[si.rig!]) } ?? (cr.x0 ?? .nan)
      return (x + si.dx.or(0), (cr.y ?? BAR_Y) + si.dy.or(0))
    }
    if let r = si.rig, r >= 0, r < world.rigs.count {
      return rigAnchor(world.rigs[r], si.dx.or(0), si.dy.or(0), si.ang.or(0), si.t0 != 0 && !si.t0.isNaN ? M.max(0, t - si.t0) : t)
    }
    return (si.ax0, si.ay0)
  }
  /// a point u of the way along plank id in a recorded frame
  func beamAt(_ f: Snap, _ id: Int, _ u: Double) -> P2 {
    let o = id * 4
    let ax = Double(f.pk[o]), ay = Double(f.pk[o + 1]), bx = Double(f.pk[o + 2]), by = Double(f.pk[o + 3])
    return (ax + (bx - ax) * u, ay + (by - ay) * u)
  }
  func endAt(_ f: Snap, _ e: End, _ si: StringInfo?) -> P2 {
    switch e.t {
    case .k: return beamAt(f, e.id, e.u)
    case .a: return si.map { anchorAt($0, f.t, f) } ?? (e.x, e.y)
    case .p: let o = e.id * 26 + e.part * 2; return (Double(f.pos[o]), Double(f.pos[o + 1]))
    case .w: return (Double(f.wts[e.id * 3]), Double(f.wts[e.id * 3 + 1]))
    }
  }
  func snapPath(_ si: StringInfo, _ f: Snap) -> [P2] {
    let a = endAt(f, si.A, si), b = endAt(f, si.B, si)
    if si.kind == .pulley { return ropeOver(a, b, si.K, si.span > 1 ? si.K2 : nil, si.wrap) }
    var len = si.len
    if si.handle != nil, let hd = f.hd {
      for k in 0..<world.handles.count where world.handles[k].strings.contains(si.id) { len -= Double(hd[k]) }
    }
    return pathFrom(a.x, a.y, b.x, b.y, M.max(12, len))
  }

  /// the scene while time runs backwards: everything comes from the recording
  func drawRewindScene(_ t: Double) {
    guard on("drawRewindScene") else { return }
    guard let rw = rewind else { return }
    let f = rw.frames[rw.k]
    for i in 0..<world.sparks.count {
      if i < f.sparks.count && f.sparks[i] != 0 { continue }
      let sp = world.sparks[i]
      ctx.fillStyle = COL.ink; starPath(sp.x, sp.y, 6, 0); ctx.fill()
    }
    for i in 0..<world.hooks.count {
      let hk = world.hooks[i]
      if !(i < f.hooks.count && f.hooks[i] == 0) { continue }
      var ax = hk.ax, ay = hk.ay, hx = hk.x, hy = hk.y
      if let r = hk.rig {
        let a = rigAnchor(world.rigs[r], hk.dx.or(0), 0, hk.ang.or(0), world.rigT(r, f.t))
        ax = a.x; ay = a.y; hx = a.x; hy = a.y + hk.len
      }
      if let b = hk.beam { let a = beamAt(f, b, hk.bu); ax = a.x; ay = a.y; hx = a.x; hy = a.y + hk.len }
      ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5
      if hk.len > 1 {
        if hk.k != 0 && !hk.k.isNaN { strokeRubber([(ax, ay), (hx, hy - 4.5)], 1 / hk.rest.or(1), hk.len * hk.rest.or(1)) } else { line(ax, ay, hx, hy - 4.5) }
      }
      hookLoop(hx, hy, hk.len <= 1)
    }
    if !world.hoops.isEmpty { drawHoops(f.t, false, f, false) }
    for i in 0..<world.planks.count {
      drawPlank(Double(f.pk[i * 4]), Double(f.pk[i * 4 + 1]), Double(f.pk[i * 4 + 2]), Double(f.pk[i * 4 + 3]), world.planks[i])
    }
    ctx.lineCap = .round
    for i in 0..<f.alive.count {
      if f.alive[i] == 0 || (i < world.strings.count && world.strings[i].hand) { continue }
      let si = stringInfo(world.strings[i], world), pts = snapPath(si, f)
      if let hT = si.hT { strokeHardening(pts, clamp((f.t - si.h0) / M.max(1e-6, hT - si.h0), 0, 1), 1.5, 2, true); continue }
      if si.elastic {
        let a = pts[0], b = pts[pts.count - 1]
        strokeRubber(pts, M.hypot(b.x - a.x, b.y - a.y) / si.len, si.len); continue
      }
      ctx.strokeStyle = si.cable ? COL.cable : COL.thread; ctx.lineWidth = si.cable ? 2 : 1.5; poly(pts)
    }
    drawLatches { i in i < f.alive.count && f.alive[i] != 0 }
    drawSnipsFront(f.t)
    drawHandsFront(f.t)
    if !world.handles.isEmpty { drawHandles(f) }
    if !world.harps.isEmpty && f.hp != nil { drawHarps(t, f) }
    if !world.fans.isEmpty { drawFans(f.t, f) }
    if !world.cannons.isEmpty { drawCannons(f.t, f) }
    for i in 0..<world.weights.count where f.wts[i * 3 + 2] == 0 {
      drawWeightAt(world.weights[i], Double(f.wts[i * 3]), Double(f.wts[i * 3 + 1]), 0, f.wm.map { Double($0[i]) } ?? world.weights[i].m)
    }
    if !world.blades.isEmpty { world.placeBlades(f.t) }
    let n = world.puppets.count
    for k in 0..<n {
      let s = world.puppets[k].s
      // a short smear of where the puppet is coming back from
      for back in [8, 4] {
        let fb = rw.frames[min(rw.frames.count - 1, rw.k + back)]
        if fb.meta[k * 2 + 1] == 2 || fb.meta[k * 2 + 1] == 4 || fb.meta[k * 2] <= 0 { continue }
        let (X, Y) = fromSnap(fb, k)
        drawBody(X, Y, s, 0.1 * (back == 4 ? 2 : 1) * Double(fb.meta[k * 2]), true)
      }
      if f.meta[k * 2 + 1] == 2 || f.meta[k * 2 + 1] == 4 { continue }
      let (X, Y) = fromSnap(f, k)
      drawBody(X, Y, s, clamp(Double(f.meta[k * 2]), 0, 1), false, pupMotion(world.puppets[k], X, Y, t), world.puppets[k].glass)
    }
    if !world.hoops.isEmpty { drawHoops(f.t, true, f, false) }
    if !world.palms.isEmpty { drawPalms(f) }
  }

  /// the previous try (or the hint) replayed in sync with the clock of this try
  func drawGhost(_ t: Double) {
    guard on("drawGhost") else { return }
    guard let ghost = ghost else { return }
    let hint = ghost.kind == "hint"
    if !hint && !ghostOn { return }
    let a = hint ? 1.0 : 0.75
    ctx.lineCap = .round; ctx.lineJoin = .round
    ctx.setLineDash([2, 6]); ctx.lineWidth = 1.2
    ctx.strokeStyle = rgba(242, 238, 236, fixed(0.2 * a, 3))
    for path in ghost.paths where path.count > 1 { poly(path) }
    ctx.setLineDash([])
    for m in ghost.marks {
      if m.lift { continue }
      ctx.strokeStyle = m.drag ? rgba(242, 238, 236, fixed(0.5 * a, 3)) : rgba(RED, fixed(0.6 * a, 3)); ctx.lineWidth = 1.3
      ctx.beginPath(); ctx.arc(m.cx, m.cy, 5.5, 0, PI2); ctx.stroke()
    }
    let wt = world.t
    let fi = M.round(wt / (Double(REC_EVERY) * DT))
    if fi >= 0 && fi < Double(ghost.frames.count) {
      let f = ghost.frames[Int(fi)]
      ctx.lineWidth = 1
      for i in 0..<f.alive.count {
        if f.alive[i] == 0 { continue }
        guard i < ghost.strings.count else { continue }
        let si = ghost.strings[i]
        ctx.strokeStyle = rgba(RED, fixed(0.28 * a, 3))
        poly(snapPath(si, f))
      }
      let n = f.meta.count / 2
      var k = 0
      while k < n && k < world.puppets.count {
        defer { k += 1 }
        if f.meta[k * 2 + 1] == 2 { continue }
        let (X, Y) = fromSnap(f, k)
        drawBody(X, Y, world.puppets[k].s, (hint ? 0.26 : 0.16) * clamp(Double(f.meta[k * 2]), 0, 1), true)
      }
    }
    // the hint shows the finger a moment before each cut
    if hint {
      for m in ghost.marks {
        let dtc = wt - m.t
        var x: Double, y: Double, al: Double
        if m.drag {
          // the finger takes hold and draws the ring or the string to its mark
          if dtc < -0.3 || dtc > 0.5 { continue }
          let k = clamp((dtc + 0.1) / 0.5, 0, 1), e = k * k * (3 - 2 * k)
          al = M.sin(PI * clamp((dtc + 0.3) / 0.8, 0, 1))
          x = m.x + ((m.tx ?? .nan) - m.x) * e; y = m.y + ((m.ty ?? .nan) - m.y) * e
        } else if m.lift {
          // the finger lets go: it rests on the string and fades as it lifts
          if dtc < -0.35 || dtc > 0.15 { continue }
          al = dtc < 0 ? M.min(1, (dtc + 0.35) / 0.15) : 1 - dtc / 0.15; x = m.x; y = m.y - (dtc > 0 ? dtc * 60 : 0)
        } else {
          if dtc < -0.45 || dtc > 0.12 { continue }
          let k = clamp((dtc + 0.45) / 0.45, 0, 1), e = k * k * (3 - 2 * k)
          al = M.sin(PI * M.min(1, (dtc + 0.45) / 0.57))
          x = m.x - 44 + 88 * e; y = m.y + 12 - 24 * e
        }
        ctx.fillStyle = rgba(242, 238, 236, fixed(0.18 * al, 3))
        ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill()
        ctx.strokeStyle = rgba(242, 238, 236, fixed(0.7 * al, 3)); ctx.lineWidth = 1.2
        ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke()
      }
    }
  }
}
