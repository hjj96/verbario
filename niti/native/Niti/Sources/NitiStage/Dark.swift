// Dark.swift — darkness, as ui.js draws it: only the lights show the stage; the door, the glints of the strings and of
// the sparks stay. And light as a rule: lamps over the stage, and hooks that catch only in the light.

import Foundation
import NitiCore
import NitiDraw

/// how a hook under the light rule last was: awake or asleep, and when it woke
final class Wake { var awake: Bool, at: Double; init(awake: Bool, at: Double) { self.awake = awake; self.at = at } }
let WAKE_T = 0.45

extension Stage {
  /// the world knows its lights (the same ones decide which hooks are awake)
  func lightsOf(_ t: Double) -> [Light] { world.lights() }

  func drawDark(_ t: Double) {
    guard on("drawDark") else { return }
    // the lights go down after a short look at the stage, and come up again when she is through
    var fade = clamp((world.t - 0.7) / 0.9, 0, 1)
    if state == .won { if wonAt < 0 { wonAt = t }; fade *= 1 - clamp((t - wonAt) / 0.6, 0, 1) } else { wonAt = -1 }
    if fade <= 0 { drawNight(t, 0); return }
    let PW = Int(M.round(cw * dpr)), PH = Int(M.round(ch * dpr))
    if darkCv == nil || darkCv!.width != PW || darkCv!.height != PH { darkCv = ctx.makeCanvas(PW, PH) }
    let d = darkCv!
    d.setTransform(1, 0, 0, 1, 0, 0); d.globalCompositeOperation = .sourceOver; d.clearRect(0, 0, Double(PW), Double(PH))
    d.fillStyle = rgba(0, 0, 0, fixed(0.97 * fade, 3)); d.fillRect(0, 0, Double(PW), Double(PH))
    d.globalCompositeOperation = .destinationOut
    for L in lightsOf(t) {
      let sx = (L.x * sc + ox) * dpr, sy = (L.y * sc + oy) * dpr, r = L.r * sc * dpr
      // a clean edge in two steps, as the pools of the spot have: the light, a ring of half light, the dark
      let e = 1 / M.max(r, 1), g = d.createRadialGradient(sx, sy, 0, sx, sy, r)
      g.addColorStop(0, rgba(0, 0, 0, 1)); g.addColorStop(0.71 - e, rgba(0, 0, 0, 1)); g.addColorStop(0.71 + e, rgba(0, 0, 0, 0.6))
      g.addColorStop(0.78 - e, rgba(0, 0, 0, 0.6)); g.addColorStop(0.78 + e, rgba(0, 0, 0, 0)); g.addColorStop(1, rgba(0, 0, 0, 0))
      d.fillStyle = .gradient(g); d.beginPath(); d.arc(sx, sy, r, 0, PI2); d.fill()
    }
    d.globalCompositeOperation = .sourceOver
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.drawImage(d, 0, 0); ctx.restore()
    drawNight(t, fade)
    // what still shows in the dark
    ctx.globalAlpha = 0.3 * fade + (1 - fade)
    ctx.lineCap = .round
    for s in world.strings {
      if !s.alive || s.hand { continue }
      let pts = s.kind == .pulley ? ropeOver((world.ex(s.A), world.ey(s.A)), (world.ex(s.B), world.ey(s.B)), s.K, s.span > 1 ? s.K2 : nil, s.wrap)
        : world.stringPath(s, 16)
      if s.hT != nil && !s.cable { strokeHardening(pts, world.grey(s), 1.2, 1.2, false); continue }
      if s.elastic { strokeRubber(pts, world.stretch(s), s.len, 1.2); continue }
      ctx.strokeStyle = s.cable ? COL.cable : COL.thread; ctx.lineWidth = 1.2; poly(pts)
    }
    ctx.globalAlpha = 0.45 * fade + (1 - fade)
    drawSparks(t)
    ctx.globalAlpha = 1
    // a lit plate shines in the dark
    if world.hasPlates { for pl in world.platforms where pl.plate && plateOn(pl, world.t) > 0 { drawPane(pl, world.t, 1) } }
    if world.hoops.contains(where: { $0.done }) { drawHoops(world.t, false, nil, true); drawHoops(world.t, true, nil, true) }
    // where light is the rule the puppets carry no light of their own (it would wake every hook they pass), so they
    // show in the dark as faintly as the threads do
    if world.lightRule {
      for p in world.puppets where p.mode != .gone && !p.broken && p.alpha > 0 {
        drawBody(joints(p.x), joints(p.y), p.s, 0.42 * fade * clamp(p.alpha, 0, 1), false, pupMotion(p, joints(p.x), joints(p.y), t), p.glass)
      }
    }
    drawDoor(t)
  }

  /// a lamp hangs from the bar above the pool it lights: a dark can with a lens; lit, a warm cone runs down to the pool,
  /// and a thin gold arc round the lens shows how much of the light is left
  func lamp(_ L: J, _ on: Double, _ rem: Double?, _ fade: Double) {
    let x = L["at"][0].d, y = L["at"][1].d, fy = BAR_Y + 14
    if on > 0 {
      let g = ctx.createLinearGradient(0, fy, 0, y)
      g.addColorStop(0, rgba(WARM, fixed(0.16 * on * fade, 3))); g.addColorStop(1, rgba(WARM, 0))
      let r = L["r"].or(100) * 0.55
      ctx.fillStyle = .gradient(g)
      ctx.beginPath(); ctx.moveTo(x - 5, fy); ctx.lineTo(x + 5, fy); ctx.lineTo(x + r, y); ctx.lineTo(x - r, y); ctx.closePath(); ctx.fill()
    }
    ctx.fillStyle = COL.thing
    ctx.fillRect(x - 1, BAR_Y, 2, 5)
    ctx.beginPath(); ctx.moveTo(x - 5, BAR_Y + 4); ctx.lineTo(x + 5, BAR_Y + 4); ctx.lineTo(x + 7, fy); ctx.lineTo(x - 7, fy); ctx.closePath(); ctx.fill()
    ctx.fillStyle = on > 0 ? rgba(WARM, fixed(0.55 + 0.45 * on, 3)) : rgb(GREY[1])
    ctx.beginPath(); ctx.ellipse(x, fy, 6, 6 * TURN, 0, 0, PI2); ctx.fill()
    if on <= 0 { ctx.strokeStyle = COL.cable; ctx.lineWidth = 1; ctx.stroke() }
    if on > 0, let rem = rem, rem < 1 {
      ctx.strokeStyle = COL.gold; ctx.lineWidth = 1.3; ctx.lineCap = .round
      ctx.beginPath(); ctx.arc(x, BAR_Y + 9, 11, -PI / 2, -PI / 2 + PI2 * clamp(rem, 0, 1)); ctx.stroke()
    }
  }

  func drawNight(_ t: Double, _ fade: Double) {
    let defs = world.lightDefs
    if defs.isEmpty && !world.lightRule { return }
    ctx.save()
    // a spotlight on a carriage: a warm cone from its lens down to its pool
    for L in world.lights() where L.kind == "beam" {
      let fy = L.fy + 13, r = L.r * 0.55, g = ctx.createLinearGradient(0, fy, 0, L.y)
      g.addColorStop(0, rgba(WARM, fixed(0.16 * fade, 3))); g.addColorStop(1, rgba(WARM, 0))
      ctx.fillStyle = .gradient(g)
      ctx.beginPath(); ctx.moveTo(L.fx - 5, fy); ctx.lineTo(L.fx + 5, fy); ctx.lineTo(L.x + r, L.y); ctx.lineTo(L.x - r, L.y); ctx.closePath(); ctx.fill()
      ctx.fillStyle = COL.thing
      ctx.beginPath(); ctx.moveTo(L.fx - 5, L.fy + 4); ctx.lineTo(L.fx + 5, L.fy + 4); ctx.lineTo(L.fx + 7, fy); ctx.lineTo(L.fx - 7, fy); ctx.closePath(); ctx.fill()
      ctx.fillStyle = rgba(WARM, 1); ctx.beginPath(); ctx.ellipse(L.fx, fy, 6, 6 * TURN, 0, 0, PI2); ctx.fill()
    }
    for L in defs {
      if !L["at"].truthy { continue }
      var on = 1.0
      var rem: Double? = nil
      if L["plate"].exists {
        let k = L["plate"].int ?? -1
        on = 0
        if k >= 0 && k < world.platforms.count && world.platforms[k].pressed {
          let pl = world.platforms[k]
          if L["dur"].truthy {
            let dur = L["dur"].d, left = dur - (world.t - pl.pressT)
            on = clamp(left / 0.25, 0, 1); rem = left / dur
          } else { on = 1 }
        }
      }
      ctx.globalAlpha = on > 0 ? 1 : 0.8 * fade + (1 - fade)
      lamp(L, on, rem, fade)
    }
    ctx.globalAlpha = 1
    if world.lightRule {
      // the look of a sleeping and a waking hook: ui.js keeps three to choose from; 'A' is the one it shows
      let S = "A"
      if wakeW !== world { wakeT.removeAll(); wakeW = world }
      ctx.lineCap = .round
      for hk in world.hooks {
        if hk.state != .ready { wakeT[hk.id] = nil; continue }
        let awake = world.lit(hk.x, hk.y), top: Double? = hk.len > 1 ? hk.y - 4.5 : nil
        let w: Wake
        if let had = wakeT[hk.id] { w = had } else { w = Wake(awake: awake, at: -9); wakeT[hk.id] = w }
        if awake && !w.awake { w.at = t }
        w.awake = awake
        if !awake {
          // asleep: A a grey ring on a dim thread; B a broken red ring; C nothing but the thread, faint
          if let top = top { ctx.globalAlpha = S == "C" ? 0.3 : 0.45; ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.2; line(hk.ax, hk.ay, hk.x, top) }
          ctx.globalAlpha = 1
          if S == "A" {
            if hk.len <= 1 { ctx.fillStyle = COL.thing; ctx.beginPath(); ctx.arc(hk.x, hk.y, 2.4, 0, PI2); ctx.fill() }
            ctx.strokeStyle = COL.cable; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5, 0, PI2); ctx.stroke()
          } else if S == "B" {
            ctx.globalAlpha = 0.7; ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5; ctx.setLineDash([2.2, 2.5])
            ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5, 0, PI2); ctx.stroke(); ctx.setLineDash([]); ctx.globalAlpha = 1
          }
          continue
        }
        // awake: the hook itself is drawn with the others; here only the sign that it woke
        let u = reduced ? 1 : (t - w.at) / WAKE_T
        if S == "A" {
          ctx.strokeStyle = rgba(GOLD, 0.55); ctx.lineWidth = 1; ctx.beginPath(); ctx.arc(hk.x, hk.y, 8, 0, PI2); ctx.stroke()
        } else if S == "B" {
          ctx.strokeStyle = rgba(255, 255, 255, 0.9); ctx.lineWidth = 1.3; ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5, PI * 1.1, PI * 1.45); ctx.stroke()
        }
        if u < 1 && S != "B" {
          let e = 1 - (1 - u) * (1 - u)
          ctx.strokeStyle = rgba(GOLD, fixed(0.9 * (1 - u), 3)); ctx.lineWidth = 1.4
          ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5 + 13 * e, 0, PI2); ctx.stroke()
        } else if u < 1 {
          ctx.strokeStyle = rgba(255, 255, 255, fixed(0.8 * (1 - u), 3)); ctx.lineWidth = 1.2
          ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5 + 6 * u, 0, PI2); ctx.stroke()
        }
      }
    }
    ctx.restore()
  }
}
