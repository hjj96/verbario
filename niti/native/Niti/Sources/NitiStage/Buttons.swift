// Buttons.swift — what the buttons around the stage do (ui.js's click handlers that reach into the play): the hint, which
// plays the level's solution out of sight and brings it back as a ghost to cut along with (solutionGhost, grabMark),
// and the result's "Again", which winds the try back. Restart and Next are Stage.restart() and Stage.next().

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  /// the hint button: the level comes anew with its solution as a ghost over it (the button goes either way)
  public func hint() {
    onUI(.hintButton(hidden: true))
    guard let g = solutionGhost() else { return }
    ghost = g
    load(idx, again: true)
  }
  /// the result's "Again": the try winds back to the start
  public func again() { startRewind() }

  /// where the hint's finger takes hold of a ring, a carriage or a gold string, and where it draws it to
  func grabMark(_ w: World, _ id: J) -> Mark? {
    switch Action(id) {
    case let .handle(k, v):
      guard k >= 0 && k < w.handles.count else { return nil }
      let h = w.handles[k]
      var to = h.notches[0]
      for n in h.notches where M.abs(n - v) < M.abs(to - v) { to = n }
      if turned(h) {
        let a = knobOf(h, h.pull), b = knobOf(h, to)
        return Mark(t: w.t, x: a.x, y: a.y, pup: -1, cx: a.x, cy: a.y, sid: -1, tx: b.x, ty: b.y, drag: true)
      }
      return Mark(t: w.t, x: h.x, y: h.y + h.pull, pup: -1, cx: h.x, cy: h.y + h.pull, sid: -1, tx: h.x, ty: h.y + to, drag: true)
    case let .car(k, v):
      guard k >= 0 && k < w.rigs.count, w.rigs[k].t == "car" else { return nil }
      let r = w.rigs[k]
      let marks = r.notches ?? [r.x0 ?? .nan], y = (r.y ?? BAR_Y) + CAR_RING
      var to = marks[0]
      for n in marks where M.abs(n - v) < M.abs(to - v) { to = n }
      let rx = r.x ?? .nan
      return Mark(t: w.t, x: rx, y: y, pup: -1, cx: rx, cy: y, sid: -1, tx: to, ty: y, drag: true)
    case let .harp(k, v):
      guard k >= 0 && k < w.harps.count else { return nil }
      let h = w.harps[k]
      var to = 0.0
      for n in h.d where M.abs(n - v) < M.abs(to - v) { to = n }
      let a = harpMid(h, h.depth), b = harpMid(h, to)
      return Mark(t: w.t, x: a.x, y: a.y, pup: -1, cx: a.x, cy: a.y, sid: -1, tx: b.x, ty: b.y, drag: true)
    case let .harpRelease(k):
      guard k >= 0 && k < w.harps.count else { return nil }
      let h = w.harps[k], p = harpMid(h, h.target)
      return Mark(t: w.t, x: p.x, y: p.y, pup: -1, cx: p.x, cy: p.y, sid: -1, lift: true)
    default:
      return nil
    }
  }
  /// the middle of a gold string at a depth (of a ledge on strings, the middle of its board)
  func harpMid(_ h: Harp, _ d: Double) -> P2 {
    let p = harpPts(h, d)
    return h.kind == "ledge" ? ((p[0].x + p[1].x) / 2, (p[0].y + p[1].y) / 2) : p[1]
  }

  /// the level's solution played on a world of its own, recorded as a ghost of the kind "hint"
  func solutionGhost() -> Ghost? {
    let w = World(level, cosmetic: false)
    let r = Rec(frames: [snap(w)])
    var acts = level["solution"].items.map { (t: $0[0].num ?? 0, ids: $0[1].items, done: false) }
    var tail = 0
    while w.t < 18 {
      for ai in acts.indices {
        if acts[ai].done || w.t < acts[ai].t { continue }
        acts[ai].done = true
        for id in acts[ai].ids {
          if id.str == "m" {
            // the puppeteer's thread: the mark goes on it, above the hand
            guard let m = w.master, m.alive else { continue }
            let ln = w.masterLine()
            r.marks.append(Mark(t: w.t, x: ln.0, y: ln.3 - 30, pup: -1, cx: ln.0, cy: ln.3 - 30, sid: -1))
            w.cutMaster()
            continue
          }
          // a hand on a ring or a gold string: the hint shows the finger taking hold and drawing it
          if let s = id.str, isGrabId(s) {
            if let g = grabMark(w, id) { r.marks.append(g) }
            w.cutAction(id)
            continue
          }
          var sid = -1
          if let s = id.str { if let k = Int(s.dropFirst()), k >= 0 && k < w.hooks.count { sid = w.hooks[k].sid } }
          else if let k = id.int { sid = k }
          guard sid >= 0 && sid < w.strings.count, w.strings[sid].alive else { continue }
          let s = w.strings[sid]
          let pts = w.stringPath(s, 18), m = pts[9]
          markCut(r, w, s, m.x, m.y)
          w.cutString(sid)
        }
      }
      w.step()
      if w.n % REC_EVERY == 0 { r.frames.append(snap(w)) }
      if w.status == .lost { break }
      if acts.allSatisfy({ $0.done }) && w.allSafe() { tail += 1; if tail > 60 { break } }
    }
    w.events.removeAll()
    return makeGhost(r, w, "hint")
  }
  /// ^[ragc]\d: an action of the hand (a ring, an aim, a gold string, a carriage)
  func isGrabId(_ s: String) -> Bool {
    let u = Array(s.utf8)
    guard u.count >= 2 else { return false }
    return (u[0] == UInt8(ascii: "r") || u[0] == UInt8(ascii: "a") || u[0] == UInt8(ascii: "g") || u[0] == UInt8(ascii: "c"))
      && u[1] >= 0x30 && u[1] <= 0x39
  }
}
