// Atmos.swift — what floats in the air of the stage, as ui.js draws it: the effects (sparks of a cut, rings, bubbles,
// slivers of glass), the trail of a swipe, and the dust that only the light shows.

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  func drawFx() {
    guard on("drawFx") else { return }
    for f in fx {
      let a = clamp(f.life / f.max, 0, 1)
      switch f.kind {
      case .ring:
        let u = 1 - a, r = f.r0 + (f.r1 - f.r0) * (1 - pow(1 - u, 3))
        ctx.globalAlpha = a * 0.8; ctx.strokeStyle = f.color; ctx.lineWidth = 1.2
        ctx.beginPath(); ctx.arc(f.x, f.y, M.max(0.1, r), 0, PI2); ctx.stroke()
      case .bubble:
        ctx.globalAlpha = M.min(1, a * 1.6) * 0.7; ctx.strokeStyle = f.color; ctx.lineWidth = 0.9
        ctx.beginPath(); ctx.arc(f.x, f.y, f.size, 0, PI2); ctx.stroke()
      case .shard:
        // a sliver of glass: an uneven thin triangle, turned as it spins, pale and see-through, with one bright edge
        // that catches the lamp as it turns
        let s = f.size, c = M.cos(f.rot), n = M.sin(f.rot), q = 0.3 + f.form * 0.4
        let P = { (x: Double, y: Double) -> P2 in (f.x + x * c - y * n, f.y + x * n + y * c) }
        let a1 = P(s, 0), a2 = P(-0.6 * s, q * s), a3 = P(-0.8 * s, -0.35 * s), gl = 0.5 + 0.5 * M.cos(f.rot * 2 + f.form * 6)
        ctx.globalAlpha = clamp(f.life / 0.6, 0, 1)
        ctx.fillStyle = GLASS.shard
        ctx.beginPath(); ctx.moveTo(a1.x, a1.y); ctx.lineTo(a2.x, a2.y); ctx.lineTo(a3.x, a3.y); ctx.closePath(); ctx.fill()
        ctx.strokeStyle = rgba(GLASS.glint, fixed(0.45 + 0.5 * gl, 3)); ctx.lineWidth = 0.6
        ctx.beginPath(); ctx.moveTo(a1.x, a1.y); ctx.lineTo(a2.x, a2.y); ctx.stroke()
      default:
        ctx.globalAlpha = a * (f.kind == .mote ? 0.8 : 1); ctx.fillStyle = f.color
        ctx.beginPath(); ctx.arc(f.x, f.y, f.size, 0, PI2); ctx.fill()
      }
    }
    ctx.globalAlpha = 1
  }

  func drawTrails() {
    guard on("drawTrails") else { return }
    ctx.lineCap = .round
    for (_, tr) in trails {
      let pts = tr.pts
      for k in stride(from: 1, to: pts.count, by: 1) {
        let age = clock - pts[k].t, a = clamp(1 - age / 0.22, 0, 1)
        if a <= 0 { continue }
        ctx.strokeStyle = rgba(242, 238, 236, fixed(0.75 * a, 3))
        ctx.lineWidth = (0.6 + 2.6 * a) / M.max(0.6, sc)
        line(pts[k - 1].x, pts[k - 1].y, pts[k].x, pts[k].y)
      }
    }
  }

  func drawMotes(_ t: Double) {
    guard on("drawMotes") else { return }
    if reduced { return }
    // only the light shows the dust, and only faintly: the spot's pool and its beam (on the GPU back), and a door when
    // she is free
    let vy = -oy / sc, BX = -0.439, BY = -0.898
    for m in motes {
      var b = 0.0
      for s in spots {
        if s.a < 0.02 { continue }
        let px = m.x - s.x, py = m.y - (s.y - 14), q = M.hypot(px, py) / 110
        if q < 1 { b += (1 - q * q) * 0.3 * s.a }
        if !bg { continue }
        let al = (s.y - 14 - vy + 160) / -BY, tt = 1 - (px * BX + py * BY) / al
        if tt <= 0.2 || tt >= 1 { continue }
        let lat = M.abs(px * BY - py * BX) / (10 + (124 * 0.95 - 10) * tt)
        if lat < 1 { b += (1 - lat) * 0.32 * s.a * (1 - tt * 0.5) }
      }
      if bg {
        for (i, d) in world.doors.enumerated() {
          let q = M.hypot(m.x - d.x, m.y - (d.y - d.h * 0.45)) / (62 + 30 * M.max((i < doorGlow.count ? doorGlow[i] : 0).or(0), winK))
          if q < 1 { b += (1 - q * q) * 0.38 * doorVis(d) * winK }
        }
      }
      let a = M.min(0.3, b * (0.6 + 0.4 * M.sin(t * 1.6 + m.ph)))
      if a < 0.03 { continue }
      ctx.fillStyle = rgba(255, 244, 228, fixed(a, 3))
      ctx.beginPath(); ctx.arc(m.x, m.y, m.s, 0, PI2); ctx.fill()
    }
  }
}
