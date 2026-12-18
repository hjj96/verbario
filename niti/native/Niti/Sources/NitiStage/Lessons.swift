// Lessons.swift — the ghost finger that teaches, as ui.js draws it: on the first level, a swipe across the first string
// until the first cut (drawTutorial); on a level that brings a new gesture, that gesture until it is made once
// (drawLesson, still in Stubs.swift: it waits for the handles, the cannons and the input).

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
}
