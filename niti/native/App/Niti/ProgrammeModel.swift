// ProgrammeModel.swift — what the programme keeps while it is open (ui.js: page, pageAct, doorArt, doorFrame, playDoor,
// watchDoors, markSeen): the page on view, the ten doors and their showing, the director's notes, the tiles of the cast
// and the props. The pictures are the stage's own (NitiStage: DoorArt.draw, Stage.legendTile), drawn by Core Graphics.

import NitiCore
import NitiDraw
import NitiStage
import QuartzCore
import SwiftUI
import UIKit

final class ProgrammeModel: ObservableObject {
  /// the doors, an act, the cast and the props, the acknowledgements (a page the web's programme has not)
  enum Page: Equatable { case doors, act(Int), props, notices }
  /// how a page comes in: an act from the right or the left, the doors back, anything else from below
  enum Turn { case none, inward, back, next, prev }

  @Published private(set) var page: Page = .doors
  @Published private(set) var turn: Turn = .none
  /// a new page (its views start afresh, so it comes in as `turn` says)
  @Published private(set) var serial = 0
  @Published private(set) var doors: [DoorArt] = []
  /// a page turned is still coming in (it comes in as `turn` says)
  @Published private(set) var shown = true
  /// the frames of the doors' showing (only the doors watch it: their pictures are drawn again)
  let clock = DoorClock()
  @Published var notes = false
  /// the act whose door to bring into view when the doors come back
  private(set) var cameFrom: Int? = nil
  /// a finger moved across an act just now: the tap it ends opens nothing
  var swipedAt = Date.distantPast
  /// a thread before a door is cut (its act, the note it sings)
  var onSnip: ((Int, Double) -> Void)? = nil

  private var link: CADisplayLink? = nil
  private var last: CFTimeInterval = 0
  private var reduced = false
  private var pics: [Int: (t: Double?, w: CGFloat, img: CGImage)] = [:]
  private var tiles: [CGImage] = []

  // ---------- open and close ----------
  /// the programme opens on its doors (ui.js openMenu, buildDoors)
  func open(_ stage: Stage, _ p: Saved, reduced: Bool) {
    self.reduced = reduced
    stop()
    doors = stage.doorArts(p, reduced: reduced)
    pics = [:]
    notes = p.notes
    cameFrom = nil
    page = .doors; turn = .none; shown = true; serial += 1
  }
  /// it closes: what the doors have shown is not news any more (ui.js closeMenu, markSeen)
  func close(_ stage: Stage, _ p: Saved) {
    stop()
    stage.markSeen(doors, p)
  }
  /// the progress is reset: the doors are built again
  func rebuild(_ stage: Stage, _ p: Saved) {
    stop()
    doors = stage.doorArts(p, reduced: reduced)
    pics = [:]
    clock.tick += 1
  }

  // ---------- the pages ----------
  /// ui.js showPage: a door still showing its news shows the end of it when you come back
  func show(_ p: Page) {
    let from = page
    if from == .doors && p != .doors {
      for a in doors { a.finish() }
      stop()
    }
    switch (from, p) {
    case (_, .doors): turn = .back; if case .act(let ci) = from { cameFrom = ci } else { cameFrom = nil }
    case (.act(let a), .act(let b)): turn = b > a ? .next : .prev
    default: turn = .inward
    }
    if reduced { turn = .none }
    shown = turn == .none
    page = p
    serial += 1
  }
  /// the new page has appeared: it comes in
  func comeIn() {
    if shown { return }
    withAnimation(.easeOut(duration: turn == .back ? 0.22 : 0.26)) { shown = true }
  }
  func toggleNotes(_ p: Saved) {
    notes.toggle()
    p.notes = notes
  }

  // ---------- the doors' showing ----------
  /// doors with news came into view: each begins a moment later, those that came in together take turns (ui.js
  /// watchDoors, playDoor)
  func inView(_ cis: [Int]) {
    var k = 0
    for ci in cis where ci < doors.count && doors[ci].t == nil {
      doors[ci].play(k); k += 1
    }
    if k > 0 && link == nil { start() }
  }
  /// the doors still waiting to come into view
  var waiting: [Int] { doors.indices.filter { doors[$0].t == nil } }

  private func start() {
    last = 0
    let l = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.fire(_:)))
    l.add(to: .main, forMode: .common)
    link = l
  }
  private func stop() {
    link?.invalidate()
    link = nil
    last = 0
  }
  /// a frame of the display (ui.js doorFrame): the first one takes no time, none more than 50 ms
  fileprivate func step(_ now: CFTimeInterval) {
    let dt = last == 0 ? 0 : min(0.05, now - last)
    last = now
    var more = false
    for a in doors {
      guard a.playing else { continue }
      if a.advance(dt) { onSnip?(a.ci, a.snipHz) }
      if a.playing { more = true }
    }
    clock.tick += 1
    if !more { stop() }
  }

  // ---------- the pictures ----------
  /// a door's picture, `w` points wide and DOOR_H high, at the screen's pixels (drawn again only when it has moved on)
  func picture(_ ci: Int, _ w: CGFloat, _ scale: CGFloat) -> CGImage? {
    guard ci < doors.count, w > 0 else { return nil }
    let a = doors[ci]
    if let p = pics[ci], p.t == a.t, p.w == w { return p.img }
    let d = Double(scale)
    let c = CGCanvas(width: Int((Double(w) * d).rounded()), height: Int((DOOR_H * d).rounded()))
    a.draw(c, Double(w), d)
    guard let img = c.image() else { return nil }
    pics[ci] = (a.t, w, img)
    return img
  }
  /// the tiles of the cast and the props, drawn once (ui.js buildLegend), 84 points square
  func legend(_ stage: Stage, _ scale: CGFloat) -> [CGImage] {
    if tiles.isEmpty {
      tiles = Stage.legend.indices.compactMap { (stage.legendTile($0, Double(scale)) as? CGCanvas)?.image() }
    }
    return tiles
  }
}

/// a frame of the doors' showing
final class DoorClock: ObservableObject {
  @Published var tick = 0
}

/// the display link's target, which does not keep the programme alive
private final class Ticker: NSObject {
  weak var model: ProgrammeModel?
  init(_ m: ProgrammeModel) { model = m }
  @objc func fire(_ l: CADisplayLink) {
    guard let m = model else { l.invalidate(); return }
    m.step(l.timestamp)
  }
}
