// House.swift — the house around the play (ui.js: drawBackdrop, stepSpots, stepMotes, lightsUp, wantDrape, doorVis,
// drawDrape, drawFlies, eraseFoot, drawLightsUp). The back wall itself (its cloth, its light, the shadows on it) is
// drawn by the host's GPU under the stage canvas from what Back.swift works out; the house curtain is in Drape.swift.

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  func moodOf() -> [Double] {
    let ch = level["ch"].int ?? 1
    return ch >= 1 && ch < MOODS.count ? MOODS[ch] : MOODS[1]
  }
  /// how much of a door shows: a door whose floor folds away fades with it
  func doorVis(_ d: Door) -> Double {
    let pl = world.platforms[d.plat]
    if !pl.off { return 1 }
    if pl.inv { return 0.16 }
    return 1 - clamp((world.t - pl.openT) / 0.35, 0, 1)
  }
  func stepSpots(_ dt: Double) {
    let ps = world.puppets
    let rw: Snap? = state == .rewind && rewind != nil ? rewind!.frames[rewind!.k] : nil
    while spots.count < ps.count { spots.append(Spot()) }
    if spots.count > ps.count { spots.removeLast(spots.count - ps.count) }
    for (i, p) in ps.enumerated() {
      let s = spots[i]
      var x: Double, y: Double, on: Bool
      if let rw = rw {
        let q = torsoOf(rw.pos, i); x = q.0; y = q.1
        on = rw.meta[i * 2 + 1] != 2 && rw.meta[i * 2 + 1] != 4 && rw.meta[i * 2] > 0.3
      } else {
        x = (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4; y = (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4
        // the spot loses her when she falls, and lets her go into the door
        on = p.mode == .phys || (p.mode == .save && p.alpha > 0.4)
      }
      if !s.set { s.x = x; s.y = y; s.set = true }
      if p.mode != .gone && p.mode != .cannon && !p.broken { let k = 1 - M.exp(-dt * 5.5); s.x += (x - s.x) * k; s.y += (y - s.y) * k }
      s.a += ((on ? 1 : 0) - s.a) * (1 - M.exp(-dt * (on ? 3.5 : 1.8)))
    }
  }
  /// ui.js drawBackdrop: the house steps on, the back of the stage is worked out for the host's GPU (Back.swift), and
  /// the stage canvas is cleared for the play. Without the GPU there is no back (ui.js then draws it in 2D on a canvas
  /// of its own under the stage, which the web frames this is held to leave out)
  func drawBackdrop(_ t: Double) {
    let dt = clamp(t - atmoLast, 0, 0.05); atmoLast = t
    stepSpots(dt); stepMotes(dt)
    let wantH = state == .lost || state == .rewind ? 0.45 : 1.0, wantW = state == .won ? 1.0 : 0
    houseK += (wantH - houseK) * (1 - M.exp(-dt * 3))
    winK += (wantW - winK) * (1 - M.exp(-dt * (wantW != 0 ? 1.4 : 6)))
    if bg { drawBackGL(t) } else { back = nil }
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, cw * dpr, ch * dpr)
  }
  /// dust in the air: it is there everywhere, but only the light shows it
  func stepMotes(_ dt: Double) {
    let vx = -ox / sc, vy = -oy / sc, vw = cw / sc, vh = ch / sc
    if motes.isEmpty {
      for _ in 0..<40 {
        let x = vx + random() * vw, y = vy + random() * vh, s = 0.45 + random() * 0.55, ph = random() * 9
        motes.append(Mote(x: x, y: y, s: s, ph: ph))
      }
    }
    let damp = M.exp(-dt * 0.9)
    for m in motes {
      if !reduced {
        m.vx = m.vx * damp + (random() - 0.5) * 26 * dt; m.vy = m.vy * damp + ((random() - 0.5) * 26 - 2.5) * dt
        m.x += m.vx * dt; m.y += m.vy * dt
      }
      // what drifts out of the view comes back in on the other side
      m.x = vx + ((m.x - vx).truncatingRemainder(dividingBy: vw) + vw).truncatingRemainder(dividingBy: vw)
      m.y = vy + ((m.y - vy).truncatingRemainder(dividingBy: vh) + vh).truncatingRemainder(dividingBy: vh)
    }
  }
  func lightsUp(_ dur: Double) { upT = clock; upDur = reduced || noIntro ? 0 : dur }
  func wantDrape(_ e: Double, _ lit: Double? = nil) { drapeWant = e; drapeLit = lit ?? 1 }

  // ---------- the curtain of the very first open ----------
  /// the very first open: a velvet curtain, lit from below, parts on the stage
  func drawDrape(_ t: Double) {
    guard on("drawDrape") else { return }
    if drapeT < 0 { return }
    // played again after the finale: the curtain opens while time runs back
    if drapeClose && state != .won { drapeClose = false; drapeT = t - 0.55 }
    // the first time, the lights come up on the closed curtain before it parts
    let hold = drapeClose ? 0 : 0.75, dur = drapeClose ? 2.4 : 2.6
    let u = clamp((t - drapeT - hold) / dur, 0, 1)
    let lit = drapeClose ? 1 : clamp((t - drapeT) / 0.5, 0, 1)
    if u >= 1 && !drapeClose { drapeT = -1; return }
    wantDrape(drapeClose ? 1 - u : u, lit * lit * (3 - 2 * lit))
  }
  /// above the batten is the dark of the flies, where the name of the scene hangs: nothing of the play shows up there.
  /// What rises past the batten (a balloon let go, the puppeteer's sleeve, the stage stepping up for the result) goes on
  /// behind the dark. The band stops a little above the batten, so what rides on it stays whole
  func drawFlies() {
    guard on("drawFlies") else { return }
    let y = M.round((baseOy + (BAR_Y - 6) * sc) * dpr)
    if y <= 0 { return }
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = .sourceOver
    ctx.fillStyle = COL.void; ctx.fillRect(0, 0, Double(canvas.width), y)
    ctx.restore()
  }
  /// the foot of the screen belongs to the words (the stage direction, the result): what falls below the stage fades out
  /// before it gets there. Only the play is wiped there, the curtain behind it goes on
  func eraseFoot() {
    guard on("eraseFoot") else { return }
    let y0 = (baseOy + H * sc) * dpr, f = 18 * dpr, cvw = Double(canvas.width), cvh = Double(canvas.height)
    if y0 >= cvh { return }
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = .destinationOut
    let g = ctx.createLinearGradient(0, y0 - 2 * dpr, 0, y0 + f)
    g.addColorStop(0, rgba(0, 0, 0, 0)); g.addColorStop(1, rgba(0, 0, 0, 1))
    ctx.fillStyle = .gradient(g); ctx.fillRect(0, y0 - 2 * dpr, cvw, f + 2 * dpr)
    ctx.fillStyle = COL.void; ctx.fillRect(0, y0 + f, cvw, cvh - y0 - f)
    ctx.restore()
  }
  func drawLightsUp(_ t: Double) {
    guard on("drawLightsUp") else { return }
    if upDur <= 0 { return }
    let u = clamp((t - upT) / upDur, 0, 1)
    if u >= 1 { upDur = 0; return }
    ctx.setTransform(1, 0, 0, 1, 0, 0)
    ctx.fillStyle = rgba(0, 0, 0, fixed(1 - u * u * (3 - 2 * u), 3)); ctx.fillRect(0, 0, cw * dpr, ch * dpr)
  }
}
