// Physics.swift — World.physics and its solvers (core.js: physics, blow, springs, solveStrings, solvePlanks,
// beamOnLedges, segContact, plankHits).

/// a value carried by an event
public enum EV: Equatable {
  case n(Double)
  case s(String)
  case b(Bool)
  case list([Int])
  @inline(__always) static func i(_ v: Int) -> EV { .n(Double(v)) }
}

/// something that happened in a step, for the sound, the haptics and the pictures
public struct Event {
  public let type: String
  public let f: [String: EV]
  public init(_ type: String, _ f: [String: EV] = [:]) { self.type = type; self.f = f }
  public subscript(_ k: String) -> Double? { if case .n(let v)? = f[k] { return v }; return nil }
  public func int(_ k: String) -> Int? { self[k].map { Int($0) } }
  public func bool(_ k: String) -> Bool { if case .b(let v)? = f[k] { return v }; return false }
  public func str(_ k: String) -> String? { if case .s(let v)? = f[k] { return v }; return nil }
}

// point (x, y, radius) against a seesaw: the plank itself and a short lip standing up at each end.
// Each contact says how the push is shared between the plank's two ends (fa, fb).
@inline(__always) func segContact(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x: Double, _ y: Double, _ RR: Double, _ out: inout [Contact],
                                  _ fa1: Double, _ fb1: Double, _ fa2: Double, _ fb2: Double) {
  let dx = x2 - x1, dy = y2 - y1, L2 = dx * dx + dy * dy
  var t = ((x - x1) * dx + (y - y1) * dy) / L2
  t = t < 0 ? 0 : t > 1 ? 1 : t
  let cx = x1 + t * dx, cy = y1 + t * dy
  var nx = x - cx, ny = y - cy
  let d2 = nx * nx + ny * ny
  if d2 >= RR * RR { return }
  var d = jsqrt(d2)
  if d < 1e-6 { let L = jsqrt(L2); nx = dy / L; ny = -dx / L; if ny > 0 { nx = -nx; ny = -ny }; d = 0 } else { nx /= d; ny /= d }
  out.append(Contact(nx: nx, ny: ny, pen: RR - d, fa: fa1 + (fa2 - fa1) * t, fb: fb1 + (fb2 - fb1) * t,
                     t: fa1 == 1 && fa2 == 1 ? 0 : fb1 == 1 && fb2 == 1 ? 1 : t))
}

extension World {
  /// the contacts of a round point with a plank, into self.hits
  @inline(__always) func plankHits(_ b: Plank, _ x: Double, _ y: Double, _ R: Double) {
    hits.removeAll(keepingCapacity: true)
    let RR = R + b.r
    if x < jmin(b.ax, b.bx) - RR - LIP || x > jmax(b.ax, b.bx) + RR + LIP || y < jmin(b.ay, b.by) - RR - LIP || y > jmax(b.ay, b.by) + RR + LIP { return }
    segContact(b.ax, b.ay, b.bx, b.by, x, y, RR, &hits, 1, 0, 0, 1)
    let dx = b.bx - b.ax, dy = b.by - b.ay, L = orNZ(jsqrt(dx * dx + dy * dy), 1)
    var ux = dy / L, uy = -dx / L
    if uy > 0 { ux = -ux; uy = -uy }
    if b.lipA { segContact(b.ax, b.ay, b.ax + ux * LIP, b.ay + uy * LIP, x, y, 3 + R, &hits, 1, 0, 1, 0) }
    if b.lipB { segContact(b.bx, b.by, b.bx + ux * LIP, b.by + uy * LIP, x, y, 3 + R, &hits, 0, 1, 0, 1) }
  }

  func emit(_ type: String, _ f: [String: EV] = [:]) { events.append(Event(type, f)) }

  func physics(_ damp: Double) {
    let g = G * DT2
    let pups = puppets, plats = platforms, wts = weights, planks = self.planks, pools = !self.pools.isEmpty
    for p in pups {
      if p.mode != .phys { continue }
      for i in 0..<NP {
        var vx = (p.x[i] - p.px[i]) * damp, vy = (p.y[i] - p.py[i]) * damp, ay = g
        if pools { let f = wet(p.x[i], p.y[i], p.r[i]); if f > 0 { let q = 1 - WDRAG * f; vx *= q; vy *= q; ay = g * (1 - BUOY[i] * f) } }
        p.px[i] = p.x[i]; p.py[i] = p.y[i]
        p.x[i] += vx; p.y[i] += vy + ay
        p.cn[i] = 0; p.cd[i] = 0; p.vset[i] = 0
      }
      // centre-of-mass velocity before collisions (used by trampolines)
      var mx = 0.0, my = 0.0, ms = 0.0
      for i in 0..<NP { let m = 1 / p.im[i]; mx += (p.x[i] - p.px[i]) * m; my += (p.y[i] - p.py[i]) * m; ms += m }
      p.vcx = mx / ms; p.vcy = my / ms
      // swept test against platform centre lines (anti-tunnelling)
      for i in 0..<NP {
        let ox = p.px[i], oy = p.py[i], nx0 = p.x[i], ny0 = p.y[i]
        let mv = jabs(nx0 - ox) + jabs(ny0 - oy)
        if mv < 4 { continue }
        for pl in plats {
          if pl.off { continue }
          let t = segHit(ox, oy, nx0, ny0, pl.x1, pl.y1, pl.x2, pl.y2)
          if t < 0 { continue }
          if pl.one && prevSd(pl, ox, oy) < -1 { continue }
          let hx = ox + (nx0 - ox) * t, hy = oy + (ny0 - oy) * t
          let side: Double = pl.one || (ox - pl.x1) * pl.nx + (oy - pl.y1) * pl.ny >= 0 ? 1 : -1
          let R = p.r[i] + pl.r + 0.5
          p.x[i] = hx + pl.nx * side * R; p.y[i] = hy + pl.ny * side * R
          break
        }
      }
    }
    for w in wts {
      if w.gone { continue }
      let dmp = truthy(w.lift) ? damp * 0.93 : damp
      var vx = (w.x - w.px) * dmp, vy = (w.y - w.py) * dmp, ay = truthy(w.lift) ? -g * w.lift : g
      // a sandbag sinks slowly; a balloon pops up
      if pools { let f = wet(w.x, w.y, w.r); if f > 0 { let q = 1 - WDRAG * f; vx *= q; vy *= q; ay -= g * (truthy(w.lift) ? 1.5 : 0.62) * f } }
      w.px = w.x; w.py = w.y; w.x += vx; w.y += vy + ay
      w.cn = 0; w.cd = 0; w.vset = 0
      if jabs(vx) + jabs(vy) > 4 {
        for pl in plats {
          if pl.off { continue }
          let t = segHit(w.px, w.py, w.x, w.y, pl.x1, pl.y1, pl.x2, pl.y2)
          if t < 0 { continue }
          if pl.one && prevSd(pl, w.px, w.py) < -1 { continue }
          let hx = w.px + (w.x - w.px) * t, hy = w.py + (w.y - w.py) * t
          let side: Double = pl.one || (w.px - pl.x1) * pl.nx + (w.py - pl.y1) * pl.ny >= 0 ? 1 : -1
          w.x = hx + pl.nx * side * (w.r + pl.r + 0.5); w.y = hy + pl.ny * side * (w.r + pl.r + 0.5)
          break
        }
      }
    }
    for b in planks {
      let avx = (b.ax - b.pax) * 0.995, avy = (b.ay - b.pay) * 0.995, bvx = (b.bx - b.pbx) * 0.995, bvy = (b.by - b.pby) * 0.995
      b.pax = b.ax; b.pay = b.ay; b.pbx = b.bx; b.pby = b.by
      b.ax += avx; b.ay += avy + g; b.bx += bvx; b.by += bvy + g
    }
    springs()
    if !fans.isEmpty { blow() }
    for _ in 0..<ITER {
      for p in pups {
        if p.mode != .phys { continue }
        let x = p.x, y = p.y, im = p.im
        for b in p.bones {
          let a = b.0, c = b.1
          let dx = x[c] - x[a], dy = y[c] - y[a]
          let d = orNZ(jsqrt(dx * dx + dy * dy), 1e-9)
          let df = (d - b.2) / (d * (im[a] + im[c]))
          x[a] += dx * df * im[a]; y[a] += dy * df * im[a]
          x[c] -= dx * df * im[c]; y[c] -= dy * df * im[c]
        }
        for b in p.mins {
          let a = b.0, c = b.1
          let dx = x[c] - x[a], dy = y[c] - y[a]
          let d = orNZ(jsqrt(dx * dx + dy * dy), 1e-9)
          if d >= b.2 { continue }
          let df = (d - b.2) / (d * (im[a] + im[c]))
          x[a] += dx * df * im[a]; y[a] += dy * df * im[a]
          x[c] -= dx * df * im[c]; y[c] -= dy * df * im[c]
        }
      }
      solveStrings()
      solvePlanks()
      for p in pups {
        if p.mode != .phys { continue }
        let x = p.x, y = p.y
        for pl in plats {
          if pl.off { continue }
          let band = pl.one ? ONE_BAND : 0
          for i in 0..<NP {
            let R = p.r[i] + pl.r
            let qx = x[i], qy = y[i]
            if qx < pl.minx - R - band || qx > pl.maxx + R + band || qy < pl.miny - R - band || qy > pl.maxy + R + band { continue }
            var t = ((qx - pl.x1) * pl.dx + (qy - pl.y1) * pl.dy) * pl.invL2
            var nx: Double, ny: Double, pen: Double
            if pl.one && t > 0 && t < 1 {
              // a gold string has one side: whatever is just behind it is put back on top
              let sd = (qx - pl.x1) * pl.nx + (qy - pl.y1) * pl.ny
              if sd >= R || sd < -R - band || (sd < 0 && prevSd(pl, p.px[i], p.py[i]) < -1) { continue }
              nx = pl.nx; ny = pl.ny; pen = R - sd
            } else {
              t = t < 0 ? 0 : t > 1 ? 1 : t
              let cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy
              nx = qx - cx; ny = qy - cy
              let d2 = nx * nx + ny * ny
              if d2 >= R * R { continue }
              var d = jsqrt(d2)
              if d < 1e-6 {
                let side: Double = pl.one || (p.px[i] - pl.x1) * pl.nx + (p.py[i] - pl.y1) * pl.ny >= 0 ? 1 : -1
                nx = pl.nx * side; ny = pl.ny * side; d = 0
              } else { nx /= d; ny /= d }
              pen = R - d
            }
            if p.vset[i] == 0 { p.vset[i] = 1; p.vpre[i] = (qx - p.px[i]) * nx + (qy - p.py[i]) * ny }
            x[i] = qx + nx * pen; y[i] = qy + ny * pen
            p.cn[i] = 1; p.cnx[i] = nx; p.cny[i] = ny; p.cd[i] += pen; p.cpl[i] = pl.idx
          }
          // platform ends poking into limbs / torso (a gold string's pegs and bend are too thin to)
          if pl.harp != nil { continue }
          for e in 0..<2 {
            let ex = e != 0 ? pl.x2 : pl.x1, ey = e != 0 ? pl.y2 : pl.y1
            for cb in CBONES {
              let a = cb.0, c = cb.1, R = cb.2 * p.s + pl.r
              let ax = x[a], ay = y[a], dx = x[c] - ax, dy = y[c] - ay
              let L2 = dx * dx + dy * dy
              if L2 < 1e-6 { continue }
              let t = ((ex - ax) * dx + (ey - ay) * dy) / L2
              if t <= 0.04 || t >= 0.96 { continue }
              let qx = ax + t * dx, qy = ay + t * dy
              var nx = qx - ex, ny = qy - ey
              let d2 = nx * nx + ny * ny
              if d2 >= R * R { continue }
              let d = orNZ(jsqrt(d2), 1e-6); nx /= d; ny /= d
              let pen = R - d, wa = 1 - t, wb = t, q = pen / (wa * wa + wb * wb)
              x[a] += nx * q * wa; y[a] += ny * q * wa; x[c] += nx * q * wb; y[c] += ny * q * wb
            }
          }
        }
        // puppets on seesaws: both the joint and the plank give way
        for b in planks {
          for i in 0..<NP {
            plankHits(b, x[i], y[i], p.r[i])
            for h in hits {
              let wp = p.im[i], wa = b.im * h.fa, wb = b.im * h.fb, Wt = wp + wa * h.fa + wb * h.fb
              let lam = h.pen / Wt
              if p.vset[i] == 0 { p.vset[i] = 1; p.vpre[i] = (x[i] - p.px[i]) * h.nx + (y[i] - p.py[i]) * h.ny }
              x[i] += h.nx * lam * wp; y[i] += h.ny * lam * wp
              b.ax -= h.nx * lam * wa; b.ay -= h.ny * lam * wa; b.bx -= h.nx * lam * wb; b.by -= h.ny * lam * wb
              p.cn[i] = 1; p.cnx[i] = h.nx; p.cny[i] = h.ny; p.cd[i] += h.pen * wp / Wt; p.cpl[i] = -1 - b.id
            }
          }
        }
      }
      // sandbags against ledges, seesaws and puppets
      for w in wts {
        if w.gone { continue }
        for pl in plats {
          if pl.off { continue }
          let R = w.r + pl.r, band = pl.one ? ONE_BAND : 0
          if w.x < pl.minx - R - band || w.x > pl.maxx + R + band || w.y < pl.miny - R - band || w.y > pl.maxy + R + band { continue }
          var t = ((w.x - pl.x1) * pl.dx + (w.y - pl.y1) * pl.dy) * pl.invL2
          var nx: Double, ny: Double, pen: Double
          if pl.one && t > 0 && t < 1 {
            let sd = (w.x - pl.x1) * pl.nx + (w.y - pl.y1) * pl.ny
            if sd >= R || sd < -R - band || (sd < 0 && prevSd(pl, w.px, w.py) < -1) { continue }
            nx = pl.nx; ny = pl.ny; pen = R - sd
          } else {
            t = t < 0 ? 0 : t > 1 ? 1 : t
            let cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy
            nx = w.x - cx; ny = w.y - cy
            let d2 = nx * nx + ny * ny
            if d2 >= R * R { continue }
            var d = jsqrt(d2)
            if d < 1e-6 { nx = pl.nx; ny = pl.ny; d = 0 } else { nx /= d; ny /= d }
            pen = R - d
          }
          if w.vset == 0 { w.vset = 1; w.vpre = (w.x - w.px) * nx + (w.y - w.py) * ny }
          w.x += nx * pen; w.y += ny * pen
          w.cn = 1; w.cnx = nx; w.cny = ny; w.cd += pen; w.cpl = pl.idx
        }
        for b in planks {
          plankHits(b, w.x, w.y, w.r)
          for h in hits {
            let wa = b.im * h.fa, wb = b.im * h.fb, Wt = w.im + wa * h.fa + wb * h.fb, lam = h.pen / Wt
            if w.vset == 0 { w.vset = 1; w.vpre = (w.x - w.px) * h.nx + (w.y - w.py) * h.ny }
            w.x += h.nx * lam * w.im; w.y += h.ny * lam * w.im
            b.ax -= h.nx * lam * wa; b.ay -= h.ny * lam * wa; b.bx -= h.nx * lam * wb; b.by -= h.ny * lam * wb
            w.cn = 1; w.cnx = h.nx; w.cny = h.ny; w.cd += h.pen * w.im / Wt; w.cpl = -1 - b.id
          }
        }
        for p in pups {
          if p.mode != .phys { continue }
          for i in 0..<NP {
            let dx = p.x[i] - w.x, dy = p.y[i] - w.y, R = w.r + p.r[i], d2 = dx * dx + dy * dy
            if d2 >= R * R || d2 < 1e-9 { continue }
            let d = jsqrt(d2), df = (R - d) / (d * (w.im + p.im[i]))
            p.x[i] += dx * df * p.im[i]; p.y[i] += dy * df * p.im[i]
            w.x -= dx * df * w.im; w.y -= dy * df * w.im
          }
        }
      }
      // puppet vs puppet
      let np = pups.count
      for a in 0..<np {
        let A = pups[a]
        if A.mode != .phys { continue }
        for b in (a + 1)..<Swift.max(a + 1, np) {
          let B = pups[b]
          if B.mode != .phys { continue }
          for i in 0..<NP {
            for k in 0..<NP {
              let dx = B.x[k] - A.x[i], dy = B.y[k] - A.y[i], R = A.r[i] + B.r[k]
              let d2 = dx * dx + dy * dy
              if d2 >= R * R || d2 < 1e-9 { continue }
              let d = jsqrt(d2), df = (d - R) / (d * (A.im[i] + B.im[k]))
              A.x[i] += dx * df * A.im[i]; A.y[i] += dy * df * A.im[i]
              B.x[k] -= dx * df * B.im[k]; B.y[k] -= dy * df * B.im[k]
            }
          }
        }
      }
    }
    // friction, impacts, trampolines
    for p in pups {
      if p.mode != .phys { continue }
      var pad: Platform? = nil
      var padVin = 0.0, padX = 0.0, padY = 0.0, breakAt = -1
      for i in 0..<NP {
        if p.cn[i] == 0 { continue }
        let nx = p.cnx[i], ny = p.cny[i]
        let onPlank = p.cpl[i] < 0, pl: Platform? = onPlank ? nil : plats[p.cpl[i]]
        var vx = p.x[i] - p.px[i], vy = p.y[i] - p.py[i]
        // friction acts on the velocity relative to the surface (a seesaw moves)
        var sx = 0.0, sy = 0.0
        if let pl = pl, pl.mover { sx = pl.vx; sy = pl.vy }
        else if let pl = pl, let hv = pl.hv {
          // a gold string moves most at its bend, not at all at its pegs
          let u = clamp(((p.x[i] - pl.x1) * pl.dx + (p.y[i] - pl.y1) * pl.dy) * pl.invL2, 0, 1)
          sx = hv[0] + (hv[2] - hv[0]) * u; sy = hv[1] + (hv[3] - hv[1]) * u
        }
        if onPlank {
          let b = planks[-1 - p.cpl[i]]
          let dx = b.bx - b.ax, dy = b.by - b.ay, L2 = dx * dx + dy * dy
          let t = clamp(((p.x[i] - b.ax) * dx + (p.y[i] - b.ay) * dy) / L2, 0, 1)
          sx = (b.ax - b.pax) * (1 - t) + (b.bx - b.pbx) * t; sy = (b.ay - b.pay) * (1 - t) + (b.by - b.pby) * t
        }
        let rx = vx - sx, ry = vy - sy
        let vn = rx * nx + ry * ny
        let tx = rx - vn * nx, ty = ry - vn * ny, vt = jsqrt(tx * tx + ty * ty)
        let vin = p.vpre[i]
        if let pl = pl, pl.pad {
          vx = tx * 0.995 + vn * nx; vy = ty * 0.995 + vn * ny
          if vin < padVin { pad = pl; padVin = vin; padX = p.x[i]; padY = p.y[i] }
        } else {
          let mu = pl != nil ? pl!.mu : planks[-1 - p.cpl[i]].mu
          let fr = mu * p.cd[i], q = vt > fr ? (vt - fr) / vt : 0
          vx = sx + tx * q + vn * nx; vy = sy + ty * q + vn * ny
          if vin < -3.2 && t - p.lastImpact > 0.12 && n > 0 {
            p.lastImpact = t
            emit("impact", ["x": .n(p.x[i]), "y": .n(p.y[i]), "v": .n(-vin / DT), "id": .i(p.id), "pl": .i(p.cpl[i])])
            if let pl = pl, let hk = pl.harp { harps[hk].hitT = t }
          }
          if p.glass && -vin / DT > BREAK_V && n > 0 && !(pl != nil && pl!.harp != nil) && breakAt < 0 { breakAt = i }
        }
        p.px[i] = p.x[i] - vx; p.py[i] = p.y[i] - vy
      }
      if breakAt >= 0 { shatter(p, breakAt); continue }
      // a trampoline throws the whole body, not just the limb that touched it
      if let pad = pad, t - orNZ(p.padT, -9) > 0.15 {
        let vn0 = p.vcx * pad.nx + p.vcy * pad.ny
        if vn0 < -1.2 {
          p.padT = t; pad.hitT = t
          let e = pad.bounce, bx = p.vcx - (1 + e) * vn0 * pad.nx, by = p.vcy - (1 + e) * vn0 * pad.ny
          var mx = 0.0, my = 0.0, ms = 0.0
          for i in 0..<NP { let m = 1 / p.im[i]; mx += (p.x[i] - p.px[i]) * m; my += (p.y[i] - p.py[i]) * m; ms += m }
          mx /= ms; my /= ms
          for i in 0..<NP {
            let rx = (p.x[i] - p.px[i]) - mx, ry = (p.y[i] - p.py[i]) - my
            p.px[i] = p.x[i] - (bx + rx * 0.4); p.py[i] = p.y[i] - (by + ry * 0.4)
          }
          emit("bounce", ["x": .n(padX), "y": .n(padY), "v": .n(-vn0 / DT), "id": .i(p.id), "pad": .i(pad.idx)])
        }
      }
    }
    for w in wts {
      if w.gone || w.cn == 0 { continue }
      let mp: Platform? = w.cpl >= 0 && plats[w.cpl].mover ? plats[w.cpl] : nil, hp: Platform? = w.cpl >= 0 && plats[w.cpl].hv != nil ? plats[w.cpl] : nil
      var sx = mp != nil ? mp!.vx : 0, sy = mp != nil ? mp!.vy : 0
      if let hp = hp, let hv = hp.hv {
        let u = clamp(((w.x - hp.x1) * hp.dx + (w.y - hp.y1) * hp.dy) * hp.invL2, 0, 1)
        sx = hv[0] + (hv[2] - hv[0]) * u; sy = hv[1] + (hv[3] - hv[1]) * u
      }
      let vx = w.x - w.px - sx, vy = w.y - w.py - sy, vn = vx * w.cnx + vy * w.cny
      let tx = vx - vn * w.cnx, ty = vy - vn * w.cny, vt = jsqrt(tx * tx + ty * ty)
      let fr = (truthy(w.lift) ? 0.08 : 0.6) * w.cd, q = vt > fr ? (vt - fr) / vt : 0
      w.px = w.x - (sx + tx * q + vn * w.cnx); w.py = w.y - (sy + ty * q + vn * w.cny)
      if w.vpre < -3 && t - w.lastImpact > 0.15 && n > 0 {
        w.lastImpact = t
        emit("impact", ["x": .n(w.x), "y": .n(w.y + w.r), "v": .n(-w.vpre / DT * 1.3), "weight": .i(w.id), "nx": .n(w.cnx), "ny": .n(w.cny)])
      }
    }
    for w in wts where !w.gone && (w.y > H + 200 || w.y < -160) { w.gone = true }
    for b in planks {
      if !b.free || b.ground == 0 { continue }
      b.ground -= 1
      b.pax = b.ax - (b.ax - b.pax) * 0.8; b.pay = b.ay - (b.ay - b.pay) * 0.8; b.pbx = b.bx - (b.bx - b.pbx) * 0.8; b.pby = b.by - (b.by - b.pby) * 0.8
    }
  }

  // the wind of every fan that is on: a push along its axis, strongest near it; balloons fly with it, bags hardly move
  func blow() {
    for fn in fans {
      if !fn.on { continue }
      let half = fn.w / 2
      func push(_ x: Double, _ y: Double) -> Double {
        let dx = x - fn.x, dy = y - fn.y, al = dx * fn.ux + dy * fn.uy
        if al < 0 || al > fn.len { return 0 }
        let ac = jabs(-dx * fn.uy + dy * fn.ux)
        if ac > half { return 0 }
        return fn.f * (1 - 0.65 * (al / fn.len)) * (1 - 0.5 * (ac / half) * (ac / half)) * DT2
      }
      for p in puppets {
        if p.mode != .phys { continue }
        for i in 0..<NP { let k = push(p.x[i], p.y[i]); if truthy(k) { p.x[i] += fn.ux * k; p.y[i] += fn.uy * k } }
      }
      for w in weights {
        if w.gone { continue }
        let k = push(w.x, w.y) * (truthy(w.lift) ? 2.4 : 0.25)
        if truthy(k) { w.x += fn.ux * k; w.y += fn.uy * k }
      }
      for b in planks {
        if !b.free { continue }
        for e in 0..<2 {
          let x = e != 0 ? b.bx : b.ax, y = e != 0 ? b.by : b.ay, k = push(x, y) * 0.3
          if !truthy(k) { continue }
          if e != 0 { b.bx += fn.ux * k; b.by += fn.uy * k } else { b.ax += fn.ux * k; b.ay += fn.uy * k }
        }
      }
    }
  }

  // rubber pulls like a spring (force k per pixel of stretch), with a little damping along its length
  func springs() {
    for s in strings {
      if !s.alive || !s.elastic || s.kind == .pulley { continue }
      let wa = s.A.t == .a ? 0 : ew(s.A), wb = ew(s.B)
      if wa + wb == 0 { continue }
      let ax = s.A.t == .a ? s.A.x : ex(s.A), ay = s.A.t == .a ? s.A.y : ey(s.A)
      let dx = ex(s.B) - ax, dy = ey(s.B) - ay, d = orNZ(jsqrt(dx * dx + dy * dy), 1e-9)
      if d <= s.len { continue }
      let nx = dx / d, ny = dy / d
      // relative speed along the band (px per step) for damping
      var rv = 0.0
      if s.B.t == .p { let p = puppets[s.B.id]; rv += (p.x[s.B.part] - p.px[s.B.part]) * nx + (p.y[s.B.part] - p.py[s.B.part]) * ny }
      if s.A.t == .p { let p = puppets[s.A.id]; rv -= (p.x[s.A.part] - p.px[s.A.part]) * nx + (p.y[s.A.part] - p.py[s.A.part]) * ny }
      let f = (s.k * (d - s.len) + 18 * rv / DT) * DT2
      emove(s.B, -nx * f * wb, -ny * f * wb)
      if truthy(wa) { emove(s.A, nx * f * wa, ny * f * wa) }
    }
  }

  // ropes: a fixed string, a link between two bodies, or a rope over a pulley
  func solveStrings() {
    for s in strings {
      if !s.alive { continue }
      if s.kind == .fix {
        let B = s.B
        if ew(B) == 0 { continue }
        let bx = ex(B), by = ey(B), dx = bx - s.A.x, dy = by - s.A.y, d = jsqrt(dx * dx + dy * dy)
        let lim = s.elastic ? s.len * 2.5 : s.len
        if d > lim { let q = lim / d; emove(B, s.A.x + dx * q - bx, s.A.y + dy * q - by) }
      } else if s.kind == .link {
        let wa = ew(s.A), wb = ew(s.B)
        if wa + wb == 0 { continue }
        let ax = ex(s.A), ay = ey(s.A), bx = ex(s.B), by = ey(s.B)
        let dx = bx - ax, dy = by - ay, d = orNZ(jsqrt(dx * dx + dy * dy), 1e-9)
        let lim = s.elastic ? s.len * 2.5 : s.len
        if d <= lim { continue }
        let df = (d - lim) / (d * (wa + wb))
        emove(s.A, dx * df * wa, dy * df * wa)
        emove(s.B, -dx * df * wb, -dy * df * wb)
      } else {
        let wa = ew(s.A), wb = ew(s.B)
        if wa + wb == 0 { continue }
        let ax = ex(s.A) - s.K.x, ay = ey(s.A) - s.K.y, bx = ex(s.B) - s.K2.x, by = ey(s.B) - s.K2.y
        let da = orNZ(jsqrt(ax * ax + ay * ay), 1e-9), db = orNZ(jsqrt(bx * bx + by * by), 1e-9)
        let c = da + db + s.span - s.len
        if c <= 0 { continue }
        let lam = c / (wa + wb)
        emove(s.A, (-ax / da) * lam * wa, (-ay / da) * lam * wa)
        emove(s.B, (-bx / db) * lam * wb, (-by / db) * lam * wb)
      }
    }
  }

  func solvePlanks() {
    for b in planks {
      // rigid length
      var dx = b.bx - b.ax, dy = b.by - b.ay
      let d = orNZ(jsqrt(dx * dx + dy * dy), 1e-9)
      let df = (d - b.len) / d / 2
      b.ax += dx * df; b.ay += dy * df; b.bx -= dx * df; b.by -= dy * df
      if b.free { beamOnLedges(b); continue }
      // pinned at the pivot
      let mx = b.ax + (b.bx - b.ax) * b.f - b.cx, my = b.ay + (b.by - b.ay) * b.f - b.cy
      b.ax -= mx; b.ay -= my; b.bx -= mx; b.by -= my
      // limited tilt: stop dead at the limit
      dx = b.bx - b.ax; dy = b.by - b.ay
      let a = JSMath.atan2(dy, dx)
      if jabs(a) > b.max {
        let lim = JSMath.sign(a) * b.max, c = jcos(lim), s = jsin(lim)
        b.ax = b.cx - c * b.len * b.f; b.ay = b.cy - s * b.len * b.f; b.bx = b.cx + c * b.len * (1 - b.f); b.by = b.cy + s * b.len * (1 - b.f)
        if !b.atLimit { b.atLimit = true; b.hitT = t }
        b.pax = b.ax; b.pay = b.ay; b.pbx = b.bx; b.pby = b.by
      } else if jabs(a) < b.max - 0.02 { b.atLimit = false }
    }
  }

  // a beam meets the ledges: points along it are pushed out of every ledge it touches; it rubs along them
  func beamOnLedges(_ b: Plank) {
    let dx = b.bx - b.ax, dy = b.by - b.ay, n = jmax(2, jceil(b.len / 9))
    for pl in platforms {
      if pl.off || pl.plate || pl.harp != nil { continue }
      let R = b.r + pl.r
      if jmax(b.ax, b.bx) < pl.minx - R || jmin(b.ax, b.bx) > pl.maxx + R || jmax(b.ay, b.by) < pl.miny - R || jmin(b.ay, b.by) > pl.maxy + R { continue }
      var k = 0.0
      while k <= n {
        defer { k += 1 }
        let u = k / n, qx = b.ax + dx * u, qy = b.ay + dy * u
        var t = ((qx - pl.x1) * pl.dx + (qy - pl.y1) * pl.dy) * pl.invL2
        t = t < 0 ? 0 : t > 1 ? 1 : t
        let cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy
        var nx = qx - cx, ny = qy - cy
        let d2 = nx * nx + ny * ny
        if d2 >= R * R { continue }
        var d = jsqrt(d2)
        if d < 1e-6 { nx = pl.nx; ny = pl.ny; d = 0 } else { nx /= d; ny /= d }
        let pen = R - d, fa = 1 - u, fb = u, q = pen / (fa * fa + fb * fb)
        b.ax += nx * q * fa; b.ay += ny * q * fa; b.bx += nx * q * fb; b.by += ny * q * fb
        b.ground = 2
      }
    }
  }

  // water: how far a round body (x, y, r) is in it: 0 out of it, 1 all under
  func wet(_ x: Double, _ y: Double, _ r: Double) -> Double {
    for q in pools {
      if x < q.x1 || x > q.x2 || y < q.y - r || y > q.bottom + r { continue }
      let f = (y - q.y + r) / (2 * r)
      return f > 1 ? 1 : f
    }
    return 0
  }
}
