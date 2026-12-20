// Mechs.swift — the machines of the stage (ui.js fanShape … drawHandles): the wind machine, the cannon, the gold string
// and the ledge on springs, the rings and winches that pull strings.

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  // ---------- the wind machine ----------
  // a pair of bellows hung from the bar by its neck, its board turned to the audience and its nozzle pointing the way it
  // blows: the pear of the board with a carved panel and a handle, and the folded leather showing round its rim. While it
  // blows, the leather swells and falls and is light; standing still, it is darker (fanFrame, fanHang and bellowsPear
  // are at the end of this file)
  func fanShape(_ g: Canvas, _ x: Double, _ y: Double, _ ux: Double, _ uy: Double, _ live: Bool, _ spin: Double) {
    // on the stage it takes the light of a spot it stands in (not in the legend, which has no spots)
    let body = g === ctx ? litAt(x, y) : COL.thing
    // how far the leather shows round the board: it breathes while the bellows blow
    let m = live ? 0.8 + 1.3 * (0.5 + 0.5 * M.cos(spin * 0.45)) : 1.3
    fanFrame(g, x, y, ux, uy)
    g.lineCap = .round; g.lineJoin = .round
    // the handle behind the board, with a hole through it
    g.strokeStyle = body; g.lineWidth = 5
    g.beginPath(); g.moveTo(-14, 0); g.lineTo(-21, 0); g.stroke()
    g.fillStyle = COL.faint; g.beginPath(); g.arc(-21, 0, 1.1, 0, PI2); g.fill()
    // the leather round the rim, its folds marked; the board over it, and the panel carved in the board
    g.lineWidth = 2 * m; g.strokeStyle = live ? COL.light : COL.cable
    g.beginPath(); bellowsPear(g, 1, -6); g.stroke()
    g.setLineDash([1.1, 1.6]); g.strokeStyle = COL.thing; g.stroke(); g.setLineDash([])
    g.fillStyle = body; g.fill()
    g.strokeStyle = COL.bar; g.lineWidth = 0.8; g.beginPath(); bellowsPear(g, 0.62, -7.5); g.stroke()
    // the nozzle and its collar
    g.fillStyle = COL.cable
    g.beginPath(); g.moveTo(3, -2.2); g.lineTo(16, -1.1); g.lineTo(16, 1.1); g.lineTo(3, 2.2); g.closePath(); g.fill()
    g.fillStyle = body; g.beginPath(); g.ellipse(4.2, 0, 1.6, 3.2, 0, 0, PI2); g.fill()
    g.restore()
  }
  func drawFans(_ t: Double, _ snap: Snap?) {
    guard on("drawFans") else { return }
    let on = snap?.fo
    ctx.lineCap = .round; ctx.lineJoin = .round
    for (k, fn) in world.fans.enumerated() {
      let live = on != nil ? on![k] != 0 : fn.on, ux = fn.ux, uy = fn.uy, nx = -uy, ny = ux
      if live && !reduced {
        for j in 0..<11 {
          let J = Double(j)
          let off = (fmod(J * 0.37, 1) - 0.5) * fn.w * 0.9, sp = 0.55 + fmod(J * 0.61, 1) * 0.5
          let al = fmod((t * sp * 150) / fn.len + J * 0.29, 1) * fn.len, a = 0.26 * (1 - al / fn.len) * M.min(1, al / 30)
          if a <= 0.01 { continue }
          let x = fn.x + ux * (al + 16) + nx * off * M.min(1, (al + 8) / 40), y = fn.y + uy * (al + 16) + ny * off * M.min(1, (al + 8) / 40)
          ctx.strokeStyle = rgba(242, 238, 236, fixed(a, 3)); ctx.lineWidth = 1.1
          line(x, y, x + ux * 16, y + uy * 16)
        }
      }
      let hg = fanHang(fn.x, fn.y, ux, uy)
      ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(hg.x, BAR_Y, hg.x, hg.y)
      fanShape(ctx, fn.x, fn.y, ux, uy, live, live && !reduced ? t * 13 : 0.5)
    }
  }

  // a circus cannon: a thick grey barrel on a wedge, a dark muzzle; loaded, it trembles and its mouth glows before it
  // fires; a white ring on the breech turns it
  func drawCannons(_ t: Double, _ snap: Snap?) {
    guard on("drawCannons") else { return }
    let angs = snap?.cn
    for (k, c) in world.cannons.enumerated() {
      let ang = ((angs != nil ? Double(angs![k]) : c.ang) * PI) / 180, loaded = angs == nil && c.load >= 0
      let u = loaded ? clamp((world.t - c.loadT) / c.delay, 0, 1) : 0
      let sh = loaded && !reduced ? M.sin(t * 70) * 1.2 * u : 0
      let body = litAt(c.x, c.y)
      ctx.fillStyle = body
      ctx.beginPath(); ctx.moveTo(c.x, c.y); ctx.lineTo(c.x - 13, c.y + 25); ctx.lineTo(c.x + 13, c.y + 25); ctx.closePath(); ctx.fill()
      ctx.save(); ctx.translate(c.x + sh, c.y); ctx.rotate(ang)
      ctx.lineCap = .round; ctx.strokeStyle = body; ctx.lineWidth = 22; line(-12, 0, c.len - 4, 0)
      ctx.fillStyle = loaded ? rgba(255, 255, 255, fixed(0.1 + 0.35 * u, 3)) : COL.void
      ctx.beginPath(); ctx.ellipse(c.len - 3, 0, 8 * TURN, 8, 0, 0, PI2); ctx.fill()
      ctx.restore()
      ctx.fillStyle = COL.joint; ctx.beginPath(); ctx.arc(c.x, c.y, 2.2, 0, PI2); ctx.fill()
      if let aim = c.aim {
        // the marks it clicks into: grey dots on an arc beyond the muzzle
        ctx.fillStyle = COL.thing
        var m = M.ceil(M.min(aim[0], aim[1]) / 10) * 10
        while m <= M.max(aim[0], aim[1]) {
          let a = (m * PI) / 180, r0 = c.len + 10
          ctx.beginPath(); ctx.arc(c.x + M.cos(a) * r0, c.y + M.sin(a) * r0, 1.9, 0, PI2); ctx.fill()
          m += 10
        }
        let h = aimHandle(c, ang)
        ctx.strokeStyle = COL.thing; ctx.lineWidth = 3; line(c.x + M.cos(ang) * c.len * 0.55, c.y + M.sin(ang) * c.len * 0.55, h.x, h.y)
        ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(h.x, h.y, 6.5, 0, PI2); ctx.stroke()
      }
    }
  }

  // a gold string: two grey pegs and a warm gold line between them, the marks it clicks into behind its middle; struck
  // or let go it shivers. A ledge on springs: a grey ledge on two gold springs from pegs above, its marks beside it
  func drawHarps(_ t: Double, _ snap: Snap?) {
    guard on("drawHarps") else { return }
    let depths = snap?.hp
    ctx.lineCap = .round; ctx.lineJoin = .round
    for (k, h) in world.harps.enumerated() {
      let depth = depths != nil ? Double(depths![k]) : h.depth, pts = harpPts(h, depth), ux = (h.x2 - h.x1) / h.L, uy = (h.y2 - h.y1) / h.L
      let since = depths != nil ? 9 : world.t - h.hitT
      let shake = depth < 0.5 && since < 0.8 && !reduced ? 3.4 * M.exp(-since * 5.5) * M.sin(since * 62) : 0
      // the marks: short grey ticks square to the pull
      ctx.strokeStyle = COL.thing; ctx.lineWidth = 1.6
      let mx = h.kind == "ledge" ? h.x2 + ux * 11 : (h.x1 + h.x2) / 2, my = h.kind == "ledge" ? h.y2 + uy * 11 : (h.y1 + h.y2) / 2
      for n in h.d { let cx = mx - h.nx * n, cy = my - h.ny * n; line(cx - ux * 3.5, cy - uy * 3.5, cx + ux * 3.5, cy + uy * 3.5) }
      let gb = depths != nil ? nil : grabs.first { $0.g.harp == k }?.g
      if h.kind == "ledge" {
        ctx.fillStyle = COL.thing
        for x in [h.x1, h.x2] { ctx.beginPath(); ctx.arc(x, h.top, 2.6, 0, PI2); ctx.fill() }
        ctx.strokeStyle = COL.gold; ctx.lineWidth = 1.5
        line(h.x1, h.top, pts[0].x, pts[0].y); line(h.x2, h.top, pts[1].x, pts[1].y)
        bodyLine(pts[0].x, pts[0].y + shake * 0.4, pts[1].x, pts[1].y + shake * 0.4, 10)
        if gb != nil {
          let c = ((pts[0].x + pts[1].x) / 2, (pts[0].y + pts[1].y) / 2)
          ctx.fillStyle = rgba(242, 238, 236, 0.12); ctx.beginPath(); ctx.arc(c.0, c.1, 14, 0, PI2); ctx.fill()
        }
        continue
      }
      ctx.fillStyle = COL.thing
      for q in [pts[0], pts[2]] { ctx.beginPath(); ctx.arc(q.x, q.y, 2.6, 0, PI2); ctx.fill() }
      ctx.strokeStyle = COL.gold; ctx.lineWidth = 1.7
      ctx.beginPath(); ctx.moveTo(pts[0].x, pts[0].y)
      if shake != 0 && !shake.isNaN { ctx.quadraticCurveTo(pts[1].x + h.nx * shake * 2, pts[1].y + h.ny * shake * 2, pts[2].x, pts[2].y) }
      else { ctx.lineTo(pts[1].x, pts[1].y); ctx.lineTo(pts[2].x, pts[2].y) }
      ctx.stroke()
      if let gb = gb {
        ctx.fillStyle = rgba(242, 238, 236, 0.12); ctx.beginPath(); ctx.arc(pts[1].x, pts[1].y, 13, 0, PI2); ctx.fill()
        ctx.save(); ctx.setLineDash([2, 4]); ctx.strokeStyle = rgba(242, 238, 236, 0.35); ctx.lineWidth = 1.1; line(pts[1].x, pts[1].y, gb.fx, gb.fy); ctx.restore()
      }
    }
  }

  // ---------- rings and winches ----------
  // a white ring waiting for a hand: it breathes softly and every couple of seconds sends out a ripple, until it has been
  // taken once (then only the faint glow stays)
  func ringPing(_ x: Double, _ y: Double, _ used: Bool, _ seed: Double) {
    if reduced { ctx.fillStyle = rgba(242, 238, 236, 0.08); ctx.beginPath(); ctx.arc(x, y, 11, 0, PI2); ctx.fill(); return }
    let br = 0.5 + 0.5 * M.sin(clock * 2.6 + seed)
    ctx.fillStyle = rgba(242, 238, 236, fixed((used ? 0.04 : 0.07) + (used ? 0.03 : 0.08) * br, 3))
    ctx.beginPath(); ctx.arc(x, y, 11 + 2 * br, 0, PI2); ctx.fill()
    if used { return }
    let per = 2.4, ph = fmod(fmod(clock + seed * 0.37, per) + per, per)
    if ph < 1 {
      let u = ph, e = 1 - (1 - u) * (1 - u)
      ctx.strokeStyle = rgba(242, 238, 236, fixed(0.55 * (1 - u), 3)); ctx.lineWidth = 1.3 - 0.6 * u
      ctx.beginPath(); ctx.arc(x, y, 7 + 15 * e, 0, PI2); ctx.stroke()
    }
  }
  // the marks a crank or a valve clicks into: grey dots round its middle at R
  func stopDots(_ h: Handle, _ R: Double) {
    ctx.fillStyle = COL.thing
    for n in h.notches { let a = winchAng(h, n); ctx.beginPath(); ctx.arc(h.x + M.cos(a) * R, h.y + M.sin(a) * R, 2.1, 0, PI2); ctx.fill() }
  }
  // the nearest mark it can go to from where it stands
  func nextNotch(_ h: Handle, _ pull: Double) -> Double? {
    var best: Double? = nil
    for n in h.notches where M.abs(n - pull) > 0.5 && (best == nil || M.abs(n - pull) < M.abs(best! - pull)) { best = n }
    return best
  }
  // until it has been turned once, one short arc shows the way from where it stands to its next mark
  func turnHint(_ h: Handle, _ k: Int, _ pull: Double, _ R: Double) {
    if usedHandles.contains(k) { return }
    guard let n = nextNotch(h, pull) else { return }
    let a0 = winchAng(h, pull), a1 = winchAng(h, n)
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 2.4; ctx.lineCap = .round
    ctx.beginPath(); ctx.arc(h.x, h.y, R, a0, a1, a1 < a0); ctx.stroke()
  }
  // the white knob it is turned by, and the soft breath of light round it until it is taken
  func knob(_ h: Handle, _ k: Int, _ kn: P2) {
    if grabs.contains(where: { $0.g.k == k }) { ctx.fillStyle = rgba(242, 238, 236, 0.14); ctx.beginPath(); ctx.arc(kn.x, kn.y, 13, 0, PI2); ctx.fill() }
    else { ringPing(kn.x, kn.y, usedHandles.contains(k), Double(k) * 1.7 + 0.4) }
    ctx.fillStyle = COL.void; ctx.beginPath(); ctx.arc(kn.x, kn.y, 6.5, 0, PI2); ctx.fill()
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(kn.x, kn.y, 6.5, 0, PI2); ctx.stroke()
  }
  /// the rope along the bar from the wheels of a handle's strings to its own wheel, and the wheels
  func handleRope(_ h: Handle) {
    let xs = h.strings.compactMap { $0 >= 0 && $0 < world.strings.count ? world.strings[$0].A.x : nil } + [h.x]
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(xs.min()!, BAR_Y + 1.5, xs.max()!, BAR_Y + 1.5)
    for i in h.strings where i >= 0 && i < world.strings.count { drawWheel(world.strings[i].A.x, BAR_Y - 6) }
    drawWheel(h.x, BAR_Y - 6)
  }
  // a winch: a solid grey drum with the coil of its rope on it, a light crank and a white knob. The rope goes up to the
  // bar, over a wheel and along the bar to the wheels of the strings it winds; grey dots on the knob's round path are
  // the marks it clicks into
  func drawWinch(_ h: Handle, _ k: Int, _ pull: Double) {
    ctx.lineCap = .round
    handleRope(h)
    let lo = h.notches.min()!, hi = h.notches.max()!, wound = clamp(hi > lo ? (pull - lo) / (hi - lo) : 0, 0, 1)
    stopDots(h, CRANK)
    turnHint(h, k, pull, CRANK)
    // the drum, and on it the coil of rope: the more is wound, the thicker it is; the rope comes straight down off the
    // wheel on the bar onto the coil
    let rc = WINCH_R - 3.5
    ctx.fillStyle = litAt(h.x, h.y); ctx.beginPath(); ctx.arc(h.x, h.y, WINCH_R + 2, 0, PI2); ctx.fill()
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 2 + 4 * wound; ctx.beginPath(); ctx.arc(h.x, h.y, rc, 0, PI2); ctx.stroke()
    ctx.lineWidth = 2; line(h.x - rc, BAR_Y + 2, h.x - rc, h.y)
    // the crank: a stout light arm from the hub to the knob
    let kn = knobOf(h, pull)
    ctx.strokeStyle = COL.light; ctx.lineWidth = 5; line(h.x, h.y, kn.x, kn.y)
    ctx.fillStyle = COL.light; ctx.beginPath(); ctx.arc(h.x, h.y, 4.2, 0, PI2); ctx.fill()
    knob(h, k, kn)
  }

  func drawHandles(_ snap: Snap?) {
    guard on("drawHandles") else { return }
    let pulls = snap?.hd
    ctx.lineCap = .round
    for (k, h) in world.handles.enumerated() {
      let pull = pulls != nil ? Double(pulls![k]) : h.pull, ry = h.y + pull
      if h.kind == "winch" { drawWinch(h, k, pull); continue }
      if h.kind == "valve" { drawValve(h, k, pull); continue }
      handleRope(h)
      // the marks it clicks into: grey dots beside its way down
      ctx.fillStyle = COL.thing
      for n in h.notches { ctx.beginPath(); ctx.arc(h.x - 10, h.y + n, 2.1, 0, PI2); ctx.fill() }
      // until it has been pulled once, one short stroke shows the way to its next mark
      if !usedHandles.contains(k) && pulls == nil {
        if let n = nextNotch(h, pull), h.y + n - (ry + 10) > 3 { ctx.strokeStyle = COL.bar; ctx.lineWidth = 2.4; line(h.x, ry + 10, h.x, h.y + n) }
      }
      ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(h.x, BAR_Y + 2, h.x, ry - 7)
      let gb = grabs.first { $0.g.k == k }?.g
      if let gb = gb {
        ctx.fillStyle = rgba(242, 238, 236, 0.14); ctx.beginPath(); ctx.arc(h.x, ry, 13, 0, PI2); ctx.fill()
        if !gb.fy.isNaN { ctx.save(); ctx.setLineDash([2, 4]); ctx.strokeStyle = rgba(242, 238, 236, 0.35); ctx.lineWidth = 1.1; line(h.x, ry, h.x, gb.fy); ctx.restore() }
      }
      if gb == nil { ringPing(h.x, ry, usedHandles.contains(k), Double(k) * 1.3) }
      ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(h.x, ry, 6.5, 0, PI2); ctx.stroke()
    }
  }
}

// ---------- the circus: hoops, the wings, hands that hold each other ----------
// a hoop seen edge on: a thin ring standing across the stage, its two knobs where it crosses the stage line. The half
// behind her is drawn before the puppets and the half in front after them, so that she flies through it. Waiting, it is
// the same clean ring it will be when lit, only pale, with a breath of light inside; flown through, it lights up white,
// glows, and stays lit
let HOOP_K = TURN, WARM_RGB: [Double] = [246, 243, 236], HOOP_IDLE = 0.4

extension Stage {
  func hoopRing(_ x: Double, _ y: Double, _ r: Double, _ ux: Double, _ uy: Double, _ front: Bool, _ lit: Double, _ k: Double,
                _ bloom: Double) {
    let a = M.atan2(uy, ux), rx = r + 1, ry = r * HOOP_K
    if !front {
      // the light inside it: a breath while it waits, a glow once lit (brighter for a moment as it lights)
      let g = lit > 0 ? (0.2 + 0.3 * bloom) * lit : 0.05
      ctx.save(); ctx.translate(x, y); ctx.rotate(a); ctx.scale(1, 0.5); glowAt(0, 0, rx + 10 + 8 * bloom, g); ctx.restore()
    }
    let base = front ? LIGHT_RGB : THING_RGB, hot = front ? WARM_RGB : [196, 194, 189]
    ctx.lineCap = .round
    ctx.strokeStyle = lit > 0 ? rgb(mixRGB(base, hot, M.max(HOOP_IDLE, lit))) : litRGB(mixRGB(base, hot, HOOP_IDLE), k)
    ctx.lineWidth = front ? 3.2 : 2.6
    // the front half lies on the side of (-uy, ux): below a hoop that lies flat, to the left of an upright one
    ctx.beginPath(); ctx.ellipse(x, y, rx, ry, a, front ? 0 : PI, front ? PI : PI2); ctx.stroke()
    if !front { return }
    // the knobs: the two hard places where it crosses the stage
    ctx.fillStyle = lit > 0.5 ? COL.ink : litRGB(mixRGB(RIM_RGB, WARM_RGB, HOOP_IDLE), k)
    for s in [-1.0, 1] { ctx.beginPath(); ctx.arc(x + ux * r * s, y + uy * r * s, 2.7, 0, PI2); ctx.fill() }
  }
  // what a hoop hangs by: a grey cable from the bar to its upper knob (to both knobs, when it lies flat)
  func hoopHangers(_ h: Hoop, _ k: Double) {
    let ends: [P2] = M.abs(h.uy) > 0.35 ? [h.ay < h.by ? (h.ax, h.ay) : (h.bx, h.by)] : [(h.ax, h.ay), (h.bx, h.by)]
    ctx.strokeStyle = litRGB(RIM_RGB, k); ctx.lineWidth = 1.3; ctx.lineCap = .round
    for e in ends where e.y - BAR_Y > 8 { line(e.x, BAR_Y + 1, e.x, e.y - 3) }
  }
  // done: from a recorded frame (the rewind), else as they are; onlyLit: the lit ones again, over the dark
  func drawHoops(_ T: Double, _ front: Bool, _ snap: Snap?, _ onlyLit: Bool) {
    guard on("drawHoops") else { return }
    let done = snap?.ho
    for (i, h) in world.hoops.enumerated() {
      let lit = done != nil ? Double(done![i]) : h.done ? 1 : 0
      if onlyLit && lit == 0 { continue }
      let k = lightAt(h.x, h.y), bloom = done == nil && h.done ? M.max(0, 1 - (T - h.doneT) / 0.5) : 0
      if !front && !onlyLit { hoopHangers(h, k) }
      hoopRing(h.x, h.y, h.r, h.ux, h.uy, front, lit, k, bloom)
    }
  }

  // the wings: tall dark cloth at both sides of the stage, in front of everything. A puppet that flies free off one side
  // comes back in from behind the other; as she passes behind a wing its hem stirs
  func wingCloth(_ edge: Double, _ side: Double, _ y1: Double, _ y2: Double, _ outer: Double, _ hem: (Double) -> Double) {
    // heavy dark cloth in a few soft folds that run down it; its inner edge sways with the folds. in: towards the stage
    func fold(_ y: Double) -> Double { 1.9 * M.sin(y * 0.083 + 0.6) + 1.2 * M.sin(y * 0.041 + 2.1) }
    func at(_ y: Double, _ off: Double) -> Double { hem(y) - side * (fold(y) * (1 - off / 30)) + side * off }
    func run(_ off: Double, _ from: Bool) {
      var y = y1
      while true {
        let x = at(y, off)
        if from && y == y1 { ctx.moveTo(x, y) } else { ctx.lineTo(x, y) }
        if y >= y2 { break }
        y = M.min(y2, y + 5)
      }
    }
    ctx.beginPath(); ctx.moveTo(outer, y1); run(0, false); ctx.lineTo(outer, y2); ctx.closePath()
    let g = ctx.createLinearGradient(edge, 0, edge - side * 60, 0)
    g.addColorStop(0, rgb(32, 32, 32)); g.addColorStop(0.12, rgb(14, 14, 14)); g.addColorStop(0.3, rgb(25, 25, 25))
    g.addColorStop(0.5, rgb(11, 11, 11)); g.addColorStop(1, rgb(20, 20, 20))
    ctx.fillStyle = .gradient(g); ctx.fill()
    ctx.lineCap = .round; ctx.lineJoin = .round
    // the folds: a ridge that catches a little light, and the deep shade beside it
    ctx.strokeStyle = rgb(36, 36, 36); ctx.lineWidth = 2.2; ctx.beginPath(); run(8, true); ctx.stroke()
    ctx.strokeStyle = rgb(7, 7, 7); ctx.lineWidth = 1.6; ctx.beginPath(); run(11.5, true); ctx.stroke()
    ctx.strokeStyle = rgb(30, 30, 30); ctx.lineWidth = 2; ctx.beginPath(); run(17, true); ctx.stroke()
    // the hem
    ctx.strokeStyle = rgb(58, 58, 58); ctx.lineWidth = 1; ctx.beginPath(); run(0.5, true); ctx.stroke()
  }
  func drawWings() {
    guard on("drawWings") else { return }
    guard let wg = world.wings else { return }
    let wl = -ox / sc, wr = (cw - ox) / sc, y1 = M.max(BAR_Y, wg.y1), y2 = wg.y2
    while let r = wingRip.first, clock - r.t > 1.4 { wingRip.removeFirst() }
    for side in [-1.0, 1] {
      let edge = side < 0 ? WING_IN : W - WING_IN, outer = side < 0 ? M.min(wl, -60) - 2 : M.max(wr, W + 60) + 2
      let rips = wingRip, clk = clock, still = reduced
      let hem = { (y: Double) -> Double in
        var d = still ? 0 : 0.6 * M.sin(y * 0.045 + clk * 0.8 + side)
        for r in rips {
          if (r.side == "l") != (side < 0) { continue }
          let age = clk - r.t
          if age < 0 { continue }
          d += 7 * M.exp(-age * 4) * M.sin(age * 15) * M.exp(-((y - r.y) * (y - r.y)) / (2 * 38 * 38))
        }
        return edge - side * d
      }
      wingCloth(edge, side, y1, y2, outer, hem)
      // a wing that starts below the bar hangs from a batten of its own
      if y1 > BAR_Y + 3 { ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; ctx.lineCap = .round; line(outer, y1, edge - side * 2, y1) }
    }
  }

  // an open palm: four small white fingers spread from her hand in a soft breath of light: a free puppet who
  // flies past takes it. Two hands that hold each other show as one white knot (the thread between them is not drawn)
  func palmMark(_ hx: Double, _ hy: Double, _ ex: Double, _ ey: Double, _ seed: Double) {
    var dx = hx - ex, dy = hy - ey
    let L = M.hypot(dx, dy).or1
    dx /= L; dy /= L
    let br = reduced ? 0.5 : 0.5 + 0.5 * M.sin(clock * 2.6 + seed)
    glowAt(hx + dx * 3, hy + dy * 3, 13 + 2 * br, 0.2 + 0.14 * br)
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.4; ctx.lineCap = .round
    for a in [-0.62, -0.2, 0.2, 0.62] {
      let c = M.cos(a), s = M.sin(a), fx = dx * c - dy * s, fy = dx * s + dy * c
      line(hx + fx * 3.4, hy + fy * 3.4, hx + fx * 7.4, hy + fy * 7.4)
    }
  }
  func clasp(_ x: Double, _ y: Double) { ctx.fillStyle = COL.ink; ctx.beginPath(); ctx.arc(x, y, 2.5, 0, PI2); ctx.fill() }
  // f: a recorded frame (the rewind), else as they are now
  func drawPalms(_ f: Snap?) {
    guard on("drawPalms") else { return }
    for q in world.palms {
      let P = world.puppets[q.pid], el = q.part == NitiCore.LH ? LE : RE, s = world.strings.first { $0.hand && $0.palm == q.id }
      if let f = f {
        let md = f.meta[q.pid * 2 + 1]
        if md == 2 || md == 4 || f.meta[q.pid * 2] <= 0.05 { continue }
        let o = q.pid * 26
        if s == nil || s!.id >= f.alive.count {
          palmMark(Double(f.pos[o + q.part * 2]), Double(f.pos[o + q.part * 2 + 1]), Double(f.pos[o + el * 2]), Double(f.pos[o + el * 2 + 1]), Double(q.id))
        } else if f.alive[s!.id] != 0 {
          let a = endAt(f, s!.A, nil), b = endAt(f, s!.B, nil); clasp((a.x + b.x) / 2, (a.y + b.y) / 2)
        }
        continue
      }
      if P.mode == .gone || P.alpha <= 0.05 { continue }
      if q.state == "open" { palmMark(P.x[q.part], P.y[q.part], P.x[el], P.y[el], Double(q.id)) }
      else if let s = s, s.alive { clasp((world.ex(s.A) + world.ex(s.B)) / 2, (world.ey(s.A) + world.ey(s.B)) / 2) }
    }
  }
}

// ---------- water ----------
// a pool: black glass, clear at the top and darker as it goes down, under one cold white line of surface and two faint
// lines of light under it, so that a puppet in it is seen dimmed (the ripples themselves: stepWater in Events.swift)
extension Stage {
  func surfPath(_ q: Pool, _ t: Double, _ close: Bool) {
    ctx.beginPath()
    var x = q.x1, k = 0
    while true {
      let y = surfAt(q, x, t)
      if k != 0 { ctx.lineTo(x, y) } else { ctx.moveTo(x, y) }
      if x >= q.x2 { break }
      x = M.min(q.x2, x + 4); k += 1
    }
    if close { ctx.lineTo(q.x2, q.bottom); ctx.lineTo(q.x1, q.bottom); ctx.closePath() }
  }
  func drawWater(_ t: Double) {
    guard on("drawWater") else { return }
    for q in world.pools {
      if q.y >= q.bottom - 0.5 { continue }
      // a stream from the spout while the water comes in
      let hv = valveOf(q)
      if let hv = hv, !sideTap(hv), hv.moving, hv.target > hv.pull {
        let sx = spoutX(hv), sy = spoutY(hv) + MOUTH, ey = surfAt(q, sx, t), wob = reduced ? 0 : M.sin(t * 23) * 0.5
        ctx.strokeStyle = WATER_LINE(0.75); ctx.lineWidth = 1.8; ctx.lineCap = .butt
        ctx.beginPath(); ctx.moveTo(sx, sy + 1); ctx.quadraticCurveTo(sx + wob, (sy + ey) / 2, sx - wob, ey); ctx.stroke()
      }
      let g = ctx.createLinearGradient(0, q.y, 0, q.bottom)
      g.addColorStop(0, rgba(12, 16, 22, 0.3)); g.addColorStop(1, rgba(4, 6, 10, 0.66))
      ctx.fillStyle = .gradient(g); surfPath(q, t, true); ctx.fill()
      ctx.lineCap = .round; ctx.lineJoin = .round
      // the glass: two faint lines of light under the surface, following it
      ctx.save(); ctx.beginPath(); ctx.rect(q.x1 + 6, q.y - 8, q.x2 - q.x1 - 12, q.bottom - q.y + 8); ctx.clip()
      for (dy, a) in [(4.5, 0.13), (10.0, 0.06)] {
        if q.y + dy > q.bottom - 3 { continue }
        ctx.strokeStyle = WATER_LINE(a); ctx.lineWidth = 1; ctx.save(); ctx.translate(0, dy); surfPath(q, t, false); ctx.stroke(); ctx.restore()
      }
      ctx.restore()
      ctx.strokeStyle = WATER_LINE(0.92); ctx.lineWidth = 1.3; surfPath(q, t, false); ctx.stroke()
      // the marks the valve clicks into, on both sides of the pool; the one it is going to, brighter
      if let hv = hv {
        ctx.lineWidth = 1.3; ctx.lineCap = .butt
        for n in hv.notches {
          let y = q.y0 - n, on = M.abs(n - hv.target) < 0.5
          ctx.strokeStyle = on ? COL.light : COL.thing
          line(q.x1 + 1, y, q.x1 + 7, y); line(q.x2 - 7, y, q.x2 - 1, y)
        }
      }
    }
  }
  // a valve: a pipe down from the bar to the water, a hand wheel on it, a white ring on the wheel's rim
  func drawValve(_ h: Handle, _ k: Int, _ pull: Double) {
    guard let pi = h.pool, pi >= 0, pi < world.pools.count else { return }
    let q = world.pools[pi]
    ctx.lineCap = .butt; ctx.lineJoin = .round
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 5
    if sideTap(h) {
      // a short pipe into the wall, with a flange where it goes in
      let ix = inletX(h, q), dir: Double = ix == q.x1 ? -1 : 1, face = ix + dir * 2 * PLAT_R
      line(h.x, h.y, ix + dir * PLAT_R, h.y)
      ctx.lineWidth = 4; line(face + dir * 2, h.y - 6, face + dir * 2, h.y + 6)
    } else {
      let sy = spoutY(h), sx = spoutX(h), rr = 7.0
      ctx.beginPath(); ctx.moveTo(h.x, BAR_Y + 2)
      if M.abs(sx - h.x) < 1 { ctx.lineTo(h.x, sy + MOUTH) }
      else {
        ctx.lineTo(h.x, sy - rr); ctx.arcTo(h.x, sy, h.x + M.sign(sx - h.x) * rr, sy, rr); ctx.arcTo(sx, sy, sx, sy + rr, rr)
        ctx.lineTo(sx, sy + MOUTH)
      }
      ctx.stroke()
      // the spout's lip
      ctx.lineWidth = 4; line(sx - 4.6, sy + MOUTH, sx + 4.6, sy + MOUTH)
    }
    ctx.lineCap = .round
    // the marks it clicks into: grey dots round the wheel, and the way to the next one until it has been turned
    stopDots(h, VALVE_R + 9.5)
    turnHint(h, k, pull, VALVE_R + 9.5)
    // a solid hand wheel: a thick grey rim on four spokes, a light hub
    let a = winchAng(h, pull), kn = knobOf(h, pull)
    ctx.strokeStyle = litAt(h.x, h.y); ctx.lineWidth = 4.5; ctx.beginPath(); ctx.arc(h.x, h.y, VALVE_R, 0, PI2); ctx.stroke()
    ctx.lineWidth = 3
    for j in 0..<4 { let b = a + (Double(j) * PI) / 2; line(h.x, h.y, h.x + M.cos(b) * VALVE_R, h.y + M.sin(b) * VALVE_R) }
    ctx.fillStyle = COL.light; ctx.beginPath(); ctx.arc(h.x, h.y, 4, 0, PI2); ctx.fill()
    knob(h, k, kn)
  }
}

// ---------- the bellows' own frame and outline (the stage, its shadow on the cloth and the legend draw with them) ----------

/// the frame the bellows are drawn in: x the way they blow, y across; blowing to the left, they are turned over, not
/// upside down. It saves the canvas: the caller restores it
func fanFrame(_ g: Canvas, _ x: Double, _ y: Double, _ ux: Double, _ uy: Double) {
  g.save(); g.translate(x, y)
  if ux < -1e-6 { g.scale(-1, 1); g.rotate(M.atan2(uy, -ux)) } else { g.rotate(M.atan2(uy, ux)) }
}
/// where the stalk from the bar meets the bellows: the top of the neck
func fanHang(_ x: Double, _ y: Double, _ ux: Double, _ uy: Double) -> (x: Double, y: Double) {
  let ex = ux < -1e-6 ? uy : -uy, ey = ux < -1e-6 ? -ux : ux
  return (x + ux - ex * 3.4, y + uy - ey * 3.4)
}
/// the outline of the board: its neck at x 4, its round back at x -16.2; scaled by s about x cx (a subpath, no
/// beginPath, so that the shadow can join it to others)
func bellowsPear(_ g: Canvas, _ s: Double, _ cx: Double) {
  let X = { (v: Double) in cx + (v - cx) * s }, Y = { (v: Double) in v * s }
  g.moveTo(X(4), Y(-2.4))
  g.bezierCurveTo(X(-1), Y(-2.8), X(-2.5), Y(-8.6), X(-8.5), Y(-8.6))
  g.bezierCurveTo(X(-13.5), Y(-8.6), X(-16.2), Y(-5), X(-16.2), Y(0))
  g.bezierCurveTo(X(-16.2), Y(5), X(-13.5), Y(8.6), X(-8.5), Y(8.6))
  g.bezierCurveTo(X(-2.5), Y(8.6), X(-1), Y(2.8), X(4), Y(2.4))
  g.closePath()
}
