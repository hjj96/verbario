// Ledges.swift — the doors and every ledge (ui.js: drawDoor, drawOneDoor, drawPlatforms, slideChainsOf, alongChain,
// chainLen, smoothChain, plateLinks, drawLinks, plateFrame, frRect, frLine, mixRGB, glowAt, plateOn, drawButton,
// drawPane, gateShown, drawGate, drawPad).

import Foundation
import NitiCore
import NitiDraw

/// a plate's own frame: s along it (0 at its first end, L at the other), h out of its line towards whatever presses it
struct PlateFrame {
  let L: Double, x1: Double, y1: Double, ux: Double, uy: Double, fx: Double, fy: Double
  @inline(__always) func P(_ s: Double, _ h: Double) -> P2 { (x1 + ux * s + fx * h, y1 + uy * s + fy * h) }
}
/// a link from a button to what it moves
struct PlateLink { let pl: Platform; let mx: Double, my: Double, x: Double, y: Double }

func mixRGB(_ a: [Double], _ b: [Double], _ k: Double) -> [Double] {
  [M.round(a[0] + (b[0] - a[0]) * k), M.round(a[1] + (b[1] - a[1]) * k), M.round(a[2] + (b[2] - a[2]) * k)]
}

extension Stage {
  func drawDoor(_ t: Double) {
    guard on("drawDoor") else { return }
    for (i, d) in world.doors.enumerated() {
      // a door whose floor has folded away fades with it
      let pl = world.platforms[d.plat]
      // a door under water is dark
      if !world.pools.isEmpty && world.flooded(d) { ctx.globalAlpha = 0.3; drawOneDoor(d, i, t); ctx.globalAlpha = 1; continue }
      if !pl.off { drawOneDoor(d, i, t); continue }
      if pl.inv { ctx.globalAlpha = 0.16; drawOneDoor(d, i, t); ctx.globalAlpha = 1; continue }
      let a = 1 - clamp((world.t - pl.openT) / 0.35, 0, 1)
      if a <= 0 { continue }
      ctx.globalAlpha = a; drawOneDoor(d, i, t); ctx.globalAlpha = 1
    }
  }
  func drawOneDoor(_ d: Door, _ i: Int, _ t: Double) {
    var saving = false
    for p in world.puppets where p.mode == .save && (p.door ?? world.door) === d { saving = true }
    while doorGlow.count <= i { doorGlow.append(0) }
    doorGlow[i] = doorGlow[i] + ((saving ? 1 : 0) - doorGlow[i]) * 0.08
    let g = M.max(doorGlow[i], winK)
    // the exit is a lamp: an opening full of warm light, brightest at the threshold, where the light comes in from beyond
    let x0 = d.x - d.w / 2, top = d.y - d.h, r = d.w / 2
    func path() { ctx.beginPath(); ctx.moveTo(x0, d.y); ctx.lineTo(x0, top + r); ctx.arc(d.x, top + r, r, PI, 0); ctx.lineTo(x0 + d.w, d.y); ctx.closePath() }
    func mix(_ a: [Double], _ b: [Double]) -> Paint { rgb(mixRGB(a, b, g)) }
    let lg = ctx.createLinearGradient(0, top, 0, d.y)
    lg.addColorStop(0, mix([82, 82, 86], [222, 222, 226]))
    lg.addColorStop(0.55, mix([168, 168, 172], [244, 244, 246]))
    lg.addColorStop(1, mix([250, 250, 250], [255, 255, 255]))
    ctx.fillStyle = .gradient(lg); path(); ctx.fill()
    // the light pours in over the threshold
    let rg = ctx.createRadialGradient(d.x, d.y + 2, 0, d.x, d.y + 2, d.w * 0.9)
    rg.addColorStop(0, rgba(255, 255, 255, fixed(0.5 + 0.3 * g, 3))); rg.addColorStop(1, rgba(255, 255, 255, 0))
    ctx.save(); path(); ctx.clip(); ctx.fillStyle = .gradient(rg); ctx.fillRect(x0, d.y - d.w, d.w, d.w); ctx.restore()
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.6; ctx.lineJoin = .round; path(); ctx.stroke()
  }
  func drawPlatforms(_ t: Double) {
    guard on("drawPlatforms") else { return }
    // every ledge, wall, slide and gate: one flat grey shape, exactly where the puppets touch it
    ctx.lineCap = .round
    let chains = slideChainsOf(world), T = world.t
    var segs: [(Double, Double, Double, Double, Double)] = []
    if world.hasPlates { drawLinks() }
    for pl in world.platforms {
      if pl.harp != nil || pl.pad || pl.plate || pl.slide || inChain.contains(pl.idx) || pl.rim != nil { continue }
      if pl.gate {
        let sh = gateShown(pl, T)
        if sh > 0.01 { segs.append((pl.x1, pl.y1, pl.x1 + (pl.x2 - pl.x1) * sh, pl.y1 + (pl.y2 - pl.y1) * sh, pl.r * 2)) }
        continue
      }
      segs.append((pl.x1, pl.y1, pl.x2, pl.y2, pl.r * 2))
    }
    bodies(segs, chains)
    for pl in world.platforms where pl.harp == nil {
      if pl.pad { drawPad(pl, t) }
      else if pl.gate { drawGate(pl, T) }
      else if pl.plate { drawButton(pl, T) }
    }
  }
  /// slippery slopes are drawn as whole chains (a curved ramp is several short ledges end to end), so that what marks
  /// them runs on smoothly over the joints
  func slideChainsOf(_ w: World) -> [[P2]] {
    if slideFor === w { return slideChains }
    let segs = w.platforms.filter { $0.slide && $0.harp == nil }
    var used = Set<Int>(), chains: [[P2]] = []
    // plain ledges that a slope runs into end to end are drawn as part of its curve, so the joint is rounded too
    let plain = w.platforms.filter { !$0.slide && $0.harp == nil && !$0.gate && !$0.plate && !$0.pad && !$0.mover && $0.rim == nil }
    inChain.removeAll()
    func near(_ a: P2, _ x: Double, _ y: Double) -> Bool { M.hypot(a.x - x, a.y - y) < 3 }
    for sg in segs {
      if used.contains(sg.idx) { continue }
      used.insert(sg.idx)
      var pts: [P2] = [(sg.x1, sg.y1), (sg.x2, sg.y2)]
      var grew = true
      while grew {
        grew = false
        for q in segs {
          if used.contains(q.idx) { continue }
          let a = pts[0], b = pts[pts.count - 1]
          if near(b, q.x1, q.y1) { pts.append((q.x2, q.y2)) }
          else if near(b, q.x2, q.y2) { pts.append((q.x1, q.y1)) }
          else if near(a, q.x2, q.y2) { pts.insert((q.x1, q.y1), at: 0) }
          else if near(a, q.x1, q.y1) { pts.insert((q.x2, q.y2), at: 0) }
          else { continue }
          used.insert(q.idx); grew = true
        }
      }
      grew = true
      while grew {
        grew = false
        for q in plain {
          if inChain.contains(q.idx) { continue }
          let a = pts[0], b = pts[pts.count - 1]
          if near(b, q.x1, q.y1) { pts.append((q.x2, q.y2)) }
          else if near(b, q.x2, q.y2) { pts.append((q.x1, q.y1)) }
          else if near(a, q.x2, q.y2) { pts.insert((q.x1, q.y1), at: 0) }
          else if near(a, q.x1, q.y1) { pts.insert((q.x2, q.y2), at: 0) }
          else { continue }
          inChain.insert(q.idx); grew = true
        }
      }
      chains.append(pts)
    }
    slideChains = chains; slideFor = w
    return chains
  }
  /// a point at arc length d along a chain, with the way it runs there and its upper side
  func alongChain(_ pts: [P2], _ d0: Double) -> (x: Double, y: Double, ux: Double, uy: Double, nx: Double, ny: Double)? {
    var d = d0
    for k in 1..<max(1, pts.count) {
      let ax = pts[k - 1].x, ay = pts[k - 1].y, dx = pts[k].x - ax, dy = pts[k].y - ay, L = M.hypot(dx, dy).or1
      if d <= L || k == pts.count - 1 {
        let u = M.min(1, d / L), ux = dx / L, uy = dy / L
        var nx = uy, ny = -ux
        if ny > 0 || (ny == 0 && nx > 0) { nx = -nx; ny = -ny }
        return (ax + dx * u, ay + dy * u, ux, uy, nx, ny)
      }
      d -= L
    }
    return nil
  }
  func chainLen(_ pts: [P2]) -> Double {
    var L = 0.0
    for k in 1..<max(1, pts.count) { L += M.hypot(pts[k].x - pts[k - 1].x, pts[k].y - pts[k - 1].y) }
    return L
  }
  /// a slope she slides down looks like any other ledge: its slant says where she will go. A ramp made of short pieces is
  /// drawn as one smooth curve: each bend is rounded off (a short fillet, so long straight runs stay straight)
  func smoothChain(_ pts: [P2]) {
    ctx.beginPath(); ctx.moveTo(pts[0].x, pts[0].y)
    if pts.count > 2 {
      for k in 1..<(pts.count - 1) {
        let p = pts[k], a = pts[k - 1], b = pts[k + 1]
        let la = M.hypot(p.x - a.x, p.y - a.y).or1, lb = M.hypot(b.x - p.x, b.y - p.y).or1
        let ca = M.min(14, la / 2), cb = M.min(14, lb / 2)
        ctx.lineTo(p.x - ((p.x - a.x) / la) * ca, p.y - ((p.y - a.y) / la) * ca)
        ctx.quadraticCurveTo(p.x, p.y, p.x + ((b.x - p.x) / lb) * cb, p.y + ((b.y - p.y) / lb) * cb)
      }
    }
    let e = pts[pts.count - 1]
    ctx.lineTo(e.x, e.y)
  }

  // ---------- what a button moves ----------
  // it is not wired across the stage: its links show for a moment when the level opens and fade away; when the button
  // goes down a bead of light runs along the link to what it moves. Where there are several buttons, a button and
  // everything it moves carry the same small dots
  func plateLinks() -> [PlateLink] {
    var out: [PlateLink] = []
    for pl in world.platforms where pl.plate {
      let mx = (pl.x1 + pl.x2) / 2, my = (pl.y1 + pl.y2) / 2
      for gi in pl.gates { let g = world.platforms[gi]; out.append(PlateLink(pl: pl, mx: mx, my: my, x: g.x1 + (g.x2 - g.x1) * 0.25, y: g.y1 + (g.y2 - g.y1) * 0.25)) }
      for k in pl.rel where k >= 0 && k < world.strings.count { let st = world.strings[k]; out.append(PlateLink(pl: pl, mx: mx, my: my, x: st.A.x, y: st.A.y + 4.2)) }
      for k in pl.runs where k >= 0 && k < world.rigs.count {
        let rig = world.rigs[k], p = rigPos(rig, world.rigT(k, world.t))
        out.append(PlateLink(pl: pl, mx: mx, my: my, x: p.0, y: rig.t == "wheel" ? p.1 : p.1 + 4))
      }
      for k in pl.fans ?? [] where k >= 0 && k < world.fans.count { let f = world.fans[k]; out.append(PlateLink(pl: pl, mx: mx, my: my, x: f.x, y: f.y)) }
      for L in world.lightDefs where L["at"].truthy && L["plate"].num == Double(pl.idx) {
        out.append(PlateLink(pl: pl, mx: mx, my: my, x: L["at"][0].d, y: BAR_Y + 17))
      }
    }
    return out
  }
  func drawLinks() {
    let links = plateLinks(), since = clock - linkT, show = since < linkHold ? 1 : M.max(0, 1 - (since - linkHold) / 0.9)
    ctx.lineCap = .round
    for L in links {
      let ago = L.pl.pressed ? world.t - L.pl.pressT : 9, flash = ago < 0.8 ? 1 - ago / 0.8 : 0, a = M.max(show * 0.34, flash * 0.5)
      if a > 0.01 {
        ctx.save(); ctx.setLineDash([2, 5]); ctx.strokeStyle = rgba(242, 238, 236, fixed(a, 3)); ctx.lineWidth = 1.1
        line(L.mx, L.my, L.x, L.y); ctx.restore()
      }
      if ago < 0.5 && !reduced {
        let u = ago / 0.5, e = 1 - (1 - u) * (1 - u), x = L.mx + (L.x - L.mx) * e, y = L.my + (L.y - L.my) * e
        ctx.fillStyle = rgba(255, 255, 255, fixed(0.3 * (1 - u), 3)); ctx.beginPath(); ctx.arc(x, y, 7, 0, PI2); ctx.fill()
        ctx.fillStyle = rgba(255, 255, 255, fixed(1 - 0.5 * u, 3)); ctx.beginPath(); ctx.arc(x, y, 2.4, 0, PI2); ctx.fill()
      }
    }
    // the dots matter only where different buttons move different things
    let plates = world.platforms.filter { $0.plate }
    func key(_ pl: Platform) -> String {
      links.filter { $0.pl === pl }.map { jsFixed($0.x, 0) + "," + jsFixed($0.y, 0) }.sorted().joined(separator: ";")
    }
    if plates.count < 2 || plates.allSatisfy({ key($0) == key(plates[0]) }) { return }
    func dots(_ x: Double, _ y: Double, _ n: Int, _ ux: Double, _ uy: Double) {
      for k in 0..<n {
        let o = (Double(k) - Double(n - 1) / 2) * 4.2
        ctx.beginPath(); ctx.arc(x + ux * o, y + uy * o, 1.35, 0, PI2); ctx.fill()
      }
    }
    ctx.fillStyle = COL.light
    for (j, pl) in plates.enumerated() {
      let L = M.hypot(pl.x2 - pl.x1, pl.y2 - pl.y1).or1
      dots((pl.x1 + pl.x2) / 2, (pl.y1 + pl.y2) / 2 + 13, j + 1, (pl.x2 - pl.x1) / L, (pl.y2 - pl.y1) / L)
    }
    for L in links {
      let j = plates.firstIndex { $0 === L.pl } ?? -1, dx = L.x - L.mx, dy = L.y - L.my, D = M.hypot(dx, dy).or1
      dots(L.x - (dx / D) * 12, L.y - (dy / D) * 12, j + 1, -dy / D, dx / D)
    }
  }
  /// a plate's own frame: the face it is pressed on lies PLAT_R out, less what it has gone in; the ledge it is set in
  /// begins at h = -1
  func plateFrame(_ pl: Platform) -> PlateFrame {
    let L = pl.L
    return PlateFrame(L: L, x1: pl.x1, y1: pl.y1, ux: (pl.x2 - pl.x1) / L, uy: (pl.y2 - pl.y1) / L, fx: pl.nx * pl.face, fy: pl.ny * pl.face)
  }
  func frRect(_ F: PlateFrame, _ s0: Double, _ s1: Double, _ h0: Double, _ h1: Double, _ r0: Double) {
    let a = F.P(s0, h0), b = F.P(s1, h0), c = F.P(s1, h1), d = F.P(s0, h1)
    let r = M.max(0, M.min(M.min(r0, M.abs(s1 - s0) / 2), M.abs(h1 - h0) / 2))
    ctx.beginPath(); ctx.moveTo((a.x + b.x) / 2, (a.y + b.y) / 2)
    ctx.arcTo(b.x, b.y, c.x, c.y, r); ctx.arcTo(c.x, c.y, d.x, d.y, r); ctx.arcTo(d.x, d.y, a.x, a.y, r); ctx.arcTo(a.x, a.y, b.x, b.y, r)
    ctx.closePath()
  }
  func frLine(_ F: PlateFrame, _ s0: Double, _ h0: Double, _ s1: Double, _ h1: Double) { let a = F.P(s0, h0), b = F.P(s1, h1); line(a.x, a.y, b.x, b.y) }
  func glowAt(_ x: Double, _ y: Double, _ r: Double, _ a: Double) {
    if a <= 0.004 || r <= 0 { return }
    let g = ctx.createRadialGradient(x, y, 0, x, y, r)
    g.addColorStop(0, rgba(255, 255, 255, fixed(a, 3))); g.addColorStop(0.45, rgba(255, 255, 255, fixed(a * 0.35, 3))); g.addColorStop(1, rgba(255, 255, 255, 0))
    ctx.fillStyle = .gradient(g); ctx.beginPath(); ctx.arc(x, y, r, 0, PI2); ctx.fill()
  }
  /// how lit a plate is: 1 while it is down (a 'hold' plate lets it go out quickly when let go)
  func plateOn(_ pl: Platform, _ T: Double) -> Double { pl.pressed ? 1 : pl.pressT > -1 ? M.max(0, 1 - (T - pl.pressT) / 0.16) : 0 }
  /// a pane of frosted glass on a low dark stand: waiting, it floats a little above the stand; pressed, it sits down on
  /// it and lights up, a soft white light that stays (it blooms once as it comes on)
  func drawButton(_ pl: Platform, _ T: Double) {
    let F = plateFrame(pl), L = F.L, face = PLAT_R - plateSink(pl, T), m = F.P(L / 2, 0), k = lightAt(m.x, m.y)
    let th = 3.3
    ctx.lineCap = .round
    ctx.fillStyle = litRGB(THING_RGB, k); frRect(F, -2, L + 2, -2, -0.4, 1); ctx.fill()
    ctx.strokeStyle = litRGB(RIM_RGB, k); ctx.lineWidth = 0.7; frLine(F, -1, -0.75, L + 1, -0.75)
    ctx.fillStyle = COL.void; frRect(F, 0.6, L - 0.6, -0.6, face - th + 0.2, 0.5); ctx.fill()
    drawPane(pl, T, k)
  }
  /// the pane itself, and its light; a lit pane is a light of its own: on a dark stage it is drawn again over the dark
  func drawPane(_ pl: Platform, _ T: Double, _ k: Double) {
    let F = plateFrame(pl), L = F.L, ago = T - pl.pressT, face = PLAT_R - plateSink(pl, T), th = 3.3
    let on = plateOn(pl, T), bloom = pl.pressed ? M.max(0, 1 - ago / 0.5) : 0
    if on > 0 {
      // the light: a long soft glow round the pane
      let c = F.P(L / 2, face - th / 2)
      ctx.save(); ctx.translate(c.x, c.y); ctx.scale(1, 0.42)
      glowAt(0, 0, L / 2 + 7 + 6 * bloom, (0.3 + 0.35 * bloom) * on)
      ctx.restore()
    }
    let base = mixRGB([132, 132, 132], [246, 243, 236], on)
    ctx.fillStyle = on > 0.5 ? rgb(base) : litRGB(base, k); frRect(F, 0, L, face - th, face, 1.2); ctx.fill()
    ctx.strokeStyle = on > 0.5 ? COL.ink : litRGB(STEEL_RGB, k); ctx.lineWidth = 0.75; frLine(F, 1.4, face - 0.45, L - 1.4, face - 0.45)
  }

  // ---------- a gate: a ledge or a wall that slides into its first end when its plate is pressed (or out of it) ----------
  /// how much of a gate is out: it folds into its first end
  func gateShown(_ pl: Platform, _ T: Double) -> Double {
    let u = clamp((T - pl.openT) / 0.35, 0, 1), e = u * u * (3 - 2 * u)
    return pl.off ? 1 - e : pl.openT > -1 ? e : 1
  }
  func drawGate(_ pl: Platform, _ T: Double) {
    let shown = gateShown(pl, T)
    if shown <= 0.01 {
      // a floor that will appear: a dashed outline of where it will be
      if pl.inv { ctx.save(); ctx.setLineDash([4, 4]); ctx.strokeStyle = COL.cable; ctx.lineWidth = 1.6; line(pl.x1, pl.y1, pl.x2, pl.y2); ctx.restore() }
      return
    }
    // its body is drawn with the other ledges (drawPlatforms); here what is its own: the stripe, the hinge, the dots
    let ex = pl.x1 + (pl.x2 - pl.x1) * shown, ey = pl.y1 + (pl.y2 - pl.y1) * shown
    // a light stripe along it: this one moves (it folds into its hinge)
    let len = pl.L * shown
    if len > 22 {
      let ux = (pl.x2 - pl.x1) / pl.L, uy = (pl.y2 - pl.y1) / pl.L
      ctx.strokeStyle = COL.light; ctx.lineWidth = 1.4
      line(pl.x1 + ux * 9, pl.y1 + uy * 9, ex - ux * 7, ey - uy * 7)
    }
    // a hinge dot marks the end it folds into
    ctx.fillStyle = COL.joint; ctx.beginPath(); ctx.arc(pl.x1, pl.y1, 2.2, 0, PI2); ctx.fill()
    if pl.and && pl.plates.count > 1 && shown > 0.6 {
      // a gate that needs every one of its plates: a dot for each, lit when that plate is down
      let L = M.hypot(pl.x2 - pl.x1, pl.y2 - pl.y1).or1, ux = (pl.x2 - pl.x1) / L, uy = (pl.y2 - pl.y1) / L
      for (j, k) in pl.plates.enumerated() {
        let d = 9 + Double(j) * 7
        ctx.fillStyle = world.platforms[k].pressed ? COL.ink : COL.void
        ctx.beginPath(); ctx.arc(pl.x1 + ux * d, pl.y1 + uy * d, 1.9, 0, PI2); ctx.fill()
      }
    }
  }
  /// a trampoline: a white membrane between two grey posts; it gives under a landing puppet
  func drawPad(_ pl: Platform, _ t: Double) {
    let age = t - (uiHit[pl.idx] ?? .nan)
    let flex = age >= 0 && age < 1 ? M.exp(-age * 7) * M.sin(age * 38) * 7 : 0
    let mx = (pl.x1 + pl.x2) / 2 - pl.nx * flex, my = (pl.y1 + pl.y2) / 2 - pl.ny * flex
    ctx.lineCap = .round
    ctx.lineWidth = 6
    for e in [(pl.x1, pl.y1), (pl.x2, pl.y2)] { ctx.strokeStyle = litAt(e.0, e.1); line(e.0, e.1, e.0 - pl.nx * 12, e.1 - pl.ny * 12) }
    // the membrane is light grey; for a moment after a bounce it flashes white
    func skin() {
      ctx.beginPath(); ctx.moveTo(pl.x1, pl.y1)
      ctx.quadraticCurveTo(mx * 2 - (pl.x1 + pl.x2) / 2, my * 2 - (pl.y1 + pl.y2) / 2, pl.x2, pl.y2); ctx.stroke()
    }
    ctx.strokeStyle = COL.light; ctx.lineWidth = 3; skin()
    let fl = age >= 0 && age < 0.35 ? 1 - age / 0.35 : 0
    if fl > 0 { let ga = ctx.globalAlpha; ctx.globalAlpha = ga * fl; ctx.strokeStyle = COL.ink; skin(); ctx.globalAlpha = ga }
  }
}

/// Number.prototype.toFixed as text (for keys that ui.js builds from numbers)
func jsFixed(_ x: Double, _ n: Int) -> String {
  let v = fixed(x, n)
  return String(format: "%.\(n)f", v)
}
