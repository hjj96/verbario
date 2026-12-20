// Back.swift — the back of the stage on the GPU (ui.js drawBackGL, shadowMask, castShadows, propShadows, shelfShade,
// shadowBody, watchPace): all that ui.js BACK_FS is given for a frame, and the small picture of the shadows on the
// cloth it reads. The shader itself is the host's (NitiMetal draws it with Metal); the stage only clears its own canvas
// for the play, as ui.js does when the back is on the GPU.

import Foundation
import NitiCore
import NitiDraw

let LIGHT_K = 0.5       // the light map: pixels per css pixel (light is soft, so it can be small)
let DOOR_K = 1.65       // how much bigger a shadow is on the cloth than the thing in front of a door
let SPOT_SH = [8.5, 17.0]  // where the spot throws a shadow on the cloth: it hangs high in front, a little to the left

/// the back of the stage for one frame: what ui.js gives its shader BACK_FS (each named after its uniform)
public struct Back {
  /// the back's pixels (uRes) and its pixels per CSS px (uPx)
  public var w = 1, h = 1, px = 1.0
  /// where the world's origin is on the screen (uO) and the curtain's (uCO), in CSS px; the world's scale (uSc)
  public var ox = 0.0, oy = 0.0, cox = 0.0, coy = 0.0, sc = 1.0
  /// from CSS px to the shadow map's coordinates (uShK), and one of its pixels (uShT)
  public var shKx = 0.0, shKy = 0.0, shTx = 0.0, shTy = 0.0
  /// the time (uT, 0 when the motion is reduced), the batten (uBar) and where it is on the screen (uTopCss)
  public var t = 0.0, bar = BAR_Y, topCss = 0.0
  /// the world in view: x, y, w, h (uView)
  public var view = [0.0, 0.0, 0.0, 0.0]
  /// the colour of the light in this chapter (uMood) and of a door's (uDoorCol), 0…1
  public var mood = [0.0, 0.0, 0.0], doorCol = [1.0, 0.975, 0.94]
  /// four numbers a light: the spots (x, y, r, a; uSpot), the doors (x, y, h, power; uDoor) and their air (reach,
  /// glow, which shadow, width; uDoorB), the lamps of a dark stage (x, y, r, a; uDark). Their counts are uNS, uND, uNK
  public var spots: [Double] = [], doors: [Double] = [], doorsB: [Double] = [], darks: [Double] = []
  /// albedo, haze, door glow, door power (uK)
  public var k = [0.3, 0.0, 0.0, 1.0]
  /// the shadows (uSh): red where the spot cannot reach, green and blue where the first and second door cannot
  public var mask: Canvas? = nil
  public var maskW = 1, maskH = 1
  public init() {}
}

extension Stage {
  // ---------- the shadows, in a small picture ----------
  /// under a door's lamp a ledge is a shelf: all the cloth behind it, away from the lamp, is in its shade
  func shelfShade(_ S: Canvas, _ d: (x: Double, ly: Double), _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ r: Double) {
    let F = 7.0, ax = x1 + (x1 - d.x) * F, ay = y1 + (y1 - d.ly) * F, bx = x2 + (x2 - d.x) * F, by = y2 + (y2 - d.ly) * F
    S.beginPath(); S.moveTo(x1, y1); S.lineTo(x2, y2); S.lineTo(bx, by); S.lineTo(ax, ay); S.closePath(); S.fill()
    S.lineWidth = r * 2; S.beginPath(); S.moveTo(x1, y1); S.lineTo(x2, y2); S.stroke()
  }
  /// the outline of a puppet, filled, for her shadow
  func shadowBody(_ L: Canvas, _ X: [Double], _ Y: [Double], _ s: Double, _ dx: Double, _ dy: Double) {
    let keep = ctx
    ctx = L; L.save(); L.translate(dx, dy)
    pupOutline(X, Y, s)
    L.restore(); ctx = keep
  }
  /// the machinery throws its shadow on the cloth as the puppets and the ledges do: a plain silhouette of every grey
  /// thing (wheels, the hand, shears, fans, winches, valves, carriages, hooks, blades, cannons), in S's own fill
  func propShadows(_ S: Canvas) {
    func disc(_ x: Double, _ y: Double, _ r: Double) { S.beginPath(); S.arc(x, y, r, 0, PI2); S.fill() }
    func seg(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ w: Double) {
      S.lineWidth = w; S.beginPath(); S.moveTo(x1, y1); S.lineTo(x2, y2); S.stroke()
    }
    func ring(_ x: Double, _ y: Double, _ r: Double, _ w: Double) { S.lineWidth = w; S.beginPath(); S.arc(x, y, r, 0, PI2); S.stroke() }
    for s in world.strings where s.kind == .pulley { for K in s.span > 1 ? [s.K, s.K2] : [s.K] { disc(K.x, K.y + WHEEL_R, WHEEL_R) } }
    let rt = state == .rewind && rewind != nil ? rewind!.frames[rewind!.k].t : world.t
    for (ri, rig) in world.rigs.enumerated() {
      let p = rigPos(rig, world.rigT(ri, rt))
      if rig.def["hand"].truthy {
        if let m = world.master, m.rig == ri, !m.alive { continue }
        guard let h = stageHand(rig, ri, p, rt) else { continue }
        var half = 22.0
        for st in world.strings where st.rig == ri { half = M.max(half, M.abs(st.rdx.or(0)) + 8) }
        S.save(); S.translate(h.x, h.y); S.rotate(h.a); seg(-half, 0, half, 0, 5); S.restore()
        // the glove and its sleeve
        let keep = ctx; ctx = S; gloveShape(h.L, h.arm); ctx = keep
        continue
      }
      if rig.t == "car" {
        S.fillRect(p.0 - 13, p.1 - 4, 26, 8)
        seg(p.0, p.1 + 4, p.0, p.1 + CAR_RING - 6.5, 2); ring(p.0, p.1 + CAR_RING, 6.5, 1.8)
        continue
      }
      if rig.t == "yank" {
        var half = 16.0
        for st in world.strings where st.rig == ri { half = M.max(half, M.abs(st.rdx.or(0)) + 7) }
        let sl = yankSleeve(rig)
        seg(p.0 - half, p.1, p.0 + half, p.1, 5); seg(p.0, p.1 - 7, p.0, p.1 + 7, 4)
        seg(p.0, p.1 - 7, sl.0, sl.1, 2.6); seg(sl.0, sl.1, sl.2, sl.3, 10)
        continue
      }
      let cx = rig.cx ?? .nan, cy = rig.cy ?? .nan
      if rig.t == "snip" {
        // the two halves as snipHalf draws them: the shank and the loop off to its own side, the boss round the screw
        let a0 = ((rig.ang ?? 0) * PI) / 180, Lh = snipLen(ri) * rig.def["grip"].or(1)
        for sd in [-1.0, 1.0] {
          let a = a0 + sd * p.2, ux = M.cos(a), uy = M.sin(a), nx = -uy, ny = ux
          let shank = Lh * 0.27, rl = Lh * 0.125, rw = Lh * 0.088, off = (rw - 0.6) * sd
          let lx = cx - ux * (shank + rl) + nx * off, ly = cy - uy * (shank + rl) + ny * off
          seg(cx, cy, lx + ux * (rl - 1.2), ly + uy * (rl - 1.2), 4)
          S.lineWidth = 3.4; S.beginPath(); S.ellipse(lx, ly, rl - 1.7, rw - 1.7, a, 0, PI2); S.stroke()
        }
        disc(cx, cy, 4.6)
        continue
      }
      if rig.plat { continue }
      if rig.t == "wheel" {
        let r = rig.r ?? .nan
        ring(cx, cy, r, 5)
        for k in 0..<3 { let a = p.2 + (Double(k) * PI2) / 3; seg(cx, cy, cx + M.cos(a) * r, cy + M.sin(a) * r, 3.5) }
        disc(cx, cy, 5.5)
      } else { S.fillRect(p.0 - 13, p.1 - 4, 26, 8) }
    }
    for hk in world.hooks where hk.state == .ready { ring(hk.x, hk.y, 4.5, 1.5) }
    for b in world.blades { bladeShape(S, b) }
    for fn in world.fans {
      // the bellows as one outline, so that they shade the cloth evenly: the board with the leather round it, the handle
      // and the nozzle, all turning the same way
      fanFrame(S, fn.x, fn.y, fn.ux, fn.uy)
      S.beginPath(); bellowsPear(S, 1.15, -6)
      S.moveTo(-14, -2.5); S.lineTo(-21, -2.5); S.arc(-21, 0, 2.5, -PI / 2, PI / 2, true); S.lineTo(-14, 2.5); S.closePath()
      S.moveTo(3, -2.2); S.lineTo(3, 2.2); S.lineTo(16, 1.1); S.lineTo(16, -1.1); S.closePath()
      S.fill(); S.restore()
    }
    for h in world.handles {
      if h.kind == "winch" || h.kind == "valve" {
        let kn = knobOf(h, h.pull)
        if h.kind == "winch" { disc(h.x, h.y, WINCH_R + 2); seg(h.x, h.y, kn.x, kn.y, 5) } else {
          ring(h.x, h.y, VALVE_R, 4.5)
          let a = winchAng(h, h.pull)
          for j in 0..<4 { let b = a + (Double(j) * PI) / 2; seg(h.x, h.y, h.x + M.cos(b) * VALVE_R, h.y + M.sin(b) * VALVE_R, 3) }
        }
        ring(kn.x, kn.y, 6.5, 1.8)
      } else { ring(h.x, h.y + h.pull, 6.5, 1.8) }
    }
    for c in world.cannons {
      S.beginPath(); S.moveTo(c.x, c.y); S.lineTo(c.x - 13, c.y + 25); S.lineTo(c.x + 13, c.y + 25); S.closePath(); S.fill()
      S.save(); S.translate(c.x, c.y); S.rotate((c.ang * PI) / 180); seg(-12, 0, c.len - 4, 0, 22); S.restore()
    }
    for h in world.hoops {
      S.lineWidth = 3; S.beginPath(); S.ellipse(h.x, h.y, h.r + 1, h.r * HOOP_K, M.atan2(h.uy, h.ux), 0, PI2); S.stroke()
    }
    for h in world.harps where h.kind == "ledge" { let q = harpPts(h, h.depth); seg(q[0].x, q[0].y, q[1].x, q[1].y, 10) }
  }
  func castShadows(_ S: Canvas, _ door: (x: Double, ly: Double)?) {
    for pl in world.platforms {
      if pl.off || pl.harp != nil || pl.rim != nil { continue }
      if let d = door { shelfShade(S, d, pl.x1, pl.y1, pl.x2, pl.y2, pl.r); continue }
      S.lineWidth = pl.r * 2; S.beginPath(); S.moveTo(pl.x1, pl.y1); S.lineTo(pl.x2, pl.y2); S.stroke()
    }
    for b in world.planks {
      if let d = door { shelfShade(S, d, b.ax, b.ay, b.bx, b.by, b.r); continue }
      S.lineWidth = b.r * 2; S.beginPath(); S.moveTo(b.ax, b.ay); S.lineTo(b.bx, b.by); S.stroke()
    }
    if let d = door { S.save(); S.translate(d.x, d.ly); S.scale(DOOR_K, DOOR_K); S.translate(-d.x, -d.ly) }
    for w in world.weights where !w.gone { S.beginPath(); S.arc(w.x, w.y, w.r, 0, PI2); S.fill() }
    propShadows(S)
    let rw: Snap? = state == .rewind && rewind != nil ? rewind!.frames[rewind!.k] : nil
    for (k, p) in world.puppets.enumerated() {
      var X: [Double], Y: [Double], a = clamp(p.alpha, 0, 1)
      if let rw = rw {
        if rw.meta[k * 2 + 1] == 2 || rw.meta[k * 2 + 1] == 4 || Double(rw.meta[k * 2]) <= 0.05 { continue }
        (X, Y) = fromSnap(rw, k); a = 1
      } else {
        if p.mode == .gone || p.mode == .cannon || p.broken || p.alpha <= 0.05 { continue }
        X = joints(p.x); Y = joints(p.y)
      }
      // close to the lamp of a door the shadow grows huge and soft, and is lost
      if let d = door { let dd = M.hypot(X[HEAD] - d.x, Y[HEAD] - d.ly); a *= clamp((dd - 20) / 40, 0, 1) }
      if a <= 0.02 { continue }
      // glass throws a lighter shadow: most of the light goes through her
      S.globalAlpha = a * (p.glass ? 0.45 : 1)
      shadowBody(S, X, Y, p.s, 0, 0)
      S.globalAlpha = 1
    }
    if door != nil { S.restore() }
  }
  /// the shadows, in a small picture: red where the spot cannot reach, green and blue where the first and second door
  /// cannot. Returns its size
  func shadowMask() -> (Int, Int) {
    let lw = max(1, Int(M.ceil(cw * LIGHT_K))), lh = max(1, Int(M.ceil(ch * LIGHT_K)))
    if shCv == nil || shCv!.width != lw || shCv!.height != lh { shCv = makeCanvas(lw, lh) }
    let S = shCv!
    S.setTransform(1, 0, 0, 1, 0, 0); S.globalCompositeOperation = .sourceOver; S.fillStyle = "#000"
    S.fillRect(0, 0, Double(lw), Double(lh))
    S.globalCompositeOperation = .lighter; S.lineCap = .round; S.lineJoin = .round
    S.setTransform(sc * LIGHT_K, 0, 0, sc * LIGHT_K, (ox + SPOT_SH[0] * sc) * LIGHT_K, (oy + SPOT_SH[1] * sc) * LIGHT_K)
    S.strokeStyle = "#f00"; S.fillStyle = "#f00"
    castShadows(S, nil)
    S.setTransform(sc * LIGHT_K, 0, 0, sc * LIGHT_K, ox * LIGHT_K, oy * LIGHT_K)
    for (i, d) in world.doors.enumerated() {
      if i > 1 || doorVis(d) <= 0.01 { continue }
      let c: Paint = i != 0 ? "#00f" : "#0f0"
      S.strokeStyle = c; S.fillStyle = c
      castShadows(S, (x: d.x, ly: d.y - d.h * 0.5))
    }
    S.globalCompositeOperation = .sourceOver
    return (lw, lh)
  }

  // ---------- the frame's numbers ----------
  /// ui.js drawBackGL: what the shader is given for this frame (kept in `back` for the host)
  func drawBackGL(_ t: Double) {
    let q = fixedBackQ ?? (backQ != 0 ? backQ : M.min(2, dpr))
    var b = Back()
    b.w = max(1, Int(M.round(cw * q))); b.h = max(1, Int(M.round(ch * q)))
    let (lw, lh) = shadowMask()
    b.mask = shCv; b.maskW = lw; b.maskH = lh
    b.px = Double(b.w) / cw
    b.ox = ox; b.oy = oy; b.sc = sc
    // the curtain hangs far behind the play: on a big stage it moves at half the speed of the world
    b.cox = baseOx - cam.x * sc * 0.5; b.coy = baseOy - cam.y * sc * 0.5
    b.shKx = LIGHT_K / Double(lw); b.shKy = LIGHT_K / Double(lh); b.shTx = 1 / Double(lw); b.shTy = 1 / Double(lh)
    b.t = reduced ? 0 : t; b.bar = BAR_Y; b.topCss = BAR_Y * sc + oy
    b.view = [-ox / sc, -oy / sc, cw / sc, ch / sc]
    let m = moodOf()
    b.mood = [m[0] / 255, m[1] / 255, m[2] / 255]
    for s in spots.prefix(4) { b.spots += [s.x, s.y - 14, 124, s.a * (0.5 + 0.5 * houseK)] }
    for (k, d) in world.doors.prefix(4).enumerated() {
      let gl0 = (k < doorGlow.count ? doorGlow[k] : 0).or(0)
      let vis = doorVis(d) * (!world.pools.isEmpty && world.flooded(d) ? 0.22 : 1)
      // the cloth round a door is lit only when she is free: while she goes through, her spot is still on her, and two
      // lights would lie one over the other there; the opening itself brightens instead
      b.doors += [d.x, d.y - d.h * 0.5, d.h, vis * 8.4 * winK * (0.55 + 0.45 * houseK)]
      b.doorsB += [200 + 50 * gl0 + 170 * winK, vis * (0.55 + 0.6 * gl0 + 0.8 * winK), k == 1 ? 1 : 0, d.w]
    }
    if level["dark"].truthy {
      for q2 in lightsOf(t) {
        if b.darks.count >= 12 { break }
        b.darks += [q2.x, q2.y, q2.r, 0.7]
      }
    }
    back = b
  }
  /// if the frames come slowly, the back is drawn with fewer pixels, but never fewer than the css has: below that the
  /// hard edges of the shadows on the cloth show their pixels. A step down stays only if the frames then come quicker:
  /// a screen held at thirty frames (a phone saving its battery) is no quicker with fewer pixels, and the back would
  /// go coarse for nothing; then the pixels come back and the watch stops
  func watchPace(_ dt: Double) {
    if !bg || paceDone || hidden || clock < 1.5 || fixedBackQ != nil { return }
    paceAcc += dt; paceN += 1
    if paceN < 40 { return }
    let avg = paceAcc / Double(paceN)
    paceAcc = 0; paceN = 0
    if let tr = paceTry {
      if avg > tr.avg * 0.88 { backQ = tr.q; paceDone = true }
      paceTry = nil; paceSlow = 0
      return
    }
    let q = backQ != 0 ? backQ : M.min(2, dpr)
    paceSlow = avg > 0.021 ? paceSlow + 1 : 0
    if paceSlow >= 2 && q > 1 { paceTry = (q: backQ, avg: avg); backQ = M.max(1, q * 0.7); paceSlow = 0 }
  }
}
