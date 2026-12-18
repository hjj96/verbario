// Lessons.swift — the ghost finger that teaches, as ui.js draws it: on the first level, a swipe across the first string
// until the first cut (drawTutorial); on a level that brings a new gesture, that gesture until it is made once
// (drawLesson).

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  func drawTutorial(_ t: Double) {
    guard on("drawTutorial") else { return }
    if idx != 0 || firstCut || state != .play { return }
    guard let s = world.strings.first(where: { $0.alive }) else { return }
    let pts = world.stringPath(s, 16), m = pts[7]
    let cyc = 2.4, u = t.truncatingRemainder(dividingBy: cyc) / cyc
    if u > 0.62 { return }
    let k = u / 0.62, e = k * k * (3 - 2 * k), a = M.sin(PI * k)
    let x0 = m.x - 52, y0 = m.y + 16, x1 = m.x + 52, y1 = m.y - 16
    let x = x0 + (x1 - x0) * e, y = y0 + (y1 - y0) * e
    ctx.strokeStyle = rgba(242, 238, 236, fixed(0.35 * a, 3)); ctx.lineWidth = 2; ctx.lineCap = .round
    line(x0 + (x - x0) * 0.35, y0 + (y - y0) * 0.35, x, y)
    ctx.fillStyle = rgba(242, 238, 236, fixed(0.16 * a, 3))
    ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill()
    ctx.strokeStyle = rgba(242, 238, 236, fixed(0.6 * a, 3)); ctx.lineWidth = 1.2
    ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke()
  }

  /// the ghost finger, a breath of light with a ring round it, at (x, y)
  func lessonFinger(_ x: Double, _ y: Double, _ a: Double) {
    ctx.fillStyle = rgba(242, 238, 236, fixed(0.16 * a, 3)); ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill()
    ctx.strokeStyle = rgba(242, 238, 236, fixed(0.6 * a, 3)); ctx.lineWidth = 1.2; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke()
  }
  func drawLesson(_ t: Double) {
    guard on("drawLesson") else { return }
    guard let lesson = level["lesson"].str, !lesson.isEmpty, !lessons.contains(lesson), state == .play, !noIntro else { return }
    if lesson == "aim" && !world.cannons.isEmpty {
      let c = world.cannons.first { $0.aim != nil } ?? world.cannons[0], cyc = 2.6, u = fmod(t, cyc) / cyc
      if u > 0.72 { return }
      let k = clamp((u - 0.12) / 0.45, 0, 1), e = k * k * (3 - 2 * k), al = M.sin(PI * M.min(1, u / 0.72))
      let hp = aimHandle(c, ((c.ang + 20 * M.sin(e * PI)) * PI) / 180)
      lessonFinger(hp.x, hp.y, al)
      return
    }
    if (lesson == "winch" || lesson == "valve") && !world.handles.isEmpty {
      // a finger takes the knob and turns the crank (or the valve's wheel) a quarter round
      guard let h = world.handles.first(where: { $0.kind == lesson }) else { return }
      let cyc = 2.8, u = fmod(t, cyc) / cyc
      if u > 0.7 || h.moving || !grabs.isEmpty { return }
      let k = clamp((u - 0.14) / 0.4, 0, 1), e = k * k * (3 - 2 * k), al = M.sin(PI * M.min(1, u / 0.7))
      let dir: Double = h.notches.contains { $0 > h.pull } ? 1 : -1, kn = knobOf(h, h.pull + dir * h.step * e)
      lessonFinger(kn.x, kn.y, al)
      return
    }
    if lesson == "car", let cars = world.cars {
      // a finger takes the ring under the carriage and leads it along to its farthest mark
      let r = world.rigs[cars[0]], cyc = 2.8, u = fmod(t, cyc) / cyc
      if u > 0.7 || r.moving || !grabs.isEmpty { return }
      let rx = r.x ?? .nan
      let marks = r.notches ?? [r.x0 ?? .nan], far = marks.reduce(rx) { a, b in M.abs(b - rx) > M.abs(a - rx) ? b : a }
      let k = clamp((u - 0.14) / 0.4, 0, 1), e = k * k * (3 - 2 * k), a = M.sin(PI * M.min(1, u / 0.7))
      let x = rx + (far - rx) * e, y = (r.y ?? BAR_Y) + CAR_RING
      lessonFinger(x, y, a)
      return
    }
    if lesson == "harp" && !world.harps.isEmpty {
      // a finger takes the middle of the gold string, pulls it back to its last mark and lets go
      let h = world.harps[0], cyc = 2.8, u = fmod(t, cyc) / cyc
      if u > 0.7 || h.depth > 0.5 || !grabs.isEmpty { return }
      let k = clamp((u - 0.14) / 0.38, 0, 1), e = k * k * (3 - 2 * k), a = M.sin(PI * M.min(1, u / 0.7))
      let n = h.d[h.d.count - 1], p = harpPts(h, 0)[h.kind == "ledge" ? 0 : 1]
      let x = (h.kind == "ledge" ? (h.x1 + h.x2) / 2 : p.x) - h.nx * n * e, y = (h.kind == "ledge" ? (h.y1 + h.y2) / 2 : p.y) - h.ny * n * e
      lessonFinger(x, y, a)
      // the string follows the ghost finger, faintly
      if e > 0.02 && h.kind != "ledge" {
        ctx.strokeStyle = rgba(GOLD, fixed(0.35 * a, 3)); ctx.lineWidth = 1.2
        ctx.beginPath(); ctx.moveTo(h.x1, h.y1); ctx.lineTo(x, y); ctx.lineTo(h.x2, h.y2); ctx.stroke()
      }
      return
    }
    if lesson == "ring" && !world.handles.isEmpty {
      let h = world.handles[0], cyc = 2.6, u = fmod(t, cyc) / cyc
      if u > 0.72 { return }
      let k = clamp((u - 0.12) / 0.4, 0, 1), e = k * k * (3 - 2 * k), a = M.sin(PI * M.min(1, u / 0.72))
      let x = h.x, y = h.y + h.pull + M.min(h.max, 80) * e
      lessonFinger(x, y, a)
    }
  }
}
